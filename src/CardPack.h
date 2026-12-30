#pragma once
#include <QtCore>
#ifdef Q_OS_WIN
#include <windows.h>
#include <bcrypt.h>
#include <dpapi.h>
#else
#include <QJniObject>
#include <QJniEnvironment>
#endif
namespace cards {
constexpr int limit=96*1024*1024, chunk=512*1024;
using Index=QHash<QString,QByteArray>;
inline void ensure(bool v){if(!v)throw QStringLiteral("口令不正确或卡片包已损坏，原资料未更改。");}
inline QByteArray number(quint32 n){n=qToBigEndian(n);return QByteArray(reinterpret_cast<const char*>(&n),4);}
inline bool valid(const QString &path){
    static const QRegularExpression rule(R"(\A(data/games\.js|assets/qq-[0-9]+\.png|media/(thumb|full|lite)/[A-Za-z0-9_-]+\.(webp|png|jpg|jpeg))\z)");
    return rule.match(path).hasMatch();
}
// MMCARDS1 | salt(16) | clear length(u32 BE) | chunks of ciphertext followed by GCM tag(16).
// Fresh salt derives a separate key for every export. Nonce = 8 zero bytes + chunk index.
#ifdef Q_OS_WIN
struct Cipher{
    BCRYPT_ALG_HANDLE aes=nullptr,sha=nullptr;
    BCRYPT_KEY_HANDLE key=nullptr;
    ~Cipher(){if(key)BCryptDestroyKey(key);if(aes)BCryptCloseAlgorithmProvider(aes,0);if(sha)BCryptCloseAlgorithmProvider(sha,0);}
    void init(QByteArray password,QByteArray salt,QByteArray *local){
        BYTE raw[32];
        auto clean=qScopeGuard([&]{SecureZeroMemory(raw,sizeof raw);});
        if(local&&!local->isEmpty()){
            ensure(local->size()==32);
            memcpy(raw,local->constData(),32);
        }else{
            ensure(BCryptOpenAlgorithmProvider(&sha,BCRYPT_SHA256_ALGORITHM,nullptr,BCRYPT_ALG_HANDLE_HMAC_FLAG)>=0);
            ensure(BCryptDeriveKeyPBKDF2(sha,PUCHAR(password.data()),ULONG(password.size()),PUCHAR(salt.data()),16,600000,raw,32,0)>=0);
            if(local)*local=QByteArray(reinterpret_cast<char*>(raw),32);
        }
        ensure(BCryptOpenAlgorithmProvider(&aes,BCRYPT_AES_ALGORITHM,nullptr,0)>=0);
        ensure(BCryptSetProperty(aes,BCRYPT_CHAINING_MODE,(PUCHAR)BCRYPT_CHAIN_MODE_GCM,sizeof(BCRYPT_CHAIN_MODE_GCM),0)>=0);
        ensure(BCryptGenerateSymmetricKey(aes,&key,nullptr,0,raw,32,0)>=0);
    }
    QByteArray run(bool seal,QByteArray data,QByteArray aad,QByteArray iv){
        const ULONG len=ULONG(data.size()-(seal?0:16));
        QByteArray out(len+(seal?16:0),Qt::Uninitialized);
        BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
        BCRYPT_INIT_AUTH_MODE_INFO(info);
        info.pbNonce=PUCHAR(iv.data());info.cbNonce=12;
        info.pbAuthData=PUCHAR(aad.data());info.cbAuthData=ULONG(aad.size());
        info.pbTag=PUCHAR((seal?out:data).data()+len);info.cbTag=16;
        ULONG written=0;
        auto fn=seal?BCryptEncrypt:BCryptDecrypt;
        ensure(fn(key,PUCHAR(data.data()),len,&info,nullptr,0,PUCHAR(out.data()),len,&written,0)>=0&&written==len);
        return out;
    }
};
#else
struct Cipher{
    QJniObject key;
    void init(QByteArray password,QByteArray salt,QByteArray *local){
        if(local&&!local->isEmpty()){
            ensure(local->size()==32);
            key=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/CardCrypto","restore","(Ljava/lang/String;)Ljavax/crypto/SecretKey;",
                QJniObject::fromString(QString::fromLatin1(local->toBase64())).object<jstring>());
            ensure(key.isValid());return;
        }
        key=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/CardCrypto","derive","(Ljava/lang/String;Ljava/lang/String;)Ljavax/crypto/SecretKey;",
            QJniObject::fromString(QString::fromLatin1(password)).object<jstring>(),QJniObject::fromString(QString::fromLatin1(salt.toBase64())).object<jstring>());
        ensure(key.isValid());
        if(local){
            auto bytes=key.callObjectMethod("getEncoded","()[B");ensure(bytes.isValid());
            auto a=bytes.object<jbyteArray>();QJniEnvironment env;ensure(env->GetArrayLength(a)==32);
            local->resize(32);env->GetByteArrayRegion(a,0,32,reinterpret_cast<jbyte*>(local->data()));
        }
    }
    QByteArray run(bool seal,const QByteArray &data,const QByteArray &aad,const QByteArray &iv){
        QJniEnvironment env;
        auto input=env->NewByteArray(data.size());ensure(input);
        env->SetByteArrayRegion(input,0,data.size(),reinterpret_cast<const jbyte*>(data.constData()));
        auto value=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/CardCrypto",seal?"seal":"open","(Ljavax/crypto/SecretKey;[BLjava/lang/String;Ljava/lang/String;)[B",
            key.object(),input,QJniObject::fromString(QString::fromLatin1(aad.toBase64())).object<jstring>(),QJniObject::fromString(QString::fromLatin1(iv.toBase64())).object<jstring>());
        env->DeleteLocalRef(input);ensure(value.isValid());
        auto bytes=value.object<jbyteArray>();
        QByteArray result(env->GetArrayLength(bytes),Qt::Uninitialized);
        env->GetByteArrayRegion(bytes,0,result.size(),reinterpret_cast<jbyte*>(result.data()));
        return result;
    }
};
#endif
// Local credentials are never included in a shared card file.
inline QByteArray protect(QByteArray input,bool wrap){
#ifdef Q_OS_WIN
    DATA_BLOB src{DWORD(input.size()),reinterpret_cast<BYTE*>(input.data())},dst{};
    BOOL ok=wrap?CryptProtectData(&src,L"MaoMao",nullptr,nullptr,nullptr,CRYPTPROTECT_UI_FORBIDDEN,&dst)
                :CryptUnprotectData(&src,nullptr,nullptr,nullptr,nullptr,CRYPTPROTECT_UI_FORBIDDEN,&dst);
    if(!ok)return {};
    QByteArray data(reinterpret_cast<char*>(dst.pbData),dst.cbData);
    SecureZeroMemory(dst.pbData,dst.cbData);LocalFree(dst.pbData);
    return data;
#else
    auto value=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/LocalVault","protect","(Ljava/lang/String;Z)Ljava/lang/String;",
        QJniObject::fromString(QString::fromLatin1(input.toBase64())).object<jstring>(),jboolean(wrap));
    return value.isValid()?QByteArray::fromBase64(value.toString().toLatin1()):QByteArray();
