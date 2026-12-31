#pragma once

// This probe uses a temporary cache and a separate settings directory. The
// two catalogues intentionally reuse every game ID and the same numbers.
inline int testShelf(QGuiApplication &app,Reader &reader,Catalog &catalog,QQuickWindow *win,bool phone,const QString &base){
    if(!win||base.isEmpty())return 221;
    const auto prefix=qEnvironmentVariable("TEMP")+(phone?"/phone-shelf":"/desktop-shelf");
    const auto pump=[&](int minMs=0){
        QElapsedTimer clock;clock.start();
        do{
            app.processEvents();
            if(clock.elapsed()>12000)return false;
            QThread::msleep(2);
        }while(clock.elapsed()<minMs||reader.property("busy").toBool()||reader.property("scanning").toBool());
        const auto error=reader.property("message").toString();
        if(!error.isEmpty()&&!error.startsWith("已取消更新")&&!error.startsWith("预览期间"))qWarning()<<error;
        return error.isEmpty();
    };
    const auto rows=[&]{return reader.property("libraries").toList();};
    auto pack=[&](QString title,QString name,int count){
        auto doc=mobile::emptyLibrary();
        QJsonObject profile{{"title",title},{"about","作品目录与收藏"}};
        if(count>100){
            QFile icon(":/app.png");
            if(icon.open(QIODevice::ReadOnly))profile["logo"]=QString::fromLatin1(icon.readAll().toBase64());
        }
        doc["profile"]=profile;
        QJsonArray games;
        for(int n=0;n<count;++n){
            games.append(QJsonObject{{"id","G"+QString::number(n)},{"legacyId",QString::number(n+42)},
                {"name",n?QString("测试作品 %1").arg(n):name},{"source","S1"},{"genres",QJsonArray{"冒险"}}});
        }
        doc["games"]=games;return doc;
    };
    Shelf shelf{base+"/current.mmcards"};
    auto importSample=[&](const QJsonObject &doc){
        const auto file=base+"/sample.mmcards";
        mobile::write(file,{{"data/games.js",mobile::payload(doc)}},{},true);
        reader.testOpen(file,{});return pump();
    };
    win->setGeometry(40,40,phone?390:1160,phone?844:740);
    catalog.setDark(phone);
    try{
        auto a=pack("海港收藏馆","海港来信",2200),b=pack("云间图书馆","云端旅途",36);
        auto firstEdition=[](QJsonObject &doc,QString summary,QString tag){
            auto records=doc["games"].toArray();
            auto row=records.first().toObject();
            row["summary"]=summary;row["genres"]=QJsonArray{"冒险",tag};row["rating"]=tag=="解谜"?8.5:9;
            records.replace(0,row);doc["games"]=records;
        };
        firstEdition(a,"沿着海岸线，寻找一封未寄出的信。","解谜");
        firstEdition(b,"乘上云间列车，前往旧日图书馆。","剧情");
        if(!importSample(a)||catalog.librarySize()!=2200)return 222;
        auto first=catalog.locate("G0");
        if(first<0)return 223;
        catalog.favorite(first);catalog.rememberSearch("海岸");
        // Simulate a V5.0 cache with no shelf metadata and a direct file open.
        QSettings(shelf.home+".ini",QSettings::IniFormat).remove("library");
        if(!importSample(b)||catalog.tile(catalog.locate("G0"))["favorite"].toBool()||shelf.files().size()!=2
           ||shelf.last()!=shelf.path(Shelf::identity(b)))return 224;
        if(shelf.target(a)!=shelf.home||!catalog.property("history").toStringList().isEmpty())return 238;
        reader.configure("home",true,false,"海港收藏馆","馆长","沿海城市的故事与冒险");
        if(!pump()||rows().size()!=2||!rows()[0].toMap()["pin"].toBool())return 225;
        if(!QMetaObject::invokeMethod(win,"openShelf",Q_ARG(QVariant,QVariant()))||!pump(420))return 226;
        auto popup=win->findChild<QObject*>("libraryShelf");
        auto search=win->findChild<QObject*>("shelfSearch");
        if(!popup||!popup->property("opened").toBool()||!search||!win->grabWindow().save(prefix+".png"))return 227;
        const auto bPath=shelf.path(Shelf::identity(b));
        const auto stamp=cardserver::stamp(bPath);
        auto remoteBook=rows().last();
        if(!QMetaObject::invokeMethod(popup,"modify",Q_ARG(QVariant,remoteBook)))return 265;
        reader.loadShelfArt(":/app.png");
        if(!pump(350)||!popup->property("customArt").toString().startsWith("data:image/")
           ||!win->grabWindow().save(prefix+"-cover.png"))return 266;
        auto chosen=popup->property("customArt").toString();
        if(!QMetaObject::invokeMethod(popup,"apply")||!pump(220)
           ||rows().last().toMap()["image"].toString()!=chosen||stamp!=cardserver::stamp(bPath))return 267;
        if(!win->grabWindow().save(prefix+"-custom.png"))return 268;
        Shelf::index(bPath,b,Shelf::readLocal(bPath),true);
        if(shelf.browse({},false,bPath).last().toMap()["image"].toString()!=chosen)return 269;
        reader.configure(Shelf::identity(b),false,false,{},{},{},QString());
        if(!pump()||!rows().last().toMap()["image"].toString().isEmpty())return 270;
        if(Duplicates::key("  Ｄemo　 １ ")!=Duplicates::key("demo 1"))return 271;
        QElapsedTimer compare;compare.start();
        if(!QMetaObject::invokeMethod(popup,"compareLibraries",Q_ARG(QVariant,QVariant(false)))||!pump()
           ||reader.property("duplicateInfo").toMap()["groups"].toInt()!=35||rows().size()!=60)return 272;
        qInfo()<<"shelf-duplicates-ms"<<compare.elapsed();
        if(!pump(200)||!win->grabWindow().save(prefix+"-duplicates.png"))return 273;
        reader.duplicatePage(1);
        if(rows().size()!=10||rows().first().toMap()["group"].toInt()!=31)return 274;
        if(!QMetaObject::invokeMethod(popup,"compareLibraries",Q_ARG(QVariant,QVariant(true)))||!pump()
           ||reader.property("duplicateInfo").toMap()["groups"].toInt()!=36||rows().first().toMap()["number"]!="42")return 275;
        QElapsedTimer pairTimer;pairTimer.start();
        if(!QMetaObject::invokeMethod(popup,"inspect",Q_ARG(QVariant,QVariant(0)))||!pump())return 281;
        qInfo()<<"shelf-compare-ms"<<pairTimer.elapsed();
        auto view=win->findChild<QObject*>("matchPane");
        if(!view||view->property("pair").toMap()["fields"].toList().size()<6
           ||!pump(160)||!win->grabWindow().save(prefix+"-pair.png"))return 282;
        if(!QMetaObject::invokeMethod(view,"plan",Q_ARG(QVariant,QVariant(true)))||!pump(140)
           ||!view->property("choosing").toBool()||!win->grabWindow().save(prefix+"-choices.png"))return 304;
        if(!QMetaObject::invokeMethod(view,"selectField",Q_ARG(QVariant,QVariant("summary")),Q_ARG(QVariant,QVariant("b"))))return 305;
        view->setProperty("choosing",false);
        if(!pump(120)||view->property("changes").toList().size()<2||!win->grabWindow().save(prefix+"-merge.png")||!QMetaObject::invokeMethod(popup,"back"))return 284;
        if(!QMetaObject::invokeMethod(popup,"back")||!pump()||popup->property("mode")!="duplicates")return 283;
        if(!QMetaObject::invokeMethod(popup,"back")||!pump()||rows().size()!=2)return 276;
        QSettings(shelf.home+".ini",QSettings::IniFormat).setValue("consented",false);
        reader.scanDuplicates(false);
        if(!pump()||!rows().isEmpty()||reader.property("duplicateInfo").toMap()["skipped"].toInt()!=1)return 279;
        QSettings(shelf.home+".ini",QSettings::IniFormat).setValue("consented",true);
        search->setProperty("text","#42");
        if(!pump(450)||rows().size()!=2||!win->grabWindow().save(prefix+"-search.png"))return 228;
        QElapsedTimer timer;timer.start();
        reader.scan("海港来信",false);
        if(!pump()||rows().size()!=1||rows()[0].toMap()["gameId"]!="G0")return 229;
        qInfo()<<"shelf-search-ms"<<timer.elapsed();
        pump(80);
        QString targetButton="shelfEntry_home";
        const auto entry=[&](auto &self,QQuickItem *node)->QQuickItem*{
            if(node->objectName()==targetButton&&node->isVisible())return node;
            for(auto child:node->childItems())if(auto hit=self(self,child))return hit;
            return nullptr;
        };
        auto button=entry(entry,win->contentItem());
        timer.restart();
        if(!button||!QMetaObject::invokeMethod(button,"clicked"))return 244;
        if(!pump()||!catalog.tile(catalog.locate("G0"))["favorite"].toBool()||!catalog.property("history").toStringList().contains("海岸"))return 230;
        qInfo()<<"shelf-switch-ms"<<timer.restart();
        if(win->property("opened").toInt()!=catalog.locate("G0"))return 239;
        if(app.arguments().contains("--qa-switch")){
            // Opt-in latency probe. Exercise the actual viewer and event loop, not just JSON parsing.
            const auto smallSlot=shelf.slot(shelf.target(b));
            for(int i=0;i<24;++i){
                if(!pump(90))return 309;
                QElapsedTimer watch;watch.start();
                reader.switchLibrary(i%2?QStringLiteral("home"):smallSlot,{},false);
                const auto caller=watch.nsecsElapsed();
                auto longest=caller;
                while(reader.property("busy").toBool()){
                    const auto start=watch.nsecsElapsed();
                    app.processEvents();
                    longest=qMax(longest,watch.nsecsElapsed()-start);
                    if(watch.elapsed()>10000)return 310;
                    QThread::msleep(2);
                }
                if(!reader.property("message").toString().isEmpty()||catalog.librarySize()!=(i%2?2200:36)
                   ||catalog.tile(catalog.locate("G0"))["favorite"].toBool()!=bool(i%2)
                   ||catalog.property("history").toStringList().contains("海岸")!=bool(i%2))return 311;
                qInfo()<<"switch-probe"<<catalog.librarySize()<<watch.elapsed()<<caller/1000000<<longest/1000000;
            }
            auto changed=b;
            auto games=changed["games"].toArray();
            auto item=games.first().toObject();item["name"]="新版作品";
            games.replace(0,item);changed["games"]=games;
            mobile::write(shelf.path(smallSlot),{{"data/games.js",mobile::payload(changed)}},{},false);
            reader.switchLibrary(smallSlot,{},false);
            if(!pump()||catalog.tile(catalog.locate("G0"))["name"]!="新版作品")return 312;
            return 0;
        }
        if(phone){
            catalog.go(0);
            int resets=0;
            const auto watchReset=QObject::connect(&catalog,&QAbstractItemModel::modelReset,win,[&]{++resets;});
            const auto original=catalog.tile(0)["name"];
            reader.switchLibrary(shelf.slot(shelf.target(b)),{},false);
            const bool rebound=pump(120)&&catalog.tile(0)["name"]!=original&&catalog.librarySize()==36;
            reader.switchLibrary("home",{},false);
            const bool returned=pump(120)&&catalog.tile(0)["name"]==original&&catalog.librarySize()==2200;
            QObject::disconnect(watchReset);
            qInfo()<<"shelf-page-resets"<<resets<<catalog.rowCount();
            if(!rebound||!returned||(catalog.rowCount()==catalog.pageSize()&&resets))return 323;
        }
        auto change=pack("海港第二版","海港来信",64);
        change["libraryId"]=a["libraryId"];
        if(!importSample(change)||shelf.files().size()!=2||catalog.librarySize()!=64||!QFileInfo(shelf.home+".previous").isFile())return 231;
        const auto contents=[](QString path){QFile file(path);return file.open(QIODevice::ReadOnly)?file.readAll():QByteArray();};
        auto before=contents(shelf.home),backup=contents(shelf.home+".previous");
        try{
            mobile::write(shelf.home,{{"data/games.js",mobile::payload(b)}},{},false,[]{throw QStringLiteral("injected backup failure");});
            return 240;
        }catch(const QString &){}
        if(before!=contents(shelf.home)||backup!=contents(shelf.home+".previous"))return 241;
        reader.switchLibrary("home",{},true);
        if(!pump()||catalog.librarySize()!=2200||!catalog.tile(catalog.locate("G0"))["favorite"].toBool())return 232;
        reader.setProperty("separate",true);
        if(!importSample(a)||shelf.files().size()!=3||catalog.tile(catalog.locate("G0"))["favorite"].toBool())return 233;
        reader.configure("home",false,true,{},{},{});
        reader.scan({},true);
        if(!pump()||rows().size()!=1||rows()[0].toMap()["slot"]!="home")return 234;
        reader.configure("home",false,false,{},{},{});
        if(!pump()||!rows().isEmpty())return 235;
        reader.createLibrary("新书架");
        if(!pump()||shelf.files().size()!=4||catalog.librarySize()!=0)return 236;
        auto legacy=pack("旧版包","旧版作品",1);legacy.remove("libraryId");
        if(!importSample(legacy)||shelf.files().size()!=5)return 242;
        catalog.favorite(0);
        if(!importSample(legacy)||shelf.files().size()!=6||catalog.tile(0)["favorite"].toBool())return 243;
        reader.switchLibrary("home",{},false);
        if(!pump(350)||catalog.librarySize()!=2200)return 245;
        const auto target=Shelf::identity(b),dest=shelf.path(target);
        const QVariant copyIds=QVariantList{"G0","G40"};
        if(!QMetaObject::invokeMethod(win,"openShelf",Q_ARG(QVariant,copyIds))||!pump(450))return 246;
        targetButton="shelfEntry_"+target;
        button=entry(entry,win->contentItem());
        popup=win->findChild<QObject*>("libraryShelf");
        if(!button||!popup||!QMetaObject::invokeMethod(button,"clicked")||!pump(250)
           ||popup->property("mode")!="transfer"||!win->grabWindow().save(prefix+"-transfer.png"))return 247;
        timer.restart();
        if(!QMetaObject::invokeMethod(popup,"apply")||!pump()||!popup->property("finished").toBool())return 248;
        qInfo()<<"shelf-copy-ms"<<timer.restart();
        const auto count=[](const QString &file){return Shelf::document(Shelf::readLocal(file))["games"].toArray().size();};
        if(count(dest)!=37||count(shelf.home)!=2200)return 249;
        QMetaObject::invokeMethod(popup,"close");pump(260);
        timer.restart();
        reader.transferGames({"G0","G40","G41"},target,true);
        if(!pump()||count(dest)!=38||count(shelf.home)!=2199||count(shelf.home+".previous")!=2200
            ||count(dest+".previous")!=37||catalog.locate("G41")>=0||catalog.locate("G40")<0)return 250;
        qInfo()<<"shelf-move-ms"<<timer.restart();
        const auto blocked=shelf.home+".previous";
        if(!QFile::rename(blocked,blocked+".save")||!QDir().mkdir(blocked))return 251;
        reader.transferGames({"G42"},target,true);
        if(!pump()||count(dest)!=39||count(shelf.home)!=2199||catalog.locate("G42")<0)return 252;
        if(!QDir().rmdir(blocked)||!QFile::rename(blocked+".save",blocked))return 253;
        auto sample=pack("潮汐档案","第一册",2200);
        const auto primary="media/thumb/sample.png",archive="media/full/old.png";
        cards::Index original{{"data/games.js",mobile::payload(sample)},{primary,"existing"},{archive,"removed"}};
        auto revised=sample;
        auto games=sample["games"].toArray();games.removeFirst();
        games.prepend(QJsonObject{{"id","extra"},{"name","新作品"},{"cover",QJsonObject{{"thumb",primary}}}});
        games.replace(1,QJsonObject{{"id","G1"},{"name","潮汐来信"},{"summary","灯塔亮起时，留意岸边的信箱。"},{"platforms",QJsonArray{"pc","android"}},{"rating",8.5},{"cover",QJsonObject{{"thumb","media/thumb/new.png"}}}});
        revised["games"]=games;
        cards::Index updated{{"data/games.js",mobile::payload(revised)},{primary,"existing"},{"media/thumb/new.png","added"}};
        const QString secret="test-51",firstFile=base+"/v1.mmcards",secondFile=base+"/v2.mmcards";
        mobile::write(firstFile,original,secret);mobile::write(secondFile,updated,secret);
        const auto patch=delta::generate(firstFile,secondFile,secret);
        qInfo()<<"shelf-delta-bytes"<<QFileInfo(patch).size()<<"full-bytes"<<QFileInfo(secondFile).size();
        if(QFileInfo(patch).size()>=QFileInfo(secondFile).size()/5)return 259;
        reader.testOpen(firstFile,secret);
        if(!pump())return 254;
        const auto local=shelf.target(sample);
        auto payload=cards::unpack(contents(patch),secret);
        auto meta=Shelf::document(payload);
        if(meta["changed"].toArray().size()!=2||payload.contains(primary)||payload.size()!=2)return 255;
        auto bad=meta;bad["result"]="invalid";
        try{delta::merge(local,payload,bad);return 256;}catch(const QString &){}
        auto paged=delta::describe(local,sample,pack("更新","分页测试",0),{},true).value("_review").value<delta::ReviewPtr>();
        if(!paged||paged->page(2,54).size()!=40||!paged->page(2,55).isEmpty()||paged->fields(2,2199).isEmpty())return 295;
        auto hidden=revised;hidden["profile"]=QJsonObject{{"adultOnly",true}};
        auto restricted=delta::describe(local,sample,hidden,{},true);
        if(restricted.value("consented").toBool()||restricted.value("_review").value<delta::ReviewPtr>())return 296;
        paged.reset();
        // Simulate a second writer briefly holding the shelf after confirmation.
        QLockFile competing(shelf.home+".shelf.lock");
        QTimer release;release.setSingleShot(true);
        QObject::connect(&release,&QTimer::timeout,&release,[&]{competing.unlock();});
        int seen=0;
        bool valid=true;
        const auto watch=QObject::connect(&reader,&Reader::previewChanged,win,[&]{
            const auto info=reader.property("updatePreview").toMap();
            if(!info.value("ready").toBool())return;
            ++seen;
            qInfo()<<"preview check"<<seen<<info.value("consented").toBool()<<info.value("metadata").toBool();
            const auto sections=info.value("sections").toList();
            if(sections.size()!=3)valid=false;
            else if(seen<=3){
                for(auto &part:sections)if(part.toMap().value("count").toInt()!=1)valid=false;
                if(!info.value("incremental").toBool()||!info.value("consented").toBool())valid=false;
            }else if(seen==4&&(!info.value("batch").toBool()||info.value("incremental").toBool()
                    ||sections.last().toMap().value("count").toInt()!=24))valid=false;
            else if(seen==5&&info.value("fields").toString()!="库资料")valid=false;
            QTimer::singleShot(210,win,[&]{
                QLockFile lock(shelf.home+".shelf.lock");
                if(!lock.tryLock(0))valid=false;
                else lock.unlock();
                auto dialog=win->findChild<QObject*>("libraryUpdatePreview");
                if(!dialog||!dialog->property("opened").toBool()){valid=false;qWarning()<<"preview not open"<<seen;}
                if(seen==6){reader.decideUpdate(false);return;}
                if(seen==4&&!reader.reviewFields(2,0).isEmpty())valid=false;
                if(seen==5&&reader.reviewFields(3,0).isEmpty())valid=false;
                if(seen==1){
                    if(!win->grabWindow().save(prefix+"-preview.png"))valid=false;
                    if(!dialog){reader.decideUpdate(false);return;}
                    auto changes=reader.reviewFields(1,0);
                    if(changes.isEmpty()||changes.first().toMap()["a"]!="测试作品 1"||changes.first().toMap()["b"]!="潮汐来信"
                       ||reader.reviewFields(0,0).isEmpty()||reader.reviewFields(2,0).isEmpty())valid=false;
                    dialog->setProperty("tab",1);
                    if(!QMetaObject::invokeMethod(dialog,"showDetails",Q_ARG(QVariant,QVariant(0))))valid=false;
                    QTimer::singleShot(160,win,[&,dialog]{
                        if(!dialog->property("inspecting").toBool()||!win->grabWindow().save(prefix+"-changes.png")
                            ||!QMetaObject::invokeMethod(dialog,"back")||dialog->property("inspecting").toBool())valid=false;
                        reader.decideUpdate(false);
                    });
                    return;
                }
                if(seen==2)QSettings(local+".ini",QSettings::IniFormat).setValue("modified",true);
                if(seen==5){
                    if(!competing.tryLock(0))valid=false;
                    else release.start(1300);
                }
                auto confirm=win->findChild<QObject*>("applyUpdate");
                if(!confirm||!QMetaObject::invokeMethod(confirm,"clicked")){valid=false;reader.decideUpdate(false);}
            });
        });
        auto disconnectPreview=qScopeGuard([&]{QObject::disconnect(watch);});
        const auto originalBytes=contents(local);
        for(int trial=0;trial<2;++trial){
            reader.testOpen(patch,secret);
            if(pump()||!valid||seen!=trial+1||contents(local)!=originalBytes||QFileInfo(local+".previous").exists()
               ||!reader.property("message").toString().startsWith(trial?"预览期间":"已取消更新"))return 277;
        }
        QSettings(local+".ini",QSettings::IniFormat).setValue("modified",false);
        reader.testOpen(patch,secret);
        if(!pump()||!valid||seen!=3||Shelf::readLocal(local)!=updated||Shelf::readLocal(local+".previous")!=original
           ||delta::cleanBase(local)!=delta::sha(contents(secondFile))||catalog.locate("extra")<0)return 257;
        try{delta::merge(local,payload,meta);return 258;}catch(const QString &){}
        // Three separate addresses and credentials. Failed items must not stop
        // subsequent downloads, or enable updating a locally edited library.
        auto addRemote=[&](QString label,QString route){
            auto doc=pack(label,"模拟联网作品",24);
            const auto path=shelf.target(doc);
            cards::Index items{{"data/games.js",mobile::payload(doc)}};
            mobile::write(path,items,{});
            delta::mark(path,delta::sha(mobile::payload(doc)),route);
            Shelf::index(path,doc,items,true);
            return path;
        };
        const QString server="https://library.example.org/";
        const auto one=addRemote("山野手记",server+"one"),two=addRemote("海港收藏馆",server+"two");
        const auto three=addRemote("云间图书馆",server+"three");
        QSettings(local+".ini",QSettings::IniFormat).setValue("server",server+"current");
        QSettings(dest+".ini",QSettings::IniFormat).setValue("server",server+"edited");
        auto task=[&](QString path,QString route){
            return QVariantMap{{"slot",shelf.slot(path)},{"server",server+route},{"login",route},{"password",secret}};
        };
        const QVariantList queue{task(dest,"edited"),task(one,"one"),task(two,"two"),task(three,"three"),task(local,"current")};
        auto next=updated;
        revised["profile"]=QJsonObject{{"title","潮汐档案 · 第三期"}};
        next["data/games.js"]=mobile::payload(revised);
        auto third=base+"/third.mmcards";
        mobile::write(third,next,secret);
        auto diff=contents(delta::generate(secondFile,third,secret));
        auto doc=Shelf::document(Shelf::readLocal(three));
        doc["games"]=QJsonArray{};
        mobile::write(third,{{"data/games.js",mobile::payload(doc)}},secret);
        auto full=contents(third);
        int requests=0,applied=0,progress=0;
        const auto link=QObject::connect(&reader,&Reader::libraryProgress,win,[&](QString,QString status,bool changed){
            ++progress;if(changed)++applied;
            if(progress%2==0)qInfo()<<"fixture result"<<progress<<status;
        });
        reader.runBatch(queue,[&](QString base,QString login,QString digest)->QByteArray{
            ++requests;
            if(base!=server+login||digest.isEmpty())throw QStringLiteral("unexpected endpoint");
            if(login=="two")return {};
            if(login=="current")return diff;
            return full;
        });
        const bool ok=pump(100);
        QObject::disconnect(link);
        if(!ok||!valid||seen!=5||applied!=2||requests!=4||progress!=10||count(one)!=24||count(two)!=24||count(three)!=0
            ||count(dest)!=39||Shelf::readLocal(local)!=next||Shelf::readLocal(local+".previous")!=updated){
            qWarning()<<"batch verification"<<ok<<valid<<seen<<applied<<requests<<progress<<count(one)<<count(two)<<count(three)<<count(dest);
            return 260;
        }
        if(release.isActive())return 306;
        // A 204 response must not acknowledge a different endpoint or edited base.
        try{
            delta::refresh(shelf,task(two,"two"),[&](QString,QString,QString){
                QSettings(two+".ini",QSettings::IniFormat).setValue("server",server+"moved");
                return QByteArray{};
            },[](QVariantMap){return false;});
            return 307;
        }catch(const QString &reason){if(!reason.contains("地址有变化"))return 308;}
        QSettings(two+".ini",QSettings::IniFormat).setValue("server",server+"two");
        qInfo()<<"shelf lock recovery and stale response checked";
        int checked=0;
        auto beforeSkip=contents(three);
        reader.runBatch({task(three,"three"),task(two,"two")},[&](QString,QString,QString){
            return ++checked==1?full:QByteArray{};
        });
        if(!pump()||seen!=6||!valid||checked!=2||contents(three)!=beforeSkip)return 278;
        auto sizes=delta::describe(local,revised,revised,{primary},true).value("sections").toList();
        if(sizes.at(1).toMap()["count"].toInt()!=1)return 280;
        qInfo()<<"shelf reviewed updates"<<seen;
        reader.useLast();
        if(!pump(300)||!QMetaObject::invokeMethod(win,"openShelf",Q_ARG(QVariant,QVariant()))||!pump(360))return 261;
        popup=win->findChild<QObject*>("libraryShelf");
        if(!popup||!QMetaObject::invokeMethod(popup,"beginSync")||!pump(200))return 262;
        targetButton="update_"+shelf.slot(local);
        button=entry(entry,win->contentItem());
        if(!button||!QMetaObject::invokeMethod(button,"clicked")||!pump(150)||popup->property("batchCount")!=1
           ||!win->grabWindow().save(prefix+"-updates.png"))return 263;
        if(!cardserver::retryable(503)||!cardserver::retryable(-1)||cardserver::retryable(429)
           ||cardserver::retryable(403)||cardserver::retryable(0))return 313;
        for(const auto &path:{one,two}){
            targetButton="update_"+shelf.slot(path);
            button=entry(entry,win->contentItem());
            if(!button||!QMetaObject::invokeMethod(button,"clicked"))return 314;
        }
        int recovered=0,offline=0,rejected=0;
        reader.runBatch({task(local,"current"),task(one,"one"),task(two,"two")},[&](QString,QString login,QString)->QByteArray{
            if(login=="current"){
                if(++recovered==1)throw cardserver::Temporary{"temporary"};
                return {};
            }
            if(login=="one"){++offline;throw cardserver::Temporary{"网络暂时不可用"};}
            ++rejected;throw QStringLiteral("服务器拒绝登录，请检查访问密码。");
        });
        if(!pump(120)||recovered!=2||offline!=2||rejected!=1||popup->property("failureCount")!=2
           ||!win->grabWindow().save(prefix+"-retry.png"))return 315;
        const auto events=reader.updateHistory();
        auto last=events.value(0).toMap();
        if(events.size()!=10||last.value("state")!="failed"||last.value("slot")!=shelf.slot(two)
           ||last.value("retried").toBool()||!events[1].toMap()["retried"].toBool()
           ||events[2].toMap()["state"]!="current"||!events[2].toMap()["retried"].toBool()
           ||events[4].toMap()["state"]!="skipped"||events[5].toMap()["state"]!="updated")return 318;
        const auto metadata=contents(shelf.home+".updates.json");
        if(metadata.isEmpty()||metadata.contains(secret.toUtf8())||metadata.contains("https://")
           ||metadata.contains(QString("服务器拒绝登录").toUtf8())||metadata.contains("password"))return 319;
        if(!QMetaObject::invokeMethod(popup,"showLog")||!pump(180)||popup->property("logEntries").toList().size()!=10
           ||!win->grabWindow().save(prefix+"-history.png")||!QMetaObject::invokeMethod(popup,"back")||!pump(100))return 320;
        if(!QMetaObject::invokeMethod(popup,"retryFailed")||!pump(160)||popup->property("batchCount")!=2
           ||popup->property("finished").toBool()||!win->grabWindow().save(prefix+"-reselected.png"))return 316;
        // Stop during the delay must cancel both the retry and remaining jobs.
        int stopped=0;
        const auto stop=QObject::connect(&reader,&Reader::libraryProgress,win,[&](QString,QString text,bool){
            if(text.contains("正在重试"))reader.stopUpdates();
        });
        reader.runBatch({task(one,"one"),task(two,"two")},[&](QString,QString,QString)->QByteArray{
            ++stopped;throw cardserver::Temporary{"temporary"};
        });
        const bool ended=pump();
        QObject::disconnect(stop);
        if(!ended||stopped!=1||popup->property("failureCount").toInt()!=0){
            qWarning()<<"stop during retry"<<ended<<stopped<<popup->property("failureCount");
            return 317;
        }
        if(reader.updateHistory().first().toMap()["state"]!="stopped")return 321;
        UpdateLog sampleLog{base+"/history-limit.json"};
        QJsonArray sampleRows;
        for(int i=0;i<125;++i)UpdateLog::add(sampleRows,"home","current",QString::number(i),false);
        if(!sampleLog.append(sampleRows)||!sampleLog.append(sampleRows)||sampleLog.read().size()!=100
           ||sampleLog.read().at(99).toObject()["detail"]!="25")return 322;
        qInfo()<<"shelf retry and update history checks passed";
        // An existing path can refer to a different cover in another library.
        auto source=Shelf::document(Shelf::readLocal(one));
        auto recipient=Shelf::document(Shelf::readLocal(two));
        auto items=source["games"].toArray();
        const auto ref="media/thumb/common.jpg";
        for(int k=0;k<2;++k){
            auto game=items[k].toObject();game["legacyId"]=QString::number(351+k);
            game["cover"]=QJsonObject{{"thumb",ref},{"full",ref}};items.replace(k,game);
        }
        source["games"]=items;
        mobile::write(one,{{"data/games.js",mobile::payload(source)},{ref,"first"}},{});
        mobile::write(two,{{"data/games.js",mobile::payload(recipient)},{ref,"second"}},{});
        QSettings(two+".ini",QSettings::IniFormat).setValue("consented",true);
        Transfer move;
        move.source=source;move.files.insert(ref,"first");
        move.run(shelf,one,two,cardserver::stamp(one),{"G0"},true);
        auto copied=Shelf::readLocal(two);
        auto cover=Shelf::document(copied)["games"].toArray().last().toObject()["cover"].toObject();
        if(!move.moved||cover["thumb"]!=cover["full"]||copied.value(cover["full"].toString())!="first"
           ||copied.value(ref)!="second"||Shelf::readLocal(one).value(ref)!="first")return 264;
        qInfo()<<"shelf batch sync checked"<<requests<<"applied"<<applied;
        QMetaObject::invokeMethod(popup,"close");pump(200);
        auto aa=pack("车站","原作",1),bb=pack("书店","再版",1);
        auto ag=aa["games"][0].toObject(),bg=bb["games"][0].toObject();
        ag["legacyId"]=bg["legacyId"]="00001";
        ag["summary"]="保留原简介";ag["platforms"]=QJsonArray{"android"};
        bg["summary"]="另一份简介";bg["note"]="补充评价";bg["genres"]=QJsonArray{"冒险","剧情"};
        aa["games"]=QJsonArray{ag};bb["games"]=QJsonArray{bg};
        if(!importSample(bb)||!importSample(aa))return 285;
        const auto pa=shelf.target(aa),pb=shelf.target(bb);
        const auto oldA=contents(pa),oldB=contents(pb);
        auto inspectA=[&](){
            reader.scanDuplicates(true);
            if(!pump())return false;
            for(auto r:rows())if(r.toMap()["number"]=="00001"&&r.toMap()["game"]=="原作"){
                reader.comparePair(r.toMap()["matchIndex"].toInt(),0);
                return pump();
            }
            return false;
        };
        if(!inspectA())return 286;
        QSettings(pb+".ini",QSettings::IniFormat).setValue("consented",false);
        reader.resolvePair(false,false,true);
        if(!pump()||contents(pb)!=oldB||contents(pa)!=oldA)return 287;
        QSettings(pb+".ini",QSettings::IniFormat).setValue("consented",true);
        if(!inspectA())return 288;
        reader.resolvePair(false,true,false);
        if(!pump()||contents(pa+".previous")!=oldA||contents(pb)!=oldB)return 289;
        const auto combined=Shelf::document(Shelf::readLocal(pa))["games"][0].toObject();
        if(combined["name"]!="原作"||combined["note"]!="补充评价"||combined["summary"]!="保留原简介"
           ||combined["aliases"].toArray()!=QJsonArray{"再版"}||combined["genres"].toArray().size()!=2
           ||combined["platforms"].toArray().size()!=2||!inspectA())return 290;
        reader.resolvePair(true,false,true);
        if(!pump()||contents(pb)!=oldB||count(pa)!=0||count(pa+".previous")!=1||catalog.librarySize()!=0)return 291;
        // A cover shared by two records must survive removal on the source side.
        auto extra=bg;extra["id"]="sibling";extra["legacyId"]="00002";
        bg["cover"]=extra["cover"]=QJsonObject{{"thumb",ref},{"full",ref}};
        bb["games"]=QJsonArray{bg,extra};
        auto artwork=[](QColor color){
            QImage image(48,32,QImage::Format_RGB32);image.fill(color);
            QByteArray result;QBuffer buffer(&result);buffer.open(QIODevice::WriteOnly);image.save(&buffer,"JPEG");
            return result;
        };
        const auto artA=artwork(Qt::red),artB=artwork(Qt::cyan);
        auto seed=[&](const QString &path,const QJsonObject &doc,QByteArray bytes){
            cards::Index data{{"data/games.js",mobile::payload(doc)},{ref,bytes}};
            mobile::write(path,data,{});Shelf::index(path,doc,data,true);
        };
        seed(pa,aa,artA);seed(pb,bb,artB);
        if(!inspectA())return 292;
        reader.resolvePair(false,true,true);
        if(!pump()||count(pb)!=1||count(pb+".previous")!=2||count(pa)!=1)return 293;
        auto finalA=Shelf::readLocal(pa);
        auto photo=Shelf::document(finalA)["games"][0]["cover"]["thumb"].toString();
        if(photo==ref||finalA.value(photo)!=artB||finalA.value(ref)!=artA||Shelf::readLocal(pb).value(ref)!=artB)return 294;
        ag["cover"]=bg["cover"];ag["rating"]=0;bg["rating"]=9;bg["id"]="other";
        aa["games"]=QJsonArray{ag};bb["games"]=QJsonArray{bg};
        bb["sources"]=QJsonObject{{"S1",QJsonObject{{"label","另一类"}}}};
        seed(pa,aa,artA);seed(pb,bb,artB);
        if(!inspectA())return 297;
        const QVariantMap picks{{"summary","b"},{"cover","b"},{"rating","a"},{"source","b"},{"genres","a"},{"platforms","b"},{"id","b"}};
        QSet<QString> changed;
        for(const auto &r:reader.mergePreview(false,picks))changed.insert(r.toMap()["key"].toString());
        if(!changed.contains("cover")||!changed.contains("summary")||changed.contains("rating")||changed.contains("genres"))return 298;
        const auto untouched=contents(pb);
        reader.resolvePair(false,true,false,picks);
        if(!pump()||contents(pb)!=untouched)return 299;
        const auto files=Shelf::readLocal(pa);
        const auto saved=Shelf::document(files);
        const auto g=saved["games"][0].toObject();
        if(g["id"]!=ag["id"]||g["rating"]!=ag["rating"]||g["summary"]!=bg["summary"]||g["genres"]!=ag["genres"]
           ||g.contains("platforms")||files.value(g["cover"]["thumb"].toString())!=artB
           ||Transfer::category(saved["sources"].toObject(),g["source"].toString())!="另一类"){qWarning()<<"choice check"<<g<<saved["sources"]<<changed;return 300;}
        seed(pa,aa,artA);
        if(!inspectA())return 301;
        reader.resolvePair(true,true,false,{{"name","a"},{"summary","b"},{"genres","union"}});
        if(!pump())return 302;
        const auto intoB=Shelf::document(Shelf::readLocal(pb))["games"][0].toObject();
        if(intoB["name"]!=ag["name"]||intoB["id"]!=bg["id"]||intoB["summary"]!=bg["summary"]
           ||!intoB["aliases"].toArray().contains("再版"))return 303;
        qInfo()<<"shelf tests passed";return 0;
    }catch(const QString &s){qWarning()<<s;return 237;}
}
