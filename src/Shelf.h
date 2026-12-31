#pragma once
#include "MobileCards.h"
#include "CardServer.h"

// The original current.mmcards remains the first slot. The other files are
// addressed only by generated UUIDs, never by a title or an imported path.
struct Shelf {
    QString home;
    QString dir() const {return home+".shelf";}
    static bool uuid(const QString &s){static const QRegularExpression pattern("\\A[0-9a-f]{32}\\z");return pattern.match(s).hasMatch();}
    static QString fresh(){return QUuid::createUuid().toString(QUuid::Id128);}
    QString path(const QString &slot) const {
        if(slot=="home")return home;
        return uuid(slot)?dir()+"/"+slot+".mmcards":QString();
    }
    QString slot(const QString &file) const {return file==home?"home":QFileInfo(file).completeBaseName();}
    QString last() const {
        const auto file=path(QSettings(home+".shelf.ini",QSettings::IniFormat).value("active").toString());
        return !file.isEmpty()&&QFileInfo(file).isFile()?file:home;
    }
    void activate(const QString &file) const {
        QSettings(home+".shelf.ini",QSettings::IniFormat).setValue("active",slot(file));
    }
    QStringList files() const {
        QStringList list;
        if(QFileInfo(home).isFile())list<<home;
        for(auto &f:QDir(dir()).entryInfoList({"*.mmcards"},QDir::Files|QDir::NoSymLinks))
            if(uuid(f.completeBaseName()))list<<f.absoluteFilePath();
        return list;
    }
    static QString identity(const QJsonObject &doc){
        const QUuid id(doc.value("libraryId").toString());
        return id.isNull()?QString():id.toString(QUuid::Id128);
    }
    QString target(const QJsonObject &doc) const {
        const auto id=identity(doc);
        if(!id.isEmpty()){
            if(QFileInfo(home).isFile()&&QSettings(home+".ini",QSettings::IniFormat).value("library").toString()==id)return home;
            if(QFileInfo(path(id)).isFile())return path(id);
        }
        // Unidentified legacy packages must not replace another library.
        if(!QFileInfo(home).exists())return home;
        return path(id.isEmpty()?fresh():id);
    }
    // A file opened from the OS can arrive before automatic migration runs.
    // Identify the old slot once, without changing its contents.
    void identifyHome() const {
        if(!QFileInfo(home).isFile())return;
        QSettings meta(home+".ini",QSettings::IniFormat);
        if(meta.contains("library"))return;
        auto bytes=readIndex(home).trimmed();
        if(bytes.isEmpty())return;
        if(bytes.endsWith(';'))bytes.chop(1);
        const auto doc=QJsonDocument::fromJson(bytes.mid(bytes.indexOf('=')+1)).object();
        if(doc["games"].isArray())meta.setValue("library",identity(doc));
    }
    static void backup(const QString &file){
        if(!QFileInfo(file).exists())return;
        QFile src(file);QSaveFile out(file+".previous");
        const auto fail=QStringLiteral("无法备份更新前的游戏库，原库未改动。请检查剩余空间。");
        if(!src.open(QIODevice::ReadOnly)||!out.open(QIODevice::WriteOnly))throw fail;
        while(!src.atEnd()){
            auto piece=src.read(512*1024);
            if(piece.isEmpty()||out.write(piece)!=piece.size())throw fail;
        }
        if(src.error()!=QFile::NoError||!out.commit())throw fail;
    }
    // Use the same device-protected codec as the offline copy. Reading the
    // shelf does not unpack covers, descriptions or any of the main archives.
    static cards::Index readLocal(const QString &file){
        QFile f(file);
        if(!f.open(QIODevice::ReadOnly)||f.size()<13||f.size()>cards::limit+1024*1024)return {};
        auto bytes=f.readAll();
        if(!bytes.startsWith("MMLOCAL1"))return {};
        auto n=qFromBigEndian<quint32>(bytes.constData()+8);
        if(!n||n>16384||bytes.size()<=12+n)return {};
        auto key=cards::protect(bytes.mid(12,n),false);
        const auto wipe=qScopeGuard([&]{key.fill(0);});
        if(key.size()!=32)return {};
        try{return cards::unpack(bytes.mid(12+n),{},&key);}
        catch(...){return {};}
    }
    static QByteArray readIndex(const QString &file){return readLocal(file).value("data/games.js");}
    static QJsonObject document(const cards::Index &entries){
        auto js=entries.value("data/games.js").trimmed();
        if(js.endsWith(';'))js.chop(1);
        return QJsonDocument::fromJson(js.mid(js.indexOf('=')+1)).object();
    }
    static void validate(const QJsonObject &doc,const cards::Index &entries){
        const auto games=doc["games"].toArray();
        cards::ensure(doc["games"].isArray()&&games.size()<=50000);
        for(auto game:games){
            const auto obj=game.toObject();
            cards::ensure(!obj["id"].toString().isEmpty()&&!obj["name"].toString().isEmpty());
            for(auto field:{"thumb","full"}){
                const auto ref=obj["cover"].toObject()[field].toString();
                cards::ensure(ref.isEmpty()||entries.contains(ref));
            }
        }
    }
    static void writeIndex(const QString &file,const QJsonDocument &json){
        mobile::write(file,{{"data/games.js",json.toJson(QJsonDocument::Compact)}},{});
    }
    static QString preview(const QByteArray &bytes){
        if(bytes.isEmpty())return {};
        QBuffer stream;stream.setData(bytes);stream.open(QIODevice::ReadOnly);
        QImageReader r(&stream);
        return preview(r);
    }
    static QString preview(QImageReader &r){
        r.setAutoTransform(true);
        const auto size=r.size();
        if(size.isEmpty()||qint64(size.width())*size.height()>16000000)return {};
        const auto fitted=size.scaled(288,166,Qt::KeepAspectRatio);
        if(fitted.width()<size.width())r.setScaledSize(fitted);
        const auto image=r.read();
        if(image.isNull())return {};
        QBuffer output;output.open(QIODevice::WriteOnly);
        const bool alpha=image.hasAlphaChannel();
        if(!image.save(&output,alpha?"PNG":"JPG",alpha?-1:84))return {};
        return (alpha?"data:image/png;base64,":"data:image/jpeg;base64,")+QString::fromLatin1(output.data().toBase64());
    }
    static QString thumbnail(const QJsonObject &doc,const cards::Index &files){
        auto logo=preview(QByteArray::fromBase64(doc["profile"].toObject()["logo"].toString().left(700000).toLatin1()));
        if(!logo.isEmpty())return logo;
        int attempts=0;
        for(auto record:doc["games"].toArray()){
            auto cover=record.toObject()["cover"].toObject();
            auto ref=cover["thumb"].toString();
            if(!files.contains(ref))ref=cover["full"].toString();
            if(!ref.startsWith("media/")||!files.contains(ref))continue;
            auto image=preview(files.value(ref));
            if(!image.isEmpty())return image;
            if(++attempts>=3)break;
        }
        return {};
    }
    static bool indexed(const QString &file,const QString &stamp){
        QSettings meta(file+".ini",QSettings::IniFormat);
        return meta.contains("library")&&meta.value("artVersion").toInt()==2&&meta.value("indexStamp").toString()==stamp
            &&QFileInfo(file+".mini").isFile()&&QFileInfo(file+".find").isFile();
    }
    static void index(const QString &file,const QJsonObject &doc,const cards::Index &files,bool updated){
        const auto stamp=cardserver::stamp(file);
        if(!updated&&indexed(file,stamp))return;
        QSettings meta(file+".ini",QSettings::IniFormat);
        meta.setValue("library",identity(doc));
        meta.remove("indexStamp");
        auto p=doc["profile"].toObject();
        const auto games=doc["games"].toArray();
        auto title=p["title"].toString(doc["title"].toString()).simplified().left(32);
        if(title.isEmpty())title="我的游戏库";
        QJsonObject summary{{"title",title},{"about",p["about"].toString().simplified().left(500)},
            {"count",games.size()},{"image",thumbnail(doc,files)}};
        QJsonArray rows;
        for(auto v:games){
            const auto g=v.toObject();
            QStringList words;
            for(const auto key:{"aliases","genres","styles","themes","features","extraTags"})
                for(auto w:g[key].toArray())words<<w.toString();
            rows.append(QJsonArray{g["id"].toString(),g["legacyId"].toVariant().toString(),g["name"].toString(),words.join(' ')});
        }
        try{
            writeIndex(file+".mini",QJsonDocument(summary));
            writeIndex(file+".find",QJsonDocument(rows));
            meta.setValue("artVersion",2);meta.setValue("indexStamp",stamp);
        }catch(...){ /* Derived data is optional. Rebuild on the next open. */ }
    }
    static bool matches(const QStringList &terms,const QJsonArray &row){
        const auto number=row.at(1).toString();
        for(const auto &t:terms){
            if(t.startsWith('#')){if(number!=t.mid(1))return false;continue;}
            if(!row.at(2).toString().contains(t,Qt::CaseInsensitive)&&!number.contains(t)
                &&!row.at(3).toString().contains(t,Qt::CaseInsensitive)&&!row.at(0).toString().contains(t,Qt::CaseInsensitive))return false;
        }
        return true;
    }
    QVariantList browse(QString query,bool archived,const QString &current) const {
        QVariantList results;
        auto terms=query.simplified().split(' ',Qt::SkipEmptyParts);
        for(const auto &file:files()){
            if(QThread::currentThread()->isInterruptionRequested())return {};
            QSettings meta(file+".ini",QSettings::IniFormat);
            if(meta.value("archived").toBool()!=archived)continue;
            const bool ready=meta.value("indexStamp").toString()==cardserver::stamp(file);
            auto item=ready?QJsonDocument::fromJson(readIndex(file+".mini")).object().toVariantMap():QVariantMap{};
            const bool allowed=ready&&meta.value("consented").toBool();
            if(!allowed){item.remove("image");item.remove("about");}
            if(item.isEmpty()){item["title"]="本地游戏库";item["about"]="打开后重建索引";item["count"]=-1;}
            const auto labels=QJsonDocument::fromJson(readIndex(file+".labels")).object();
            item["labels"]=labels.toVariantMap();
            if(allowed&&labels.contains("image")){
                item["automatic"]=item.value("image");
                item["image"]=labels["image"].toString();
            }
            for(auto k:{"title","keeper","about"})if(!labels[k].toString().isEmpty())item[k]=labels[k].toString();
            item["allowed"]=allowed;item["slot"]=slot(file);item["active"]=file==current;
            item["server"]=meta.value("server").toString();
            item["clean"]=ready&&!meta.value("modified").toBool()&&meta.value("sha256").toString().size()==64
                          &&meta.value("stamp").toString()==meta.value("indexStamp").toString();
            item["pin"]=meta.value("pinned").toBool();
            item["backup"]=QFileInfo(file+".previous").isFile();
            const auto date=QFileInfo(file).lastModified();
            item["date"]=date.toString("yyyy.MM.dd");item["time"]=date.toMSecsSinceEpoch();
            if(terms.isEmpty()||item["title"].toString().contains(query,Qt::CaseInsensitive)){
                results<<item;
                if(terms.isEmpty())continue;
            }
            if(!ready||!allowed)continue;
            const auto rows=QJsonDocument::fromJson(readIndex(file+".find")).array();
            int count=0;
            for(auto v:rows){
                if(QThread::currentThread()->isInterruptionRequested())return {};
                auto row=v.toArray();
                if(!matches(terms,row))continue;
                auto hit=item;hit.remove("image");hit.remove("labels");hit.remove("automatic");hit["gameId"]=row.at(0).toString();hit["number"]=row.at(1).toString();hit["game"]=row.at(2).toString();
                results<<hit;
                if(++count>=30)break;
            }
        }
        std::stable_sort(results.begin(),results.end(),[](const QVariant &a,const QVariant &b){
            auto x=a.toMap(),y=b.toMap();
            if(x["pin"]!=y["pin"])return x["pin"].toBool();
            return x["time"].toLongLong()>y["time"].toLongLong();
        });
        return results;
    }
};
