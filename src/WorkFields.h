#pragma once
#include <QtCore>

// Shared presentation for comparisons and update reviews. Only project
// public game fields. Never pass a whole record or drive credentials to QML.
namespace workfields {
struct Field { const char *key,*label; };
inline constexpr Field fields[]={
    {"name","作品名"},{"legacyId","编号"},{"source","来源"},{"platforms","平台"},
    {"aliases","别名"},{"genres","玩法"},{"styles","画面"},{"features","特性"},{"themes","题材"},
    {"extraTags","额外标签"},{"summary","简介"},{"note","评价"},{"rating","评分"},{"recommended","推荐"},
    {"cover","本地封面"},{"remoteCover","在线封面"},{"previewUrls","预览图"},{"website","官网"},
    {"links","其他链接"},{"download","下载入口"}
};
inline QString address(const QString &url){
    QUrl value(url);
    return value.isValid()&&!value.host().isEmpty()?value.toDisplayString(QUrl::RemoveUserInfo|QUrl::RemoveQuery|QUrl::RemoveFragment):QString();
}
inline QString readable(const QString &key,const QJsonValue &value){
    if(value.isUndefined()||value.isNull())return {};
    if(key=="recommended")return value.toBool()?"是":"否";
    if(key=="platforms"){
        const auto list=value.toArray();
        return !list.contains("android")?"PC":list.contains("pc")?"PC + 安卓":"安卓";
    }
    if(key=="cover"){
        if(value["thumb"].toString().isEmpty()&&value["full"].toString().isEmpty())return {};
        if(value["width"].toInt()&&value["height"].toInt())return QString("%1 × %2").arg(value["width"].toInt()).arg(value["height"].toInt());
        return "有封面";
    }
    if(key=="remoteCover"||key=="website")return address(value.toString());
    if(key=="download"){
        if(!value["custom"].toBool())return "沿用本库";
        QStringList names;
        for(QJsonValue item:value["entries"].toArray()){
            const auto host=QUrl(item["url"].toString()).host();
            names<<item["name"].toString(item["id"].toString())+(host.isEmpty()?QString():" ("+host+")");
        }
        return names.isEmpty()?"隐藏入口":names.join(" · ");
    }
    if(value.isArray()){
        QStringList list;
        for(QJsonValue item:value.toArray()){
            if(key=="links")list<<(item["title"].toString(item["t"].toString())+" "+address(item["url"].toString(item["u"].toString(item.toString())))).trimmed();
            else if(key=="previewUrls")list<<address(item.toString());
            else list<<item.toString();
        }
        return list.join(key=="links"||key=="previewUrls"?"\n":" · ");
    }
    return value.toVariant().toString();
}
inline QJsonObject display(QJsonObject game,const QJsonObject &sources){
    const auto key=game["source"].toString();
    game["source"]=sources[key]["label"].toString(key);
    return game;
}
inline QVariantList rows(const QJsonObject &a,const QJsonObject &b,bool onlyChanges,bool media=false){
    QVariantList out;
    for(const auto &field:fields){
        const QString key=field.key;
        const bool changed=a[key]!=b[key]||(media&&key=="cover");
        if(!changed&&(onlyChanges||(!a.contains(key)&&key!="platforms")))continue;
        auto first=readable(key,a[key]),second=readable(key,b[key]);
        if(key=="platforms"||key=="download"||key=="recommended"){
            const QString fallback=key=="platforms"?"PC":key=="download"?"沿用本库":"否";
            if(!a.isEmpty()&&first.isEmpty())first=fallback;
            if(!b.isEmpty()&&second.isEmpty())second=fallback;
        }
        if(!changed&&first.isEmpty()&&second.isEmpty())continue;
        out.append(QVariantMap{{"key",key},{"label",QString(field.label)},{"a",first},{"b",second},{"changed",changed}});
    }
    return out;
}
}
