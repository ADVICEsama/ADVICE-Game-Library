#include "Share.h"
#include "Admin.h"
#include "PackFiles.h"
#include "LibrarySetup.h"
#include "PointerProbe.h"
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QIcon>
#include <QMimeData>
#include <QDragEnterEvent>
#include <QQuickItem>

// Route the vertical wheel before a text editor or its private Flickable consumes it.
class PageWheel final : public QObject {
    bool eventFilter(QObject *window,QEvent *event) override {
        if(event->type()==QEvent::MouseButtonPress){
            QMetaObject::invokeMethod(window,"stopWheel",Qt::DirectConnection);
        }else if(event->type()==QEvent::Wheel){
            auto wheel=static_cast<QWheelEvent*>(event);
            if(wheel->modifiers()&(Qt::ControlModifier|Qt::ShiftModifier)||wheel->buttons()!=Qt::NoButton)return false;
            const auto pos=wheel->position();
            QVariant handled;
            if(QMetaObject::invokeMethod(window,"routeWheel",Qt::DirectConnection,
                Q_RETURN_ARG(QVariant,handled),Q_ARG(QVariant,pos.x()),Q_ARG(QVariant,pos.y()),
                Q_ARG(QVariant,wheel->angleDelta().y()),Q_ARG(QVariant,wheel->pixelDelta().y()))&&handled.toBool()){
                wheel->accept();return true;
            }
        }
        return false;
    }
};
static QFile report;
static void record(QtMsgType,const QMessageLogContext &,const QString &s){
    static QMutex mutex;QMutexLocker lock(&mutex);
    report.write(s.toUtf8()+"\n");report.flush();
}
int runUnifiedViewer(QGuiApplication &app,bool software,const QStringList &args,bool &returnHome,const QString &incoming,const QString &previewSite={});
static int runWorkspace(QGuiApplication &app,bool software,const QStringList &flags,bool &returnHome);
int main(int argc,char **argv){
    const bool software=qEnvironmentVariable("QT_QUICK_BACKEND")=="software"||
        QSettings(QSettings::IniFormat,QSettings::UserScope,"MaoMaoOpen","NativePreview").value("ui/software",0).toInt()||
        std::any_of(argv+1,argv+argc,[](const char *s){return !strcmp(s,"--software");});
    if(software)QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
    QGuiApplication app(argc,argv);
    QCoreApplication::setOrganizationName("MaoMaoOpen");
    QCoreApplication::setApplicationName("NativeManager");
    app.setApplicationDisplayName(QLocale::system().language()==QLocale::English ? QStringLiteral("ADVICE's Game Library") : QStringLiteral("猫猫游戏库"));
    app.setWindowIcon(QIcon(":/app.png"));
    QFont f;f.setFamily("Microsoft YaHei UI");f.setPixelSize(14);f.setHintingPreference(QFont::PreferNoHinting);f.setStyleStrategy(QFont::StyleStrategy(QFont::PreferAntialias|QFont::NoSubpixelAntialias));app.setFont(f);
    if(app.arguments().contains("--qa-browser")){
        app.setQuitOnLastWindowClosed(false);
        QTimer::singleShot(30000,&app,[]{QCoreApplication::exit(38);});
        QTimer::singleShot(0,&app,[]{openArticle(nullptr,{},[](QJsonObject data,QString){
            QCoreApplication::exit(data["title"]=="QA game"&&data["text"].toString().contains("Second paragraph")?0:39);
        },true);});
        return app.exec();
    }
    // Startup arguments are one-shot. Destroy the role engine and release the
    // library lock before showing a fresh chooser, even after a file launch.
    QStringList flags=app.arguments();
    const bool checkReturn=flags.contains("--return-tour")&&(flags.contains("--qa")||flags.contains("--bench"));
    for(;;){
        bool returnHome=false;
        app.setApplicationName("NativeManager");
        int result=runWorkspace(app,software,flags,returnHome);
        if(result||!returnHome)return result;
        const bool testSwitch=checkReturn&&flags.contains("--qa");
        flags={app.applicationFilePath()};
        if(testSwitch)flags<<"--qa-home-viewer"<<"--bench"<<"--design"<<"--return-tour";
        else if(checkReturn)flags<<"--qa-returned";
    }
}
static int runWorkspace(QGuiApplication &app,bool software,const QStringList &flags,bool &returnHome){
    auto home=QCoreApplication::applicationDirPath();
    QString base,incoming,previewSite;
    bool viewing=false;
    const bool homeTest=flags.contains("--qa-home-viewer")||flags.contains("--qa-home-drop");
    if(!homeTest&&(flags.contains("--viewer")||flags.contains("--site")||flags.contains("--bench")||flags.contains("--self-test")
       ||(flags.size()==2&&flags.at(1).endsWith(".mmcards",Qt::CaseInsensitive)))){
        if(flags.size()>1&&flags.at(1).endsWith(".mmcards",Qt::CaseInsensitive))incoming=QFileInfo(flags.at(1)).absoluteFilePath();
        return runUnifiedViewer(app,software,flags,returnHome,incoming);
    }
    if(flags.contains("--qa-library")){
        try{
            auto path=flags.value(flags.indexOf("--qa-library")+1);
            const auto blank=LibrarySetup::prepare(0,path,"Empty");
            const auto demo=LibrarySetup::prepare(3,path,"Demo");
            native::Store store(demo);
            auto settings=store.perform("games",{});
            native::require(settings["games"].toArray().size()==3,"demo");
            bool refused=false;
            try{LibrarySetup::prepare(0,path,"Empty");}catch(const QString &){refused=true;}
            native::require(refused,"overwrite");
            LibrarySetup::prepare(2,path,"Copy",demo);
            native::require(LibrarySetup::targets(demo,false)==QStringList{demo},"source");
            native::require(LibrarySetup::targets(demo+"/site/data",false)==QStringList{demo},"child");
            native::require(LibrarySetup::targets(demo,true)==QStringList{demo+"/site"},"preview");
            native::require(LibrarySetup::targets(path,false).size()==3,"multiple");
            auto data=native::Store(blank).perform("games",{});
            native::require(data["games"].toArray().isEmpty()&&data["settings"].toObject()["drives"].toObject()["quark"].toString().isEmpty(),"empty");
            return 0;
        }catch(const QString &reason){native::write(home+"/setup-error.log",reason.toUtf8());return 41;}
    }
    if(flags.contains("--qa")||flags.contains("--qa-export")||flags.contains("--qa-launch")){
        if(!flags.contains("--library"))return 44;
        base=QDir::fromNativeSeparators(flags.value(flags.indexOf("--library")+1));
        try{LibrarySetup::validate(base);}catch(...){return 44;}
    }else{
        LibrarySetup setup;
        QQmlApplicationEngine chooser;
        chooser.rootContext()->setContextProperty("setup",&setup);
        app.setQuitOnLastWindowClosed(false);
        QEventLoop loop;
        QObject::connect(&setup,&LibrarySetup::ready,&loop,&QEventLoop::quit);
        QObject::connect(&setup,&LibrarySetup::canceled,&loop,&QEventLoop::quit);
        chooser.load(QUrl("qrc:/LibrarySetup.qml"));
        if(chooser.rootObjects().isEmpty())return 42;
        auto page=qobject_cast<QQuickWindow*>(chooser.rootObjects().first());
        if(flags.contains("--qa-returned")){
            app.processEvents();
            return page&&page->isVisible()&&!page->property("managing").toBool()
                &&page->findChild<QQuickItem*>("viewerChoice")&&page->findChild<QQuickItem*>("managerChoice")?0:149;
        }
        if(flags.contains("--manager"))QMetaObject::invokeMethod(page,"openManager");
        if(homeTest){
            if(flags.contains("--qa-pack-source")){
                QObject::connect(&setup,&LibrarySetup::editPack,&setup,[&,page](QString,bool locked){
                    QTimer::singleShot(250,&setup,[&,page,locked]{
                        const QFileInfo target(flags.value(flags.indexOf("--qa-right")+1));
                        auto name=page->findChild<QObject*>("sourceName");
                        auto folder=page->findChild<QObject*>("sourceFolder");
                        auto pass=page->findChild<QObject*>("sourcePassword");
                        if(!name||!folder||!pass||page->property("mode").toInt()!=4)return setup.canceled();
                        page->grabWindow().save(QDir::tempPath()+"/pack-source.png");
                        name->setProperty("text",target.fileName());
                        folder->setProperty("text",target.absolutePath());
                        if(locked)pass->setProperty("text",qEnvironmentVariable("MAOMAO_TEST_PASSWORD"));
                        QMetaObject::invokeMethod(page,"submit");
                    });
                });
            }
            if(flags.contains("--qa-multiple")){
                QObject::connect(&setup,&LibrarySetup::choices,&setup,[&,page](const QStringList &items){
                    if(items.size()!=3)return setup.canceled();
                    QTimer::singleShot(80,&setup,[&,page,items]{
                        if(page->property("matches").toStringList().size()!=3)return setup.canceled();
                        setup.chooseDrop(items.indexOf(QDir::fromNativeSeparators(flags.value(flags.indexOf("--qa-right")+1))));
                    });
                });
            }
            QTimer::singleShot(250,&setup,[&,page]{
                if(flags.contains("--qa-home-drop")){
                    QMimeData data;data.setUrls({QUrl::fromLocalFile(flags.value(flags.indexOf("--qa-home-drop")+1))});
                    QPoint point(page->width()*(flags.contains("--qa-right")?3:1)/4,page->height()/2);
                    QDragEnterEvent over(point,Qt::CopyAction,&data,Qt::LeftButton,Qt::NoModifier);
                    QCoreApplication::sendEvent(page,&over);
                    QDropEvent drop(point,Qt::CopyAction,&data,Qt::LeftButton,Qt::NoModifier);
                    QCoreApplication::sendEvent(page,&drop);
                }else{
                    auto choice=page->findChild<QQuickItem*>("viewerChoice");
                    if(choice)QMetaObject::invokeMethod(choice,"click");
                }
            });
            QTimer::singleShot(4500,&setup,[&]{setup.canceled();});
        }
        if(flags.contains("--qa-first-run")){
            QTimer::singleShot(150,&setup,[&,page]{
                auto choice=page->findChild<QQuickItem*>("managerChoice");
                if(!choice||!QMetaObject::invokeMethod(choice,"click")||!page->property("managing").toBool())return setup.canceled();
                QMetaObject::invokeMethod(page,"backHome");
                if(page->property("managing").toBool())return setup.canceled();
                QMetaObject::invokeMethod(choice,"click");
                setup.start(0,flags.value(flags.indexOf("--qa-first-run")+1),"Fresh",{});
            });
            QTimer::singleShot(10000,&setup,[&]{if(setup.selected.isEmpty())setup.canceled();});
        }
        if(flags.contains("--qa-wizard")){
            auto win=qobject_cast<QQuickWindow*>(chooser.rootObjects().first());
            QTimer::singleShot(500,&setup,[&,win]{
                if(win)win->grabWindow().save(home+"/wizard.png");
                setup.canceled();
            });
        }
        loop.exec();
        if(homeTest&&flags.contains("--qa-right")){
            const auto expected=flags.value(flags.indexOf("--qa-right")+1);
            return !setup.viewing&&!setup.selected.isEmpty()&&QFileInfo(setup.selected)==QFileInfo(expected)?0:99;
        }
        if(homeTest&&flags.contains("--qa-preview-site")){
            const auto expected=flags.value(flags.indexOf("--qa-preview-site")+1);
            return setup.viewing&&!setup.previewSite.isEmpty()&&QFileInfo(setup.previewSite)==QFileInfo(expected)?0:100;
        }
        if(homeTest&&!setup.viewing)return 98;
        viewing=setup.viewing;incoming=setup.incoming;previewSite=setup.previewSite;
        if(!viewing&&setup.selected.isEmpty())return 0;
        base=setup.selected;
    }
    // Release the chooser engine before constructing either workspace.
    if(viewing)return runUnifiedViewer(app,software,flags,returnHome,incoming,previewSite);
    app.setQuitOnLastWindowClosed(true);
    if(flags.contains("--qa-launch"))return QFileInfo::exists(base+"/data/games.json")?0:44;
    bool qa=flags.contains("--qa");
    const bool realThumbs=qa&&flags.contains("--qa-covers");
    if(flags.contains("--qa-export")){
        if(!flags.contains("--cards"))return 45;
        Admin model(base,true);
        bool exporting=false;
        const auto args=flags;
        const QString dest=args.contains("--destination")?args.value(args.indexOf("--destination")+1):QString();
        QObject::connect(&model,&Admin::exportChanged,&app,[&]{
            QFile log(home+"/export-qa.log");
            if(log.open(QIODevice::Append))log.write(QByteArray::number(model.property("exportPercent").toInt())+"% "+model.property("exportStage").toString().toUtf8()+"\n");
        });
        QObject::connect(&model,&Admin::loaded,&app,[&]{
            exporting=true;model.post("export",{{"packPassword",qEnvironmentVariable("MAOMAO_TEST_PASSWORD")},{"mode","cards"},{"output",dest},{"compact",args.contains("--compact")}});
        });
        QObject::connect(&model,&Admin::exported,&app,[&]{
            QFile file(home+"/export-location.txt");if(file.open(QIODevice::WriteOnly|QIODevice::Truncate))file.write(model.property("exportFolder").toString().toUtf8());
            QCoreApplication::quit();
        });
        QTimer::singleShot(180000,&app,[]{QCoreApplication::exit(32);});
        QObject::connect(&model,&Admin::state,&app,[&]{
            if(exporting&&!model.property("busy").toBool())QTimer::singleShot(100,&app,[]{QCoreApplication::exit(33);});
            QFile log(home+"/export-qa.log");
            if(log.open(QIODevice::Append))log.write(model.property("status").toString().toUtf8()+"\n");
        });
        return app.exec();
    }
    HANDLE mutex=nullptr;
    std::unique_ptr<QTemporaryDir> scratch;
    if(qa){
        report.setFileName(home+"/admin-qa.log");if(!report.open(QIODevice::WriteOnly|QIODevice::Truncate))return 2;
        qInstallMessageHandler(record);
        scratch=std::make_unique<QTemporaryDir>(home+"/qa-XXXXXX");
        if(!scratch->isValid())return 4;
        auto tmp=scratch->path();
        for(auto sub:{"site/media/thumb","site/media/full","site/data","data"})QDir().mkpath(tmp+"/"+sub);
        QFile src(base+"/data/games.json");if(!src.open(QIODevice::ReadOnly))return 6;
        auto db=QJsonDocument::fromJson(src.readAll()).object();QJsonArray rows;
        QImage sample(360,202,QImage::Format_RGB32);QList<QByteArray> samples;
        int copied=0;
        for(auto item:db["games"].toArray()){
            auto g=item.toObject();
            g["name"]=QString("测试条目 %1").arg(rows.size()+1);
            // Keep the number-collision fixture independent of future real catalog updates.
            if(g["legacyId"].toVariant().toString().toInt()>=81001&&g["legacyId"].toVariant().toString().toInt()<=81010)
                g["legacyId"]=QString::number(810000+rows.size());
            if(rows.size()==3){g["legacyId"]="81009";g["source"]="S1";}
            for(auto s:{"summary","note","publicReview","website","remoteCover"})g[s]="";
            g["aliases"]=QJsonArray();g["links"]=QJsonArray();g["previewUrls"]=QJsonArray();g.remove("aiPending");
            if((!realThumbs&&rows.isEmpty())||(g["cover"].isObject()&&!g["cover"].toObject()["thumb"].toString().isEmpty())){
                auto file=QString("media/thumb/sample-%1.webp").arg(rows.size());
                sample.fill(QColor::fromHsv((rows.size()*13)%360,66,166));
                if(samples.size()<32){QByteArray b;QBuffer buf(&b);buf.open(QIODevice::WriteOnly);if(!sample.save(&buf,"WEBP"))return 22;samples<<b;}
                QFile pic(tmp+"/site/"+file);
                if(realThumbs){
                    auto path=g["cover"].toObject()["thumb"].toString();
                    if(!path.startsWith("media/thumb/")||path.contains("..")||!QFile::copy(base+"/site/"+path,pic.fileName()))return 22;
                    ++copied;
                }else if(!pic.open(QIODevice::WriteOnly)||pic.write(samples.at(rows.size()%samples.size()))<=0)return 22;
                auto cover=g["cover"].toObject();cover["thumb"]=file;g["cover"]=cover;
            }
            rows.append(g);
        }
        if(samples.isEmpty()){
            sample.fill(Qt::darkCyan);
            QByteArray bytes;QBuffer buf(&bytes);buf.open(QIODevice::WriteOnly);
            if(!sample.save(&buf,"WEBP"))return 22;
            samples<<bytes;native::write(tmp+"/site/media/thumb/sample-0.webp",bytes);
        }
        if(realThumbs)qInfo()<<"copied thumbnails"<<copied;
        auto sampleCover=QString("data:image/webp;base64,")+samples.first().toBase64();
        QJsonObject classic{{"drafts",QJsonArray{QJsonObject{{"name","QA old"},{"legacyId","11902"},{"key","abc"},{"summary","a\nb"}}}},
            {"covers",QJsonArray{QJsonValue(QJsonArray{"abc",QJsonObject{{"prepared",QJsonObject{{"full",sampleCover}}}}})}}};
        native::write(tmp+"/data/admin-workspace.json",QJsonDocument(classic).toJson());
        QFile fixture(home+"/批量样例.tsv");
        if(fixture.open(QIODevice::ReadOnly)){
            auto text=QString::fromUtf8(fixture.readAll());
            auto bad=QJsonObject{{"name",text.section('\n',0,0)},{"legacyId",""},{"summary",text.section('\n',1)}};
            auto state=QJsonObject{{"text",text},{"drafts",QJsonArray{bad}}};
            native::write(tmp+"/data/admin-workspace.json",QJsonDocument(state).toJson());
            native::write(tmp+"/data/test-workspace.json",QJsonDocument(classic).toJson());
        }
        db["games"]=rows;QFile dst(tmp+"/data/games.json");if(!dst.open(QIODevice::WriteOnly))return 7;
        dst.write(QJsonDocument(db).toJson());dst.close();base=tmp;
        QTimer::singleShot(120000,&app,[]{qWarning()<<"timeout";QCoreApplication::exit(9);});
    }else{
        mutex=CreateMutexW(nullptr,TRUE,L"Local\\MaoMaoOpenManager-v5");
        if(!mutex||GetLastError()==ERROR_ALREADY_EXISTS){
            MessageBoxW(nullptr,L"已有管理端正在运行，请先关闭它再打开 V5。",L"猫猫游戏库",MB_OK|MB_ICONINFORMATION);return 1;
        }
    }
    int code=0;
    {
        Admin model(base,qa);
        PointerProbe pointer;
        PackFiles packFiles;
        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("packFiles",&packFiles);
        Share poster(engine);

        if(qa&&flags.contains("--export-ui"))engine.rootContext()->setContextProperty("testExportDir",base+"/卡片包 测试");
        if(qa&&flags.contains("--design"))engine.rootContext()->setContextProperty("designProbe",&pointer);
        if(qa&&flags.contains("--pointer"))engine.rootContext()->setContextProperty("pointerProbe",&pointer);
        engine.rootContext()->setContextProperty("catalog",&model);
        engine.rootContext()->setContextProperty("qaMode",qa);
        engine.rootContext()->setContextProperty("stressMode",qa&&flags.contains("--stress"));
        engine.rootContext()->setContextProperty("sheetFixture",qa&&QFileInfo::exists(base+"/data/test-workspace.json"));
        QString testImage;
        if(qa){
            testImage=base+"/测试 #1.webp";
            if(!QFile::copy(base+"/site/media/thumb/sample-0.webp",testImage))return 47;
        }
        engine.rootContext()->setContextProperty("testImage",testImage);
        auto storage=QDir(base).absoluteFilePath("data/");
        engine.rootContext()->setContextProperty("storagePath",QDir::toNativeSeparators(storage));
        engine.rootContext()->setContextProperty("storageUrl",QUrl::fromLocalFile(storage));
        engine.rootContext()->setContextProperty("backupUrl",QUrl::fromLocalFile(QDir(base).absoluteFilePath("data/backups/")));
        engine.rootContext()->setContextProperty("baseUrl",QUrl::fromLocalFile(base+"/site/").toString());
        engine.load(QUrl("qrc:/Manager.qml"));if(engine.rootObjects().isEmpty())return 8;
        PageWheel wheel;engine.rootObjects().first()->installEventFilter(&wheel);
        if(qa){
            auto w=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
            auto simulate=[w,testImage](bool web){
                QQuickItem *box=nullptr;
                for(auto item:w->findChildren<QQuickItem*>(web?"linksDrop":"coverDrop"))
                    if(item->isVisible()){box=item;break;}
                if(!box)return;
                auto p=box->mapToScene(box->boundingRect().center()).toPoint();
                QMimeData mime;
                if(web){
                    mime.setUrls({QUrl("https://example.org/article"),QUrl::fromLocalFile(testImage)});
                    mime.setHtml("<a href='https://example.org/article'><img src='https://img.example.org/a.webp?size=12&amp;ver=5'></a><img data-src='https://img.example.org/b' src='data:placeholder'>");
                }else mime.setUrls({QUrl::fromLocalFile(testImage)});
                QDragEnterEvent enter(p,Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);
                QCoreApplication::sendEvent(w,&enter);
                QDragMoveEvent move(p,Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);
                QCoreApplication::sendEvent(w,&move);
                QDropEvent drop(p,Qt::CopyAction,&mime,Qt::LeftButton,Qt::NoModifier);
                QCoreApplication::sendEvent(w,&drop);
                qInfo()<<"drop"<<enter.isAccepted()<<move.isAccepted()<<drop.isAccepted();
            };
            QObject::connect(&model,&Admin::simulateDrop,w,[simulate]{simulate(false);});
            QObject::connect(&model,&Admin::simulateWebDrop,w,[simulate]{simulate(true);});
            if(!realThumbs)QObject::connect(&model,&Admin::loaded,w,[w,home]{
                static bool first=true;if(!first)return;first=false;
                QTimer::singleShot(350,w,[w,home]{w->grabWindow().save(home+"/manager.png");});
            });
        }
        if(flags.contains("--qa-first-run")){
            auto win=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
            QTimer::singleShot(1200,win,[win]{
                win->grabWindow().save(QCoreApplication::applicationDirPath()+"/empty.png");
                QMetaObject::invokeMethod(win,"navigate",Q_ARG(QVariant,QVariant(5)));
            });
            QTimer::singleShot(2000,win,[win]{
                win->grabWindow().save(QCoreApplication::applicationDirPath()+"/profile.png");
                QCoreApplication::quit();
            });
        }
        code=app.exec();
        returnHome=engine.rootObjects().first()->property("returningHome").toBool();
        if(qa&&flags.contains("--return-tour")&&!returnHome&&!code)code=150;
    }
    if(mutex){ReleaseMutex(mutex);CloseHandle(mutex);}
    return code;
}
