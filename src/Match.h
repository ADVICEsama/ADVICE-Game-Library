#pragma once
#include "Duplicates.h"
#include "WorkFields.h"

struct Match {
    struct Entry {
        Duplicates::Hit hit;
        QString file,stamp,image;
        QJsonObject game;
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
            for(QJsonValue record:doc["games"].toArray()){
                if(record["id"].toString()!=hit.id)continue;
                if(!game.isEmpty())throw QStringLiteral("库内存在重复的作品 ID，无法对比。");
                game=workfields::display(record.toObject(),doc["sources"].toObject());
                auto artwork=files.value(record["cover"]["thumb"].toString());
                if(artwork.isEmpty())artwork=files.value(record["cover"]["full"].toString());
                if(!artwork.isEmpty())image=Shelf::preview(artwork);
            }
            if(game.isEmpty())throw QStringLiteral("找不到这部作品，请重新查重。");
            verify();
        }
        QVariantMap summary() const{
            return {{"library",hit.library},{"name",hit.title},{"number",hit.number},{"image",image}};
        }
    };
    Entry a,b;
    QVariantMap view;
    QString error;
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
        view={{"a",a.summary()},{"b",b.summary()},{"choices",choices},{"other",other},{"index",index},
              {"fields",workfields::rows(a.game,b.game,false,a.image!=b.image)}};
    }
};
