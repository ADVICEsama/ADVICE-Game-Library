#pragma once
#include <QtCore>
#include <QtNetwork>
#include <QTextDocument>
#include <QImage>
namespace native {
using Obj=QJsonObject;
using Arr=QJsonArray;
inline const QStringList tags{"genres","styles","features","themes","extraTags"};
inline void require(bool ok,const QString &error){if(!ok)throw error;}
inline QString now(){return QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs);}
inline QByteArray read(const QString &path){
    QFile f(path);require(f.open(QIODevice::ReadOnly),"无法读取 "+path);
    auto data=f.readAll();require(f.error()==QFileDevice::NoError,"读取不完整 "+path);return data;
}
inline void write(const QString &path,const QByteArray &data){
    QSaveFile f(path);
    require(QDir().mkpath(QFileInfo(path).absolutePath())&&f.open(QIODevice::WriteOnly)&&f.write(data)==data.size()&&f.commit(),
            "未写入 "+path+" · "+f.errorString());
}
inline QJsonDocument json(const QString &path,bool optional=false){
    if(optional&&!QFile::exists(path))return {};
    auto doc=QJsonDocument::fromJson(read(path));require(!doc.isNull(),"资料文件损坏，已停止写入 "+path);return doc;
}
inline QByteArray compact(Obj value){return QJsonDocument(value).toJson(QJsonDocument::Compact);}
inline QByteArray payload(Obj value){return "window.GAME_DATA = "+compact(value).replace("</","<\\/")+";\n";}
inline QString url(QString v,bool strict=false){
    if(v.trimmed().isEmpty())return {};
    QUrl u(v.trimmed(),QUrl::StrictMode);
    if(u.isValid()&&!u.host().isEmpty()&&u.userInfo().isEmpty()&&(u.scheme()=="https"||u.scheme()=="http"))return v.trimmed();
    require(!strict,"网址无效，请检查链接");return {};
}
inline QStringList words(const QJsonValue &v){
    QStringList result;
    for(const auto &it:v.toArray()){
        auto s=it.toString().trimmed();
        if(!s.isEmpty()&&!result.contains(s))result<<s;
    }
    return result;
}
inline Arr merge(QStringList a,const QStringList &b,int limit=30){
    a.append(b);a.removeDuplicates();return Arr::fromStringList(a.mid(0,limit));
}
inline Arr platforms(const Obj &g){
    auto p=g["platform"].toString();
    if(p=="both")return {"pc","android"};
    if(p=="android"||p=="pc")return {p};
    static const auto flags=QRegularExpression::CaseInsensitiveOption;
    static const QRegularExpression onlyPc(R"((?:仅|僅|只支持|只有)\s*(?:PC|电脑|電腦))",flags),
        onlyAndroid(R"((?:仅|僅|只支持|只有)\s*(?:安卓|Android)|安卓独占)",flags),
        both(R"(双端|雙端|双平台|安卓和电脑|(?:PC|电脑)\s*(?:[+&/、,]|和|及)\s*(?:安卓|Android)|(?:安卓|Android)\s*(?:[+&/、,]|和|及)\s*(?:PC|电脑)|android入り)",flags),
        mobile(R"(安卓(?:版|端)|android\s*(?:版|端)|[【(\[]\s*(?:安卓|android|apk)\s*[】)\]]|\.apk\b)",flags),
        tag(R"((^|\s)(安卓|android|apk)($|\s))",flags);
    auto t=(words(g["features"])+words(g["extraTags"])).join(' ');
    auto s=(g["name"].toString()+" "+t+" "+g["note"].toString()).normalized(QString::NormalizationForm_KC);
    if(onlyPc.match(s).hasMatch())return {"pc"};
    if(onlyAndroid.match(s).hasMatch())return {"android"};
    if(both.match(s).hasMatch())return {"pc","android"};
    if(mobile.match(s).hasMatch()||tag.match(t).hasMatch())return {"android"};
    return {"pc"};
}
inline QString publicText(QString s){
    static const QRegularExpression privateText(R"(奖\s*励\s*(?:代\s*)?[码碼]|獎勵碼|礼包码|兑换码|(?:reward|bonus|gift)[\s_-]*code)",QRegularExpression::CaseInsensitiveOption);
    return privateText.match(s).hasMatch()?QString():s;
}
inline Arr links(QJsonValue values,bool publish){
    Arr result;
    for(auto it:values.toArray()){
        const auto entry=it.toObject();auto link=url(entry["url"].toString(entry["u"].toString()),!publish);auto title=entry["title"].toString(entry["t"].toString());
        if(link.isEmpty()||(publish&&(publicText(link).isEmpty()||publicText(title)!=title)))continue;
        result.append(Obj{{"title",title},{"url",link}});
    }
    return result;
}
inline Obj drives(const Obj &settings){
    Obj d=settings["drives"].toObject();
    Obj out{{"code",d["code"].toString().trimmed()}};
    require(out["code"].toString().size()<=80,"解压码太长");
    const QMap<QString,QString> domains{{"quark","pan.quark.cn"},{"uc","drive.uc.cn"},{"baidu","pan.baidu.com"}};
    for(auto k:domains.keys()){
        auto link=url(d[k].toString(),true);QUrl u(link);
        require(link.isEmpty()||(u.scheme()=="https"&&u.host()==domains[k]&&u.port(443)==443),"请使用 "+domains[k]+" 的 HTTPS 分享地址");
        out[k]=link;
    }
    return out;
}
inline Obj viewerSettings(const Obj &s){
    auto v=s["viewer"].toObject();auto p=v["pack"].toString();
    return {{"onlineCovers",v["onlineCovers"].toBool()},{"pack",p=="lite"||p=="mini"?p:"auto"}};
}
inline Obj taxonomy(const Obj &db,const Obj &settings){
    const auto defaults=json(":/taxonomy.json").object(),custom=settings["taxonomy"].toObject();
    Obj result;
    for(auto key:tags.mid(0,4)){
        Arr items;QSet<QString> seen;
        auto values=custom[key].toArray();
        if(!custom[key].isArray())values=merge(words(defaults[key]),words(db["facets"][key]),500);
        for(QJsonValue v:values){
            auto label=(v.isString()?v.toString():v["value"].toString()).trimmed();
            if(label.isEmpty()||seen.contains(label))continue;
            items.append(Obj{{"value",label},{"enabled",v.isString()||v["enabled"].toBool(true)}});seen.insert(label);
            if(items.size()>=500)break;
        }
        result[key]=items;
    }
    return result;
}
inline Obj profile(const Obj &s){
    const auto raw=s["profile"].toObject();
    auto name=raw["title"].toString().simplified();
    auto note=raw["notice"].toString().trimmed();
    auto about=raw["about"].toString().trimmed();
    auto disclaimer=raw["disclaimer"].toString().trimmed();
    require(about.size()<=500&&disclaimer.size()<=1500,"游戏库简介最多 500 字，免责声明最多 1500 字");
    require(name.size()<=32 && note.size()<=500,"库名最多 32 字，公告最多 500 字");
    Arr ids,qr;
    for(auto v:raw["groups"].toArray()){
        auto id=v.toString().trimmed();
        if(id.isEmpty()||ids.contains(id))continue;
        require(QRegularExpression("^[1-9][0-9]{4,11}$").match(id).hasMatch()&&ids.size()<3,"请填写最多三个有效的 QQ 群号");
        ids.append(id);
        if(raw["qr"].toArray().contains(id))qr.append(id);
    }
    return {{"title",name.isEmpty()?QStringLiteral("猫猫游戏库"):name},{"about",about},{"notice",note},{"disclaimer",disclaimer},{"adultOnly",raw["adultOnly"].toBool(false)},{"groups",ids},{"qr",qr},{"logo",raw["logo"].toString()},{"shareLogo",raw["shareLogo"].toString()}};
}
inline Obj shareOptions(const Obj &s){
    auto result=drives(s);
    result["shareLogo"]=profile(s)["shareLogo"];
    return result;
}
inline Obj safeSettings(const Obj &db,const Obj &s){
    auto ai=s["ai"].toObject();
    Obj info{{"baseUrl",ai["baseUrl"].toString("https://api.deepseek.com")},{"model",ai["model"].toString("deepseek-chat")},{"hasKey",!ai["apiKey"].toString().isEmpty()}};
    return {{"ai",info},{"profile",profile(s)},{"drives",shareOptions(s)},{"viewer",viewerSettings(s)},{"taxonomy",taxonomy(db,s)}};
}
inline Obj facets(const Arr &games){
    Obj result;
    for(auto key:tags.mid(0,4)){
        QMap<QString,int> counts;
        for(auto v:games)for(auto s:v[key].toArray())counts[s.toString()]++;
        auto list=counts.keys();QCollator collator{QLocale(QLocale::Chinese)};
        std::sort(list.begin(),list.end(),[&](const QString &a,const QString &b){
            return counts[a]==counts[b]?collator.compare(a,b)<0:counts[a]>counts[b];});
        result[key]=Arr::fromStringList(list);
    }
    return result;
}
inline Obj publicData(const Obj &db,const Obj &settings){
    auto online=viewerSettings(settings)["onlineCovers"].toBool();Arr games;Obj sources;
    for(auto k:db["sources"].toObject().keys())sources[k]=Obj{{"label",db["sources"][k]["label"].toString(k)}};
    static const QRegularExpression image(R"(^media/(?:thumb|full)/[a-zA-Z0-9_-]+\.webp$)");
    for(auto item:db["games"].toArray()){
        const auto g=item.toObject(),c=g["cover"].toObject();
        Obj d,cover;
        for(auto k:{"id","name","source","legacyId","order","createdAt","rating"})d[k]=g[k];
        for(auto k:tags+QStringList{"aliases"})d[k]=g[k].toArray();
        const auto original=publicText(g["summary"].toString());
        const auto translation=publicText(g["summaryZh"].toString());
        d["summary"]=g["useTranslated"].toBool()&&!original.isEmpty()&&!translation.trimmed().isEmpty()?translation:original;
        d["note"]=publicText(g["publicReview"].toString());
        d["website"]=url(g["website"].toString());d["links"]=links(g["links"],true);d["platforms"]=platforms(g);
        d["recommended"]=g["recommended"].toBool();
        for(auto k:{"thumb","full"}){
            auto rel=c[k].toString();cover[k]=image.match(rel).hasMatch()?rel:QString();
        }
        cover["status"]=c["status"].toString()=="ok"?"ok":"missing";
        for(auto k:{"width","height"})cover[k]=c[k].toInt();
        d["cover"]=cover;
        if(online){
            auto remote=url(g["remoteCover"].toString());if(!remote.isEmpty())d["remoteCover"]=remote;
            Arr pics;for(auto s:words(g["previewUrls"]))if(!url(s).isEmpty()&&s!=remote)pics.append(s);
            if(!pics.isEmpty())d["previewUrls"]=pics;
        }
        auto accepted=g["ai"]["acceptedAt"].toString();if(!accepted.isEmpty())d["ai"]=Obj{{"acceptedAt",accepted}};
        games.append(d);
    }
    return {{"schemaVersion",2},{"title",profile(settings)["title"]},{"profile",profile(settings)},{"libraryId",db["libraryId"]},{"updatedAt",db["updatedAt"]},{"coveredAt",db["coveredAt"]},
        {"sources",sources},{"facets",db["facets"]},{"onlineCovers",online},{"drives",drives(settings)},{"games",games}};
}
}
