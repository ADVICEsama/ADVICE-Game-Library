#pragma once
#include "Publish.h"

// Recreate only the fields that the public export contains. Package member
// names are lookup keys, never filenames in the new editable directory.
namespace native {
inline void restorePack(const QString &path,const QString &pass,const QString &tmp,Obj &db,Obj &settings){
    auto bytes=delta::read(path);
    require(bytes.startsWith("MMCARDS1")||bytes.startsWith("MMPUBLIC"),"不支持这个文件，请拖入本软件导出的完整卡片包。");
    cards::Index files;
    try{files=cards::unpack(bytes,pass);}
    catch(...){throw QStringLiteral("无法打开，请核对卡片包密码及文件完整性。");}
    bytes.clear();
    auto doc=Shelf::document(files);
    require(!doc.contains("shelfDelta"),"增量包不含全部作品，请先在左侧应用更新，或拖入完整包。");
    Shelf::validate(doc,files);
    auto publicProfile=doc["profile"].toObject();
    if(publicProfile["title"].toString().isEmpty())publicProfile["title"]=doc["title"].toString("我的游戏库");
    settings["profile"]=profile({{"profile",publicProfile}});
    settings["drives"]=drives(doc);
    settings["viewer"]=Obj{{"onlineCovers",doc["onlineCovers"].toBool()}};
    for(auto group:settings["profile"].toObject()["qr"].toArray()){
        const auto key="assets/qq-"+group.toString()+".png";
        require(files.contains(key),"缺少群二维码，未创建副本。");
        write(tmp+"/site/"+key,files.value(key));
    }
    if(!Shelf::identity(doc).isEmpty())db["libraryId"]=doc["libraryId"];
    Obj sources;
    for(const auto &key:doc["sources"].toObject().keys())
        sources[key]=Obj{{"label",doc["sources"][key]["label"].toString(key)}};
    QHash<QString,QString> paths;
    auto image=[&](const QString &ref,const QString &kind){
        if(ref.isEmpty())return QString();
        if(paths.contains(ref))return paths.value(ref);
        auto value=files.value(ref);
        if(!value.startsWith("RIFF")||value.mid(8,4)!="WEBP"){
            QBuffer input(&value);input.open(QIODevice::ReadOnly);
            QImageReader reader(&input);const QSize size=reader.size();
            require(!size.isEmpty()&&qint64(size.width())*size.height()<=32000000,"封面尺寸无效或过大。");
            auto decoded=reader.read();
            QByteArray webp;QBuffer output(&webp);output.open(QIODevice::WriteOnly);
            require(!decoded.isNull()&&decoded.save(&output,"WEBP",94),"封面格式无法转换，未创建副本。");
            value=webp;
        }
        const auto dest="media/"+kind+"/"+Shelf::fresh()+".webp";
        write(tmp+"/site/"+dest,value);
        paths.insert(ref,dest);return dest;
    };
    Arr games;
    QSet<QString> ids;
    for(auto v:doc["games"].toArray()){
        const auto g=v.toObject();Obj item;
        const auto id=g["id"].toString();
        require(!ids.contains(id)&&id.size()<=128&&!id.contains('/')&&id!="add"&&id!="bulk",
                "作品 ID 重复或无效，未创建副本。");ids.insert(id);
        for(const auto k:{"id","name","legacyId","order","createdAt","rating","summary","recommended","remoteCover","previewUrls","aliases"})
            if(g.contains(k))item[k]=g[k];
        for(const auto &k:tags)item[k]=g[k].toArray();
        const auto src=g["source"].toString("S1");
        item["source"]=src;
        if(!sources.contains(src))sources[src]=Obj{{"label",src}};
        item["publicReview"]=g["note"].toString();
        item["website"]=url(g["website"].toString());
        item["links"]=links(g["links"],true);
        storage::setOverride(item,g["download"]);
        const auto platforms=g["platforms"].toArray();
        item["platform"]=platforms.contains("android")?(platforms.contains("pc")?"both":"android"):"pc";
        const auto c=g["cover"].toObject();
        auto thumb=image(c["thumb"].toString(),"thumb"),full=image(c["full"].toString(),"full");
        if(thumb.isEmpty())thumb=full;
        if(full.isEmpty())full=thumb;
        item["cover"]=Obj{{"thumb",thumb},{"full",full},{"status",thumb.isEmpty()?"missing":"ok"},
            {"width",c["width"].toInt()},{"height",c["height"].toInt()}};
        games.append(item);
    }
    if(!sources.isEmpty())db["sources"]=sources;
    db["games"]=games;
}
}
