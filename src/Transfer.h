#pragma once
#include "Shelf.h"

// Work only on local shelf copies. A movement commits the destination first.
// If the second write fails, both libraries retain the transferred works.
struct Transfer {
    QJsonObject source;
    cards::Index files;
    QString error;
    bool copied=false,moved=false;
    int count=0,skipped=0;
    QStringList conflicts;
    static QString number(const QJsonObject &g){return g["legacyId"].toVariant().toString().trimmed();}
    static QString category(const QJsonObject &sources,const QString &key){
        return sources[key].toObject()["label"].toString(key).trimmed();
    }
    static void save(const QString &path,const QJsonObject &doc,cards::Index &data){
        data["data/games.js"]=mobile::payload(doc);
        Shelf::validate(doc,data);
        mobile::write(path,data,{},false,[&]{Shelf::backup(path);});
        QSettings meta(path+".ini",QSettings::IniFormat);
        meta.setValue("modified",true);meta.remove("stamp");
        Shelf::index(path,doc,data,true);
    }
    void run(const Shelf &shelf,const QString &from,const QString &to,const QString &expected,
             const QStringList &ids,bool move){
        QLockFile lock(shelf.home+".shelf.lock");
        if(!lock.tryLock(1000))throw QStringLiteral("另一个窗口正在写入，请稍后重试。");
        if(from==to||to.isEmpty()||!QFileInfo(to).isFile()||expected!=cardserver::stamp(from))
            throw QStringLiteral("书架已变化，请重新打开原库再操作。");
        QSettings meta(to+".ini",QSettings::IniFormat);
        if(!meta.value("consented").toBool()||meta.value("archived").toBool())
            throw QStringLiteral("请先打开目标库并确认声明。");
        auto data=Shelf::readLocal(to);
        auto dest=Shelf::document(data);
        Shelf::validate(dest,data);
        if(Shelf::identity(dest)==Shelf::identity(source))throw QStringLiteral("请选另一个独立的库。");
        const auto sources=source["sources"].toObject();
        auto groups=dest["sources"].toObject();
        QHash<QString,QString> byLabel,media;
        for(auto it=groups.begin();it!=groups.end();++it)byLabel[category(groups,it.key())]=it.key();
        QSet<QString> used,requested(ids.cbegin(),ids.cend()),seen,removed,retained;
        QSet<QPair<QString,QString>> numbers;
        auto games=dest["games"].toArray();
        for(auto v:games){
            auto g=v.toObject();
            used.insert(g["id"].toString());
            numbers.insert({category(groups,g["source"].toString()),number(g)});
        }
        QJsonArray remaining;
        auto keep=[&](const QJsonObject &g){
            remaining.append(g);
            for(auto field:{"thumb","full"})retained.insert(g["cover"][field].toString());
        };
        for(auto v:source["games"].toArray()){
            auto g=v.toObject();
            const auto id=g["id"].toString();
            if(!requested.contains(id)){if(move)keep(g);continue;}
            if(seen.contains(id))throw QStringLiteral("原库的作品 ID 重复，已取消。");
            seen.insert(id);
            const auto src=g["source"].toString(),label=category(sources,src),num=number(g);
            if(numbers.contains({label,num})){
                if(conflicts.size()<5)conflicts<<"#"+num;
                ++skipped;if(move)keep(g);continue;
            }
            if(games.size()>=50000)throw QStringLiteral("目标库将超过 50000 部上限，未写入。");
            numbers.insert({label,num});
            if(!byLabel.contains(label)){
                QString key=src;
                if(key.isEmpty()||groups.contains(key))key="S-"+Shelf::fresh();
                byLabel.insert(label,key);groups.insert(key,QJsonObject{{"label",label}});
            }
            g["source"]=byLabel.value(label);
            // New internal identities never inherit a removed game's local history.
            QString newId;
            do{newId="M-"+Shelf::fresh();}while(used.contains(newId));
            used.insert(newId);g["id"]=newId;g["order"]=games.size();
            auto cover=g["cover"].toObject();
            for(auto field:{"thumb","full"}){
                const auto old=cover[field].toString();
                if(old.isEmpty())continue;
                if(!old.startsWith("media/")||!files.contains(old))throw QStringLiteral("选中的作品缺少封面文件，原库未改动。");
                if(!media.contains(old)){
                    auto path=old;
                    if(data.contains(old)&&data[old]!=files[old])
                        path=old.left(old.lastIndexOf('/')+1)+Shelf::fresh()+"."+QFileInfo(old).suffix();
                    if(data.contains(path)&&data[path]!=files[old])throw QStringLiteral("封面名称冲突，请重试。");
                    data.insert(path,files.value(old));media.insert(old,path);
                }
                cover[field]=media.value(old);removed.insert(old);
            }
            if(!cover.isEmpty())g["cover"]=cover;
            games.append(g);++count;
        }
        if(seen!=requested)throw QStringLiteral("部分作品已不存在，请重新选择。");
        if(!count)return;
        dest["sources"]=groups;dest["games"]=games;
        save(to,dest,data);copied=true;
        if(!move)return;
        // Read back the entire authenticated result before removing anything.
        if(Shelf::readLocal(to)!=data)throw QStringLiteral("目标库回读未通过，原库未删除任何作品。");
        data.clear();
        source["games"]=remaining;
        for(auto &ref:removed)if(!retained.contains(ref))files.remove(ref);
        save(from,source,files);
        files.remove("data/games.js");moved=true;
    }
};
