#pragma once
#include "Duplicates.h"
#include "WorkFields.h"
#include "Transfer.h"

struct Match {
    struct Entry {
        Duplicates::Hit hit;
        QString file,stamp,image;
        QJsonObject game,raw;
        QString identity;
        QByteArray fullImage;
        void verify() const{
            QSettings meta(file+".ini",QSettings::IniFormat);
            if(stamp.isEmpty()||meta.value("archived").toBool()||!meta.value("consented").toBool()
               ||meta.value("indexStamp").toString()!=stamp||cardserver::stamp(file)!=stamp)
                throw QStringLiteral("游戏库或授权已变化，请返回重新查重。");
        }
        void load(){
            verify();
            const auto files=Shelf::readLocal(file);
            const auto doc=Shelf::document(files);
            Shelf::validate(doc,files);
            identity=Shelf::identity(doc);
            for(QJsonValue record:doc["games"].toArray()){
                if(record["id"].toString()!=hit.id)continue;
                if(!game.isEmpty())throw QStringLiteral("库内存在重复的作品 ID，无法对比。");
                raw=record.toObject();
                game=workfields::display(raw,doc["sources"].toObject());
                auto artwork=files.value(record["cover"]["thumb"].toString());
                if(artwork.isEmpty())artwork=files.value(record["cover"]["full"].toString());
                if(!artwork.isEmpty())image=Shelf::preview(artwork);
                const auto full=files.value(record["cover"]["full"].toString());
                if(!full.isEmpty())fullImage=QCryptographicHash::hash(full,QCryptographicHash::Sha256);
            }
            if(game.isEmpty())throw QStringLiteral("找不到这部作品，请重新查重。");
            verify();
        }
        QVariantMap summary() const{
            return {{"library",hit.library},{"name",hit.title},{"number",hit.number},{"image",image}};
        }
    };
    static bool hasCover(const QJsonObject &g){
        return !g["cover"]["thumb"].toString().isEmpty()||!g["cover"]["full"].toString().isEmpty();
    }
    // Only accept side selections for fields offered by this comparison.
    struct Selection {
        QSet<QString> keep,take;
    };
    Selection selection(bool useB,const QVariantMap &choices) const{
        Selection s;
        for(const auto &item:view.value("conflicts").toList()){
            const auto field=item.toMap();
            const auto key=field.value("key").toString();
            const auto value=choices.value(key).toString();
            if(value=="a"||value=="b")((value=="b")==useB?s.keep:s.take).insert(key);
        }
        return s;
    }
    static QJsonObject combine(const QJsonObject &keep,const QJsonObject &other,const Selection &s={}){
        auto g=keep;
        for(auto key:{"summary","note","website","remoteCover","rating","recommended"})
            if(keep[key].toVariant().toString().trimmed().isEmpty()&&!other[key].toVariant().toString().trimmed().isEmpty())
                g[key]=other[key];
        if(!hasCover(keep)&&hasCover(other))g["cover"]=other["cover"];
        if(!keep.contains("download")&&other["download"]["custom"].toBool())g["download"]=other["download"];
        for(auto key:{"aliases","genres","styles","features","themes","extraTags","links","previewUrls","platforms"}){
            auto list=keep[key].toArray(),extra=other[key].toArray();
            if(key==QLatin1String("aliases")&&keep["name"]!=other["name"])
                extra.append(s.take.contains("name")?keep["name"]:other["name"]);
            if(key==QLatin1String("platforms")){
                if(list.isEmpty())list.append("pc");
                if(extra.isEmpty())extra.append("pc");
            }
            const auto size=list.size();
            QSet<QJsonValue> seen;
            for(QJsonValue x:list)seen.insert(x);
            for(QJsonValue x:extra)if(!seen.contains(x)){seen.insert(x);list.append(x);}
            if(list.size()!=size)g[key]=list;
        }
        for(const auto &key:s.keep)g.insert(key,keep[key]);
        for(const auto &key:s.take)g.insert(key,other[key]);
        return g;
    }
    Entry a,b;
    QVariantMap view;
    QString error;
    bool differentImage() const{return a.image!=b.image||a.fullImage!=b.fullImage;}
    QVariantList preview(bool useB,const QVariantMap &choices) const{
        const auto &keep=useB?b.game:a.game,&other=useB?a.game:b.game;
        const auto s=selection(useB,choices);
        return workfields::rows(keep,combine(keep,other,s),true,s.take.contains("cover")&&differentImage());
    }
    void compare(const Shelf &store,const Duplicates &list,int index,int other){
        if(index<0||index>=list.results.size())throw QStringLiteral("请重新选择作品。");
        const auto &first=list.results.at(index);
        int start=index;
        while(start>0&&list.results.at(start-1).group==first.group)--start;
        int choices=0;
        for(int i=start;i<list.results.size()&&list.results.at(i).group==first.group;++i){
            const auto &row=list.results.at(i);
            if(row.slot==first.slot)continue;
            if(choices++==other)b.hit=row;
        }
        if(b.hit.slot.isEmpty())throw QStringLiteral("没有可对比的其他库。");
        a.hit=first;
        // Read one archive at a time. Keep only the compared records and thumbnails.
        for(auto *entry:{&a,&b}){
            entry->file=store.path(entry->hit.slot);
            entry->stamp=list.stamps.value(entry->hit.slot);
            entry->load();
        }
        const auto fields=workfields::rows(a.game,b.game,false,differentImage());
        QVariantList conflicts;
        for(const auto &item:fields){
            auto row=item.toMap();
            const auto key=row.value("key").toString();
            if(!row.value("changed").toBool()||row.value("a").toString().isEmpty()||row.value("b").toString().isEmpty())continue;
            if((key=="platforms"||key=="recommended")&&row.value("a")==row.value("b"))continue;
            row.insert("multi",a.game[key].isArray()||b.game[key].isArray());
            conflicts.append(row);
        }
        view={{"a",a.summary()},{"b",b.summary()},{"choices",choices},{"other",other},{"index",index},
              {"intoA",workfields::rows(a.game,combine(a.game,b.game),true)},
              {"intoB",workfields::rows(b.game,combine(b.game,a.game),true)},
              {"fields",fields},{"conflicts",conflicts}};
    }
};
