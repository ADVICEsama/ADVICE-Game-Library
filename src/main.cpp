#include "Share.h"
#include "Catalog.h"
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QIcon>
#include <QImageReader>
#include <QFontDatabase>
#ifdef Q_OS_WIN
#include "PointerProbe.h"
#include <QDragEnterEvent>
#include <QScopeGuard>
#include <QMimeData>
#include <windows.h>
#include <bcrypt.h>
static bool verifyBundle(const uchar *data,qint64 size,const QByteArray &expected){
    if(size<=0||size>UINT32_MAX||expected.size()!=32)return false;
    BCRYPT_ALG_HANDLE alg=nullptr;
    if(BCryptOpenAlgorithmProvider(&alg,BCRYPT_SHA256_ALGORITHM,nullptr,0)<0)return false;
    QByteArray digest(32,Qt::Uninitialized);
    auto result=BCryptHash(alg,nullptr,0,const_cast<PUCHAR>(data),ULONG(size),reinterpret_cast<PUCHAR>(digest.data()),32);
    BCryptCloseAlgorithmProvider(alg,0);
    return result>=0&&digest==expected;
}
#else
#include <QQuickImageProvider>
#include <QJniObject>
#include <QJniEnvironment>
#include <QThreadPool>
#include <atomic>
// Keep local covers independent of network timeouts. The engine owns each
// response until finished(), including jobs cancelled during delegate reuse.
class CoverResponse final: public QQuickImageResponse {
public:
    std::atomic_bool cancelled{false};
    QImage image;
    void cancel() override { cancelled.store(true); }
    QQuickTextureFactory *textureFactory() const override {
        return image.isNull()?nullptr:QQuickTextureFactory::textureFactoryForImage(image);
    }
    QString errorString() const override {
        return image.isNull()&&!cancelled.load()?QStringLiteral("封面加载失败"):QString();
    }
    void complete(QImage result){
        if(!cancelled.load())image=std::move(result);
        emit finished();
    }
};
class CoverProvider: public QQuickAsyncImageProvider {
    QThreadPool pool;
    using Decode=QImage (*)(const QString &,const QSize &,const std::atomic_bool &);
    Decode decode;
public:
    CoverProvider(int threads,Decode fn):decode(fn){pool.setMaxThreadCount(threads);}
    QQuickImageResponse *requestImageResponse(const QString &id,const QSize &requested) override {
        auto job=new CoverResponse;
        pool.start([job,id,requested,fn=decode]{
            QImage image;
            if(!job->cancelled.load())image=fn(id,requested,job->cancelled);
            job->complete(std::move(image));
        });
        return job;
    }
};
class RemoteImages : public CoverProvider {
public:
    RemoteImages():CoverProvider(2,read){}
    static QImage read(const QString &id,const QSize &requested,const std::atomic_bool &cancelled){
        auto url=QString::fromUtf8(QByteArray::fromBase64(id.toLatin1(),QByteArray::Base64UrlEncoding));
        auto str=QJniObject::fromString(url);
        auto result=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/RemoteImage","read","(Ljava/lang/String;)[B",str.object<jstring>());
        if(!result.isValid()||cancelled.load())return {};
        QJniEnvironment env;auto bytes=result.object<jbyteArray>();
        QByteArray data(env->GetArrayLength(bytes),Qt::Uninitialized);
        env->GetByteArrayRegion(bytes,0,data.size(),reinterpret_cast<jbyte*>(data.data()));
        QBuffer buffer(&data);buffer.open(QIODevice::ReadOnly);QImageReader reader(&buffer);
        QSize size=reader.size();if(!size.isValid()||qint64(size.width())*size.height()>32000000)return {};
        if(cancelled.load())return {};
        if(requested.width()>0&&requested.width()<size.width())reader.setScaledSize(size.scaled(requested.width(),8192,Qt::KeepAspectRatio));
        return reader.read();
    }
};
class AssetImages : public CoverProvider {
public:
    AssetImages():CoverProvider(QThread::idealThreadCount()>=6?2:1,read){}
    static QImage read(const QString &id,const QSize &requested,const std::atomic_bool &cancelled){
        if(id.contains("..")||(!id.startsWith("media/")&&!id.startsWith("assets/qq-")))return {};
        QImageReader reader("assets:/viewer/"+id);
        QSize size=reader.size();if(cancelled.load()||!size.isValid()||size.isEmpty())return {};
        if(requested.width()>0&&requested.width()<size.width())reader.setScaledSize(QSize(requested.width(),qMax(1,requested.width()*size.height()/size.width())));
        return reader.read();
    }
};
#endif

#include "Reader.h"
#ifdef Q_OS_WIN
#include "ShelfTests.h"
#endif
#include "PackFiles.h"

// Read once per gesture so an OS preference change takes effect without a restart.
bool Catalog::systemMotionAllowed() const {
    if(testing)return true; // Deterministic motion tours on headless runners.
#ifdef Q_OS_WIN
    BOOL enabled=TRUE;
    return !SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION,0,&enabled,0)||enabled;
#elif defined(Q_OS_ANDROID)
    return QJniObject::callStaticMethod<jboolean>("android/animation/ValueAnimator","areAnimatorsEnabled","()Z");
#else
    return true;
#endif
}
static QFile report;
static QElapsedTimer clockMs;
static void record(QtMsgType,const QMessageLogContext &, const QString &msg){
    static QMutex lock;
    QMutexLocker guard(&lock);
    report.write(QByteArray::number(clockMs.elapsed())+" "+msg.toUtf8()+"\n");report.flush();
}

