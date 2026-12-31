#pragma once
#include "Catalog.h"
#include "CardPack.h"
#include "CardServer.h"
#include "MobileCards.h"
#include "Transfer.h"
#include "Delta.h"
#include "UpdateLog.h"
#include "Resolve.h"
#include <QQuickImageProvider>
#include <QImageReader>
#ifdef Q_OS_WIN
#include <commdlg.h>
#endif
class CardImages final: public QQuickImageProvider {
public:
    QReadWriteLock lock;
    cards::Index images;
    CardImages():QQuickImageProvider(Image,ForceAsynchronousImageLoading){}
    QImage requestImage(const QString &id,QSize *actual,const QSize &target) override {
        QByteArray bytes;
        {QReadLocker guard(&lock);bytes=images.value(id.section('/',1));}
        if(bytes.isEmpty())return {};
        QBuffer buffer(&bytes);buffer.open(QIODevice::ReadOnly);QImageReader r(&buffer);
        auto s=r.size();if(s.isEmpty()||qint64(s.width())*s.height()>32000000)return {};
        if(actual)*actual=s;
        if(target.width()>0&&target.width()<s.width())r.setScaledSize(s.scaled(target.width(),8192,Qt::KeepAspectRatio));
        return r.read();
    }
};
class Reader final: public QObject{
    Q_OBJECT
    Q_PROPERTY(bool canSaveAs READ canSaveAs NOTIFY changed)
    Q_PROPERTY(bool publicFile MEMBER publicFile NOTIFY changed)
    Q_PROPERTY(bool accepted MEMBER accepted NOTIFY changed)
    Q_PROPERTY(bool visible MEMBER visible NOTIFY changed)
    Q_PROPERTY(bool restoring MEMBER restoring NOTIFY changed)
    Q_PROPERTY(bool busy MEMBER busy NOTIFY changed)
    Q_PROPERTY(bool requiredPack READ requiredPack NOTIFY changed)
    Q_PROPERTY(QString serverAddress MEMBER serverAddress NOTIFY changed)
    Q_PROPERTY(QString file MEMBER file NOTIFY changed)
    Q_PROPERTY(QString message MEMBER message NOTIFY changed)
    Q_PROPERTY(bool saved READ saved NOTIFY changed)
    Q_PROPERTY(bool high MEMBER high NOTIFY changed)
    Q_PROPERTY(QVariantList libraries MEMBER libraries NOTIFY shelfChanged)
    Q_PROPERTY(QVariantMap updatePreview MEMBER updatePreview NOTIFY previewChanged)
    Q_PROPERTY(QVariantMap duplicateInfo MEMBER duplicateInfo NOTIFY shelfChanged)
    Q_PROPERTY(bool scanning MEMBER scanning NOTIFY shelfChanged)
    Q_PROPERTY(QString shelfError MEMBER shelfError NOTIFY shelfChanged)
    Q_PROPERTY(bool separate MEMBER separate NOTIFY changed)
    Q_PROPERTY(QString localTitle MEMBER localTitle NOTIFY changed)
    Shelf shelf;
    QVariantList libraries;
    QString shelfError,localTitle,shelfQuery,jumpTarget,localSource,restoreTo;
    bool scanning=false,archived=false,separate=false;
    int revision=0,duplicateMode=0;
    QVariantMap duplicateInfo;
    std::shared_ptr<Duplicates> duplicates;
    std::shared_ptr<Match> match;
    // Only the worker waits. It owns the verified snapshot and holds no
    // file lock while the user reviews it. Shutdown interrupts the wait.
    struct Decision { QSemaphore answered; bool accepted=false; };
    std::shared_ptr<Decision> pendingDecision;
    QVariantMap updatePreview;
    delta::ReviewPtr details;
    bool reviewUpdate(QVariantMap info,bool batch){
        auto reply=std::make_shared<Decision>();
        auto thread=QThread::currentThread();
        const auto review=info.take("_review").value<delta::ReviewPtr>();
        info.insert("batch",batch);
        QMetaObject::invokeMethod(this,[this,info,reply,thread,review]{
            if(worker!=thread||thread->isInterruptionRequested())return;
            details=review;pendingDecision=reply;updatePreview=info;emit previewChanged();
        },Qt::QueuedConnection);
        while(!thread->isInterruptionRequested())
            if(reply->answered.tryAcquire(1,150))return reply->accepted&&!thread->isInterruptionRequested();
        return false;
    }
    QThread *scanner=nullptr;
    Catalog &model;
    CardImages *provider;
    QString selected,cache,file,message,serverAddress,loadedStamp;
    bool restoring=false,autoLoad=false,accepted=false,visible=false,busy=false,high=true,unlocked=false,testing=false;
    QTimer poll;
    QThread *worker=nullptr;
    QJsonObject document;
    std::shared_ptr<Catalog::Prepared> previousRows;
    bool editing=false,choosing=false,publicFile=false,choosingArt=false;
    QString openedPath;
    QString pendingExport;
    mobile::Selection selection;
    void rememberActive(){
        if(testing)return;
        loadedStamp=cardserver::stamp(cache);
        shelf.activate(cache);
        QSettings meta(cache+".ini",QSettings::IniFormat);
        meta.setValue("consented",accepted);meta.setValue("archived",false);
        serverAddress=meta.value("server").toString();
        localTitle=QJsonDocument::fromJson(Shelf::readIndex(cache+".labels")).object()["title"].toString();
    }
    void focusGame(){
        const auto id=std::exchange(jumpTarget,QString());
        if(!id.isEmpty())emit gameRequested(id);
    }
    void finishEdit(const QString &error){
        busy=false;choosing=false;
        if(!pendingExport.isEmpty()){QFile::remove(pendingExport);pendingExport.clear();}
        emit changed();emit editFinished(error);
    }
#ifdef Q_OS_ANDROID
    void selectDocument(const QString &path){
        choosing=true;
        auto title=QStringLiteral("游戏卡片-")+QDateTime::currentDateTime().toString("yyyyMMdd-HHmm")+".mmcards";
        QJniObject::callStaticMethod<void>("cn/maomao/library/viewer/ViewerActivity","editDocument",
            "(Ljava/lang/String;Ljava/lang/String;)V",QJniObject::fromString(path).object<jstring>(),QJniObject::fromString(title).object<jstring>());
    }
    void checkDocument(){
        auto result=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","takeEditResult","()Ljava/lang/String;").toString();
        if(result.isEmpty())return;
        if(pendingExport.isEmpty()){
            choosing=false;
            if(std::exchange(choosingArt,false)){
                if(result.startsWith("content://"))loadShelfArt(result);
                else{busy=false;emit changed();emit shelfArt({},result=="cancel"?QString():QStringLiteral("无法读取图片，请重试。"));}
                return;
            }
            if(!result.startsWith("content://")){busy=false;emit changed();emit coverSelected(result);return;}
            auto picked=std::make_shared<mobile::Selection>();
            auto preview=std::make_shared<QString>();
            worker=QThread::create([result,picked,preview]{
                try{
                    mobile::cover(picked->game,picked->files,result);
                    auto thumb=picked->game["cover"].toObject()["thumb"].toString();
                    *preview="data:image/jpeg;base64,"+QString::fromLatin1(picked->files.value(thumb).toBase64());
                }catch(const QString &s){*preview="error"+s;}catch(...){*preview="error图片处理失败";}
            });
            connect(worker,&QThread::finished,this,[this,picked,preview]{
                worker->deleteLater();worker=nullptr;
                if(!preview->startsWith("error"))selection=*picked;
                busy=false;emit changed();emit coverSelected(*preview);
            });
            worker->start();return;
        }
        finishEdit(result=="ok"?QString():result=="cancel"?"已取消导出":"导出失败，请检查文件夹和剩余空间。");
    }
#endif
    void writeDocument(QString id,QVariantMap values,bool remove,QString uri,QString password,bool exporting=false,QString newTitle={}){
        if(busy||(!editing&&!exporting&&newTitle.isEmpty()))return;
        const bool plain=exporting&&values.value("publicPackage").toBool();
        if(newTitle.isEmpty()&&!unlocked&&(!requiredPack()||saved()||exporting||remove||!id.isEmpty())){
            emit editFinished("请先打开本地游戏库。");return;
        }
        busy=true;emit changed();
        struct Job {QJsonObject doc;cards::Index files;QString error;QByteArray json;};
        auto job=std::make_shared<Job>();
        job->doc=unlocked&&newTitle.isEmpty()?document:mobile::emptyLibrary();
        if(!newTitle.isEmpty())job->doc["profile"]=QJsonObject{{"title",newTitle}};
        if(exporting&&(values.contains("notice")||values.contains("disclaimer")||values.contains("adultOnly"))){
            auto profile=job->doc["profile"].toObject();
            for(QString key:{"notice","disclaimer","adultOnly"})
                if(values.contains(key))profile[key]=QJsonValue::fromVariant(values.value(key));
            job->doc["profile"]=profile;
        }
        if(unlocked&&newTitle.isEmpty()){QReadLocker guard(&provider->lock);job->files=provider->images;}
        if(exporting)pendingExport=QStandardPaths::writableLocation(QStandardPaths::CacheLocation)+"/export-"+QUuid::createUuid().toString(QUuid::Id128)+".mmcards";
#ifdef Q_OS_WIN
        if(exporting){
            if(QCoreApplication::arguments().contains("--qa-edit"))pendingExport=cache+".export";
            else{
                const auto name="游戏卡片-"+QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss")+".mmcards";
                const QString proposed=openedPath.isEmpty()?name:QFileInfo(openedPath).dir().filePath(name);
                wchar_t path[32768]={};
                QDir::toNativeSeparators(proposed).left(32766).toWCharArray(path);
                OPENFILENAMEW dlg{};dlg.lStructSize=sizeof(dlg);dlg.hwndOwner=GetActiveWindow();
                dlg.lpstrFilter=L"猫猫游戏卡片 (*.mmcards)\0*.mmcards\0\0";dlg.lpstrDefExt=L"mmcards";
                dlg.lpstrTitle=L"另存为卡片包";dlg.lpstrFile=path;dlg.nMaxFile=32768;
                dlg.Flags=OFN_OVERWRITEPROMPT|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
                pendingExport.clear();
                if(!GetSaveFileNameW(&dlg)){finishEdit("已取消另存为");return;}
                const auto chosen=QString::fromWCharArray(path);
                if(QFileInfo(chosen)==QFileInfo(cache)||(!openedPath.isEmpty()&&QFileInfo(chosen)==QFileInfo(openedPath))||!chosen.endsWith(".mmcards",Qt::CaseInsensitive)){
                    finishEdit("请选择不同于原件和本机缓存的 .mmcards 文件。");return;
                }
                // Never let temporary-file cleanup remove a user-selected destination.
                pendingExport=chosen;
            }
        }
#endif
        const auto output=exporting?pendingExport:newTitle.isEmpty()?cache:shelf.target(job->doc);
#ifdef Q_OS_WIN
        pendingExport.clear();
#endif
        worker=QThread::create([job,id,values,remove,uri,password,exporting,plain,chosen=selection,path=output,newTitle,store=shelf,expected=loadedStamp]{
            try{
                QDir().mkpath(QFileInfo(store.home).absolutePath());
                QLockFile lock(store.home+".shelf.lock");
                if(!exporting){
                    if(!lock.tryLock(1000))throw QStringLiteral("另一窗口正在更新游戏库。");
                    if(!expected.isEmpty()&&newTitle.isEmpty()&&cardserver::stamp(path)!=expected)
                        throw QStringLiteral("本库已在其他窗口更新，请重新打开。");
                }
                if(exporting&&values.contains("drives"))job->doc["drives"]=storage::normalize(QJsonObject::fromVariantMap(values.value("drives").toMap()));
                if(!exporting&&newTitle.isEmpty())mobile::update(job->doc,job->files,id,values,remove,uri,chosen);
                job->json=mobile::payload(job->doc);
                job->files["data/games.js"]=job->json;
                mobile::write(path,job->files,password,plain);
                job->files.remove("data/games.js");
                if(!exporting){
                    QSettings(path+".ini",QSettings::IniFormat).setValue("modified",true);
                    Shelf::index(path,job->doc,job->files,true);
                }
            }catch(const QString &why){job->error=why;}catch(...){job->error="保存未完成，请检查剩余空间。";}
        });
        connect(worker,&QThread::finished,this,[this,job,exporting,output,newTitle]{
            worker->deleteLater();worker=nullptr;
            if(!job->error.isEmpty()){finishEdit(job->error);return;}
            if(exporting){
#ifdef Q_OS_ANDROID
                selectDocument(pendingExport);return;
#else
                pendingExport.clear();
#endif
            }else{
                cache=output;
                if(!newTitle.isEmpty())openedPath.clear();
                document=job->doc;
                {QWriteLocker guard(&provider->lock);provider->images.swap(job->files);}
                model.parseDocument("image://cards/"+Shelf::fresh()+"/",job->doc,false);
                if(!unlocked)model.acceptNotice();
                unlocked=true;accepted=true;rememberActive();visible=false;selected.clear();file.clear();message.clear();emit imported();
            }
            finishEdit({});
        });
        worker->start();
    }
    void choose(const QString &path){
        publicFile=false;separate=false;localSource.clear();restoreTo.clear();jumpTarget.clear();
#ifdef Q_OS_WIN
        QFile probe(path);
        if(probe.open(QIODevice::ReadOnly))publicFile=probe.read(8)=="MMPUBLIC";
#endif
        selected=path;file=path.startsWith("content://")?"其他应用传入的卡片包":QFileInfo(path).fileName();
        message.clear();visible=true;emit changed();emit fileSelected();
    }
public:
    Reader(Catalog &m,CardImages *images,bool test,bool loadLocal=false,const QString &qaCache={},const QString &incoming={}):model(m),provider(images),testing(test){
        cache=QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation)+"/cards/current.mmcards";
        accepted=model.shell||model.noticeAccepted();
        visible=!accepted||requiredPack();
        if(test&&!qaCache.isEmpty()){testing=false;cache=qaCache;}
        shelf.home=cache;
        if(!testing)cache=shelf.last();
        if(!test)serverAddress=QSettings(cache+".ini",QSettings::IniFormat).value("server").toString();
        autoLoad=loadLocal||requiredPack();
        if(!incoming.isEmpty()){
            // An explicit file takes precedence over the remembered pack.
            visible=true;
            QTimer::singleShot(0,this,[this,incoming]{choose(incoming);});
        }else if(accepted&&saved()&&autoLoad)useLast();
        refresh(model.option("highRefresh",1));
#ifdef Q_OS_ANDROID
        const auto check=[this]{
            if(choosing){checkDocument();return;}
            if(busy||editing)return;
            auto value=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","takeIncoming","()Ljava/lang/String;").toString();
            if(!value.isEmpty()){waiting=false;choose(value);return;}
            if(!waiting)return;
            auto path=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","result","()Ljava/lang/String;").toString();
            if(!path.isEmpty()){waiting=false;if(path!="-")choose(path);}
        };
        connect(&poll,&QTimer::timeout,this,check);
        auto wake=[this,check]{QTimer::singleShot(0,this,check);};
        connect(qGuiApp,&QGuiApplication::applicationStateChanged,this,wake);
        connect(qGuiApp,&QGuiApplication::focusWindowChanged,this,wake);
        connect(this,&Reader::imported,this,wake);
        wake();poll.start(300);
#endif
    }
    bool canSaveAs()const{return unlocked&&accepted;}
    Q_INVOKABLE QVariantMap draft(const QString &id){
        if(busy||!accepted||(!unlocked&&(!requiredPack()||saved())))return {};
        auto doc=unlocked?document:mobile::emptyLibrary();
        QVariantMap item;
        if(!id.isEmpty()){
            for(auto value:doc["games"].toArray()){
                auto game=value.toObject();
                if(game["id"].toString()==id){item=game.toVariantMap();break;}
            }
            if(item.isEmpty())return {};
        }
        auto sources=doc["sources"].toObject();
        if(sources.isEmpty())sources=mobile::emptyLibrary()["sources"].toObject();
        QVariantMap labels;
        for(auto i=sources.begin();i!=sources.end();++i)labels[i.key()]=i.value().toObject()["label"].toString(i.key());
        auto src=item.value("source").toString();
        if(!src.isEmpty()&&!labels.contains(src))labels[src]=src;
        QFile f(":/taxonomy.json");f.open(QIODevice::ReadOnly);
        editing=true;
        return {{"item",item},{"sources",labels},{"tags",QJsonDocument::fromJson(f.readAll()).object().toVariantMap()}};
    }
    Q_INVOKABLE void endEdit(){if(!busy){editing=false;selection={};}}
    Q_INVOKABLE void pickCover(){
#ifdef Q_OS_ANDROID
        if(editing&&!busy){busy=true;emit changed();selectDocument({});}
#endif
    }
    Q_INVOKABLE void saveGame(QString id,QVariantMap values,bool remove,QString uri){
        writeDocument(id,values,remove,uri,{});
    }
    Q_INVOKABLE void exportCards(QString password,QVariantMap settings){
        if(settings.value("notice").toString().size()>500||settings.value("disclaimer").toString().size()>1500){
            emit editFinished("公告最多 500 字，免责声明最多 1500 字。");return;
        }
        const bool plain=settings.value("publicPackage").toBool();
        if(!plain&&(password.trimmed().size()<4||password.size()>128)){emit editFinished("请设置 4 至 128 个字符的口令。");return;}
        writeDocument({},settings,false,{},plain?QString():password,true);
    }
    bool waiting=false;
    ~Reader(){if(scanner){scanner->requestInterruption();scanner->wait();delete scanner;}if(worker){worker->requestInterruption();worker->wait();delete worker;}}
    bool saved()const{return !testing&&QFileInfo(cache).isFile();}
    bool requiredPack()const{return model.shell&&!unlocked;}
    Q_INVOKABLE void refresh(bool enable){
        high=enable;
#ifdef Q_OS_ANDROID
        QJniObject::callStaticMethod<void>("cn/maomao/library/viewer/ViewerActivity","setHigh","(Z)V",jboolean(enable));
#endif
        model.remember("highRefresh",enable);emit changed();
    }
    Q_INVOKABLE void consent(){
        accepted=true;if(!requiredPack())model.acceptNotice();
        if(!unlocked&&autoLoad&&saved()&&selected.isEmpty()){useLast();return;}
        visible=requiredPack()||!selected.isEmpty();if(unlocked)rememberActive();emit changed();if(!visible)focusGame();
    }
    Q_INVOKABLE void open(){if(busy)return;separate=false;publicFile=false;localSource.clear();restoreTo.clear();jumpTarget.clear();selected.clear();file.clear();message.clear();visible=true;emit changed();}
    Q_INVOKABLE void cancel(){
        if(busy)return;
        if(!accepted||requiredPack()){QCoreApplication::quit();return;}
        visible=false;emit changed();
    }
    Q_INVOKABLE void useLast(){if(!busy&&saved()&&accepted){selected=cache;localSource=cache;restoreTo.clear();separate=false;visible=true;file.clear();unlock({});}}
