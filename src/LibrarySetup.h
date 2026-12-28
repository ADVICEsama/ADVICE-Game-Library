#pragma once
#ifndef Q_MOC_RUN
#include "Store.h"
#include <QtConcurrent>
#include <shobjidl.h>
#include <wrl/client.h>
#include <QQmlApplicationEngine>
#include <QQmlContext>

#endif
class LibrarySetup final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString recent READ recent CONSTANT)
    Q_PROPERTY(QString suggested READ suggested CONSTANT)
public:
    QString selected,incoming;
    bool viewing=false;
    Q_INVOKABLE bool enterViewer(const QList<QUrl> &urls){
        if(working||viewing)return false;
        if(!urls.isEmpty()){
            const auto url=urls.first();
            const QFileInfo path(url.toLocalFile());
            if(urls.size()!=1||!url.isLocalFile()||!url.host().isEmpty()
               ||path.suffix().compare("mmcards",Qt::CaseInsensitive)||!path.isFile()||!path.isReadable()){
                emit failed("请拖入一个可读取的本地 .mmcards 文件");return false;
            }
            incoming=path.absoluteFilePath();
        }
        viewing=true;emit ready();return true;
    }
    bool working=false;
    QString recent()const{return QSettings("MaoMaoOpen","Libraries").value("recent").toString();}
    QString suggested()const{return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)+"/MaoMaoLibraries";}
    Q_INVOKABLE QString browse(QString current){
        const auto init=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
        const auto cleanup=qScopeGuard([&]{if(SUCCEEDED(init))CoUninitialize();});
        using Microsoft::WRL::ComPtr;
        ComPtr<IFileOpenDialog> picker;
        if(FAILED(CoCreateInstance(CLSID_FileOpenDialog,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&picker)))){
            return current;
        }
        FILEOPENDIALOGOPTIONS flags=0;
        picker->GetOptions(&flags);
        picker->SetOptions(flags|FOS_PICKFOLDERS|FOS_FORCEFILESYSTEM|FOS_PATHMUSTEXIST|FOS_DONTADDTORECENT);
        picker->SetTitle(L"选择游戏库文件夹");
        picker->SetOkButtonLabel(L"选择此文件夹");
        ComPtr<IShellItem> initial,chosen;
        const auto path=QDir::toNativeSeparators(current).toStdWString();
        if(SUCCEEDED(SHCreateItemFromParsingName(path.c_str(),nullptr,IID_PPV_ARGS(&initial))))picker->SetFolder(initial.Get());
        if(FAILED(picker->Show(GetActiveWindow()))||FAILED(picker->GetResult(&chosen)))return current;
        PWSTR file=nullptr;
        if(FAILED(chosen->GetDisplayName(SIGDN_FILESYSPATH,&file)))return current;
        const auto result=QString::fromWCharArray(file);CoTaskMemFree(file);return result;
    }

