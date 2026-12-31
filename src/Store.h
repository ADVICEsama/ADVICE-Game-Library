#pragma once
#include "Publish.h"
#include "Assistant.h"
namespace native {
// Keep batch validation and the write transaction on the same numbering rules.
inline QString sourceNumberKey(QString source, const QString &serial){
    source=source.trimmed();
    return (source.isEmpty()?QStringLiteral("S1"):source)+'\t'+serial.trimmed().toCaseFolded();
}
class Store {
    QString home,base,data;
    Obj db,settings;
    Arr trash;
    QByteArray original;
    bool loaded=false;

    void open(){
        if(loaded)return;
        original=read(data+"games.json");
        db=QJsonDocument::fromJson(original).object();
        require(db["games"].isArray()&&db["sources"].isObject(),"游戏库格式错误，未修改文件");
        auto s=json(data+"settings.json",true),t=json(data+"trash.json",true);
        require((s.isNull()||s.isObject())&&(t.isNull()||t.isArray()),"本机设置或回收记录格式错误");
        settings=s.object();trash=t.array();
        auto ai=settings["ai"].toObject();
        ai.remove("apiKey");
        if(QFileInfo(credentialPath()).isFile()){
            auto local=QJsonDocument::fromJson(cards::protect(read(credentialPath()),false)).object();
            if(ai["baseUrl"]==local["baseUrl"])ai["apiKey"]=local["apiKey"];
        }
        if(!ai.isEmpty())settings["ai"]=ai;
        QSet<QString> ids;int next=qMax(1,db["nextId"].toInt());
        auto account=[&](const QString &id){if(id.startsWith('G'))next=qMax(next,1+id.mid(1).toInt());};
        for(QJsonValue v:db["games"].toArray()){
            QString id=v["id"].toString();
            require(!id.isEmpty()&&!ids.contains(id),"发现空 ID 或重复 ID，已停止写入");
            ids.insert(id);account(id);
        }
        for(QJsonValue v:trash)account(v["game"].toObject()["id"].toString());
        db["nextId"]=next;loaded=true;
    }
    void persist(Obj next,Obj prefs,Arr removed,QMap<QString,QByteArray> images={}){
        const bool changed=next!=db;
        if(!changed&&prefs==settings&&removed==trash)return;
        require(read(data+"games.json")==original,"资料已被其他程序更新，请重启管理端后再修改");
        if(changed){
            next["facets"]=facets(next["games"].toArray());next["updatedAt"]=now();
            QDir backups(data+"backups");
            auto name="native-"+QDateTime::currentDateTimeUtc().toString("yyyyMMdd-HHmmss-zzz")+"-"+QUuid::createUuid().toString(QUuid::Id128)+".json";
            write(backups.filePath(name),original);
            auto copies=backups.entryList({"native-*.json"},QDir::Files|QDir::NoSymLinks,QDir::Name);
            while(copies.size()>16)backups.remove(copies.takeFirst());
        }
        auto viewer=publicData(next,prefs);viewer["localPreview"]=true;
        images[base+"/site/data/games.js"]=payload(viewer);
        if(removed!=trash)images[data+"trash.json"]=QJsonDocument(removed).toJson(QJsonDocument::Compact);
        if(prefs!=settings){
            auto disk=prefs;auto ai=disk["ai"].toObject();
            const auto key=ai.take("apiKey").toString();
            if(disk.contains("ai"))disk["ai"]=ai;
            images[data+"settings.json"]=compact(disk);
            if(key!=settings["ai"].toObject()["apiKey"].toString()){
                auto bytes=cards::protect(compact({{"apiKey",key},{"baseUrl",ai["baseUrl"]}}),true);
                require(!bytes.isEmpty(),"无法保存本机凭据");images[credentialPath()]=bytes;
            }
        }
        QMap<QString,QByteArray> undo;QStringList created;
        auto bytes=changed?compact(next):original;
        try{
            for(auto it=images.cbegin();it!=images.cend();++it){
                if(QFileInfo::exists(it.key()))undo.insert(it.key(),read(it.key()));else created<<it.key();
                write(it.key(),it.value());
            }
            if(changed)write(data+"games.json",bytes);
        }catch(...){
            for(auto it=undo.cbegin();it!=undo.cend();++it)write(it.key(),it.value());
            for(const auto &file:created)QFile::remove(file);
            throw;
        }
        original=bytes;db=next;settings=prefs;trash=removed;
    }
    static void acceptSuggestion(Obj &g){
        const auto pending=g.value("aiPending").toObject(),a=pending["data"].toObject();
        require(!a.isEmpty(),"没有待审核的建议");
        for(auto k:tags+QStringList{"aliases"})g[k]=merge(words(g.value(k)),words(a[k]),500);
        if(a["rating"].isDouble())g["rating"]=a["rating"];
        g["ai"]=Obj{{"acceptedAt",now()},{"model",pending["model"]}};
    }
    Obj fields(Obj g,const Obj &input){
        for(auto k:{"name","source","legacyId","note","publicReview","platform"})
            if(input.contains(k))g[k]=input[k].toVariant().toString().trimmed();
        require(!g["name"].toString().isEmpty()&&!g["legacyId"].toString().isEmpty(),"名称和编号必填");
        if(g["source"].toString().isEmpty())g["source"]="S1";
        require(db["sources"].toObject().contains(g["source"].toString()),"来源无效");
        if(input.contains("summary"))g["summary"]=input["summary"].toString().replace("\r\n","\n").replace('\r','\n');
        if(input.contains("summaryZh")){
            auto zh=input["summaryZh"].toString().replace("\r\n","\n").replace('\r','\n');
            if(zh.trimmed().isEmpty()){g.remove("summaryZh");g.remove("useTranslated");}
            else{g["summaryZh"]=zh;g["useTranslated"]=input["useTranslated"].toBool();}
        }
        if(input.contains("recommended"))g["recommended"]=input["recommended"].toBool();
        for(auto k:tags+QStringList{"aliases"})if(input.contains(k)||!g.contains(k))g[k]=Arr::fromStringList(words(input[k]));
        if(input.contains("rating")){
            auto v=input["rating"].toVariant().toString().trimmed();
            if(v.isEmpty())g["rating"]=QJsonValue::Null;
            else{bool ok=false;auto n=v.toDouble(&ok);require(ok&&n>=0&&n<=10,"评分必须在 0 到 10 之间");g["rating"]=n;}
        }
        if(input.contains("download"))storage::setOverride(g,input["download"]);
        if(input.contains("links"))g["links"]=links(input["links"],false);
        for(auto k:{"website","remoteCover"})if(input.contains(k))g[k]=url(input[k].toString(),true);
        if(input.contains("previewUrls")){
            auto list=words(input["previewUrls"]);
            require(list.size()<=80,"每部最多 80 张预览图");
            for(auto &s:list)s=url(s,true);
            if(g["remoteCover"].toString().isEmpty()&&!list.isEmpty())g["remoteCover"]=list.takeFirst();
            list.removeAll(g["remoteCover"].toString());g["previewUrls"]=Arr::fromStringList(list);
        }
        g["updatedAt"]=now();return g;
    }
    void cover(Obj &g,const Obj &body,QMap<QString,QByteArray> &files){
        if(body.isEmpty())return;
        QString id=g["id"].toString();
        // Imported mobile and transferred records can have nonnumeric IDs.
        // Keep their identities for updates, but never use them as file paths.
        if(!QRegularExpression("\\AG[0-9]{1,12}\\z").match(id).hasMatch())
            id="M-"+QString::fromLatin1(QCryptographicHash::hash(id.toUtf8(),QCryptographicHash::Sha256).toHex());
        auto decode=[&](QString key){
            auto bytes=QByteArray::fromBase64(body[key].toString().section(',',1).toLatin1());
            require(bytes.startsWith("RIFF")&&bytes.mid(8,4)=="WEBP","封面压缩失败，请重新选图");return bytes;
        };
        auto thumb=decode("thumb"),full=decode("full");
        QString t="media/thumb/"+id+".webp",f=thumb==full?t:"media/full/"+id+".webp";
        files[base+"/site/"+t]=thumb;files[base+"/site/"+f]=full;
        QString lt="lite/"+id+".thumb.webp",lf="lite/"+id+".full.webp";
        files[data+lt]=decode("liteThumb");files[data+lf]=decode("liteFull");
        Obj pack{{"thumb",lt},{"full",lf},{"width",body["liteWidth"]},{"height",body["liteHeight"]},
            {"thumbWidth",body["liteThumbWidth"]},{"thumbHeight",body["liteThumbHeight"]}};
        bool low=qMax(body["width"].toInt(),body["height"].toInt())<720;
        g["cover"]=Obj{{"status","ok"},{"thumb",t},{"full",f},{"width",body["width"]},{"height",body["height"]},
            {"pack",pack},{"lowres",low},{"hd",!low},{"source","manual"},{"legacyFile",g["cover"].toObject()["legacyFile"]}};
    }
    Obj modify(QString action,Obj args){
        Obj next=db,result;
        Arr games=db["games"].toArray(),removed=trash;
        QMap<QString,QByteArray> files;
        if(action=="games/add"){
            auto entries=args["entries"].toArray();Arr added,skipped;
            require(entries.size()>0&&entries.size()<=500,"每次可导入 1 至 500 部");
            QSet<QString> names,numbers;int order=0,id=next["nextId"].toInt();
            const bool checkNumbers=args["checkNumbers"].toBool();
            auto numberKey=[](const Obj &row){
                return sourceNumberKey(row["source"].toString(),row["legacyId"].toVariant().toString());
            };
            for(QJsonValue item:std::as_const(games)){
                names.insert(item["name"].toString().simplified().toCaseFolded());
                if(checkNumbers)numbers.insert(numberKey(item.toObject()));
                order=qMax(order,item["order"].toInt());
            }
            for(QJsonValue v:entries){
                auto row=v.toObject();const auto prepared=row.take("_cover").toObject();auto name=row["name"].toString().simplified().toCaseFolded();
                const auto problem=row.take("_coverFailure").toString();
                if(!problem.isEmpty()){row["reason"]=problem;skipped.append(row);continue;}
                if(checkNumbers&&!args["allowNumbers"].toBool()&&numbers.contains(numberKey(row))){
                    row["reason"]="同来源已有该编号";skipped.append(row);continue;
                }
                if(name.isEmpty()||row["legacyId"].toVariant().toString().trimmed().isEmpty()||(!args["allowDuplicates"].toBool()&&names.contains(name))){
                    row["reason"]=names.contains(name)?"已存在同名游戏":"名称或编号为空";skipped.append(row);continue;
                }
                auto key=QString("G%1").arg(id++,4,10,QChar('0'));
                auto g=fields(Obj{{"id",key},{"createdAt",now()},{"order",++order},{"rating",QJsonValue::Null},
                    {"note",""},{"summary",""},{"platform",""},{"links",Arr{}},{"website",""},{"legacyCategory",""},{"legacyStars",0},
                    {"cover",Obj{{"status","missing"},{"thumb",""},{"full",""},{"width",0},{"height",0}}}},row);
                if(!prepared.isEmpty())cover(g,prepared,files);
                else if(entries.size()==1)cover(g,args["_cover"].toObject(),files);
                if(checkNumbers)numbers.insert(numberKey(g));
                names.insert(name);games.append(g);added.append(key);
            }
            next["nextId"]=id;result={{"added",added},{"skipped",skipped}};
            if(added.isEmpty())return result;
        }else if(action=="games/bulk"){
            auto list=words(args["ids"]);QSet<QString> ids(list.begin(),list.end());
            Arr keep;int changed=0;auto op=args["action"].toString();auto p=args["payload"].toObject();
            for(QJsonValue v:std::as_const(games)){
                if(!ids.contains(v["id"].toString())){keep.append(v);continue;}
                ++changed;auto g=v.toObject();
                if(op=="delete"){removed.append(Obj{{"deletedAt",now()},{"game",g}});continue;}
                if(op=="accept"){
                    if(!g["aiPending"].isObject()){--changed;keep.append(v);continue;}
                    acceptSuggestion(g);g["aiPending"]=QJsonValue::Null;
                }else if(op=="add-tags"){
                    for(auto k:tags)if(p[k].isArray())g[k]=merge(words(g[k]),words(p[k]),500);
                }else if(op=="set-source"){
                    require(db["sources"].toObject().contains(p["source"].toString()),"来源无效");g["source"]=p["source"];
                }else throw QString("未知批量操作");
                g["updatedAt"]=now();keep.append(g);
            }
            games=keep;result["changed"]=changed;
        }else if(action=="restore"){
            require(!removed.isEmpty(),"没有可恢复的记录");
            auto g=removed.takeAt(removed.size()-1)["game"].toObject();
            int pos=0;
            for(QJsonValue v:std::as_const(games)){
                require(v["id"]!=g["id"],"ID 已存在，不能重复恢复");
                if(v["order"].toInt()<g["order"].toInt())++pos;
            }
            games.insert(pos,g);
        }else{
            bool ai=action.startsWith("ai/");
            auto id=ai?args["id"].toString():action.section('/',1,1);
            int i=0;while(i<games.size()&&games.at(i)["id"]!=id)++i;
            require(i<games.size(),"未找到作品");auto g=games.at(i).toObject();
            if(!ai){
                g=fields(g,args);cover(g,args["_cover"].toObject(),files);
            }else if(action=="ai/suggest"){
                auto suggestion=assistant(action,g,db,settings);
                g["aiPending"]=Obj{{"at",now()},{"model",settings["ai"].toObject()["model"]},{"data",suggestion}};
            }else{
                if(action=="ai/apply"){
                    acceptSuggestion(g);
                }
                g["aiPending"]=QJsonValue::Null;
            }
            g["updatedAt"]=now();games.replace(i,g);
        }
        next["games"]=games;persist(next,settings,removed,files);return result;
    }
    QString credentialPath()const{
        auto tag=QCryptographicHash::hash((base+"|"+db["libraryId"].toString()).toUtf8(),QCryptographicHash::Sha256).toHex();
        return QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation)+"/keys/"+tag+".bin";
    }
    Obj configure(QString action,Obj args){
        Obj updated=settings;
        if(args.contains("profile")){
            auto p=profile(args);
            auto old=profile(settings);Arr qr;
            for(QString k:{"logo","shareLogo"}){
                auto path=args[k+"Path"].toString();
                if(path=="-"){p[k]="";continue;}
                if(path.isEmpty()){p[k]=old[k];continue;}
                require(QFileInfo(path).isFile()&&QFileInfo(path).size()<=512*1024,"请使用 512 KB 以内的 PNG 标识");
                auto b=read(path);
                auto img=QImage::fromData(b,"PNG");
                require(!img.isNull()&&img.width()<=2048&&img.height()<=2048,"请选择长宽均不超过 2048 的 PNG 标识");
                p[k]=QString::fromLatin1(b.toBase64());
            }
            auto paths=args["qrFiles"].toArray();
            QMap<QString,QByteArray> images;
            int index=0;
            for(auto v:p["groups"].toArray()){
                auto id=v.toString();QString src=paths.at(index++).toString();
                auto target=base+"/site/assets/qq-"+id+".png";
                if(src.isEmpty()){
                    if(old["qr"].toArray().contains(id)&&QFileInfo(target).isFile())qr.append(id);
                }else if(src!="-"){
                    require(QFileInfo(src).size()<4000000,"群二维码请使用小于 4 MB 的 PNG 文件");
                    auto bytes=read(src);
                    require(!QImage::fromData(bytes,"PNG").isNull(),"群二维码必须为 PNG 文件");
                    images[target]=bytes;qr.append(id);
                }
            }
            p["qr"]=qr;updated["profile"]=p;
            persist(db,updated,trash,images);return {};
        }
        if(action=="taxonomy/reset")updated.remove("taxonomy");
        else if(action=="taxonomy"){
            for(auto k:tags.mid(0,4))require(args["taxonomy"].toObject()[k].isArray(),"分类缺失 "+k);
            updated["taxonomy"]=taxonomy(db,args);
        }else if(args.contains("drives"))updated["drives"]=drives(args);
        else if(args.contains("viewer"))updated["viewer"]=viewerSettings(args);
        else {
            auto ai=settings["ai"].toObject();
            for(auto k:{"apiKey","model","baseUrl"})if(!args[k].toString().trimmed().isEmpty())ai[k]=args[k].toString().trimmed();
            if(args["clearKey"].toBool()||(ai["baseUrl"]!=settings["ai"].toObject()["baseUrl"]&&args["apiKey"].toString().trimmed().isEmpty()))ai["apiKey"]="";
            url(ai["baseUrl"].toString(),true);updated["ai"]=ai;
        }
        persist(db,updated,trash);return {};
    }
public:
    Store(QString folder):home(QCoreApplication::applicationDirPath()),base(folder),data(folder+"/data/"){}
    Obj perform(QString path,Obj body,ExportProgress progress={}){
        open();
        if(path=="games"){
            Arr rows;
            for(QJsonValue v:db["games"].toArray()){
                auto g=v.toObject();g["platforms"]=platforms(g);rows.append(g);
            }
            return {{"games",rows},{"meta",Obj{{"sources",db["sources"]}}},{"settings",safeSettings(db,settings)},{"trashCount",int(trash.size())}};
        }
        if(path=="settings"||path.startsWith("taxonomy"))return configure(path,body);
        if(path=="export"){
            require(body["mode"].toString("cards")=="cards","仅支持导出 .mmcards 卡片包");
            auto config=settings;
            if(body["compact"].toBool()){
                auto viewer=config["viewer"].toObject();viewer["pack"]="mini";config["viewer"]=viewer;
            }
            return Publication{home,base,body["output"].toString(),std::move(progress)}.publish(db,config,body["packPassword"].toString(),body);
        }
        if(path=="cover/list"||path=="cover/local"||path=="ai/website"||path=="ai/test"||path=="ai/parse-games")return assistant(path,body,db,settings);
        return modify(path,body);
    }
};
}
