#pragma once
#include "Shelf.h"
#include "Review.h"

// A delta travels in a normal encrypted envelope. The previous full package
// identifies its exact base, independent of the local cache's encryption.
namespace delta {
inline QString sha(const QByteArray &bytes){
    return QString::fromLatin1(QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex());
}
inline bool digest(const QString &s){
    static const QRegularExpression pattern("\\A[0-9a-f]{64}\\z");
    return pattern.match(s).hasMatch();
}
inline QByteArray read(const QString &path){
    QFile f(path);
    if(!f.open(QIODevice::ReadOnly)||f.size()<1||f.size()>cardserver::limit)
        throw QStringLiteral("无法读取卡片包，请检查文件和大小。");
    auto bytes=f.readAll();cards::ensure(bytes.size()==f.size());return bytes;
}
inline QHash<QString,QJsonObject> records(const QJsonArray &games){
    QHash<QString,QJsonObject> map;
    for(auto v:games){
        auto id=v.toObject()["id"].toString();
        if(id.isEmpty()||map.contains(id))throw QStringLiteral("作品 ID 缺失或重复，请使用完整包。");
        map.insert(id,v.toObject());
    }
    return map;
}
// Stable digest for reconstructed content, including names and image bytes.
inline QString content(const cards::Index &data){
    QCryptographicHash hash(QCryptographicHash::Sha256);
    auto names=data.keys();names.sort();
    for(auto &name:names){
        auto bytes=data.value(name);
        if(name=="data/games.js")bytes=mobile::payload(Shelf::document(data));
        hash.addData(cards::number(name.size()));hash.addData(name.toUtf8());
        hash.addData(QCryptographicHash::hash(bytes,QCryptographicHash::Sha256));
    }
    return QString::fromLatin1(hash.result().toHex());
}
inline cards::Index difference(const cards::Index &old,const cards::Index &next,const QString &base,const QString &target){
    const auto prev=Shelf::document(old);
    auto meta=Shelf::document(next);
    if(Shelf::identity(prev).isEmpty()||Shelf::identity(prev)!=Shelf::identity(meta))
        throw QStringLiteral("请选择同一游戏库上一版的完整加密包。");
    Shelf::validate(prev,old);Shelf::validate(meta,next);
    const auto prior=records(prev["games"].toArray());
    const auto games=meta.take("games").toArray();
    QJsonArray order,changed,removed;
    QSet<QString> seen;
    for(auto v:games){
        auto id=v.toObject()["id"].toString();
        cards::ensure(!seen.contains(id));seen.insert(id);
        order.append(id);
        if(prior.value(id)!=v.toObject())changed.append(v);
    }
    QJsonArray unset;
    for(const auto &key:prev.keys())if(key!="games"&&!meta.contains(key))unset.append(key);
    for(const auto &key:meta.keys())if(key!="libraryId"&&meta[key]==prev[key])meta.remove(key);
    cards::Index files;
    for(auto it=old.begin();it!=old.end();++it)if(!next.contains(it.key()))removed.append(it.key());
    for(auto it=next.begin();it!=next.end();++it)
        if(it.key()!="data/games.js"&&it.value()!=old.value(it.key()))files.insert(it.key(),it.value());
    files["data/games.js"]=mobile::payload({{"shelfDelta",1},{"base",base},{"target",target},{"result",content(next)},
        {"libraryId",meta["libraryId"]},{"meta",meta},{"unset",unset},{"order",order},{"changed",changed},{"removed",removed}});
    return files;
}
inline QString generate(const QString &previous,const QString &full,const QString &password){
    auto bytes=read(previous);
    if(!bytes.startsWith("MMCARDS1"))throw QStringLiteral("增量导出需要上一版完整加密包。");
    const auto base=sha(bytes);
    cards::Index old;
    try{old=cards::unpack(bytes,password);}catch(...){throw QStringLiteral("无法打开上一版，请确认两版密码相同。");}
    bytes=read(full);
    const auto target=sha(bytes);
    auto next=cards::unpack(bytes,password);
    bytes.clear();
    const auto path=QFileInfo(full).absolutePath()+"/"+base+"-"+target+".mmcards";
    mobile::write(path,difference(old,next,base,target),password);
    return path;
}
inline QString cleanBase(const QString &file){
    QSettings m(file+".ini",QSettings::IniFormat);
    if(m.value("modified").toBool()||cardserver::stamp(file)!=m.value("stamp").toString())return {};
    auto id=m.value("sha256").toString();
    return digest(id)?id:QString();
}
inline void mark(const QString &file,const QString &version,const QString &server={}){
    QSettings meta(file+".ini",QSettings::IniFormat);
    meta.setValue("consented",false);meta.setValue("modified",false);
    if(!server.isEmpty())meta.setValue("server",server);
    if(version.isEmpty()){meta.remove("stamp");meta.remove("sha256");}
    else{meta.setValue("stamp",cardserver::stamp(file));meta.setValue("sha256",version);}
}
struct Changes {
    int count=0;
    Review *review;
    int sectionId;
    void add(const QJsonObject &before,const QJsonObject &after,const QString &reason,bool artwork=false){
        ++count;
        if(review)review->sections[sectionId].append(Review::Item{before,after,reason.left(160),artwork});
    }
    QVariantMap section() const{
        return {{"count",count},{"items",review?review->page(sectionId,0):QVariantList{}}};
    }
};
inline QVariantMap describe(const QString &file,const QJsonObject &prev,const QJsonObject &next,
                            const QSet<QString> &media,bool incremental){
    const auto profile=prev["profile"].toObject(),incoming=next["profile"].toObject();
    auto name=QJsonDocument::fromJson(Shelf::readIndex(file+".labels")).object()["title"].toString();
    if(name.isEmpty())name=profile["title"].toString("本地游戏库");
    bool consented=QSettings(file+".ini",QSettings::IniFormat).value("consented").toBool();
    if(incoming["adultOnly"].toBool()||!incoming["notice"].toString().isEmpty()||!incoming["disclaimer"].toString().isEmpty()){
        for(auto k:{"title","about","notice","disclaimer","adultOnly"})if(profile[k]!=incoming[k])consented=false;
    }
    auto review=consented?std::make_shared<Review>():ReviewPtr{};
    Changes added{0,review.get(),0},edited{0,review.get(),1},removed{0,review.get(),2};
    const auto before=prev["games"].toArray(),after=next["games"].toArray();
    auto left=records(before);
    bool reordered=false;
    for(int i=0;i<after.size();++i){
        const auto g=after.at(i).toObject();
        const auto id=g["id"].toString();
        const auto old=left.take(id);
        if(old.isEmpty()){added.add({},g,"新增作品");continue;}
        if(i>=before.size()||before.at(i).toObject()["id"]!=g["id"])reordered=true;
        auto cover=g["cover"].toObject();
        bool artwork=old["cover"]!=g["cover"]||media.contains(cover["thumb"].toString())||media.contains(cover["full"].toString());
        if(old==g&&!artwork)continue;
        QStringList what;
        if(old["name"]!=g["name"])what<<"原名 "+old["name"].toString().left(70);
        if(old["legacyId"]!=g["legacyId"])what<<"编号变更";
        if(artwork)what<<"封面";
        if(old["download"]!=g["download"])what<<"下载入口";
        if(old["summary"]!=g["summary"])what<<"简介";
        if(old["note"]!=g["note"]||old["rating"]!=g["rating"])what<<"评价";
        if(old["platforms"]!=g["platforms"])what<<"平台";
        for(auto k:{"genres","themes","styles","features","extraTags","source"})
            if(old[k]!=g[k]){what<<"分类";break;}
        edited.add(old,g,what.isEmpty()?QStringLiteral("作品资料"):what.join(" · "),artwork);
    }
    for(auto v:before)if(left.contains(v.toObject()["id"].toString()))removed.add(v.toObject(),{},"将从本库移除");
    QStringList fields;
    if(profile!=incoming)fields<<"库资料";
    if(prev["drives"]!=next["drives"])fields<<"网盘";
    if(prev["sources"]!=next["sources"])fields<<"分类";
    if(prev["onlineCovers"]!=next["onlineCovers"])fields<<"在线封面";
    if(reordered&&!added.count&&!removed.count)fields<<"顺序";
    if(review)review->library(prev,next,media,reordered&&!added.count&&!removed.count);
    if(!added.count&&!edited.count&&!removed.count&&fields.isEmpty())fields<<"版本信息";
    return {{"ready",true},{"incremental",incremental},{"title",name.left(50)},{"consented",consented},
        {"before",before.size()},{"after",after.size()},{"fields",fields.join("、")},
        {"_review",QVariant::fromValue(review)},{"metadata",review&&!review->metadata.isEmpty()},
        {"sections",QVariantList{added.section(),edited.section(),removed.section()}}};
}
inline QString merge(const QString &file,cards::Index &patch,const QJsonObject &p,QVariantMap *preview=nullptr){
    const auto base=cleanBase(file);
    if(base.isEmpty()||p["base"].toString()!=base)
        throw QStringLiteral("本机版本不匹配或有本地修改，未覆盖。请核对上一版或另存后导入完整包。");
    const auto target=p["target"].toString();
    cards::ensure(p["shelfDelta"].toInt()==1&&digest(target)&&p["order"].isArray()&&p["removed"].isArray()
                  &&p["changed"].isArray()&&p["order"].toArray().size()<=50000&&p["changed"].toArray().size()<=50000);
    auto data=Shelf::readLocal(file);
    const auto prev=Shelf::document(data);
    auto next=prev;
    for(auto key:p["unset"].toArray())next.remove(key.toString());
    const auto edits=p["meta"].toObject();
    for(auto it=edits.begin();it!=edits.end();++it)next[it.key()]=it.value();
    const auto id=Shelf::identity(p);
    cards::ensure(!id.isEmpty()&&id==Shelf::identity(prev)&&id==Shelf::identity(next));
    auto snapshot=records(prev["games"].toArray());
    auto changes=records(p["changed"].toArray());
    QJsonArray games;
    for(auto v:p["order"].toArray()){
        const auto key=v.toString();
        if(changes.contains(key)){games.append(changes.take(key));snapshot.remove(key);}
        else{cards::ensure(snapshot.contains(key));games.append(snapshot.take(key));}
    }
    cards::ensure(changes.isEmpty());
    next["games"]=games;
    for(auto v:p["removed"].toArray())cards::ensure(v.toString()!="data/games.js"&&data.remove(v.toString())==1);
    QSet<QString> media;
    for(auto it=patch.cbegin();it!=patch.cend();++it)if(it.key()!="data/games.js"){
        if(preview&&data.value(it.key())!=it.value())media.insert(it.key());
        data.insert(it.key(),it.value());
    }
    data["data/games.js"]=mobile::payload(next);
    Shelf::validate(next,data);
    if(content(data)!=p["result"].toString())throw QStringLiteral("增量内容校验未通过，原库未改动。");
    if(preview)*preview=describe(file,prev,next,media,true);
    patch.swap(data);return target;
}
// Re-check the displayed endpoint and local version both before and after
// I/O. No credentials are stored or shared across these requests.
using Fetch=std::function<QByteArray(QString,QString,QString)>;
// The server can fall back to a full package. Review that replacement too.
inline QVariantMap fullPreview(const QString &path,const cards::Index &entries,const QJsonObject &doc){
    const auto old=Shelf::readLocal(path);
    const auto prev=Shelf::document(old);
    if(Shelf::identity(prev)!=Shelf::identity(doc))throw QStringLiteral("游戏库不匹配，原库未改动。");
    QSet<QString> media;
    for(auto it=entries.cbegin();it!=entries.cend();++it)
        if(it.key()!="data/games.js"&&it.value()!=old.value(it.key()))media.insert(it.key());
    return describe(path,prev,doc,media,false);
}
using ReviewCallback=std::function<bool(QVariantMap)>;
// Worker only. Do not repeat logins, downloads or writes during contention.
inline void waitForShelf(QLockFile &lock){
    QDeadlineTimer deadline(3200);
    int delay=40;
    while(!QThread::currentThread()->isInterruptionRequested()){
        if(lock.tryLock(0))return;
        if(lock.error()!=QLockFile::LockFailedError)
            throw QStringLiteral("无法锁定书架，请检查本地目录的写入权限。");
        if(deadline.hasExpired())throw QStringLiteral("书架仍被占用，本库未更新，请稍后重试。");
        QThread::msleep(delay);
        delay=qMin(160,delay*2);
    }
    throw QStringLiteral("已停止检查。");
}
struct BatchAttempt {
    QString phase;
    bool skipped=false,retried=false;
    std::function<void()> retrying;
};
inline QString refresh(const Shelf &shelf,const QVariantMap &job,const Fetch &fetch,const ReviewCallback &review,
                       BatchAttempt *batch=nullptr){
    auto stage=[&](const QString &label,bool skipped=false){
        if(batch){batch->phase=label;batch->skipped=skipped;}
    };
    stage("检查本地版本");
    const auto path=shelf.path(job.value("slot").toString());
    const auto address=cardserver::baseAddress(job.value("server").toString());
    const auto login=job.value("login").toString(),password=job.value("password").toString();
    if(path.isEmpty()||login.isEmpty()||login.size()>128||password.size()<4||password.size()>128)
        throw QStringLiteral("请填写访问密码和卡片口令。");
    QLockFile lock(shelf.home+".shelf.lock");
    waitForShelf(lock);
    QSettings meta(path+".ini",QSettings::IniFormat);
    const auto expected=cleanBase(path);
    if(expected.isEmpty()){
        stage("本地已修改或缺少版本",true);
        throw QStringLiteral("本库已修改或缺少版本信息，已跳过。");
    }
    const auto library=meta.value("library").toString();
    auto check=[&]{
        meta.sync();
        if(meta.status()!=QSettings::NoError)throw QStringLiteral("无法读取本库的版本信息，请检查本地文件。");
        if(QThread::currentThread()->isInterruptionRequested())throw QStringLiteral("已停止检查。");
        if(!Shelf::uuid(library)||meta.value("library").toString()!=library||meta.value("archived").toBool()
           ||meta.value("server").toString()!=address||cleanBase(path)!=expected)
            throw QStringLiteral("库或地址有变化，请重新打开书架。");
    };
    check();
    lock.unlock();
    QByteArray bytes;
    // Only retry the read-only download. Never repeat a login rejection, review or write.
    for(int attempt=0;;++attempt){
        stage("连接服务器");
        try{bytes=fetch(address,login,expected);break;}
        catch(const cardserver::Temporary &e){
            if(attempt||!batch||!batch->retrying)throw e.message;
            batch->retrying();
            for(int i=0;i<9&&!QThread::currentThread()->isInterruptionRequested();++i)QThread::msleep(100);
            stage("复核本地版本");
            waitForShelf(lock);
            check();
            lock.unlock();
            batch->retried=true;
        }
    }
    stage("校验下载内容");
    if(bytes.isEmpty()){
        waitForShelf(lock);
        check();
        return {};
    }
    cards::ensure(bytes.startsWith("MMCARDS1"));
    auto entries=cards::unpack(bytes,password);
    auto doc=Shelf::document(entries);
    if(Shelf::identity(doc)!=library)throw QStringLiteral("服务器返回了不同游戏库，未覆盖。");
    const bool patch=doc.contains("shelfDelta");
    auto latest=patch?QString():sha(bytes);
    bytes.clear();
    waitForShelf(lock);
    check();
    QVariantMap info;
    if(patch){latest=merge(path,entries,doc,&info);doc=Shelf::document(entries);}
    Shelf::validate(doc,entries);
    if(!patch)info=fullPreview(path,entries,doc);
    const auto version=cardserver::stamp(path);
    lock.unlock();
    if(!review(info)){
        stage("手动跳过",true);
        throw QStringLiteral("已跳过，原库未改动。");
    }
    stage("提交更新");
    waitForShelf(lock);
    check();
    if(version!=cardserver::stamp(path))throw QStringLiteral("预览期间游戏库已变化，请重新检查。");
    mobile::write(path,entries,{},false,[&]{Shelf::backup(path);});
    mark(path,latest,address);
    Shelf::index(path,doc,entries,true);
    return patch?QStringLiteral("已增量更新"):QStringLiteral("已更新完整包");
}
}
