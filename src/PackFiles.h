#pragma once
#include "MobileCards.h"
#include <QThread>
#include <QTimer>
#ifdef Q_OS_WIN
#include <commdlg.h>
#endif

// A password operation owns its input file, independent of the library open in the UI.
class PackFiles final:public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy MEMBER busy NOTIFY changed)
    Q_PROPERTY(bool locked MEMBER locked NOTIFY changed)
    Q_PROPERTY(QString name MEMBER name NOTIFY changed)
    Q_PROPERTY(QString error MEMBER error NOTIFY changed)
    Q_PROPERTY(bool done MEMBER done NOTIFY changed)
    bool busy=false,locked=false,done=false;
    QString name,path,error;
    QThread *job=nullptr;
#ifdef Q_OS_ANDROID
    QTimer timer;
    QTemporaryDir temp;
    QString localFile()const{return temp.filePath("input.mmcards");}
    void picker(const QString &input){
        busy=true;emit changed();
        QJniObject::callStaticMethod<void>("cn/maomao/library/viewer/ViewerActivity","editDocument",
            "(Ljava/lang/String;Ljava/lang/String;)V",QJniObject::fromString(input).object<jstring>(),
            QJniObject::fromString("游戏卡片-"+QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss")+".mmcards").object<jstring>());
        timer.start(250);
    }
#endif
    void inspect(QString target){
        reset();busy=true;emit changed();
        auto result=std::make_shared<QString>();
        auto label=std::make_shared<QString>();
        auto header=std::make_shared<QByteArray>();
#ifdef Q_OS_ANDROID
        const auto source=localFile();
#else
        const auto source=target;
#endif
        job=QThread::create([=]{
#ifdef Q_OS_ANDROID
            if(!QJniObject::callStaticMethod<jboolean>("cn/maomao/library/viewer/ViewerActivity","copyPack",
                "(Ljava/lang/String;Ljava/lang/String;)Z",QJniObject::fromString(target).object<jstring>(),
                QJniObject::fromString(source).object<jstring>())){*result="无法读取文件，请先下载到本机。";return;}
            *label=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","documentName",
                "(Ljava/lang/String;)Ljava/lang/String;",QJniObject::fromString(target).object<jstring>()).toString();
#else
            *label=QFileInfo(target).fileName();
#endif
            QFile file(source);
            if(!file.open(QIODevice::ReadOnly)||file.size()>97*1024*1024||file.size()<41){
                *result="请选择可读取的 .mmcards 文件。";return;
            }
            *header=file.read(8);
            if(*header!="MMCARDS1"&&*header!="MMPUBLIC")*result="这不是可分享的 .mmcards 文件。";
        });
        connect(job,&QThread::finished,this,[this,target,label,header,result]{
            job->deleteLater();job=nullptr;busy=false;error=*result;
            if(error.isEmpty()){name=label->isEmpty()?"已选卡片包":*label;path=target;locked=*header=="MMCARDS1";}
            emit changed();
        });
        job->start();
    }
public:
    PackFiles(){
#ifdef Q_OS_ANDROID
        connect(&timer,&QTimer::timeout,this,[this]{
            const auto value=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","takeEditResult","()Ljava/lang/String;").toString();
            if(value.isEmpty())return;
            timer.stop();busy=false;
            if(value.startsWith("content://")){inspect(value);return;}
            QFile::remove(temp.filePath("output.mmcards"));
            done=value=="ok";error=done?"":value=="cancel"?"已取消操作":"无法保存，请重新选择位置。";
            emit changed();
        });
#endif
    }
    ~PackFiles(){if(job){job->wait();delete job;}}
    Q_INVOKABLE void reset(){
        if(busy)return;
        path.clear();name.clear();error.clear();done=false;locked=false;
#ifdef Q_OS_ANDROID
        if(temp.isValid()){QFile::remove(localFile());QFile::remove(temp.filePath("output.mmcards"));}
#endif
        emit changed();
    }
    Q_INVOKABLE void select(){
        if(busy)return;
#ifdef Q_OS_ANDROID
        if(!temp.isValid()){error="无法创建临时目录";emit changed();return;}
        picker(":password");
#else
        wchar_t buf[32768]={};OPENFILENAMEW d{};d.lStructSize=sizeof(d);
        d.hwndOwner=GetActiveWindow();d.lpstrFile=buf;d.nMaxFile=32768;
        d.lpstrTitle=L"选择要管理密码的卡片包";
        d.lpstrFilter=L"游戏卡片 (*.mmcards)\0*.mmcards\0\0";
        d.Flags=OFN_FILEMUSTEXIST|OFN_NOCHANGEDIR;
        if(GetOpenFileNameW(&d))inspect(QString::fromWCharArray(buf));
#endif
    }
    static void convert(const QString &src,const QString &dst,bool expectedLocked,const QString &oldPass,const QString &newPass,bool plain){
        QFile input(src);
        if(!input.open(QIODevice::ReadOnly)||input.size()>97*1024*1024)throw QString("无法读取卡片包。");
        const auto bytes=input.readAll();
        input.close();
        if(!bytes.startsWith(expectedLocked?"MMCARDS1":"MMPUBLIC"))throw QString("文件已更改，请重新选择。");
        if(expectedLocked&&oldPass.isEmpty())throw QString("请输入原密码。");
        if(!expectedLocked&&plain)throw QString("这个文件已经免密。");
        if(!plain&&(newPass.trimmed().size()<4||newPass.size()>128))throw QString("新密码应为 4–128 个字符。");
        const auto files=cards::unpack(bytes,oldPass);
        mobile::write(dst,files,newPass,plain);
    }
    Q_INVOKABLE void apply(QString oldPass,QString newPass,bool plain,bool copy){
        if(busy||path.isEmpty()||done)return;
        error.clear();
#ifdef Q_OS_WIN
        QString src=path,dst=path;
        if(copy){
            wchar_t buf[32768]={};
            auto initial=QFileInfo(path).completeBaseName()+"-副本.mmcards";
            initial.left(32766).toWCharArray(buf);
            OPENFILENAMEW d{};d.lStructSize=sizeof(d);d.hwndOwner=GetActiveWindow();
            d.lpstrFile=buf;d.nMaxFile=32768;d.lpstrDefExt=L"mmcards";d.lpstrFilter=L"游戏卡片 (*.mmcards)\0*.mmcards\0\0";
            d.Flags=OFN_NOCHANGEDIR|OFN_PATHMUSTEXIST|OFN_OVERWRITEPROMPT;
            if(!GetSaveFileNameW(&d))return;
            dst=QString::fromWCharArray(buf);
            if(!dst.endsWith(".mmcards",Qt::CaseInsensitive)||QFileInfo(dst)==QFileInfo(src)){
                error="另存时请选择不同的 .mmcards 文件。";emit changed();return;
            }
        }
#else
        copy=true; // Document providers cannot guarantee atomic replacement.
        const QString src=localFile(),dst=temp.filePath("output.mmcards");
#endif
        busy=true;emit changed();
        auto result=std::make_shared<QString>();
        job=QThread::create([=,protectedFile=locked]{
            try{
                convert(src,dst,protectedFile,oldPass,newPass,plain);
            }catch(const QString &why){*result=why;}catch(...){*result="操作未完成，请检查文件和存储空间。";}
        });
        connect(job,&QThread::finished,this,[this,copy,dst,result]{
            job->deleteLater();job=nullptr;error=*result;busy=false;
#ifdef Q_OS_ANDROID
            if(error.isEmpty()&&copy){picker(dst);return;}
#endif
            done=error.isEmpty();emit changed();
        });
        job->start();
    }
signals:
    void changed();
};
