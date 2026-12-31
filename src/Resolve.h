#pragma once
#include "Match.h"

// Reopen each archive under the same lock as transfer and update. The values
// sent to QML are for display only and cannot become the saved records.
struct Resolution {
    using Entry=Match::Entry;
    QJsonObject active;
    cards::Index activeFiles;
    QString error,stamp;
    bool merged=false,removed=false;
    struct Library {
        cards::Index files;
        QJsonObject doc;
        QJsonArray games;
        int index=-1;
        explicit Library(const Entry &e){
            e.verify();
            files=Shelf::readLocal(e.file);
            doc=Shelf::document(files);Shelf::validate(doc,files);
            games=doc["games"].toArray();
            for(int i=0;i<games.size();++i)if(games.at(i)["id"].toString()==e.hit.id){
                if(index!=-1)throw QStringLiteral("作品 ID 重复，请先检查游戏库。");
                index=i;
            }
            if(index<0||games.at(index).toObject()!=e.raw||Shelf::identity(doc)!=e.identity)
                throw QStringLiteral("作品已变化，请重新查重。");
        }
    };
    void run(const Shelf &shelf,const Entry &keep,const Entry &other,bool merge,bool remove,const QString &current,const Match::Selection &s={}){
        QLockFile lock(shelf.home+".shelf.lock");
        if(!lock.tryLock(1000))throw QStringLiteral("游戏库正在写入，请稍后重试。");
        if(keep.file==other.file||(!keep.identity.isEmpty()&&keep.identity==other.identity))
            throw QStringLiteral("请选两个独立的库。");
        auto save=[&](Library &lib,const Entry &entry){
            entry.verify();
            lib.doc["games"]=lib.games;
            Transfer::save(entry.file,lib.doc,lib.files);
            if(entry.file==current){
                active=lib.doc;activeFiles=lib.files;activeFiles.remove("data/games.js");
                stamp=cardserver::stamp(current);
            }
        };
        Library dest(keep);
        Library src(other);
        keep.verify();other.verify();
        if(merge){
            auto result=Match::combine(keep.raw,other.raw,s);
            if(s.take.contains("source")){
                auto groups=dest.doc["sources"].toObject();
                const auto label=other.game["source"].toString().trimmed();
                QString key;
                for(auto it=groups.constBegin();it!=groups.constEnd();++it)
                    if(Transfer::category(groups,it.key())==label){key=it.key();break;}
                if(key.isEmpty()){
                    key="S-"+Shelf::fresh();
                    groups.insert(key,QJsonObject{{"label",label}});
                    dest.doc["sources"]=groups;
                }
                result["source"]=key;
            }
            if(s.take.contains("source")||s.take.contains("legacyId")){
                const auto groups=dest.doc["sources"].toObject();
                const auto label=Transfer::category(groups,result["source"].toString());
                for(int i=0;i<dest.games.size();++i){
                    const auto g=dest.games.at(i).toObject();
                    if(i!=dest.index&&Transfer::number(g)==Transfer::number(result)&&Transfer::category(groups,g["source"].toString())==label)
                        throw QStringLiteral("目标库已有相同来源和编号的作品，请更换编号或来源后重试。");
                }
            }
            if((!Match::hasCover(keep.raw)||s.take.contains("cover"))&&Match::hasCover(other.raw)){
                auto cover=result["cover"].toObject();
                QHash<QString,QString> refs;
                for(auto k:{"thumb","full"}){
                    const auto old=cover[k].toString();
                    if(old.isEmpty())continue;
                    if(!old.startsWith("media/")||!src.files.contains(old))throw QStringLiteral("封面文件无效，已取消合并。");
                    if(!refs.contains(old)){
                        auto ref=old;
                        if(dest.files.contains(ref)&&dest.files.value(ref)!=src.files.value(old))
                            ref="media/"+QString(k)+"/"+Shelf::fresh()+"."+QFileInfo(old).suffix();
                        dest.files.insert(ref,src.files.value(old));refs.insert(old,ref);
                    }
                    cover[k]=refs.value(old);
                }
                result["cover"]=cover;
            }
            if(result==keep.raw)throw QStringLiteral("没有可补充的字段，两个库均未改动。");
            dest.games.replace(dest.index,result);
            save(dest,keep);merged=true;
            if(!remove)return;
            if(Shelf::readLocal(keep.file)!=dest.files)throw QStringLiteral("合并结果回读失败。");
        }else keep.verify();
        dest.files.clear();
        src.games.removeAt(src.index);
        QSet<QString> discard;
        for(auto k:{"thumb","full"}){
            auto ref=other.raw["cover"][k].toString();
            if(ref.startsWith("media/"))discard.insert(ref);
        }
        if(!discard.isEmpty())for(QJsonValue game:std::as_const(src.games))
            for(auto k:{"thumb","full"})discard.remove(game["cover"][k].toString());
        for(auto &ref:discard)src.files.remove(ref);
        save(src,other);removed=true;
    }
};
