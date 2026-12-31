#pragma once
#include "NativeData.h"
#include "CardPack.h"
#include "Delta.h"
#include <windows.h>
#include <functional>
namespace native {
using ExportProgress=std::function<void(int,QString)>;
inline QString defaultExportDir(const QString &base){
    return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)+"/MaoMaoExports/"+QFileInfo(base).fileName();
}
struct Publication {
    QString home,base,output;
    ExportProgress progress;
    void report(int percent,QString stage){
        if(progress)progress(percent,stage);
    }
    QMap<QString,QString> files;
    int covered=0,unavailable=0;
    qint64 fileBytes=0;
    void add(QString name,QString path){
        if(files.contains(name))return;
        QFileInfo f(path);require(f.isFile()&&!f.isSymLink(),"无法打包 "+name);
        files[name]=path;fileBytes+=f.size();
    }
    void prepare(Obj viewer,const Arr &records,const QString &temp,QString pack,int start,int span){
        files.clear();covered=unavailable=0;fileBytes=0;
        Arr games=viewer["games"].toArray();
        for(int i=0;i<games.size();++i){
            if(i%100==0||i+1==games.size())
                report(start+int((i+1)*span/games.size()),QString("整理%1封面   %2 / %3").arg(pack=="mini"?"精简":pack=="lite"?"轻量":"").arg(i+1).arg(games.size()));
            auto item=games.at(i).toObject(),c=item["cover"].toObject(),lite=records.at(i)["cover"]["pack"].toObject();
            bool useSmall=false;
            auto resolve=[&](QString key){
                QString rel=c[key].toString();if(rel.isEmpty()||c["status"]!="ok")return QString();
                if(files.contains(rel))return rel;
                auto file=base+"/site/"+rel;
                static const QRegularExpression safe(R"(^lite/[A-Za-z0-9_-]+\.(?:thumb|full)\.webp$)");
                auto candidate=lite[key].toString();
                if(pack!="auto"&&safe.match(candidate).hasMatch()&&QFileInfo::exists(base+"/data/"+candidate)){
                    file=base+"/data/"+candidate;useSmall=true;
                }
                if(!QFileInfo::exists(file))return QString();
                add(rel,file);return rel;
            };
            auto thumb=resolve("thumb"),full=pack=="mini"&&!thumb.isEmpty()?thumb:resolve("full");
            if(thumb.isEmpty())thumb=full;
            if(full.isEmpty())full=thumb;
            if(!full.isEmpty()){
                ++covered;
                if(useSmall){
                    bool tiny=thumb==full;
                    c["width"]=lite[tiny?"thumbWidth":"width"].toInt(c["width"].toInt());
                    c["height"]=lite[tiny?"thumbHeight":"height"].toInt(c["height"].toInt());
                }
            }else{
                if(c["status"]=="ok")++unavailable;
                c={{"status","missing"},{"width",0},{"height",0}};
            }
            c["thumb"]=thumb;c["full"]=full;item["cover"]=c;games.replace(i,item);
        }
        for(auto number:viewer["profile"].toObject()["qr"].toArray()){
            auto name=QString("assets/qq-")+number.toString()+".png";add(name,base+"/site/"+name);
        }
        viewer["games"]=games;
        write(temp+"/games.js",payload(viewer));add("data/games.js",temp+"/games.js");
    }
    // Publish completed artifacts only. Downloads can reject a probe or its deletion.
    static bool copyNew(const QString &source,const QString &target,DWORD &error){
        if(CopyFileW(QDir::toNativeSeparators(source).toStdWString().c_str(),QDir::toNativeSeparators(target).toStdWString().c_str(),TRUE))return true;
        error=GetLastError();
        return false;
    }
    DWORD deliver(const QString &source,const QString &directory,QStringList &renamed,bool newFile){
        const QFileInfo info(source);
        const auto name=info.fileName();
        auto target=QDir::toNativeSeparators(QDir(directory).filePath(name)).toStdWString();
        DWORD error=0;
        if(copyNew(source,QDir(directory).filePath(name),error))return ERROR_SUCCESS;
        if(error!=ERROR_FILE_EXISTS&&error!=ERROR_ALREADY_EXISTS&&GetFileAttributesW(target.c_str())==INVALID_FILE_ATTRIBUTES)return error;
        const auto altName=info.completeBaseName()+"-"+QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss-zzz")+"."+info.suffix();
        auto alt=QDir::toNativeSeparators(QDir(directory).filePath(altName)).toStdWString();
        if(!copyNew(source,QDir(directory).filePath(altName),error))return error;
        if(newFile||!MoveFileExW(alt.c_str(),target.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))renamed<<altName;
        return ERROR_SUCCESS;
    }
    Obj publish(const Obj &db,const Obj &settings,const QString &password,const Obj &options={}){
        const bool plain=options["publicPackage"].toBool();
        const bool newFile=plain||options["saveAs"].toBool();
        auto title=options["fileName"].toString().trimmed();
        if(title.endsWith(".mmcards",Qt::CaseInsensitive))title.chop(8);
        if(newFile){
            static const QRegularExpression invalid(R"([<>:"/\\|?*\x00-\x1f])");
            require(!title.isEmpty()&&title.size()<=120&&!invalid.match(title).hasMatch()&&!title.endsWith('.'),"请填写有效文件名，不能含路径或特殊符号。");
        }
        const auto stamp=QDate::currentDate().toString("yyyy-MM-dd");
        if(output.isEmpty())output=defaultExportDir(base);
        output=QDir::cleanPath(QDir::fromNativeSeparators(output));
        require(QDir::isAbsolutePath(output),"请输入完整导出路径");
        QString fallback;
        DWORD copyError=0;
        const auto destination=output;
        QTemporaryDir temp(home+"/publish-XXXXXX");
        require(temp.isValid(),"无法创建临时目录");
        report(3,"生成公开游戏资料");
        auto pack=viewerSettings(settings)["pack"].toString();
        auto view=publicData(db,settings);
        prepare(view,db["games"].toArray(),temp.path(),pack,5,pack=="auto"?13:24);
        if(pack=="auto"&&fileBytes>50000000){
            prepare(view,db["games"].toArray(),temp.path(),"lite",18,6);
            if(fileBytes>50000000)prepare(view,db["games"].toArray(),temp.path(),"mini",24,5);
        }
        report(38,plain?"整理卡片与封面":"加密公开卡片与封面");
        const auto name=(newFile?title:"猫猫游戏库-游戏卡片-"+stamp)+".mmcards";
        const auto file=QDir(temp.path()).filePath(name);
        write(file,cards::pack(files,password,plain));
        QString patch;
        if(!plain&&!options["deltaBase"].toString().isEmpty()){
            report(70,"比较上一版，生成加密增量包");
            patch=delta::generate(options["deltaBase"].toString(),file,password);
        }
        report(90,"保存卡片包");
        QStringList renamed;
        if(!QFileInfo(destination).isDir())QDir().mkpath(destination);
        copyError=deliver(file,destination,renamed,newFile||!patch.isEmpty());
        if(copyError){
            fallback=destination;
            output=QDir(QDir::cleanPath(defaultExportDir(base))).filePath("另存-"+QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss-zzz"));
            require(QDir().mkpath(output),"无法建立备用导出目录");
            require(deliver(file,output,renamed,newFile)==ERROR_SUCCESS,"无法将文件复制到备用导出目录");
        }
        Arr exported{renamed.isEmpty()?name:renamed.first()};
        if(!patch.isEmpty()){
            QStringList alternatives;
            require(deliver(patch,output,alternatives,false)==ERROR_SUCCESS&&alternatives.isEmpty(),
                "完整包已保存，但增量包写入失败，请换一个可写目录。");
            exported.append(QFileInfo(patch).fileName());
        }
        report(100,"导出完成");
        return {{"files",exported},{"fallback",fallback},{"copyError",int(copyError)},
                {"alternate",renamed.join("、")},{"output",output},{"count",int(db["games"].toArray().size())},
                {"covered",covered},{"unavailable",unavailable},{"mode","cards"}};
    }
};
}
