#pragma once
#include "WorkFields.h"
#include <memory>

namespace delta {
// Keep implicitly shared records only for the lifetime of the preview.
// The interface receives up to 40 labels or a single projected diff.
struct Review {
    struct Item {QJsonObject before,after;QString reason;bool artwork;};
    QList<Item> sections[3];
    QVariantList metadata;
    QJsonObject sources[2];
    static QVariantMap label(const Item &item){
        const auto &game=item.after.isEmpty()?item.before:item.after;
        return {{"name",game["name"].toString().left(150)},
                {"number",game["legacyId"].toVariant().toString().left(30)},{"detail",item.reason}};
    }
    QVariantList page(int section,int number) const{
        QVariantList result;
        if(section<0||section>=3||number<0||number>=1250)return result;
        const auto &items=sections[section];
        for(int i=number*40;i<items.size()&&result.size()<40;++i)result.append(label(items.at(i)));
        return result;
    }
    QVariantList fields(int section,int index) const{
        if(section==3)return metadata;
        if(section<0||section>=3||index<0||index>=sections[section].size())return {};
        const auto &item=sections[section].at(index);
        auto display=[&](const QJsonObject &record,int side){
            return record.isEmpty()?record:workfields::display(record,sources[side]);
        };
        auto result=workfields::rows(display(item.before,0),display(item.after,1),true,item.artwork);
        for(auto field:{"createdAt","order","updatedAt"}){
            auto a=item.before[field],b=item.after[field];
            if(a==b)continue;
            QString title=QString(field)=="order"?"排列序号":QString(field)=="createdAt"?"添加时间":"修改时间";
            result.append(QVariantMap{{"label",title},{"a",a.toVariant().toString()},{"b",b.toVariant().toString()},{"changed",true}});
        }
        return result;
    }
    void library(const QJsonObject &prev,const QJsonObject &next,const QSet<QString> &media,bool reordered){
        sources[0]=prev["sources"].toObject();sources[1]=next["sources"].toObject();
        auto add=[&](QString label,QString a,QString b){
            metadata.append(QVariantMap{{"label",label},{"a",a},{"b",b},{"changed",true}});
        };
        auto p=prev["profile"].toObject(),n=next["profile"].toObject();
        for(auto field:{workfields::Field{"title","库名"},{"about","简介"},{"notice","公告"},{"disclaimer","声明"},
                        {"adultOnly","年龄限制"},{"groups","交流群"},{"logo","库标识"},{"shareLogo","分享标识"},{"qr","群二维码"}}){
            const QString key=field.key;
            if(p[key]==n[key])continue;
            auto text=[&](QJsonValue v)->QString{
                if(key=="logo"||key=="shareLogo")return v.toString().isEmpty()?"未设置":"已设置";
                if(key=="adultOnly")return v.toBool()?"18+":"未限制";
                return workfields::readable(key,v);
            };
            add(field.label,text(p[key]),text(n[key]));
        }
        if(prev["drives"]!=next["drives"]){
            auto names=[](const QJsonObject &doc){
                auto drives=doc["drives"].toObject();drives["custom"]=true;
                return workfields::readable("download",drives);
            };
            add("全库下载入口",names(prev),names(next));
        }
        if(prev["onlineCovers"]!=next["onlineCovers"])
            add("在线封面",prev["onlineCovers"].toBool()?"开启":"关闭",next["onlineCovers"].toBool()?"开启":"关闭");
        if(sources[0]!=sources[1]){
            QStringList oldLabels,newLabels;
            for(auto k:sources[0].keys())if(sources[0].value(k)!=sources[1].value(k))oldLabels<<sources[0].value(k)["label"].toString(k);
            for(auto k:sources[1].keys())if(sources[1].value(k)!=sources[0].value(k))newLabels<<sources[1].value(k)["label"].toString(k);
            add("分类",oldLabels.join(" · "),newLabels.join(" · "));
        }
        if(reordered)add("目录顺序","原顺序","已重新排列");
        for(const auto &key:media)if(key.startsWith("assets/qq-")){add("群二维码图片","原图","已更新");break;}
    }
};
using ReviewPtr=std::shared_ptr<Review>;
}