#ifdef Q_OS_WIN
    Q_INVOKABLE bool dropPack(const QList<QUrl> &urls){
        if(!visible||busy||!accepted)return false;
        auto reject=[this](const QString &reason){message=reason;emit changed();return false;};
        if(urls.size()!=1)return reject("请一次只拖入一个 .mmcards 卡片包。");
        const auto &url=urls.first();
        if(!url.isLocalFile()||!url.host().isEmpty())
            return reject("请先下载卡片包，再从本机文件夹拖入。");
        const QFileInfo info(url.toLocalFile());
        if(info.suffix().compare("mmcards",Qt::CaseInsensitive)!=0&&info.suffix().compare("mmpack",Qt::CaseInsensitive)!=0)
            return reject("请选择 .mmcards 或 .mmpack 游戏卡片包。");
        if(!info.isFile()||!info.isReadable())
            return reject("无法读取该文件，请确认下载完成后重试。");
        // As with the file picker, selecting a file does not unlock or replace the local library.
        choose(info.absoluteFilePath());
        return true;
    }
#endif
    Q_INVOKABLE void select(){
        if(!accepted||busy)return;
#ifdef Q_OS_ANDROID
        waiting=true;
        QJniObject::callStaticMethod<void>("cn/maomao/library/viewer/ViewerActivity","selectPack","()V");
#else
        wchar_t path[32768]={};OPENFILENAMEW dlg{};dlg.lStructSize=sizeof(dlg);
        dlg.hwndOwner=GetActiveWindow();dlg.lpstrFile=path;dlg.nMaxFile=32768;
        dlg.lpstrFilter=L"猫猫游戏卡片 (*.mmcards)\0*.mmcards\0所有文件\0*.*\0\0";
        dlg.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
        if(GetOpenFileNameW(&dlg))choose(QString::fromWCharArray(path));
#endif
    }
    void simulateIncoming(const QString &path){if(testing){accepted=false;choose(path);}}
    void testOpen(const QString &path,const QString &pass){localSource.clear();restoreTo.clear();selected=path;unlock(pass);}
    Q_INVOKABLE void unlock(QString password){
        if(!accepted||busy||selected.isEmpty())return;
        startUnlock(password,{},{});
    }
    Q_INVOKABLE void syncCards(QString address,QString login,QString password){
        if(!accepted||busy)return;
        try{
            if(login.isEmpty()||login.size()>128||password.size()<4||password.size()>128)
                throw QStringLiteral("请填写访问密码和 4–128 位卡片口令");
            startUnlock(password,cardserver::baseAddress(address),login);
        }catch(const QString &e){message=e;emit changed();}
    }
