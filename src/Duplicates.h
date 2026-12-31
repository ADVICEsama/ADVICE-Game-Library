#pragma once
#include "Shelf.h"

// Never match the internal game ID. It is scoped to a single library.
// Keep the index work off the UI thread and only materialise one page for QML.
struct Duplicates {
    struct Hit { QString slot,library,id,title,number; int group=0; };
    QVector<Hit> results;
    QHash<QString,QString> stamps;
    int groups=0,scanned=0,skipped=0;
    static constexpr int pageSize=60;
    static QString key(QString text){
        return text.normalized(QString::NormalizationForm_KC).simplified().toCaseFolded();
    }
    void check(const Shelf &store,bool byNumber){
        QMap<QString,QList<Hit>> buckets;
        auto *thread=QThread::currentThread();
        for(const auto &file:store.files()){
            if(thread->isInterruptionRequested())return;
            QSettings meta(file+".ini",QSettings::IniFormat);
            if(meta.value("archived").toBool())continue;
            const auto stamp=meta.value("indexStamp").toString();
            if(stamp.isEmpty()||!meta.value("consented").toBool()||stamp!=cardserver::stamp(file)){++skipped;continue;}
            const auto index=QJsonDocument::fromJson(Shelf::readIndex(file+".find"));
            if(!index.isArray()||stamp!=cardserver::stamp(file)){++skipped;continue;}
            auto library=QJsonDocument::fromJson(Shelf::readIndex(file+".labels")).object()["title"].toString();
            if(library.isEmpty())library=QJsonDocument::fromJson(Shelf::readIndex(file+".mini")).object()["title"].toString("本地游戏库");
            ++scanned;
            const auto slot=store.slot(file);
            stamps.insert(slot,stamp);
            const auto rows=index.array();
            for(const auto &v:rows){
                if(thread->isInterruptionRequested())return;
                const auto row=v.toArray();
                const auto value=key(row.at(byNumber?1:2).toString());
                if(value.isEmpty()||row.at(0).toString().isEmpty())continue;
                buckets[value].append(Hit{slot,library,row.at(0).toString(),row.at(2).toString(),row.at(1).toString()});
            }
        }
        for(const auto &group:std::as_const(buckets)){
            if(thread->isInterruptionRequested())return;
            // Each slot was traversed once, its entries are contiguous.
            if(group.first().slot==group.last().slot)continue;
            ++groups;
            for(auto hit:group){hit.group=groups;results.append(std::move(hit));}
        }
    }
    QVariantMap page(int index,QVariantList &rows) const{
        const int count=int(results.size()),pages=qMax(1,(count+pageSize-1)/pageSize);
        index=qBound(0,index,pages-1);
        rows.clear();
        for(int i=index*pageSize;i<qMin(count,(index+1)*pageSize);++i){
            const auto &h=results.at(i);
            rows.append(QVariantMap{{"slot",h.slot},{"title",h.library},{"gameId",h.id},{"game",h.title},{"number",h.number},{"group",h.group},{"matchIndex",i}});
        }
        return {{"total",count},{"scanned",scanned},{"skipped",skipped},{"groups",groups},{"pages",pages},{"page",index}};
    }
};
