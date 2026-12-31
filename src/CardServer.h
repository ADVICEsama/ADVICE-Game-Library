#pragma once
#include <QtCore>
#ifdef Q_OS_ANDROID
#include <QJniObject>
#else
#include <QtNetwork>
#endif

namespace cardserver {
inline constexpr int limit=97*1024*1024;
inline QString baseAddress(QString input){
    input=input.trimmed();
    if(!input.contains("://"))input.prepend("https://");
    QUrl u(input,QUrl::StrictMode);
    if(!u.isValid()||u.scheme()!="https"||u.host().isEmpty()||u.port()==0||u.hasQuery()||
       u.hasFragment()||u.authority().contains('@')||input.size()>1024||input.contains('\\'))
        throw QStringLiteral("请输入 HTTPS 服务器地址，可带端口和路径，请勿包含账号、参数或片段。");
    return u.adjusted(QUrl::StripTrailingSlash|QUrl::NormalizePathSegments).toString(QUrl::FullyEncoded);
}
inline QString stamp(const QString &cache){
    QFileInfo f(cache);
    return QString::number(f.size())+"-"+QString::number(f.lastModified().toMSecsSinceEpoch());
}
// Runs only on Reader's worker thread. Never follow a redirect carrying credentials.
inline QByteArray fetch(QString base,QString login,QString digest){
    const auto url=base+"/v1/cards";
    const auto json=QJsonDocument(QJsonObject{{"password",login},{"sha256",digest},{"delta",digest.isEmpty()?0:1}}).toJson(QJsonDocument::Compact);
    QByteArray bytes;
    int status=0;
#ifdef Q_OS_ANDROID
    QTemporaryFile temp;
    if(!temp.open())throw QStringLiteral("无法创建下载缓存");
    temp.close();
    status=QJniObject::callStaticMethod<jint>("cn/maomao/library/viewer/RemoteImage","postCards",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)I",
        QJniObject::fromString(url).object<jstring>(),QJniObject::fromString(QString::fromUtf8(json)).object<jstring>(),
        QJniObject::fromString(temp.fileName()).object<jstring>());
    if(status==200){
        if(!temp.open()||temp.size()>limit)throw QStringLiteral("无法读取下载缓存");
        bytes=temp.readAll();
    }
#else
    QNetworkAccessManager manager;
    QNetworkRequest req{QUrl(url)};
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::ManualRedirectPolicy);
    req.setHeader(QNetworkRequest::ContentTypeHeader,"application/json");
    req.setRawHeader("Accept-Encoding","identity");
    req.setTransferTimeout(15000);
    auto reply=manager.post(req,json);
    reply->setReadBufferSize(512*1024);
    QEventLoop loop;
    QTimer deadline;
    deadline.setSingleShot(true);
    QObject::connect(&deadline,&QTimer::timeout,reply,&QNetworkReply::abort);
    QObject::connect(reply,&QNetworkReply::finished,&loop,&QEventLoop::quit);
    bool over=false;
    auto consume=[&]{
        if(reply->header(QNetworkRequest::ContentLengthHeader).toLongLong()>limit||
           reply->bytesAvailable()>limit-bytes.size()){
            over=true;if(!reply->isFinished())reply->abort();
        }else if(reply->isOpen())bytes+=reply->readAll();
    };
    QObject::connect(reply,&QIODevice::readyRead,&loop,consume);
    deadline.start(120000);
    if(!reply->isFinished())loop.exec();
    consume();
    status=reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if(over)status=413;
    else if(reply->error()!=QNetworkReply::NoError&&status<400)status=0;
#endif
    if(status==204&&!digest.isEmpty())return {};
    if(status==401||status==403)throw QStringLiteral("服务器拒绝登录，请检查访问密码。");
    if(status==413)throw QStringLiteral("卡片包超过 97 MiB 的下载上限。");
    if(status==429)throw QStringLiteral("登录过于频繁，请稍后再试。");
    if(!status)throw QStringLiteral("连接未完成，请检查网络、服务器地址和 HTTPS 证书。");
    if(status!=200||!bytes.startsWith("MMCARDS1"))
        throw QStringLiteral("服务器未返回有效卡片包（HTTP %1），请核对服务地址。").arg(status);
    return bytes;
}
}
