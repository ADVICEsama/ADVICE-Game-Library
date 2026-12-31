#pragma once
#include "Shelf.h"

// Per-device metadata only. Do not persist jobs, server responses or free-form errors.
struct UpdateLog {
    QString file;
    static constexpr int limit=100;
    QJsonArray read() const {
        QFile f(file);
        if(!f.open(QIODevice::ReadOnly)||f.size()>64*1024)return {};
        auto list=QJsonDocument::fromJson(f.readAll()).array();
        return list.size()<=limit?list:QJsonArray{};
    }
    static void add(QJsonArray &list,const QString &slot,const QString &state,const QString &detail,bool retried){
        if(slot!="home"&&!Shelf::uuid(slot))return;
        if(list.size()>=limit)list.removeLast();
        list.prepend(QJsonObject{{"slot",slot},{"state",state},{"detail",detail},{"retried",retried},
            {"time",QDateTime::currentDateTime().toString("yyyy-MM-dd HH:mm:ss")}});
    }
    bool append(QJsonArray records) const {
        if(records.isEmpty())return true;
        QLockFile lock(file+".lock");
        if(!lock.tryLock(500))return false;
        for(const auto &item:read()){
            if(records.size()>=limit)break;
            records.append(item);
        }
        const auto json=QJsonDocument(records).toJson(QJsonDocument::Compact);
        QSaveFile f(file);
        return f.open(QIODevice::WriteOnly)&&f.write(json)==json.size()&&f.commit();
    }
};