private:
    void startScan(){
        const int ticket=revision;
        auto result=std::make_shared<QVariantList>();
        auto report=duplicateMode?std::make_shared<Duplicates>():nullptr;
        scanner=QThread::create([store=shelf,query=shelfQuery,hidden=archived,current=unlocked?cache:QString(),result,report,mode=duplicateMode]{
            if(report){report->check(store,mode==2);return;}
            try{*result=store.browse(query,hidden,current);}catch(...){}
        });
        connect(scanner,&QThread::finished,this,[this,result,ticket,report]{
            scanner->deleteLater();scanner=nullptr;
            if(ticket!=revision){if(scanning)startScan();return;}
            scanning=false;
            if(report){duplicates=report;duplicatePage(0);return;}
            libraries=*result;emit shelfChanged();
        });
        scanner->start(QThread::LowPriority);
    }
public:
    Q_INVOKABLE void comparePair(int index,int other){
        if(!duplicates||busy||scanning||testing||editing||!accepted)return;
        auto job=std::make_shared<Match>();
        busy=true;match.reset();emit changed();
        worker=QThread::create([job,index,other,store=shelf,list=duplicates]{
            try{job->compare(store,*list,index,other);}
            catch(const QString &reason){job->error=reason;}
            catch(...){job->error="读取失败，请重新打开游戏库后再试。";}
        });
        connect(worker,&QThread::finished,this,[this,job,ticket=revision]{
            worker->deleteLater();worker=nullptr;busy=false;
            if(ticket==revision){
                if(job->error.isEmpty())match=job;
                emit pairReady(job->view,job->error);
            }
            emit changed();
        });
        worker->start(QThread::LowPriority);
    }
    Q_INVOKABLE QVariantList mergePreview(bool useB,const QVariantMap &choices) const{
        return match?match->preview(useB,choices):QVariantList{};
    }
    Q_INVOKABLE void resolvePair(bool useB,bool merge,bool remove,QVariantMap choices={}){
        if(busy)return;
        if(!match||scanning||editing||testing||!accepted||(!merge&&!remove)){
            emit pairSaved(false,"对比已过期，请返回重新查重。");return;
        }
        auto job=std::make_shared<Resolution>();
        busy=true;emit changed();
        worker=QThread::create([job,pair=match,store=shelf,current=cache,useB,merge,remove,choices]{
            try{job->run(store,useB?pair->b:pair->a,useB?pair->a:pair->b,merge,remove,current,pair->selection(useB,choices));}
            catch(const QString &reason){job->error=reason;}
            catch(...){job->error="操作未完成，请检查本地可用空间。";}
        });
        connect(worker,&QThread::finished,this,[this,job,useB]{
            worker->deleteLater();worker=nullptr;busy=false;match.reset();
            if(!job->active.isEmpty()){
                document=job->active;
                {QWriteLocker guard(&provider->lock);provider->images.swap(job->activeFiles);}
                model.parseDocument("image://cards/"+Shelf::fresh()+"/",document,false);
                loadedStamp=job->stamp;emit imported();
            }
            emit changed();
            const auto label=useB?QString("B"):QString("A");
            auto text=job->error;
            if(text.isEmpty()){
                text=job->merged?"资料已合并至 "+label+(job->removed?"，另一份已移除。":"，另一份已保留。"):"已保留 "+label+"，另一份已移除。";
            }else if(job->merged)text="已写入 "+label+"，另一份仍保留。"+text;
            if(job->merged||job->removed)text+=" 可在对应库的管理页恢复上一版。";
            emit pairSaved(job->merged||job->removed,text);
        });
        worker->start(QThread::LowPriority);
    }
    Q_INVOKABLE void releasePair(){match.reset();}
    Q_INVOKABLE void duplicatePage(int index){
        if(!duplicates||scanning)return;
        duplicateInfo=duplicates->page(index,libraries);
        emit shelfChanged();
    }
    Q_INVOKABLE void scanDuplicates(bool byNumber){requestScan({},false,byNumber?2:1);}
    Q_INVOKABLE void scan(QString query,bool hidden){requestScan(query,hidden,0);}
    void requestScan(QString query,bool hidden,int mode){
        if(mode||duplicateMode)libraries.clear();
        match.reset();duplicates.reset();duplicateInfo.clear();duplicateMode=mode;
        if(testing)return;
        shelfQuery=query.trimmed().left(90);archived=hidden;++revision;
        scanning=true;shelfError.clear();emit shelfChanged();
        if(scanner){scanner->requestInterruption();return;}
        startScan();
    }
    Q_INVOKABLE void closeShelf(){
        ++revision;scanning=false;duplicateMode=0;match.reset();duplicates.reset();duplicateInfo.clear();
        if(scanner)scanner->requestInterruption();
        libraries.clear();shelfQuery.clear();emit shelfChanged();
    }
    void loadShelfArt(QString path){
        auto image=std::make_shared<QString>();
        busy=true;emit changed();
        worker=QThread::create([image,path]() mutable {
            try{
#ifdef Q_OS_ANDROID
                QTemporaryFile temp;
                if(!temp.open())return;
                auto uri=path;path=temp.fileName();temp.close();
                if(!QJniObject::callStaticMethod<jboolean>("cn/maomao/library/viewer/ViewerActivity","copyPack",
                    "(Ljava/lang/String;Ljava/lang/String;)Z",QJniObject::fromString(uri).object<jstring>(),
                    QJniObject::fromString(path).object<jstring>()))return;
#endif
                if(!QFileInfo(path).isFile()||QFileInfo(path).size()>32*1024*1024)return;
                QImageReader reader(path);
                const auto format=reader.format();
                if(format=="jpeg"||format=="png"||format=="webp")*image=Shelf::preview(reader);
            }catch(...){}
        });
        connect(worker,&QThread::finished,this,[this,image]{
            worker->deleteLater();worker=nullptr;busy=false;emit changed();
            emit shelfArt(*image,image->isEmpty()?QStringLiteral("请选择 32 MiB、1600 万像素以内的 JPG、PNG 或 WebP 图片。"):QString());
        });
        worker->start(QThread::LowPriority);
    }
    Q_INVOKABLE void pickShelfArt(){
        if(testing||busy||editing||!accepted)return;
#ifdef Q_OS_ANDROID
        choosingArt=true;busy=true;emit changed();selectDocument({});
#else
        wchar_t name[32768]={};OPENFILENAMEW d{};d.lStructSize=sizeof(d);
        d.lpstrFile=name;d.nMaxFile=32768;d.hwndOwner=GetActiveWindow();
        d.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
        d.lpstrFilter=L"书架封面\0*.jpg;*.jpeg;*.png;*.webp\0\0";
        if(GetOpenFileNameW(&d))loadShelfArt(QString::fromWCharArray(name));
#endif
    }
    Q_INVOKABLE void configure(QString slot,bool pin,bool hide,QString title,QString keeper,QString about,QString art="keep"){
        const auto path=shelf.path(slot);
        if(testing||busy||path.isEmpty()||!QFileInfo(path).isFile())return;
        if(path==cache&&hide){shelfError="请切换到其他游戏库，再收起当前库。";emit shelfChanged();return;}
        try{
            QJsonObject labels{{"title",title.simplified().left(32)},{"keeper",keeper.simplified().left(32)},{"about",about.simplified().left(120)}};
            if(art=="keep")art=QJsonDocument::fromJson(Shelf::readIndex(path+".labels")).object()["image"].toString();
            if(!art.isEmpty()){
                if(art.size()>350000||(!art.startsWith("data:image/jpeg;base64,")&&!art.startsWith("data:image/png;base64,")))
                    throw QStringLiteral("invalid thumbnail");
                labels["image"]=art;
            }
            Shelf::writeIndex(path+".labels",QJsonDocument(labels));
            QSettings meta(path+".ini",QSettings::IniFormat);
            meta.setValue("pinned",pin);meta.setValue("archived",hide);
            if(cache==path){localTitle=labels["title"].toString();emit changed();}
            scan(shelfQuery,archived);
        }catch(...){shelfError="未能保存书架设置，请检查可用空间。";emit shelfChanged();}
    }
    Q_INVOKABLE QVariantList reviewPage(int section,int number) const{
        return details?details->page(section,number):QVariantList{};
    }
    Q_INVOKABLE QVariantList reviewFields(int section,int index) const{
        return details?details->fields(section,index):QVariantList{};
    }
    Q_INVOKABLE void decideUpdate(bool accept){
        if(!pendingDecision)return;
        auto reply=std::move(pendingDecision);
        details.reset();updatePreview.clear();emit previewChanged();
        reply->accepted=accept;reply->answered.release();
    }
    Q_INVOKABLE QVariantList updateHistory() const {
        return UpdateLog{shelf.home+".updates.json"}.read().toVariantList();
    }
    Q_INVOKABLE void updateLibraries(QVariantList jobs){runBatch(jobs,cardserver::fetchBatch);}
    void runBatch(const QVariantList &jobs,delta::Fetch fetch){
        if(testing||!accepted||editing||busy||jobs.isEmpty())return;
        busy=true;emit changed();
        worker=QThread::create([this,store=shelf,jobs,fetch]{
            QJsonArray records;
            for(const auto &request:jobs){
                if(QThread::currentThread()->isInterruptionRequested())break;
                const auto job=request.toMap();
                const auto slot=job.value("slot").toString();
                emit libraryProgress(slot,"正在检查…",false);
                delta::BatchAttempt batch;
                batch.retrying=[&]{
                    emit libraryProgress(slot,"连接暂时中断，正在重试 1/1…",false);
                };
                QString state="failed",text;
                try{
                    const auto result=delta::refresh(store,job,fetch,[this](QVariantMap info){return reviewUpdate(info,true);},&batch);
                    state=result.isEmpty()?"current":"updated";
                    text=result.isEmpty()?QStringLiteral("已是最新"):result;
                }catch(const QString &why){
                    text=why;
                    if(QThread::currentThread()->isInterruptionRequested()){state="stopped";text="已停止";}
                    else if(batch.skipped)state="skipped";
                }catch(...){text="检查失败，请重试";}
                emit libraryProgress(slot,(batch.retried?QStringLiteral("已重试 · "):QString())+text,state=="updated");
                emit libraryOutcome(slot,state);
                const QString detail=state=="updated"?text:state=="skipped"||state=="failed"?batch.phase:QString();
                UpdateLog::add(records,slot,state,detail,batch.retried);
            }
            if(!UpdateLog{store.home+".updates.json"}.append(records))emit historyNotSaved();
        });
        connect(worker,&QThread::finished,this,[this]{
            worker->deleteLater();worker=nullptr;busy=false;
            emit changed();emit updatesFinished();
        });
        worker->start(QThread::LowPriority);
    }
    Q_INVOKABLE void stopUpdates(){if(worker&&busy){worker->requestInterruption();decideUpdate(false);}}
    Q_INVOKABLE void transferGames(QStringList ids,QString slot,bool move){
        if(testing||!canSaveAs()||busy||editing||ids.isEmpty()||ids.size()>50000){
            emit transferFinished(false,"请先打开书架内的游戏库并选择作品。");return;
        }
        auto task=std::make_shared<Transfer>();task->source=document;
        {QReadLocker guard(&provider->lock);task->files=provider->images;}
        busy=true;emit changed();
        worker=QThread::create([task,store=shelf,from=cache,to=shelf.path(slot),expected=loadedStamp,ids,move]{
            try{task->run(store,from,to,expected,ids,move);}
            catch(const QString &why){task->error=why;}
            catch(...){task->error="转库未完成，请检查可用空间。";}
        });
        connect(worker,&QThread::finished,this,[this,task]{
            worker->deleteLater();worker=nullptr;busy=false;
            if(task->moved){
                document=task->source;
                {QWriteLocker guard(&provider->lock);provider->images.swap(task->files);}
                model.parseDocument("image://cards/"+Shelf::fresh()+"/",document,false);
                loadedStamp=cardserver::stamp(cache);emit imported();
            }
            emit changed();
            QString text=task->error;
            if(text.isEmpty()){
                text=QString(task->moved?"已移动 %1 部":"已复制 %1 部").arg(task->count);
                if(task->skipped)text+=QString("。同来源同编号跳过 %1 部，原库保留 %2").arg(task->skipped).arg(task->conflicts.join("、"));
            }else if(task->copied)text="目标库已写入，原库保留。"+text;
            emit transferFinished(task->copied,text);
        });
        worker->start(QThread::LowPriority);
    }
    Q_INVOKABLE void createLibrary(QString name){
        name=name.simplified().left(32);
        if(testing||name.isEmpty()||!accepted||busy||editing)return;
        writeDocument({},{},false,{},{},false,name);
    }
    Q_INVOKABLE void switchLibrary(QString slot,QString game,bool previous){
        const auto path=shelf.path(slot);
        if(testing||busy||editing||!accepted||path.isEmpty())return;
        if(!previous&&unlocked&&path==cache&&loadedStamp==cardserver::stamp(cache)){
            visible=false;emit changed();
            if(!game.isEmpty()){emit imported();emit gameRequested(game);}
            return;
        }
        selected=previous?path+".previous":path;localSource=selected;
        restoreTo=previous?path:QString();jumpTarget=game;separate=false;publicFile=false;
        file.clear();visible=true;unlock({});
    }
