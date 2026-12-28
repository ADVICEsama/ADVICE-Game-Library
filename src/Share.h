#pragma once
#include <QObject>
#include <QImage>
#include <QThreadPool>
#include <QVariantMap>
#include <functional>
#include <atomic>

class QQmlApplicationEngine;
class PosterPreview;
class Share final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool opened MEMBER opened NOTIFY changed)
    Q_PROPERTY(bool busy MEMBER busy NOTIFY changed)
    Q_PROPERTY(QString message MEMBER message NOTIFY changed)
    Q_PROPERTY(QString preview MEMBER preview NOTIFY changed)
    Q_PROPERTY(bool android READ android CONSTANT)
    Q_PROPERTY(bool batch READ isBatch NOTIFY changed)
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(int pages READ pages NOTIFY changed)
    Q_PROPERTY(int page MEMBER page NOTIFY changed)
    Q_PROPERTY(int done MEMBER done NOTIFY changed)
    Q_PROPERTY(bool exporting MEMBER exporting NOTIFY changed)
    Q_PROPERTY(QString destination MEMBER destination NOTIFY changed)
    QList<QVariantMap> original,ordered;
    QVariantMap drives;
    Q_PROPERTY(bool split MEMBER split NOTIFY changed)
    bool split=false;
    int page=0,per=4,done=0;
    bool exporting=false;
    QString destination;
    std::atomic<int> generation{0};
    QImage cover(const QVariantMap &game) const;
    void beginPicture(QVariantMap game,QVariantMap drives,bool direct);
    void renderPage();
    void writePages(bool save,QString folder);
    bool opened=false,busy=false;
    QString message,preview,filename;
    QByteArray png;
    PosterPreview *provider;
    QThreadPool jobs;
public:
    explicit Share(QQmlApplicationEngine &engine);
    ~Share() override;
    std::function<QImage(const QString &)> readCard,readOnline;
    bool android() const;
    Q_INVOKABLE void show(QVariantMap game,QVariantMap drives);
    bool isBatch() const{return !original.isEmpty();}
    int total() const{return int(ordered.size());}
    int pages() const{return (total()+per-1)/per;}
    Q_INVOKABLE void showBatch(QVariantList games,QVariantMap links);
    Q_INVOKABLE void configure(int size,int sort,bool includeText,bool qr,bool code);
    Q_INVOKABLE void turn(int index);
    Q_INVOKABLE void exportAll(bool save);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void reveal();
    Q_INVOKABLE void shareNow(QVariantMap game,QVariantMap drives);
    Q_INVOKABLE void close();
    QVariantMap originalDrives;
    Q_INVOKABLE void output(bool save);
#if defined(Q_OS_WIN) && defined(POSTER_FIXTURE)
    int check(const QString &dir);
#endif
signals:
    void changed();
};