#ifndef Q_MOC_RUN
    static void validate(const QString &path){
        auto db=native::json(path+"/data/games.json").object();
        native::require(!QUuid(db["libraryId"].toString()).isNull(),"旧库请使用「复制旧库」，原目录不会被修改。");
        auto data=native::Store(path).perform("games",{});
        native::require(data["games"].isArray()&&!db["sources"].toObject().isEmpty(),"资料格式不正确");
    }
    // Publish the new directory only after all required files are ready.
    static QString prepare(int mode,QString path,QString title,QString source={}){
        using namespace native;
        path=QDir::cleanPath(QDir::fromNativeSeparators(path.trimmed()));
        require(QDir::isAbsolutePath(path),"请选择完整的游戏库路径");
        if(mode==1){validate(path);return path;}
        require(mode==0||mode==2||mode==3,"操作无效");
        title=title.simplified();
        require(!title.isEmpty()&&title.size()<=32&&!title.endsWith('.')&&!title.contains(QRegularExpression("[\\\\/:*?\"<>|]")),"请输入合法的库名，最多 32 个字");
        const auto target=path+"/"+title;
        require(!QFileInfo::exists(target),"同名目录已存在，请换一个名字，或选择「打开已有」。");
        Obj db{{"schemaVersion",2},{"nextId",1},{"games",Arr{}},{"sources",Obj{
            {"S1",Obj{{"label","非Galgame游戏"}}},{"S2",Obj{{"label","Galgame游戏"}}},{"S3",Obj{{"label","离线游戏"}}}}}};
        if(mode==2){
            source=QDir::cleanPath(QDir::fromNativeSeparators(source.trimmed()));
            require(QDir::isAbsolutePath(source)&&QFileInfo(source).isDir(),"请选择包含 data 文件夹的旧库根目录");
            auto parent=QFileInfo(source).canonicalFilePath()+"/";
            require(!(target+"/").startsWith(parent,Qt::CaseInsensitive),"请将新库保存在原库之外");
            db=json(source+"/data/games.json").object();
            require(db["games"].isArray()&&db["sources"].isObject(),"原库缺少游戏或来源");
        }
        require(QDir().mkpath(path),"无法创建目录，请检查保存位置");
        QTemporaryDir staging(path+"/.create-XXXXXX");
        require(staging.isValid(),"无法写入该文件夹");
        auto tmp=staging.path();
        if(mode==2){
            QSet<QString> seen;
            const QRegularExpression media("^media/(thumb|full)/[\\w-]+\\.webp$");
            const QRegularExpression lite("^lite/[\\w-]+\\.(thumb|full)\\.webp$");
            for(auto item:db["games"].toArray()){
                const auto c=item.toObject()["cover"].toObject();
                const auto pack=c["pack"].toObject();
                for(auto ref:{c["thumb"],c["full"],pack["thumb"],pack["full"]}){
                    auto key=ref.toString();
                    if(key.isEmpty()||seen.contains(key))continue;
                    require(media.match(key).hasMatch()||lite.match(key).hasMatch(),"封面路径异常，已停止复制");
                    const auto rel=(key.startsWith("lite/")?"/data/":"/site/")+key;
                    QFileInfo f(source+rel);
                    require(f.isFile()&&!f.isSymLink()&&f.canonicalFilePath().startsWith(QFileInfo(source).canonicalFilePath()+"/",Qt::CaseInsensitive),"封面缺失或路径无效 "+key);
                    require(QDir().mkpath(QFileInfo(tmp+rel).absolutePath())&&QFile::copy(f.filePath(),tmp+rel),"无法复制 "+key);
                    seen.insert(key);
                }
            }
        }
        db["libraryId"]=QUuid::createUuid().toString(QUuid::WithoutBraces);
        db["facets"]=facets(db["games"].toArray());db["updatedAt"]=now();
        Obj settings{{"profile",Obj{{"title",title}}}};
        write(tmp+"/data/games.json",compact(db));
        write(tmp+"/data/settings.json",compact(settings));
        auto viewer=publicData(db,settings);viewer["localPreview"]=true;
        write(tmp+"/site/data/games.js",payload(viewer));
        if(mode==3){
            Arr entries;
            int i=0;
            for(QString name:{"星港来信","纸飞机的夏天","云海列车"}){
                entries.append(Obj{{"name",name},{"legacyId",QString::number(++i)},{"source","S1"},
                    {"summary","虚构示例作品，可编辑或删除。"},{"genres",Arr{"ADV"}}});
            }
            Store(tmp).perform("games/add",{{"entries",entries}});
        }
        validate(tmp);
        require(QDir().rename(tmp,target),"无法完成建库，目标位置已被占用");
        staging.setAutoRemove(false);
        return target;
    }
#endif
    Q_INVOKABLE void start(int mode,QString path,QString title,QString source){
        if(working)return;
        working=true;
        auto watcher=new QFutureWatcher<QStringList>(this);
        connect(watcher,&QFutureWatcher<QStringList>::finished,this,[this,watcher]{
            auto result=watcher->result();watcher->deleteLater();working=false;
            if(result[0].isEmpty()){emit failed(result[1]);return;}
            selected=result[0];if(!QCoreApplication::arguments().contains("--qa-first-run"))QSettings("MaoMaoOpen","Libraries").setValue("recent",selected);emit ready();
        });
        watcher->setFuture(QtConcurrent::run([=]()->QStringList{
            try{return {prepare(mode,path,title,source)};}catch(const QString &e){return {QString(),e};}
            catch(...){return {QString(),"无法打开游戏库，请检查路径或磁盘空间"};}
        }));
    }
signals:
    void ready();
    void failed(QString error);
    void canceled();
};