#ifndef MAOMAO_UNIFIED
int main(int argc,char**argv){
    clockMs.start();
    QSettings config(QSettings::IniFormat,QSettings::UserScope,"MaoMaoOpen","NativePreview");
    const bool self=std::any_of(argv+1,argv+argc,[](const char *s){return !strcmp(s,"--self-test");});
    const bool test=self||std::any_of(argv+1,argv+argc,[](const char *s){return !strcmp(s,"--bench")||!strcmp(s,"--demo")||!strcmp(s,"--test-records");});
    const bool forceSoftware=std::any_of(argv+1,argv+argc,[](const char *s){return !strcmp(s,"--software");});
    const bool software=forceSoftware||qEnvironmentVariable("QT_QUICK_BACKEND")=="software"||(!test&&config.value("ui/software",0).toInt());
    if(software)QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
    QSurfaceFormat format=QSurfaceFormat::defaultFormat();format.setSwapInterval(1);QSurfaceFormat::setDefaultFormat(format);
    QGuiApplication app(argc,argv);
    const QString incoming,previewSite;
    const auto args=app.arguments();
#else
int runUnifiedViewer(QGuiApplication &app,bool software,const QStringList &args,bool &returnHome,const QString &incoming,const QString &previewSite){
    clockMs.start();
    app.setQuitOnLastWindowClosed(true);
    const bool self=args.contains("--self-test");
    const bool test=self||args.contains("--bench")||args.contains("--demo")||args.contains("--test-records");
#endif
    app.setOrganizationName("MaoMaoOpen"); app.setApplicationName("Viewer");
    const bool demo=args.contains("--demo"),bench=args.contains("--bench");
    QDir home(QCoreApplication::applicationDirPath());
    if(bench||demo){
        report.setFileName(home.filePath(demo?"demo.log":"benchmark.log"));
        if(!report.open(QIODevice::WriteOnly|QIODevice::Truncate))return 3;
        qInstallMessageHandler(record);
    }
    app.setWindowIcon(QIcon(":/app.png"));
    app.setApplicationDisplayName(QLocale::system().language()==QLocale::English ? QStringLiteral("ADVICE's Game Library") : QStringLiteral("猫猫游戏库"));
    #ifdef Q_OS_WIN
    QFont font; font.setFamily("Microsoft YaHei UI");
    font.setHintingPreference(QFont::PreferNoHinting);
    font.setStyleStrategy(QFont::StyleStrategy(QFont::PreferAntialias|QFont::NoSubpixelAntialias)); // Keep automatic fallback. Extra families trigger a full font scan at first layout.
    #else
    QFont font=app.font();
    #endif
    font.setPixelSize(14);app.setFont(font);
    bool shelfProbe=false;
#ifdef Q_OS_WIN
    shelfProbe=bench&&args.contains("--qa-shelf");
    std::unique_ptr<QTemporaryDir> shelfDir;
    if(shelfProbe){
        shelfDir=std::make_unique<QTemporaryDir>();
        if(!shelfDir->isValid())return 220;
        QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,shelfDir->path());
    }
#endif
    Catalog catalog(test&&!shelfProbe);
    bool standalone=false;
    #ifdef Q_OS_ANDROID
    const bool mobile=true;
    QString site="assets:/viewer";
    #else
    const bool mobile=args.contains("--mobile");
    QString site;
    QFile bundle;
    const uchar *registered=nullptr;
    auto releaseBundle=qScopeGuard([&]{if(registered)QResource::unregisterResource(registered);});
    const auto portable=home.filePath("viewer.data");
    standalone=args.contains("--bundle")||QFileInfo::exists(portable);
    if(standalone){
        bundle.setFileName(args.contains("--bundle")?args.value(args.indexOf("--bundle")+1):portable);
        bool ok=bundle.open(QIODevice::ReadOnly)&&bundle.size()>56&&bundle.seek(bundle.size()-56);
        const auto footer=ok?bundle.read(56):QByteArray();
        const auto bytes=footer.mid(8,16).toLongLong(nullptr,16);
        ok=ok&&footer.startsWith("MIAOV42!")&&bytes>20&&bytes<bundle.size()-56;
        auto data=ok?bundle.map(bundle.size()-56-bytes,bytes):nullptr;
        if(!data||!verifyBundle(data,bytes,footer.right(32))||!QResource::registerResource(data)){
            if(!test)MessageBoxW(nullptr,L"游戏资料包不完整，请重新获取原始 EXE。",L"猫猫游戏库",MB_ICONERROR);
            return 12;
        }
        registered=data;
        if(bench)qInfo()<<"verified";
        site=":/viewer";
    }else if(!previewSite.isEmpty())site=previewSite;
    else if(args.contains("--site"))site=QDir(args.value(args.indexOf("--site")+1)).absolutePath();
    else {site=":";standalone=true;}
    #endif
    if(mobile)catalog.setMobile();
    const bool loaded=!site.isEmpty()&&catalog.load(site,demo||(bench&&args.contains("--design")&&!args.contains("--fixture-art")));
    if(!loaded||!QImageReader::supportedImageFormats().contains("webp")){
        if(bench||demo)qWarning()<<"missing catalog or WebP";
        #ifdef Q_OS_WIN
        else MessageBoxW(nullptr,L"无法读取观众版资料或 WebP 组件。请检查资料路径并保留完整插件文件夹。",L"猫猫游戏库",MB_OK|MB_ICONERROR);
        #endif
        return 2;
    }
    if(bench)qInfo()<<"loaded"<<catalog.rowCount()<<"software"<<software;
    auto images=new CardImages;
#ifdef Q_OS_WIN
    // Compare the very same synthetic site using the production card image provider.
    // The round trip stays in memory and never touches the user's installed library.
    if(bench&&args.contains("--qa-packed-site")){
        if(!args.contains("--site")||standalone||!incoming.isEmpty())return 135;
        QDir fixture(site);
        QMap<QString,QString> files;
        files.insert("data/games.js",fixture.filePath("data/games.js"));
        for(const auto &area:{"media/thumb","media/lite","media/full","assets"}){
            QDir dir(fixture.filePath(area));
            for(const auto &info:dir.entryInfoList(QDir::Files|QDir::NoSymLinks)){
                const QString key=QString(area)+"/"+info.fileName();
                if(cards::valid(key))files.insert(key,info.filePath());
            }
        }
        try{
            const auto transient=QUuid::createUuid().toString();
            images->images=cards::unpack(cards::pack(files,transient),transient);
            const auto payload=images->images.take("data/games.js");
            if(!catalog.parse("image://cards/fixture/",payload,false)){delete images;return 136;}
        }catch(...){delete images;return 136;}
        qInfo()<<"packed fixture"<<catalog.rowCount()<<images->images.size();
    }
#endif
    if(bench&&args.contains("--qa-profile")){
        Reader r(catalog,images,true);
        auto loadPack=[&](const QString &arg){
            r.open();r.testOpen(args.value(args.indexOf(arg)+1),qEnvironmentVariable("MAOMAO_TEST_PASSWORD"));
            QElapsedTimer elapsed;elapsed.start();
            while(r.property("busy").toBool()&&elapsed.elapsed()<30000){app.processEvents();QThread::msleep(3);}
            return !r.property("visible").toBool()&&!r.property("busy").toBool();
        };
        if(!loadPack("--qa-profile"))return 91;
        const auto p=catalog.property("profile").toMap(),d=catalog.property("drives").toMap();
        if(!catalog.needsNotice()||!p["adultOnly"].toBool()||p["about"]!="Example\nLibrary"||p["disclaimer"]!="Example terms"||p["notice"]!="Example notice"
            ||!p["groups"].toStringList().contains("123456")||!p["qr"].toStringList().contains("123456")
            ||d["code"]!="fixture"||d["quark"]!="https://pan.quark.cn/"
            ||images->requestImage("test/assets/qq-123456.png",nullptr,{}).isNull())return 92;
        auto token=catalog.noticeToken();
        if(!loadPack("--qa-clean"))return 93;
        auto clean=catalog.property("profile").toMap();
        if(catalog.needsNotice()||clean["adultOnly"].toBool()||!clean["about"].toString().isEmpty()||!clean["notice"].toString().isEmpty()||!clean["disclaimer"].toString().isEmpty()
            ||!clean["groups"].toStringList().isEmpty()||!clean["qr"].toStringList().isEmpty()||catalog.noticeToken()==token
            ||!catalog.property("drives").toMap()["code"].toString().isEmpty()
            ||images->images.contains("assets/qq-123456.png"))return 94;
        delete images;return 0;
    }
    if(bench&&args.contains("--qa-local")){
        QTemporaryDir d;
        if(!d.isValid())return 71;
        const QString path=args.value(args.indexOf("--qa-local")+1),dest=d.filePath("current.mmcards");
        auto wait=[&](Reader &r){
            QElapsedTimer elapsed;elapsed.start();
            while(r.property("busy").toBool()&&elapsed.elapsed()<30000){app.processEvents();QThread::msleep(3);}
            return !r.property("visible").toBool()&&!r.property("busy").toBool();
        };
        auto snapshot=[&]{QFile f(dest);return f.open(QIODevice::ReadOnly)?f.readAll():QByteArray();};
        auto pass=qEnvironmentVariable("MAOMAO_TEST_PASSWORD");
        {Reader r(catalog,images,true,true,dest);r.open();r.testOpen(path,pass);if(!wait(r))return 72;}
        const auto before=snapshot();if(!before.startsWith("MMLOCAL1"))return 73;
        {Reader r(catalog,images,true,true,dest);if(!wait(r))return 74;
         r.open();r.testOpen(path,pass+"!");if(wait(r)||snapshot()!=before)return 75;}
        {Reader r(catalog,images,true,true,dest);if(!wait(r))return 76;
         r.open();r.testOpen(path,pass);if(!wait(r)||snapshot()==before)return 77;}
        if(!QFile::remove(dest)||!QFile::copy(path,dest))return 78;
        {Reader r(catalog,images,true,true,dest);if(wait(r))return 79;r.unlock(pass);if(!wait(r))return 80;}
        {Reader r(catalog,images,true,true,dest);if(!wait(r))return 81;}
        const auto copy=d.filePath("copy.mmcards"),plain=d.filePath("plain.mmcards");
        auto bytes=[](const QString &file){QFile f(file);return f.open(QIODevice::ReadOnly)?f.readAll():QByteArray();};
        const auto original=bytes(path);
        if(!QFile::copy(path,copy))return 201;
        try{
            try{PackFiles::convert(copy,copy,true,pass+"!",{},true);return 202;}catch(const QString &){}
            if(bytes(copy)!=original)return 203;
            PackFiles::convert(copy,copy,true,pass,"demo-new",false);
            try{cards::unpack(bytes(copy),pass);return 204;}catch(const QString &){}
            PackFiles::convert(copy,plain,true,"demo-new",{},true);
            const auto entries=cards::unpack(original,pass);
            if(cards::unpack(bytes(plain),{})!=entries||cards::unpack(bytes(copy),"demo-new")!=entries)return 205;
            auto damaged=bytes(plain);damaged[10]^=1;
            try{cards::unpack(damaged,{});return 206;}catch(const QString &){}
            const auto cache=d.filePath("newlocal");
            {Reader r(catalog,images,true,true,cache);r.open();r.testOpen(plain,{});if(!wait(r)||!bytes(cache).startsWith("MMLOCAL1"))return 207;}
            {Reader r(catalog,images,true,true,cache);if(!wait(r))return 208;}
            PackFiles::convert(plain,plain,false,{},"demo-back",false);
            if(cards::unpack(bytes(plain),"demo-back")!=entries)return 209;
        }catch(const QString &error){qWarning()<<error;return 210;}
        qInfo()<<"local restore, replacement, bad password and migration passed";delete images;return 0;
    }
    const bool editProbe=bench&&mobile&&args.contains("--qa-edit");
    std::unique_ptr<QTemporaryDir> editTestDir;
    if(editProbe)editTestDir=std::make_unique<QTemporaryDir>();
    auto editPath=editProbe?editTestDir->filePath("test.mmcards"):QString();
#ifdef Q_OS_WIN
    if(shelfProbe)editPath=shelfDir->filePath("current.mmcards");
#endif
    Reader reader(catalog,images,test,standalone||mobile,editPath,incoming);
    PackFiles packFiles;
    QQmlApplicationEngine engine;
    auto ctx=engine.rootContext();
    ctx->setContextProperty("packFiles",&packFiles);
    engine.addImageProvider("cards",images);
    Share poster(engine);
    poster.readCard=[images](const QString &id){return images->requestImage(id,nullptr,QSize(1600,1600));};
#ifdef Q_OS_ANDROID
    poster.readOnline=[](const QString &id){return RemoteImages::read(id,QSize(1600,1600),std::atomic_bool{false});};
#endif
    if(bench&&args.contains("--qa-consent"))
        reader.simulateIncoming(args.contains("--qa-drop")?QString():args.value(args.indexOf("--qa-consent")+1));
    ctx->setContextProperty("reader",&reader);
#ifdef Q_OS_WIN
    if(bench&&args.contains("--test-pack")){
        QObject::connect(&reader,&Reader::changed,&app,[&]{
            if(!reader.property("busy").toBool()){
                if(!reader.property("message").toString().isEmpty()){qInfo()<<reader.property("message");app.exit(56);return;}
                qInfo()<<"UNLOCKED"<<catalog.total()<<catalog.get(0)["number"];
                int good=0;
                for(auto it=images->images.cbegin();it!=images->images.cend();++it){
                    if(!QImage::fromData(it.value()).isNull())++good;else {app.exit(58);return;}
                }
                qInfo()<<"decoded"<<good;app.exit(good>0?0:57);
            }
        });
        QTimer::singleShot(0,&app,[&]{reader.testOpen(args.value(args.indexOf("--test-pack")+1),qEnvironmentVariable("MAOMAO_TEST_PASSWORD"));});
        return app.exec();
    }
#endif
    #ifdef Q_OS_WIN
    PointerProbe pointer;
    if(bench&&args.contains("--design"))ctx->setContextProperty("designProbe",&pointer);
    if(bench&&args.contains("--pointer"))ctx->setContextProperty("pointerProbe",&pointer);
    #endif
    ctx->setContextProperty("catalog",&catalog);
    ctx->setContextProperty("standalone",standalone);
    ctx->setContextProperty("demoMode",demo||(bench&&args.contains("--design")));
    ctx->setContextProperty("benchMode",bench);
    ctx->setContextProperty("software",software);
    ctx->setContextProperty("liteBench",args.contains("--lite"));
    #ifndef Q_OS_WIN
    engine.addImageProvider("remote",new RemoteImages);
    engine.addImageProvider("library",new AssetImages);
    #endif
    ctx->setContextProperty("compareOnly",args.contains("--compare"));
    if(bench){
        auto start=args.value(args.indexOf("--started")+1).toULongLong(),unpack=args.value(args.indexOf("--unpacked")+1).toULongLong();
        if(start&&unpack>=start)qInfo()<<"runtime-ms"<<(unpack-start);
        qInfo()<<"before-ui";
    }
    engine.load(mobile?QUrl("qrc:/Mobile.qml"):QUrl("qrc:/Main.qml"));
    if(bench)qInfo()<<"ui-loaded";
#ifdef Q_OS_WIN
    if(shelfProbe)return testShelf(app,reader,catalog,qobject_cast<QQuickWindow*>(engine.rootObjects().value(0)),mobile,shelfDir->path());
    if(bench&&args.contains("--qa-notice")){
        auto win=qobject_cast<QQuickWindow*>(engine.rootObjects().value(0));
        if(!win||!catalog.shell||catalog.needsNotice())return 118;
        auto check=[&](const QString &name,const QString &caption){
            for(int i=0;i<14;i++){app.processEvents();QThread::msleep(15);}
            auto button=win->findChild<QQuickItem*>("noticeContinue");
            if(!button||!button->isVisible()||button->property("text").toString()!=caption)return false;
            return win->grabWindow().save(qEnvironmentVariable("TEMP")+(mobile?"/phone-":"/desktop-")+name+".png");
        };
        if(!check("import","解锁并打开"))return 119;
        QJsonObject profile{{"title","示例游戏库"},{"disclaimer","本包评分是整理者的个人体验，仅供参考。"}};
        auto simulate=[&]{
            catalog.parse("image://cards/demo/",mobile::payload({{"games",QJsonArray{}},{"profile",profile}}),false);
            reader.simulateIncoming({});
        };
        simulate();
        if(!catalog.needsNotice()||!check("notice","我已阅读，继续"))return 120;
        auto before=catalog.noticeToken();
        profile["adultOnly"]=true;
        simulate();
        if(before==catalog.noticeToken()||!check("restricted","我已满 18 周岁"))return 121;
        profile.remove("disclaimer");simulate();
        if(!catalog.needsNotice())return 122;
        profile.remove("adultOnly");simulate();
        if(catalog.needsNotice())return 123;
        return 0;
    }
    if(editProbe){
        auto win=qobject_cast<QQuickWindow*>(engine.rootObjects().value(0));
        if(!win||!editTestDir->isValid())return 101;
        auto path=args.value(args.indexOf("--qa-edit")+1);
        auto pass=qEnvironmentVariable("MAOMAO_TEST_PASSWORD");
        auto wait=[&](Reader &r){
            QElapsedTimer timer;timer.start();
            while(r.property("busy").toBool()&&timer.elapsed()<20000){app.processEvents();QThread::msleep(3);}
            return !r.property("busy").toBool()&&!r.property("visible").toBool();
        };
        auto read=[](const QString &name){QFile f(name);return f.open(QIODevice::ReadOnly)?f.readAll():QByteArray();};
        const auto original=read(path);
        reader.testOpen(path,pass);
        if(!wait(reader)||catalog.rowCount()!=3)return 102;
        QString id=catalog.get(0)["id"].toString();
        auto old=reader.draft(id)["item"].toMap();
        if(!QMetaObject::invokeMethod(win,"show",Q_ARG(QVariant,QVariant(0))))return 117;
        if(old.isEmpty())return 103;
        QString error;
        auto connection=QObject::connect(&reader,&Reader::editFinished,&app,[&](QString why){error=why;});
        if(!QMetaObject::invokeMethod(win,"startEdit",Q_ARG(QVariant,QVariant(id)),Q_ARG(QVariant,QVariant(false))))return 104;
        for(int i=0;i<12;++i){app.processEvents();QThread::msleep(15);}
        auto form=win->findChild<QObject*>("mobileEditor");
        if(!form||!form->property("visible").toBool())return 105;
        win->grabWindow().save(qEnvironmentVariable("TEMP")+"/mobile-edit.png");
        form->setProperty("expanded","genres");app.processEvents();
        form->setProperty("expanded","");app.processEvents();
        auto summary=win->findChild<QObject*>("mobileSummary");
        if(!summary||!summary->setProperty("text","line 1\n第二行"))return 106;
        auto back=[&](){return QMetaObject::invokeMethod(win,"requestBack");};
        auto settle=[&](){
            QElapsedTimer elapsed;elapsed.start();
            while(elapsed.elapsed()<270){app.processEvents();QThread::msleep(5);}
        };
        if(!back()||form->property("confirmMode").toInt()!=1)return 131;
        settle();
        if(!back()||!back())return 132;
        settle();
        if(win->findChild<QObject*>("mobileEditor")!=form||form->property("confirmMode").toInt()!=0||
           summary->property("text").toString()!="line 1\n第二行")return 133;
        if(!QMetaObject::invokeMethod(form,"submit"))return 106;
        if(!wait(reader)||!error.isEmpty())return 107;
        settle();
        if(win->findChild<QObject*>("mobileEditor"))return 134;
        qInfo()<<"PASS unsaved confirmation, repeated back, retained text and editor cleanup";
        auto now=reader.draft(id)["item"].toMap();
        if(now["summary"].toString()!="line 1\n第二行"||old["cover"]!=now["cover"])return 108;
        const auto before=read(editPath);
        reader.saveGame({},now,false,{});
        if(!wait(reader)||error.isEmpty()||read(editPath)!=before)return 109;
        now["legacyId"]="09090";now["name"]="Mobile Demo";
        reader.saveGame({},now,false,":/app.png");
        if(!wait(reader)||!error.isEmpty()||catalog.rowCount()!=4)return 110;
        reader.exportCards(pass,{{"adultOnly",true},{"disclaimer","test terms"}});
        if(!wait(reader)||!error.isEmpty()||original!=read(path))return 111;
        const auto files=cards::unpack(read(editPath+".export"),pass);
        auto previous=cards::unpack(original,pass);
        for(auto i=previous.cbegin();i!=previous.cend();++i)
            if(i.key()!="data/games.js"&&files.value(i.key())!=i.value())return 112;
        QObject::disconnect(connection);
        {Reader local(catalog,images,true,true,editPath);
         if(!wait(local)||catalog.rowCount()!=4)return 113;
         local.draft(id);local.saveGame(id,{},true,{});
         if(!wait(local)||catalog.rowCount()!=3)return 114;}
        {Reader fresh(catalog,images,true,true,editPath+".new");
         fresh.draft({});fresh.saveGame({},{{"source","S1"},{"name","First"},{"legacyId","001"}},false,{});
         if(!wait(fresh)||catalog.rowCount()!=1)return 115;
         fresh.testOpen(editPath+".export",pass);
         if(!wait(fresh)||catalog.rowCount()!=4||!catalog.needsNotice()||catalog.property("profile").toMap()["disclaimer"]!="test terms")return 116;}
        qInfo()<<"mobile edit, duplicate, image, delete, create, restore, export and reopen passed";
        return 0;
    }
    if(bench&&args.contains("--qa-incoming")){
        QTimer::singleShot(250,&app,[&]{
            if(incoming.isEmpty()||!reader.property("visible").toBool()||reader.property("file").toString()!=QFileInfo(incoming).fileName())return app.exit(95);
            reader.unlock(qEnvironmentVariable("MAOMAO_TEST_PASSWORD"));
        });
        QObject::connect(&reader,&Reader::imported,&app,[&]{app.exit(catalog.rowCount()==3?0:96);});
        QTimer::singleShot(15000,&app,[&]{app.exit(97);});
    }
    if(bench&&args.contains("--qa-consent")){
        QTimer::singleShot(500,&app,[&]{
            auto window=engine.rootObjects().value(0);
            if(!window||!window->findChild<QObject*>("noticeGate")||reader.property("accepted").toBool()){app.exit(59);return;}
            reader.consent();
            QTimer::singleShot(220,&app,[&]{
                if(args.contains("--qa-drop")){
                    if(!reader.property("visible").toBool())reader.open();
                    auto win=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
                    if(!win)return app.exit(82);
                    auto drop=[win](const QList<QUrl> &urls){
                        QMimeData mime;mime.setUrls(urls);
                        QPoint p(win->width()/2,win->height()/2);
                        QDragEnterEvent enter(p,Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);
                        QCoreApplication::sendEvent(win,&enter);
                        QDragMoveEvent move(p,Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);
                        QCoreApplication::sendEvent(win,&move);
                        QDropEvent event(p,Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);
                        QCoreApplication::sendEvent(win,&event);
                        return enter.isAccepted()&&move.isAccepted()&&event.isAccepted()&&event.dropAction()==Qt::CopyAction;
                    };
                    const QString path=args.value(args.indexOf("--qa-consent")+1);
                    const auto file=QUrl::fromLocalFile(path);
                    if(drop({file,file})||drop({QUrl::fromLocalFile(path+".txt")})||drop({QUrl("https://example.org/game.mmcards")})
                       ||!reader.property("file").toString().isEmpty())return app.exit(83);
                    if(!drop({file})||reader.property("file").toString()!=QFileInfo(path).fileName())return app.exit(84);
                    auto field=win->findChild<QQuickItem*>("cardPassword");
                    if(!field||!field->hasActiveFocus())return app.exit(85);
                    field->setProperty("text","old-password");
                    if(!drop({file})||!field->property("text").toString().isEmpty())return app.exit(86);
                    QTimer::singleShot(350,&app,[&,win]{
                        pointer.shot(win,87);
                        reader.unlock(qEnvironmentVariable("MAOMAO_TEST_PASSWORD"));
                    });
                    return;
                }
                if(!reader.property("visible").toBool()){app.exit(60);return;}
                reader.unlock(qEnvironmentVariable("MAOMAO_TEST_PASSWORD"));
            });
        });
        QObject::connect(&reader,&Reader::imported,&app,[&]{
            QTimer::singleShot(600,&app,[&]{
                if(reader.property("visible").toBool()||catalog.total()<1){app.exit(61);return;}
                qInfo()<<"PASS age gate, incoming card and import"<<catalog.total()<<catalog.get(0)["number"];
                if(args.contains("--qa-drop")){
                    reader.open();
                    QTimer::singleShot(350,&app,[&]{
                        auto win=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
                        pointer.shot(win,88);
                        for(auto button:win->findChildren<QQuickItem*>("exitViewer")){
                            if(button->mapToScene(QPointF(0,0)).y()>=15)continue;
                            qInfo()<<"PASS desktop drop, focus, reselect, import and click exit";
                            pointer.send(button);
                            return;
                        }
                        app.exit(87);
                    });
                    return;
                }
                app.quit();
            });
        });
        QTimer::singleShot(7000,&app,[]{QCoreApplication::exit(62);});
    }
#endif
    if(engine.rootObjects().isEmpty())return 4;
    auto w=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
#ifdef Q_OS_WIN
    if(args.contains("--test-records")){
        QObject::connect(&catalog,&Catalog::localChanged,&app,[&]{
            auto status=catalog.property("migration").toString();
            QFile trace(QCoreApplication::applicationDirPath()+"/records-qa.log");if(trace.open(QIODevice::Append))trace.write(status.toUtf8()+"\n");
            if(status.isEmpty()||status=="正在读取…")return;
            int code=catalog.property("history").toStringList().contains("QA history")?0:68;
            QTimer::singleShot(800,&app,[code]{QCoreApplication::exit(code);});
        });
        QTimer::singleShot(200,&catalog,&Catalog::importLegacy);
        QTimer::singleShot(21000,&app,[]{QCoreApplication::exit(69);});
    }
    if(self){
        if(!standalone||catalog.launch(true))return 13;
        int images=0;
        QDirIterator it(":/viewer/media",{"*.webp"},QDir::Files,QDirIterator::Subdirectories);
        while(it.hasNext()){
            auto path=it.next();if(!QImageReader(path).canRead())return 14;
            if(!images++&&QImage(path).isNull())return 15;
        }
        QTimer::singleShot(420,&app,&QCoreApplication::quit);
    }
#endif
    if(bench||demo){
        const auto launch=args.value(args.indexOf("--started")+1).toULongLong();
        QObject::connect(w,&QQuickWindow::frameSwapped,w,[launch](){
            static bool first=true;
#ifdef Q_OS_WIN
            if(first&&launch)qInfo()<<"launcher-to-frame-ms"<<(GetTickCount64()-launch);
#endif
            first=false;qInfo()<<"swap";
        },Qt::QueuedConnection);
        QObject::connect(w,&QWindow::visibleChanged,w,[](bool v){qInfo()<<"visible"<<v;});
        if(demo)for(int i=0;i<5;++i)QTimer::singleShot(700+600*i,w,[&,i]{
            QString name=mobile?QString("mobile%1.png").arg(i):i?QString("preview%1.png").arg(i):"preview.png";
            w->grabWindow().save(home.filePath(name));
            if(i==4)w->close();else QMetaObject::invokeMethod(w,"demoStep",Q_ARG(QVariant,QVariant(i+1)));
        });
        QTimer::singleShot(55000,&app,[]{qWarning()<<"TIMEOUT";QCoreApplication::exit(5);});
    }
    int result=app.exec();
#ifdef MAOMAO_UNIFIED
    returnHome=w->property("returningHome").toBool();
    if(bench&&args.contains("--return-tour")&&!returnHome&&!result)result=150;
#endif
    if(bench||demo)qInfo()<<"event-loop-end";
    return result;
}
