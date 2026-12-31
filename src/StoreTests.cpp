#include "Store.h"
#include "PackSource.h"
#include <QGuiApplication>
using namespace native;
static void translationChecks(){
    QTcpServer server;
    require(server.listen(QHostAddress::LocalHost,0),"mock server");
    bool valid=false,partial=false;
    QObject::connect(&server,&QTcpServer::newConnection,&server,[&]{
        auto socket=server.nextPendingConnection();
        QObject::connect(socket,&QTcpSocket::readyRead,socket,[&,socket]{
            QByteArray bytes=socket->peek(socket->bytesAvailable());int i=bytes.indexOf("\r\n\r\n");
            if(i<0)return;
            auto body=QJsonDocument::fromJson(bytes.mid(i+4)).object();
            if(body.isEmpty())return;
            socket->readAll();
            auto msg=body["messages"].toArray().last().toObject()["content"].toString();
            auto rows=QJsonDocument::fromJson(msg.toUtf8()).object()["lines"].toArray();
            valid=rows.size()==3&&!msg.contains("private")&&!msg.contains("https:")&&msg.contains("旅")&&msg.contains("출발")&&msg.contains("voyage");
            Arr parts{Obj{{"id",0},{"text","开始旅程。"}},Obj{{"id",2},{"text","旅行。"}},Obj{{"id",3},{"text","出发。"}}};
            if(partial)parts.removeLast();
            auto answer=QString::fromUtf8(compact(Obj{{"lines",parts}}));
            auto out=compact(Obj{{"choices",Arr{Obj{{"finish_reason","stop"},{"message",Obj{{"content",answer}}}}}}});
            socket->write("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: "+QByteArray::number(out.size())+"\r\n\r\n"+out);
            socket->disconnectFromHost();
        });
    });
    Obj credentials{{"ai",Obj{{"apiKey","test"},{"baseUrl",QString("http://127.0.0.1:%1").arg(server.serverPort())}}}};
    Obj data{{"summary","The voyage.\n\n旅です。\n출발합니다.\nhttps://example.org/secret\n"},{"note","private"}};
    const auto result=assistant("ai/translate",data,{},credentials);
    require(valid&&result["translation"]=="开始旅程。\n\n旅行。\n出发。\nhttps://example.org/secret\n","translation lines");
    partial=true;
    bool rejected=false;
    try{assistant("ai/translate",data,{},credentials);}catch(const QString &){rejected=true;}
    require(rejected,"translation partial");
}
static void runChecks(){
    translationChecks();
    require(imageLinks("",{"https://example.org/i?a=1&b=2","file:///C:/pic.jpg"},"https://example.org/i?a=1&b=2")==QStringList{"https://example.org/i?a=1&b=2"},"drag URL");
    require(imageLinks("<img src='blob:temporary'>",{"https://example.org/post"},"").isEmpty(),"temporary image");
    require(imageLinks("",{},"javascript:alert('test')\nfile:///C:/test.jpg").isEmpty(),"invalid schemes");
    QTemporaryDir fixture(QCoreApplication::applicationDirPath()+"/qa-store-XXXXXX");
    require(fixture.isValid(),"temp");
    auto root=fixture.path();
    auto path=root+"/data/games.json";
    Obj library{{"libraryId",QUuid::createUuid().toString(QUuid::WithoutBraces)},{"schemaVersion",2},{"games",Arr{}},{"sources",Obj{{"S1",Obj{{"label","QA"}}}}}};
    write(path,compact(library));
    Obj settings{{"ai",Obj{{"apiKey","secret-canary"}}}};
    write(root+"/data/settings.json",compact(settings));
    Store store(root);
    auto old=storage::normalize(Obj{{"quark","https://pan.quark.cn/"},{"uc","https://drive.uc.cn/"}});
    require(old["entries"].toArray().size()==2&&old["uc"]=="https://drive.uc.cn/","legacy drives");
    Obj mirror{{"name","Mirror"},{"id","M1"},{"url","https://mega.nz/file/demo#example"}};
    Obj alt{{"name","Backup"},{"id","M2"},{"url","https://mega.nz/folder/other"}};
    Obj custom{{"entries",Arr{mirror,alt}},{"code","QA-only"},{"custom",true}};
    require(storage::normalize(custom)["entries"].toArray().size()==2,"same provider mirrors");
    alt["id"]="m1";
    try{storage::normalize(Obj{{"entries",Arr{mirror,alt}}});throw 2;}catch(const QString&){}
    try{storage::normalize(Obj{{"entries",Arr{Obj{{"url","file:///test"}}}}});throw 2;}catch(const QString&){}
    require(storage::provider("sub.lanzoux.com")=="lanzou"&&storage::provider("pan.quark.cn.example.org")=="other","provider matches");
    require(storage::androidPackage(QUrl("https://pan.quark.cn/"))=="com.quark.browser"
        &&storage::androidPackage(QUrl("https://drive.uc.cn/?public=1"))=="com.UCMobile"
        &&storage::androidPackage(QUrl("https://pan.baidu.com/?pwd=test"))=="com.baidu.netdisk"
        &&storage::androidPackage(QUrl("https://mega.nz/file/demo#key"))=="mega.privacy.android.app","Android drive apps");
    for(auto link:{"https://pan.quark.cn.example.org/s/demo","https://pan.baidu.com@other.test/",
                   "http://drive.uc.cn/","https://mega.nz:8443/","https://sub.lanzoux.com/test","https://example.org/"})
        require(storage::androidPackage(QUrl(link)).isEmpty(),"no forced app for other links");

    Obj entry{{"name","QA entry"},{"links",Arr{Obj{{"title","test"},{"url","https://links.invalid/page"}}}},{"legacyId","0046"},{"note","private-canary"},{"summary","first\n\nsecond"},
        {"publicReview","public review"},{"recommended",true},{"platform","both"},
        {"remoteCover","https://example.org/a.jpg"},{"previewUrls",Arr{"https://example.org/b.jpg"}}};
    auto added=store.perform("games/add",{{"entries",Arr{entry,entry}}});
    require(added["added"].toArray().size()==1&&added["skipped"].toArray().size()==1,"deduplication");
    auto viewPath=root+"/site/data/games.js";
    old["showGlobal"]=false;
    store.perform("settings",{{"drives",old}});
    require(read(viewPath).contains("\"showGlobal\":false"),"global navigation hidden");
    store.perform("games/G0001",{{"download",custom}});
    require(read(viewPath).contains("QA-only")&&read(viewPath).contains("https://mega.nz/file/demo#example"),"custom downloads");
    store.perform("games/G0001",{{"download",Obj{{"custom",true},{"entries",Arr{}}}}});
    require(read(viewPath).contains("\"download\"")&&!read(viewPath).contains("QA-only"),"hidden downloads");
    store.perform("games/G0001",{{"download",Obj{{"custom",false}}}});
    require(!read(viewPath).contains("\"download\"")&&read(viewPath).contains("https://drive.uc.cn/"),"inherit downloads");
    auto view=read(viewPath);
    require(view.contains("links.invalid")&&!view.contains("canary")&&!view.contains("example.org")&&view.contains("public review")&&view.contains("first\\n\\nsecond"),"public fields");
    require(!compact(store.perform("games",{})).contains("secret-canary"),"settings");
    store.perform("games/G0001",{{"summaryZh","第一段\n\n第二段"},{"useTranslated",true}});
    auto translated=read(viewPath);
    require(translated.contains("第一段\\n\\n第二段")&&!translated.contains("first")&&!translated.contains("summaryZh")&&!translated.contains("useTranslated"),"translation publish");
    {
        const QString output=root+"/copies",file=output+"/测试.mmcards";
        Obj options{{"saveAs",true},{"fileName","测试.mmcards"},{"output",output},{"packPassword","demo-500"}};
        store.perform("export",options);
        const auto original=read(file);
        require(original.startsWith("MMCARDS1"),"encrypted copy with custom name");
        options["deltaBase"]=file;
        auto pair=store.perform("export",options)["files"].toArray();
        require(pair.size()==2&&read(file)==original,"preserve base and produce two files");
        auto diff=cards::unpack(read(output+"/"+pair[1].toString()),"demo-500");
        auto envelope=Shelf::document(diff);
        require(envelope["base"]==delta::sha(original)&&envelope["changed"].toArray().isEmpty()
                &&envelope["target"]==delta::sha(read(output+"/"+pair[0].toString())),"delta and full pair");
        Obj restored,prefs;
        const auto tmp=root+"/rebuilt";
        try{restorePack(file,"incorrect",tmp,restored,prefs);throw 2;}catch(const QString&){}
        try{restorePack(output+"/"+pair[1].toString(),"demo-500",tmp,restored,prefs);throw 2;}catch(const QString&){}
        restorePack(file,"demo-500",tmp,restored,prefs);
        require(restored["libraryId"]==library["libraryId"]&&!compact(restored).contains("canary")
                &&!prefs.contains("ai")&&restored["games"][0]["publicReview"]=="public review"
                &&restored["games"][0]["summary"]=="第一段\n\n第二段","editable public data");
        auto doc=Shelf::document(cards::unpack(original,"demo-500"));
        auto game=doc["games"][0].toObject();
        game["id"]="M-transfer";
        game["cover"]=Obj{{"full","media/full/photo.jpg"}};
        doc["games"]=Arr{game};
        QImage image(80,40,QImage::Format_RGB32);image.fill(Qt::yellow);
        QByteArray jpg;QBuffer buffer(&jpg);buffer.open(QIODevice::WriteOnly);
        require(image.save(&buffer,"JPG"),"test photo");
        mobile::write(output+"/photo.mmpack",{{"data/games.js",mobile::payload(doc)},{"media/full/photo.jpg",jpg}},{},true);
        restorePack(output+"/photo.mmpack",{},tmp,restored,prefs);
        const auto full=restored["games"][0]["cover"]["full"].toString();
        require(full.startsWith("media/full/")&&full.endsWith(".webp")&&QImage(tmp+"/site/"+full).size()==image.size(),"converted cover");
        options["publicPackage"]=true;options.remove("packPassword");
        const auto second=store.perform("export",options)["alternate"].toString();
        require(!second.isEmpty()&&read(file)==original,"save as must not overwrite");
        const auto data=read(output+"/"+second);
        require(data.startsWith("MMPUBLIC")&&!data.contains("canary")&&
                cards::unpack(data,{})==cards::unpack(original,"demo-500"),"public copy matches shared data");
        options["fileName"]="../outside";
        try{store.perform("export",options);throw 2;}catch(const QString&){}
    }
    auto saved=json(path).object()["games"].toArray().first().toObject();
    require(saved["summary"]=="first\n\nsecond"&&saved["summaryZh"]=="第一段\n\n第二段","original preserved");
    store.perform("games/G0001",{{"summaryZh",saved["summaryZh"]},{"useTranslated",false}});
    require(read(viewPath).contains("first\\n\\nsecond"),"original publish");
    store.perform("settings",{{"viewer",Obj{{"pack","mini"},{"onlineCovers",true}}}});
    require(read(viewPath).contains("example.org/b.jpg"),"gallery");
    store.perform("games/G0001",{{"publicReview","gift code: test"}});
    require(!read(viewPath).contains("gift code"),"private codes");
    auto backup=read(path);
    try{store.perform("games/G0001",{{"rating",22}});throw 1;}catch(const QString&){}
    require(backup==read(path),"invalid rating");
    store.perform("games/bulk",{{"ids",Arr{"G0001"}},{"action","delete"}});
    Store reopened(root);
    auto result=reopened.perform("games/add",{{"entries",Arr{entry}}});
    require(result["added"].toArray().at(0)=="G0002","ID collision");
    reopened.perform("restore",{});
    require(reopened.perform("games",{})["games"].toArray().size()==2,"restore");
    auto originalRows=QJsonDocument::fromJson(read(path)).object();
    auto items=originalRows["games"].toArray();auto target=items.at(0).toObject();
    target["aiPending"]=Obj{{"data",Obj{{"genres",Arr{"QA tag"}},{"summary","shortened"}}}};
    items.replace(0,target);originalRows["games"]=items;write(path,compact(originalRows));
    Store bulk(root);
    auto changed=bulk.perform("games/bulk",{{"ids",Arr{"G0001","G0002"}},{"action","accept"}});
    auto after=bulk.perform("games",{})["games"].toArray().at(0).toObject();
    require(changed["changed"].toInt()==1&&after["summary"]=="first\n\nsecond"&&after["genres"].toArray().contains("QA tag"),"batch accept");
    auto modified=read(path)+"\n";write(path,modified);
    try{bulk.perform("games/G0002",{{"name","stale"}});throw 2;}catch(const QString&){}
    require(read(path)==modified,"stale write");
    require(platforms(Obj{{"name","test"}})==Arr{"pc"}&&platforms(Obj{{"features",Arr{"双端"}}})==Arr{"pc","android"}&&
        platforms(Obj{{"name","仅安卓"}})==Arr{"android"},"platforms");
    Obj article{{"title","Game"},{"text","Game\n原文\n\n第二段"},{"covers",Arr{"https://example.org/a.jpg"}}};
    auto page=assistant("ai/website",{{"rendered",article},{"number","46"}},library,{});
    require(page["fields"].toObject()["summary"]=="原文\n\n第二段","verified page");
}
int main(int argc,char**argv){
    QGuiApplication app(argc,argv);
    try{runChecks();QTextStream(stdout)<<"PASS store, translation mock, partial rejection, original and translated publish, privacy, cover policy, deduplication, restore, concurrent writes, platform, verified page"<<Qt::endl;return 0;}
    catch(const QString &s){QTextStream(stderr)<<s<<Qt::endl;return 1;}
    catch(...){return 2;}
}
