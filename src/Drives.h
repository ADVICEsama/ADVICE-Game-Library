#pragma once
#include <QtCore>

// An absent game override inherits the catalogue. An explicit empty override hides all links.
namespace storage {
inline QString provider(const QString &host){
    const auto h=host.toLower();
    if(h=="pan.quark.cn")return "quark";
    if(h=="pan.baidu.com"||h=="yun.baidu.com")return "baidu";
    if(h=="drive.uc.cn"||h=="fast.uc.cn")return "uc";
    if(h=="mega.nz"||h=="mega.co.nz"||h=="mega.io")return "mega";
    static const QRegularExpression lanzou(R"((^|\.)lanzou[a-z]?\.(com|net|cn)$)");
    if(lanzou.match(h).hasMatch())return "lanzou";
    return "other";
}
// The destination is derived from the URL, never from an editable mirror name or ID.
inline QString androidPackage(const QUrl &url){
    if(!url.isValid()||url.scheme()!="https"||!url.userInfo().isEmpty()||url.port(443)!=443)return {};
    const auto type=provider(url.host());
    if(type=="quark")return "com.quark.browser";
    if(type=="uc")return "com.UCMobile";
    if(type=="baidu")return "com.baidu.netdisk";
    if(type=="mega")return "mega.privacy.android.app";
    return {};
}
inline QJsonObject normalize(const QJsonObject &raw,bool strict=true){
    const auto reject=[strict](const QString &s){if(strict)throw s;};
    const auto code=raw.value("code").toString().trimmed();
    QJsonObject result;
    if(raw.value("showGlobal").isBool())result["showGlobal"]=raw.value("showGlobal");
    if(code.size()>80)reject("解压码最多 80 字");else result["code"]=code;
    auto entries=raw.value("entries").toArray();
    if(!raw.contains("entries")){
        for(auto k:{"quark","uc","baidu","mega","lanzou"}){
            auto link=raw.value(k).toString().trimmed();
            if(link.isEmpty())continue;
            if(provider(QUrl(link).host())!=k){reject("网盘类型与域名不匹配");continue;}
            entries.append(QJsonObject{{"id",k},{"url",link}});
        }
    }
    const QMap<QString,QString> defaults{{"quark","夸克"},{"baidu","百度"},{"uc","UC"},{"mega","MEGA"},{"lanzou","蓝奏云"},{"other","网盘"}};
    if(entries.size()>6)reject("每组最多配置 6 个网盘入口");
    static const QRegularExpression validId("^[A-Za-z0-9_-]{1,24}$");
    static const QRegularExpression invalidName("[<>\\p{C}]");
    QSet<QString> seen;QJsonArray clean;
    for(int i=0;i<qMin(6,entries.size());++i){
        auto entry=entries.at(i).toObject();
        auto link=entry["url"].toString().trimmed();
        auto id=entry["id"].toString().trimmed();
        auto name=entry["name"].toString().trimmed();
        QString prefix=QStringLiteral("网盘入口 %1 · ").arg(i+1);
        if(link.isEmpty()&&id.isEmpty()&&name.isEmpty())continue;
        QUrl u(link,QUrl::StrictMode);
        if(link.size()>2048||!u.isValid()||u.host().isEmpty()||u.scheme()!="https"||!u.userInfo().isEmpty()){
            reject(prefix+"请填写有效的 HTTPS 分享链接");continue;
        }
        auto type=provider(u.host());
        if(name.isEmpty())name=type=="other"?u.host().left(16):defaults[type];
        if(name.size()>16||invalidName.match(name).hasMatch()){reject(prefix+"名称最多 16 字，不可含尖括号或控制符");continue;}
        if(id.isEmpty()){
            id=type;
            for(int n=2;seen.contains(id);++n)id=type+"-"+QString::number(n);
        }
        if(!validId.match(id).hasMatch()||seen.contains(id.toLower())){
            reject(prefix+"ID 需唯一，只能填 1–24 位字母、数字、短横线或下划线");continue;
        }
        seen.insert(id.toLower());
        clean.append(QJsonObject{{"name",name},{"id",id},{"url",link},{"provider",type}});
        if(type!="other"&&!result.contains(type))result[type]=link;
    }
    result["entries"]=clean;
    return result;
}
inline void setOverride(QJsonObject &game,const QJsonValue &value,bool strict=true){
    auto in=value.toObject();
    if(in.value("custom").toBool()){
        auto out=normalize(in,strict);out.remove("showGlobal");out["custom"]=true;game["download"]=out;
    }else game.remove("download");
}
}