#endif
}
inline QByteArray crypt(bool seal,const QByteArray &source,const QString &pass,QByteArray *local=nullptr){
    QByteArray header="MMCARDS1";
    if(seal){
        QByteArray salt(16,Qt::Uninitialized);
        for(int i=0;i<4;++i)qToBigEndian(QRandomGenerator::system()->generate(),salt.data()+i*4);
        header+=salt+number(source.size());
    }else{
        ensure(source.startsWith(header)&&source.size()>=28);
        header=source.left(28);
    }
    const auto len=qFromBigEndian<quint32>(header.constData()+24);
    ensure(len&&len<=limit&&((local&&local->size()==32)||(pass.size()>=4&&pass.size()<=128)));
    const int size=int(len)+28+16*((int(len)+chunk-1)/chunk);
    ensure(seal||source.size()==size);
    Cipher cipher;
    cipher.init(pass.normalized(QString::NormalizationForm_C).toUtf8().toHex(),header.mid(8,16),local);
    QByteArray result;
    result.reserve(seal?size:len);
    if(seal)result+=header;
    for(int at=0,i=0;at<int(len);at+=chunk,++i){
        auto count=qMin(chunk,int(len)-at);
        auto index=number(i);
        result+=cipher.run(seal,source.mid(seal?at:28+at+16*i,count+(seal?0:16)),header+index,QByteArray(8,0)+index);
    }
    return result;
}
// Public files are a distinct, opt-in format. The digest detects transfer damage only.
inline QByteArray publicFile(const QByteArray &plain){
    return "MMPUBLIC"+QCryptographicHash::hash(plain,QCryptographicHash::Sha256)+plain;
}
inline QByteArray pack(const QMap<QString,QString> &files,const QString &pass,bool publishPublic=false){
    if(!publishPublic&&(pass.trimmed().size()<4||pass.size()>128))throw QStringLiteral("请设置 4 至 128 个字符的卡片包口令。");
    QByteArray plain;
    for(auto it=files.cbegin();it!=files.cend();++it){
        QFile file(it.value());auto name=it.key().toUtf8();
        ensure(valid(it.key())&&file.open(QIODevice::ReadOnly)&&file.size()>0&&name.size()<=250);
        if(plain.size()+file.size()+name.size()+8>limit)throw QStringLiteral("卡片包超过 96 MiB，请使用精简画质。");
        auto data=file.readAll();ensure(data.size()==file.size());
        plain+=number(name.size())+number(data.size())+name;
        plain+=data;
    }
    return publishPublic?publicFile(plain):crypt(true,plain,pass);
}
inline Index unpack(const QByteArray &bytes,const QString &pass,QByteArray *local=nullptr){
    QByteArray raw;
    if(bytes.startsWith("MMPUBLIC")){
        ensure(bytes.size()>40&&bytes.size()<=limit+40);
        raw=bytes.mid(40);
        ensure(QCryptographicHash::hash(raw,QCryptographicHash::Sha256)==bytes.mid(8,32));
    }else raw=crypt(false,bytes,pass,local);
    Index items;
    for(int p=0;p<raw.size();){
        ensure(raw.size()-p>=8&&items.size()<30000);
        auto n=qFromBigEndian<quint32>(raw.constData()+p),len=qFromBigEndian<quint32>(raw.constData()+p+4);p+=8;
        ensure(n>0&&n<=250&&len>0&&len<=limit&&n+len<=raw.size()-p);
        auto name=QString::fromUtf8(raw.constData()+p,n);p+=n;
        ensure(valid(name)&&!items.contains(name));
        items.insert(name,raw.mid(p,len));p+=len;
    }
    ensure(items.contains("data/games.js"));
    return items;
}
}
