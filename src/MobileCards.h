#pragma once
#include "CardPack.h"
#include "Drives.h"
#include <QImageReader>
#include <functional>

namespace mobile {
inline QJsonObject emptyLibrary(){
    return {{"libraryId",QUuid::createUuid().toString(QUuid::WithoutBraces)},
        {"profile",QJsonObject{{"title","我的游戏库"}}},
        {"sources",QJsonObject{{"S1",QJsonObject{{"label","非Galgame游戏"}}},
                               {"S2",QJsonObject{{"label","Galgame游戏"}}},
                               {"S3",QJsonObject{{"label","离线游戏"}}}}},
        {"games",QJsonArray{}}};
}
inline QByteArray payload(const QJsonObject &doc){
    return "window.GAME_DATA = "+QJsonDocument(doc).toJson(QJsonDocument::Compact)+";";
}
// Stream one authenticated MMCARDS1 chunk at a time, including for large image libraries.
inline void write(const QString &path,const cards::Index &entries,const QString &password,bool publishPublic=false,
                  const std::function<void()> &beforeReplace={}){
    const bool local=password.isEmpty();
    qint64 total=0;
    for(auto i=entries.cbegin();i!=entries.cend();++i){
        cards::ensure(cards::valid(i.key())&&!i.value().isEmpty()&&i.key().size()<=250);
        total+=8+i.key().size()+i.value().size();
    }
    if(total>cards::limit||entries.size()>30000)throw QStringLiteral("卡片包过大，请减少图片后重试。");
    QSaveFile out(path);
    if(!QDir().mkpath(QFileInfo(path).absolutePath())||!out.open(QIODevice::WriteOnly))
        throw QStringLiteral("无法打开本地文件，请检查剩余空间。");
    auto put=[&](const QByteArray &data){
        if(out.write(data)!=data.size())throw QStringLiteral("写入失败，请检查剩余空间。");
    };
    if(publishPublic){
        QByteArray data;
        data.reserve(total);
        for(auto i=entries.cbegin();i!=entries.cend();++i){
            const auto name=i.key().toUtf8();
            data+=cards::number(name.size())+cards::number(i.value().size())+name;
            data+=i.value();
        }
        put(cards::publicFile(data));
        if(!out.commit())throw QStringLiteral("保存公开包失败。");
        return;
    }
    auto random=[](int size){
        QByteArray data(size,Qt::Uninitialized);
        for(int i=0;i<size;i+=4)qToBigEndian(QRandomGenerator::system()->generate(),data.data()+i);
        return data;
    };
    const auto salt=random(16);
    cards::Cipher cipher;
    if(local){
        auto key=random(32);
        auto wipe=qScopeGuard([&]{key.fill(0);});
        cipher.init({},salt,&key);
        auto wrapped=cards::protect(key,true);
        if(wrapped.isEmpty())throw QStringLiteral("系统无法保存本机密钥，未覆盖原资料。");
        put("MMLOCAL1"+cards::number(wrapped.size())+wrapped);
    }else{
        cards::ensure(password.size()>=4&&password.size()<=128);
        cipher.init(password.normalized(QString::NormalizationForm_C).toUtf8().toHex(),salt,nullptr);
    }
    const QByteArray header="MMCARDS1"+salt+cards::number(total);
    put(header);
    QByteArray buf;
    int index=0;
    auto flush=[&]{
        auto n=cards::number(index++);
        auto block=cipher.run(true,buf,header+n,QByteArray(8,0)+n);
        cards::ensure(block.size()==buf.size()+16);
        put(block);buf.resize(0);
    };
    auto append=[&](QByteArrayView bytes){
        while(!bytes.isEmpty()){
            auto n=qMin<qsizetype>(cards::chunk-buf.size(),bytes.size());
            buf.append(bytes.data(),n);bytes=bytes.sliced(n);
            if(buf.size()==cards::chunk)flush();
        }
    };
    for(auto i=entries.cbegin();i!=entries.cend();++i){
        auto name=i.key().toUtf8();
        append(cards::number(name.size())+cards::number(i.value().size())+name);
        append(i.value());
    }
    if(!buf.isEmpty())flush();
    if(beforeReplace){
        if(!out.flush())throw QStringLiteral("未能写入新版本，原库未改动。");
        beforeReplace();
    }
    if(!out.commit())throw QStringLiteral("保存失败，请检查剩余空间。");
}
inline void cover(QJsonObject &game,cards::Index &entries,const QString &uri){
    QString path=uri;
#ifdef Q_OS_ANDROID
    QTemporaryFile temp;
    if(!temp.open())throw QStringLiteral("无法缓存图片");
    path=temp.fileName();temp.close();
    if(!uri.startsWith("content://")||!QJniObject::callStaticMethod<jboolean>(
        "cn/maomao/library/viewer/ViewerActivity","copyPack","(Ljava/lang/String;Ljava/lang/String;)Z",
        QJniObject::fromString(uri).object<jstring>(),QJniObject::fromString(path).object<jstring>()))
        throw QStringLiteral("无法读取这张图片，请重新选择。");
#endif
    QImageReader reader(path);reader.setAutoTransform(true);
    const QSize s=reader.size();
    if(s.isEmpty()||qint64(s.width())*s.height()>32000000)throw QStringLiteral("请选择 3200 万像素以内的普通图片。");
    if(qMax(s.width(),s.height())>1280)reader.setScaledSize(s.scaled(1280,1280,Qt::KeepAspectRatio));
    auto image=reader.read();
    if(image.isNull())throw QStringLiteral("封面解码失败，请选择 JPG 或 PNG 图片。");
    QJsonObject info{{"width",image.width()},{"height",image.height()},{"status","ok"}};
    for(QString field:{"full","thumb"}){
        const auto name="media/"+field+"/"+QUuid::createUuid().toString(QUuid::Id128)+".jpg";
        if(field=="thumb"&&qMax(image.width(),image.height())>480)image=image.scaled(480,480,Qt::KeepAspectRatio,Qt::SmoothTransformation);
        QBuffer b;b.open(QIODevice::WriteOnly);
        if(!image.save(&b,"JPG",85))throw QStringLiteral("封面转换失败。");
        entries.insert(name,b.data());info[field]=name;
    }
    game["cover"]=info;
}
struct Selection {QJsonObject game;cards::Index files;};
inline void update(QJsonObject &doc,cards::Index &entries,const QString &id,const QVariantMap &values,bool remove,const QString &uri,const Selection &selection){
    auto games=doc["games"].toArray();
    const auto name=values.value("name").toString().trimmed();
    const auto number=values.value("legacyId").toString().trimmed();
    const auto source=values.value("source").toString();
    int row=-1;
    for(int i=0;i<games.size();++i){
        auto other=games.at(i).toObject();
        if(other["id"].toString()==id){
            if(row>=0)throw QStringLiteral("内部 ID 重复，无法安全修改。");
            row=i;
        }else if(!remove&&other["source"].toString()==source&&other["legacyId"].toVariant().toString().trimmed()==number)
            throw QStringLiteral("同一来源已有这个编号，请核对。");
    }
    if((!id.isEmpty()||remove)&&row<0)throw QStringLiteral("找不到要编辑的作品。");
    QJsonObject game=row<0?QJsonObject{}:games.at(row).toObject();
    const auto oldCover=game["cover"].toObject();
    if(remove)games.removeAt(row);
    else{
        if(name.isEmpty()||number.isEmpty()||source.isEmpty())throw QStringLiteral("请填写编号、名称并选择来源。");
        if(row<0){
            if(games.size()>=50000)throw QStringLiteral("作品数量已达上限。");
            game["id"]="M-"+QUuid::createUuid().toString(QUuid::Id128);
            game["order"]=games.size();game["createdAt"]=QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
        }
        game["name"]=name;game["legacyId"]=number;game["source"]=source;
        for(QString key:{"summary","note","recommended","platforms","genres","styles","features","themes","extraTags","aliases"})
            if(values.contains(key))game[key]=QJsonValue::fromVariant(values.value(key));
        if(values.contains("download"))storage::setOverride(game,QJsonValue::fromVariant(values.value("download")));
        if(values.contains("rating")){
            QString text=values["rating"].toString().trimmed();
            if(text.isEmpty())game.remove("rating");
            else{
                bool ok=false;double r=text.toDouble(&ok);
                if(!ok||!qIsFinite(r)||r<0||r>10)throw QStringLiteral("评分应为 0 到 10，或留空。");
                game["rating"]=r;
            }
        }
        if(!uri.isEmpty()){
            if(uri=="selected"){
                if(selection.files.isEmpty())throw QStringLiteral("请重新选择封面。");
                game["cover"]=selection.game["cover"];
                entries.insert(selection.files);
            }else cover(game,entries,uri);
            // An old online cover would otherwise take priority over the replacement.
            auto remote=game.take("remoteCover").toString();
            if(!remote.isEmpty()){
                auto links=game["previewUrls"].toArray();
                if(!links.contains(remote))links.prepend(remote);
                game["previewUrls"]=links;
            }
        }
        if(row<0)games.append(game);else games.replace(row,game);
    }
    doc["games"]=games;
    if(remove||!uri.isEmpty()){
        auto json=payload(doc);
        for(auto field:{"thumb","full"}){
            auto path=oldCover[field].toString();
            if(path.startsWith("media/")&&!json.contains(path.toUtf8()))entries.remove(path);
        }
    }
}
}
