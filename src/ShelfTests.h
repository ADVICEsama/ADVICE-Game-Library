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
        if(!error.isEmpty())qWarning()<<error;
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
        if(!QMetaObject::invokeMethod(win,"openShelf")||!pump(420))return 226;
        auto popup=win->findChild<QObject*>("libraryShelf");
        auto search=win->findChild<QObject*>("shelfSearch");
        if(!popup||!popup->property("opened").toBool()||!search||!win->grabWindow().save(prefix+".png"))return 227;
        search->setProperty("text","#42");
        if(!pump(450)||rows().size()!=2||!win->grabWindow().save(prefix+"-search.png"))return 228;
        QElapsedTimer timer;timer.start();
        reader.scan("海港来信",false);
        if(!pump()||rows().size()!=1||rows()[0].toMap()["gameId"]!="G0")return 229;
        qInfo()<<"shelf-search-ms"<<timer.elapsed();
        pump(80);
        const auto entry=[](auto &self,QQuickItem *node)->QQuickItem*{
            if(node->objectName()=="shelfEntry_home"&&node->isVisible())return node;
            for(auto child:node->childItems())if(auto hit=self(self,child))return hit;
            return nullptr;
        };
        auto button=entry(entry,win->contentItem());
        timer.restart();
        if(!button||!QMetaObject::invokeMethod(button,"clicked"))return 244;
        if(!pump()||!catalog.tile(catalog.locate("G0"))["favorite"].toBool()||!catalog.property("history").toStringList().contains("海岸"))return 230;
        qInfo()<<"shelf-switch-ms"<<timer.restart();
        if(win->property("opened").toInt()!=catalog.locate("G0"))return 239;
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
        qInfo()<<"shelf tests passed";return 0;
    }catch(const QString &s){qWarning()<<s;return 237;}
}