private:
    void startUnlock(QString password,QString server,QString login){
        QString digest;
        if(!server.isEmpty()&&unlocked&&saved()){
            QSettings meta(cache+".ini",QSettings::IniFormat);
            if(server==meta.value("server").toString())digest=delta::cleanBase(cache);
        }
        const bool local=server.isEmpty()&&!localSource.isEmpty()&&selected==localSource;
        const bool previous=local&&!restoreTo.isEmpty();
        auto location=std::make_shared<QString>(previous?restoreTo:local?selected:cache);
        busy=true;restoring=local&&password.isEmpty();
        message=!server.isEmpty()?"正在登录并检查更新，有新版时将下载并校验…":restoring?"正在打开本地卡片…":"正在校验口令和卡片资料…";emit changed();
        auto data=std::make_shared<cards::Index>();auto issue=std::make_shared<QString>();
        auto raw=std::make_shared<QJsonObject>();
        auto latest=std::make_shared<QString>();
        const auto imageBase="image://cards/"+Shelf::fresh()+"/";
        // Unlocking a legacy cache with a password rewrites its local envelope.
        // Only a read-only cache switch can compare the same stamp across the whole load.
        std::shared_ptr<Catalog::Prepared> prepared;
        if(local&&!previous&&!testing&&password.isEmpty())
            prepared=previousRows?std::move(previousRows):std::make_shared<Catalog::Prepared>();
        struct Opening {QString title,stamp;};
        auto labels=std::make_shared<Opening>();
        worker=QThread::create([this,imageBase,prepared,labels,path=selected,password,data,issue,raw,location,store=shelf,local,previous,
                                fork=separate&&!local&&server.isEmpty(),test=testing,server,login,digest,latest]{
            try{
                const auto openedStamp=prepared?cardserver::stamp(path):QString();
                QByteArray encrypted;
                if(!server.isEmpty()){
                    encrypted=cardserver::fetch(server,login,digest);
                    if(encrypted.isEmpty())return;
                    *latest=delta::sha(encrypted);
                }else{
                    QString src=path;
#ifdef Q_OS_ANDROID
                    QTemporaryFile temp;
                    if(path.startsWith("content://")){
                        if(!temp.open())throw QStringLiteral("缓存空间不足");
                        src=temp.fileName();temp.close();
                        if(!QJniObject::callStaticMethod<jboolean>("cn/maomao/library/viewer/ViewerActivity","copyPack","(Ljava/lang/String;Ljava/lang/String;)Z",
                            QJniObject::fromString(path).object<jstring>(),QJniObject::fromString(src).object<jstring>()))
                            throw QStringLiteral("无法读取，请先下载完整文件，再用「选择卡片包」打开。");
                    }
#endif
                    QFile f(src);if(!f.open(QIODevice::ReadOnly)||f.size()>97*1024*1024)
                        throw QStringLiteral("请选择有效的 .mmcards 游戏卡片包");
                    encrypted=f.readAll();f.close();
                }
                QByteArray key;
                const auto wipe=qScopeGuard([&]{key.fill(0);});
                if(local&&encrypted.startsWith("MMLOCAL1")){
                    cards::ensure(encrypted.size()>12);
                    auto n=qFromBigEndian<quint32>(encrypted.constData()+8);
                    cards::ensure(n&&n<=16384&&encrypted.size()>12+n);
                    if(password.isEmpty())key=cards::protect(encrypted.mid(12,n),false);
                    encrypted.remove(0,12+n);
                }
                const bool plain=encrypted.startsWith("MMPUBLIC")&&server.isEmpty()&&!local;
                if(!plain&&!encrypted.startsWith("MMCARDS1"))throw QStringLiteral("请选择有效的 .mmcards 游戏卡片包");
                if(!plain&&password.isEmpty()&&key.size()!=32)throw QStringLiteral("该卡片包已加密，请输入原密码。");
                if(!plain&&!local&&server.isEmpty())*latest=delta::sha(encrypted);
                *data=cards::unpack(encrypted,password,&key);
                auto doc=Shelf::document(*data);
                const bool incremental=doc.contains("shelfDelta");
                if(incremental&&(local||plain||fork||test||Shelf::identity(doc).isEmpty()))
                    throw QStringLiteral("增量包只能更新已有游戏库，请关闭「作为独立库」或选择完整包。");
                if(!test&&!QDir().mkpath(QFileInfo(store.home).absolutePath()))throw QStringLiteral("无法创建本地游戏库。");
                QLockFile lock(store.home+".shelf.lock");
                const bool indexed=prepared&&Shelf::indexed(path,openedStamp);
                if(!test&&!indexed&&!lock.tryLock(1000))throw QStringLiteral("另一窗口正在更新游戏库，请稍后重试。");
                if(prepared&&cardserver::stamp(path)!=openedStamp)
                    throw QStringLiteral("打开期间游戏库已更新，请重新打开。");
                if(!test&&!local)store.identifyHome();
                if(incremental){
                    const auto target=store.target(doc);
                    const auto stamp=cardserver::stamp(target);
                    QVariantMap info;
                    encrypted.clear();
                    *latest=delta::merge(target,*data,doc,&info);
                    lock.unlock();
                    if(!reviewUpdate(info,false))throw QStringLiteral("已取消更新，原库未改动。");
                    if(!lock.tryLock(1000)||target!=store.target(doc)||cardserver::stamp(target)!=stamp
                       ||delta::cleanBase(target)!=doc["base"].toString())
                        throw QStringLiteral("预览期间游戏库已变化或正忙，请重新检查。");
                    doc=Shelf::document(*data);
                }
                Shelf::validate(doc,*data);
                *raw=doc;
                if(test)return;
                const bool newIdentity=fork||(!local&&Shelf::identity(doc).isEmpty());
                if(newIdentity){
                    doc["libraryId"]=QUuid::createUuid().toString(QUuid::WithoutBraces);
                    *raw=doc;(*data)["data/games.js"]=mobile::payload(doc);
                }
                if(!local)*location=store.target(doc);
                const auto &dest=*location;
                if(!incremental&&!server.isEmpty()&&!digest.isEmpty()&&QFileInfo(dest).isFile()){
                    if(delta::cleanBase(dest)!=digest)throw QStringLiteral("本地版本已变化，请重新检查。");
                    const auto stamp=cardserver::stamp(dest);
                    const auto info=delta::fullPreview(dest,*data,doc);
                    lock.unlock();
                    if(!reviewUpdate(info,false))throw QStringLiteral("已取消更新，原库未改动。");
                    if(!lock.tryLock(1000)||dest!=store.target(doc)||cardserver::stamp(dest)!=stamp)
                        throw QStringLiteral("预览期间游戏库已变化或正忙，请重新检查。");
                }
                // Finish writing the replacement before rotating the one-deep backup.
                const auto backup=[&]{Shelf::backup(dest);};
                if(!server.isEmpty()&&QFileInfo(dest).isFile()){
                    QSettings meta(dest+".ini",QSettings::IniFormat);
                    if(meta.value("modified").toBool()||(!digest.isEmpty()&&delta::cleanBase(dest)!=digest))
                        throw QStringLiteral("本库已有本地修改或版本已变化，未覆盖。请先另存后再导入完整包。");
                }
                if(plain||newIdentity||previous||incremental)mobile::write(dest,*data,{},false,backup);
                else if(!password.isEmpty()){
                    const auto wrapped=cards::protect(key,true);
                    if(wrapped.isEmpty())throw QStringLiteral("无法保存本机凭据，请检查系统密钥存储。");
                    const auto header="MMLOCAL1"+cards::number(wrapped.size())+wrapped;
                    QSaveFile out(dest);
                    if(!QDir().mkpath(QFileInfo(dest).absolutePath())||!out.open(QIODevice::WriteOnly)||out.write(header)!=header.size()||out.write(encrypted)!=encrypted.size()||!out.flush())
                        throw QStringLiteral("无法保存加密包，请检查本机空间。");
                    if(!local)backup();
                    if(!out.commit())throw QStringLiteral("无法保存游戏库，原库未改动。");
                }
                if(!local||previous)delta::mark(dest,newIdentity?QString():*latest,server);
                if(!indexed)Shelf::index(dest,doc,*data,!local||previous);
                if(prepared){
                    if(lock.isLocked())lock.unlock();
                    encrypted.clear();
                    Catalog::prepareSwitch(*prepared,imageBase,doc,data->take("data/games.js"));
                    labels->stamp=openedStamp;
                    labels->title=QJsonDocument::fromJson(Shelf::readIndex(dest+".labels")).object().value("title").toString();
                    if(cardserver::stamp(path)!=openedStamp)throw QStringLiteral("打开期间游戏库已更新，请重新打开。");
                    store.activate(dest);
                }
            }catch(const QString &s){*issue=s;}catch(...){*issue="未能导入卡片包";}
        });
        connect(worker,&QThread::finished,this,[this,data,issue,raw,latest,server,location,local,previous,prepared,imageBase,labels]{
            worker->deleteLater();worker=nullptr;busy=false;message=*issue;
            if(restoring&&!message.isEmpty())file="本地卡片包";
            restoring=false;
            if(message.isEmpty()){
                if(!server.isEmpty()&&latest->isEmpty()){
                    message="本地已是最新版本，无需重复下载。";emit changed();return;
                }
                cache=*location;
                openedPath=!local&&server.isEmpty()?selected:QString();localSource.clear();restoreTo.clear();
                document=*raw;
                data->remove("data/games.js");
                {QWriteLocker guard(&provider->lock);provider->images.swap(*data);}
                model.parseDocument(imageBase,document,false,prepared.get());
                unlocked=true;separate=false;accepted=model.noticeAccepted();visible=!accepted;selected.clear();file.clear();message.clear();
                if(prepared){
                    if(!prepared->key.isEmpty())previousRows=prepared;
                    loadedStamp=labels->stamp;
                    localTitle=labels->title;
                    QSettings meta(cache+".ini",QSettings::IniFormat);
                    if(meta.value("consented").toBool()!=accepted)meta.setValue("consented",accepted);
                    if(meta.value("archived").toBool())meta.setValue("archived",false);
                    serverAddress=meta.value("server").toString();
                }else rememberActive();
                emit imported();if(accepted)focusGame();
            }
            emit changed();
        });
        worker->start();
    }
signals:
    void changed();
    void imported();
    void pairReady(QVariantMap result,QString error);
    void pairSaved(bool written,QString text);
    void previewChanged();
    void shelfChanged();
    void libraryProgress(QString slot,QString text,bool updated);
    void libraryOutcome(QString slot,QString state);
    void historyNotSaved();
    void updatesFinished();
    void transferFinished(bool copied,QString text);
    void gameRequested(QString gameId);
    void fileSelected();
    void editFinished(QString error);
    void coverSelected(QString result);
    void shelfArt(QString image,QString error);
};
