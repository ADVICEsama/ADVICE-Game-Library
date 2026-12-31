#pragma once
#include <QtCore>
#include <QtNetwork>
#include <QImageReader>
#include <QImageWriter>
#include <QClipboard>
#include <QGuiApplication>
#include <QDesktopServices>
#include <QTextDocument>
#include <QtConcurrent>
#include <windows.h>
#include <commdlg.h>
#include <shobjidl.h>
#include <wrl/client.h>
#include "Store.h"
#include "Import.h"
#include "NameOrder.h"

class Admin final:public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY changed)
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(int selected READ selected NOTIFY selection)
    Q_PROPERTY(int pending READ pending NOTIFY changed)
    Q_PROPERTY(int missing READ missing NOTIFY changed)
    Q_PROPERTY(int lowres READ lowres NOTIFY changed)
    Q_PROPERTY(QVariantMap settings MEMBER settings NOTIFY settingsChanged)
    Q_PROPERTY(QStringList sources MEMBER sources NOTIFY settingsChanged)
    Q_PROPERTY(QStringList sourceIds MEMBER sourceIds NOTIFY settingsChanged)
    Q_PROPERTY(QString status MEMBER status NOTIFY state)
    Q_PROPERTY(bool busy MEMBER busy NOTIFY state)
    Q_PROPERTY(bool simple READ simple CONSTANT)
    Q_PROPERTY(int motion READ motion CONSTANT)
    Q_PROPERTY(bool ready MEMBER ready NOTIFY state)
    struct Row{QJsonObject data;QString id,name,serial,keywords,src,thumb,tags,sourceLine,tagLine,created;bool pending,low;int tone=0,number;double rating;};
    QList<Row> games;
    QHash<QString,int> firstByNumber;
    QList<int> nameRank;
    QList<int> rows;
    QSet<QString> picks;
    QStringList facets;
    QHash<QString,quint32> ranks;
    Q_PROPERTY(QVariantMap choices MEMBER choices NOTIFY changed)
    QVariantMap choices;
    Q_PROPERTY(int matches READ matchCount NOTIFY changed)
    Q_PROPERTY(int pageNo READ pageNumber NOTIFY changed)
    int matchCount()const{return allRows.size();}
    int pageNumber()const{return pageIndex;}
    QList<int> allRows;
    int perPage=0,pageIndex=0;
    QList<int> pageRows(int page){
        if(!perPage){pageIndex=0;return allRows;}
        pageIndex=qBound(0,page,qMax(0,(int(allRows.size())-1)/perPage));
        return allRows.mid(pageIndex*perPage,perPage);
    }
    void showPage(int page){
        auto next=pageRows(page);
        // Sorting and full-page moves can update existing delegates in place.
        if(next.size()!=rows.size()){
            beginResetModel();rows=std::move(next);endResetModel();
        }else if(next!=rows){
            rows=std::move(next);
            emit dataChanged(index(0),index(int(rows.size())-1));
        }
        emit changed();
    }
    QString base,query,platform,source,status="正在打开本地游戏库…";
    QStringList sources,sourceIds;
    QVariantMap settings;
    int section=0,ordering=3,nPending=0,nMissing=0,nLow=0;
    bool busy=true,ready=false,testing;
    int translationSerial=0;
    QSharedPointer<native::Store> store;
    Q_PROPERTY(int discarded MEMBER discarded NOTIFY changed)
    int discarded=0;
    Q_PROPERTY(bool batchActive MEMBER batchActive NOTIFY state)
    bool batchActive=false;
    std::shared_ptr<std::atomic_bool> cancelBatch;
    Q_PROPERTY(QString lastExport MEMBER lastExport NOTIFY state)
    QString lastExport;
    Q_PROPERTY(QString pendingFolder MEMBER pendingFolder NOTIFY exportChanged)
    QString pendingFolder;
    QList<QUrl> pendingFiles;
    Q_INVOKABLE void copyExportFiles(){
        if(testing||pendingFolder.isEmpty()||pendingFiles.isEmpty())return;
        for(const auto &file:pendingFiles)if(!QFileInfo::exists(file.toLocalFile())){
            info("找不到已导出的文件，请重新导出");return;
        }
        auto mime=new QMimeData;
        mime->setUrls(pendingFiles);
        QGuiApplication::clipboard()->setMimeData(mime);
        QDesktopServices::openUrl(QUrl::fromLocalFile(pendingFolder));
        info("已复制文件，在目标文件夹按 Ctrl+V 粘贴即可");
    }
    Q_PROPERTY(QString exportFolder MEMBER exportFolder NOTIFY exportChanged)
    Q_PROPERTY(int exportPercent MEMBER exportPercent NOTIFY exportChanged)
    Q_PROPERTY(QString exportStage MEMBER exportStage NOTIFY exportChanged)
    QString exportFolder,exportStage;
    int exportPercent=0;
    bool exporting=false;
    Q_PROPERTY(QVariantMap health MEMBER health NOTIFY changed)
    QVariantMap health;
    QSet<QString> duplicates;
    QSettings prefs{QSettings::IniFormat,QSettings::UserScope,"MaoMaoOpen","NativeManager"};
    using Callback=std::function<void(QJsonObject)>;
    void info(QString msg,bool work=false){status=msg;busy=work;emit state();}
    void request(QString op,QByteArray,QJsonObject body,Callback callback,QString imagePath={}){
        auto watcher=new QFutureWatcher<QJsonObject>(this);
        connect(watcher,&QFutureWatcher<QJsonObject>::finished,this,[this,watcher,callback,op]{
            auto data=watcher->result();watcher->deleteLater();
            if(op=="export")exporting=false;
            if(data.contains("_error")){
                info(data["_error"].toString());
                if(op=="export")emit exportFailed();
                return;
            }
            callback(data);
        });
        native::ExportProgress progress;
        if(op=="export")progress=[self=QPointer<Admin>(this)](int n,QString stage){
            if(!self)return;
            QMetaObject::invokeMethod(self,[self,n,stage]{
                if(!self||!self->exporting||n<self->exportPercent)return;
                if(n==self->exportPercent&&stage==self->exportStage)return;
                self->exportPercent=n;self->exportStage=stage;emit self->exportChanged();
            },Qt::QueuedConnection);
        };
        watcher->setFuture(QtConcurrent::run([db=store,op,body,imagePath,dir=base,qa=testing,progress]()mutable{
            try{
                if(op=="local/drafts"){
                    QFile file(qa&&QFileInfo::exists(dir+"/data/test-workspace.json")?dir+"/data/test-workspace.json":dir+"/data/admin-workspace.json");
                    native::require(file.open(QIODevice::ReadOnly)&&file.size()<=32*1024*1024,"没有可读取的经典版工作区");
                    const auto state=QJsonDocument::fromJson(file.readAll()).object();
                    auto items=state["drafts"].toArray();
                    native::require(!items.isEmpty(),"经典管理端没有未入库草稿");
                    QHash<QString,QJsonObject> covers;
                    for(auto v:state["covers"].toArray()){
                        const auto pair=v.toArray();
                        if(pair.size()==2)covers.insert(pair[0].toVariant().toString(),pair[1]["prepared"].toObject());
                    }
                    auto cache=qa?dir:QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
                    for(int i=0;i<items.size();++i){
                        auto row=items[i].toObject();
                        for(auto k:{"imagePath","_cover","id","aiPending"})row.remove(k);
                        const auto key=row.take("key").toVariant().toString();
                        const auto prepared=covers.value(key);
                        if(!prepared.isEmpty()){
                            auto url=prepared["full"].toString(prepared["thumb"].toString());
                            native::require(url.startsWith("data:image/webp;base64,"),"旧稿封面格式无效，已取消导入");
                            auto bytes=QByteArray::fromBase64(url.section(',',1).toLatin1());
                            QBuffer buf(&bytes);buf.open(QIODevice::ReadOnly);
                            QImageReader reader(&buf);auto size=reader.size();
                            native::require(reader.format()=="webp"&&size.isValid()&&qint64(size.width())*size.height()<=60000000,"旧稿封面损坏，已取消导入");
                            auto path=cache+"/legacy-"+QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex()+".webp";
                            native::write(path,bytes);row["imagePath"]=path;
                        }
                        row["raw"]=i==0?state["text"].toString():QString();
                        items.replace(i,row);
                    }
                    return QJsonObject{{"items",items}};
                }
                if(!imagePath.isEmpty()){
                    QString issue;auto prepared=encodeImage(imagePath,&issue);
                    native::require(!prepared.isEmpty(),issue+"，请重新选图或撤销选图后保存");
                    body["_cover"]=prepared;
                }
                if(op=="games/add"&&body.take("_drafts").toBool()){
                    auto entries=body["entries"].toArray();
                    qsizetype total=0;
                    for(int i=0;i<entries.size();++i){
                        auto row=entries.at(i).toObject();
                        row.remove("_cover");row.remove("_coverFailure");
                        auto path=row["imagePath"].toString().trimmed();
                        if(path.isEmpty())continue;
                        // Some drafts received a URL in the local file slot. Never open it as a file.
                        if(auto remote=native::url(path);!remote.isEmpty()){
                            auto current=row["remoteCover"].toString();
                            if(current.isEmpty())row["remoteCover"]=remote;
                            else if(current!=remote)row["previewUrls"]=native::merge(native::words(row["previewUrls"]),{remote},81);
                            row.remove("imagePath");entries.replace(i,row);continue;
                        }
                        QString issue;auto cover=encodeImage(path,&issue);
                        if(cover.isEmpty()){
                            row["_coverFailure"]=QString("#%1 · %2，请重新选图或撤销选图").arg(row["legacyId"].toVariant().toString(),issue);
                            entries.replace(i,row);continue;
                        }
                        total+=QJsonDocument(cover).toJson(QJsonDocument::Compact).size();
                        native::require(total<=64*1024*1024,"图片总量过大，请分组保存");
                        row["_cover"]=cover;entries.replace(i,row);
                    }
                    body["entries"]=entries;
                }
                return db->perform(op,body,progress);
            }catch(const QString &error){return QJsonObject{{"_error",error}};}
            catch(...){return QJsonObject{{"_error","操作失败，请检查本地文件和剩余空间"}};}
        }));
    }
    void prepareNameOrder(){
        if(nameRank.size()!=games.size())nameRank=catalogNameRanks(games);
    }
    void rebuild(const QList<Row> *previous=nullptr,bool reset=false){
        QList<int> rows;rows.reserve(games.size());
        const auto parts=query.toCaseFolded().simplified().split(' ',Qt::SkipEmptyParts);
        for(int i=0;i<games.size();++i){
            const auto &g=games.at(i);
            if((section==1&&g.thumb.isEmpty())||(section==2&&!g.thumb.isEmpty())||(section==3&&!g.pending)||(section==4&&!g.low)||(section==5&&!g.data["recommended"].toBool()))continue;
            if((section==6&&!duplicates.contains(g.id))||(section==7&&!g.data["genres"].toArray().isEmpty())
                ||(section==8&&!g.data["summary"].toString().trimmed().isEmpty())||(section==9&&g.data["website"].toString().isEmpty())
                ||(section==10&&g.rating<0))continue;
            if(!source.isEmpty()&&g.src!=source)continue;
            bool skip=false;
            for(int k=0;k<facets.size()&&k<4;++k)
                if(!facets[k].isEmpty()&&!g.data[native::tags.at(k)].toArray().contains(facets[k])){skip=true;break;}
            if(skip)continue;
            if(!platform.isEmpty()){
                auto p=g.data["platforms"].toArray();
                if(platform=="both"?p.size()<2:!p.contains(platform))continue;
            }
            if(!std::all_of(parts.cbegin(),parts.cend(),[&](const QString &p){return p.startsWith('#')?QStringView(g.serial).compare(QStringView(p).sliced(1),Qt::CaseInsensitive)==0:g.keywords.contains(p);}))continue;
            rows<<i;
        }
        if(ordering==9){
            for(auto i:std::as_const(rows)){
                auto &key=games.at(i).id;
                if(!ranks.contains(key))ranks.insert(key,QRandomGenerator::global()->generate());
            }
        }
        if(ordering==5||ordering==7)prepareNameOrder();
        if(ordering==1)std::reverse(rows.begin(),rows.end());
        else if(ordering>1)std::stable_sort(rows.begin(),rows.end(),[&](int l,int r){
            auto &a=games.at(l);auto &b=games.at(r);
            if(ordering==2)return a.number<b.number;
            if(ordering==3)return a.number>b.number;
            if(ordering==4)return a.rating>b.rating;
            if(ordering==6)return a.created<b.created;
            if(ordering==7)return nameRank.at(l)>nameRank.at(r);
            if(ordering==8)return (a.rating<0?11:a.rating)<(b.rating<0?11:b.rating);
            if(ordering==9)return ranks.value(a.id)<ranks.value(b.id);
            return nameRank.at(l)<nameRank.at(r);
        });
        allRows=std::move(rows);
        if(!previous){showPage(pageIndex);return;}
        // Reloading after an edit also refreshes fields of rows whose ID did not change.
        auto next=pageRows(pageIndex);
        reset=reset||this->rows.size()!=next.size();
        for(int i=0;!reset&&i<next.size();i++)
            reset=previous->at(this->rows.at(i)).id!=games.at(next.at(i)).id;
        if(reset)beginResetModel();
        auto oldRows=std::move(this->rows);
        this->rows=std::move(next);
        if(reset)endResetModel();
        else for(int i=0;i<this->rows.size();i++){
            const auto &a=previous->at(oldRows.at(i)),&b=games.at(this->rows.at(i));
            if(a.data!=b.data)emit dataChanged(index(i),index(i));
        }
        emit changed();
    }
    struct Snapshot{
        QString error;
        QList<Row> items;
        QHash<QString,int> firstByNumber;
        QStringList keys,names;
        QVariantMap settings,health,choices;
        QSet<QString> duplicates,ids;
        int pending=0,low=0,missing=0,discarded=0;
    };
    void reload(QString note){
        auto watcher=new QFutureWatcher<Snapshot>(this);
        connect(watcher,&QFutureWatcher<Snapshot>::finished,this,[this,watcher,note]{
            auto next=watcher->future().takeResult();watcher->deleteLater();
            if(!next.error.isEmpty()){info(next.error);return;}
            auto previous=std::move(games);
            bool reset=!ready||sourceIds!=next.keys||sources!=next.names;
            if(!nameRank.isEmpty()&&(previous.size()!=next.items.size()||
               !std::equal(previous.cbegin(),previous.cend(),next.items.cbegin(),
                     [](const Row &a,const Row &b){return a.name==b.name;})))nameRank.clear();
            firstByNumber=std::move(next.firstByNumber);
            games=std::move(next.items);picks.intersect(next.ids);
            sourceIds=next.keys;sources=next.names;
            nPending=next.pending;nLow=next.low;nMissing=next.missing;discarded=next.discarded;
            choices=next.choices;health=next.health;duplicates=next.duplicates;
            settings=next.settings;ready=true;
            rebuild(&previous,reset);emit settingsChanged();emit selection();info(note);emit loaded();
        });
        watcher->setFuture(QtConcurrent::run([db=store,dir=base]{
            Snapshot result;
            try{
                auto json=db->perform("games",{});
                result.discarded=json["trashCount"].toInt();
                auto entries=json["games"].toArray();auto labels=json["meta"].toObject()["sources"].toObject();
                result.settings=json["settings"].toObject().toVariantMap();
                result.keys=labels.keys();for(auto k:result.keys)result.names<<labels[k].toObject()["label"].toString(k);
                result.items.reserve(entries.size());
                result.firstByNumber.reserve(entries.size());
                int noGenre=0,noSummary=0,websites=0,rated=0,dups=0;
                QHash<QString,QString> first;
                QMap<QString,QMap<QString,int>> groups;
                for(auto obj:entries){
                    auto d=obj.toObject();Row g{};g.data=d;
                    g.id=d["id"].toString();g.name=d["name"].toString();g.src=d["source"].toString();
                    g.created=d["createdAt"].toString();
                    g.serial=d["legacyId"].toVariant().toString();g.number=g.serial.toInt();g.rating=d["rating"].toDouble(-1);
                    g.pending=d["aiPending"].isObject();auto c=d["cover"].toObject();
                    auto file=c["thumb"].toString();g.low=c["lowres"].toBool();
                    if(file.startsWith("media/thumb/")&&!file.contains("..")){
                        QUrl url=QUrl::fromLocalFile(dir+"/site/"+file);
                        url.setQuery("v="+d["updatedAt"].toString());g.thumb=url.toString();
                    }
                    result.pending+=g.pending;result.missing+=g.thumb.isEmpty();result.low+=g.low;
                    QStringList labels;
                    for(auto k:native::tags)for(auto value:d[k].toArray()){
                        labels<<value.toString();
                        if(k!="extraTags")++groups[k][value.toString()];
                    }
                    for(auto c:labels.value(0).toUcs4())g.tone=(g.tone+c)%4;
                    g.tags=labels.join(" · ");
                    g.sourceLine=result.names.value(result.keys.indexOf(g.src))+"  ·  "+g.id+(g.low?"  ·  低清":"")+(g.pending?"  ·  待审":"");
                    g.tagLine=(g.rating>=0?"★ "+QString::number(g.rating)+"    ":QString())+g.tags;
                    for(auto v:d["aliases"].toArray())labels<<v.toString();
                    g.keywords=QStringList{g.id,g.name,g.serial,labels.join(" "),d["note"].toString(),d["publicReview"].toString(),d["summary"].toString(),d["summaryZh"].toString()}.join("\n").toCaseFolded();
                    noGenre+=d["genres"].toArray().isEmpty();noSummary+=d["summary"].toString().trimmed().isEmpty();
                    websites+=!d["website"].toString().isEmpty();rated+=g.rating>=0;
                    auto key=g.name.simplified().toCaseFolded();
                    if(first.contains(key)){
                        if(!result.duplicates.contains(first[key]))++dups;
                        result.duplicates.insert(first[key]);result.duplicates.insert(g.id);
                    }else first.insert(key,g.id);
                    result.ids.insert(g.id);
                    if(!g.serial.trimmed().isEmpty()){
                        const auto number=native::sourceNumberKey(g.src,g.serial);
                        if(!result.firstByNumber.contains(number))result.firstByNumber.insert(number,int(result.items.size()));
                    }
                    result.items<<std::move(g);
                }
                for(auto it=groups.cbegin();it!=groups.cend();++it){
                    auto names=it->keys();
                    std::stable_sort(names.begin(),names.end(),[&](const QString &a,const QString &b){return it->value(a)>it->value(b);});
                    result.choices[it.key()]=names;
                }
                result.health={{"noGenre",noGenre},{"noSummary",noSummary},{"websites",websites},{"rated",rated},{"duplicates",dups}};
            }catch(const QString &e){result.error=e;}
            catch(...){result.error="游戏库索引生成失败";}
            return result;
        }));
    }
    static QJsonObject encodeImage(QString imagePath,QString *issue=nullptr){
            auto fail=[&](QString why){if(issue)*issue=why;return QJsonObject{};};
            if(imagePath.startsWith("file:",Qt::CaseInsensitive))imagePath=QUrl(imagePath).toLocalFile();
            QFileInfo f(imagePath);
            if(!f.isFile())return fail("本地封面不存在或缓存已失效");
            if(!f.isReadable()||!f.size())return fail("本地封面为空或无读取权限");
            QImageReader reader(imagePath);reader.setDecideFormatFromContent(true);reader.setAutoTransform(true);
            QSize size=reader.size();
            if(!size.isValid())return fail("文件不是可读图片或格式不支持");
            if(qint64(size.width())*size.height()>60000000)return fail("封面超过 6000 万像素");
            if(size.width()>1920||size.height()>1920)reader.setScaledSize(size.scaled(1920,1920,Qt::KeepAspectRatio));
            auto image=reader.read();if(image.isNull())return fail("封面解码失败或文件损坏");
            auto encoded=[&](int width,int height,int quality){
                auto scaled=image.size().boundedTo({width,height})==image.size()?image:image.scaled(width,height,Qt::KeepAspectRatio,Qt::SmoothTransformation);
                QByteArray data;QBuffer buffer(&data);buffer.open(QIODevice::WriteOnly);
                if(!scaled.save(&buffer,"WEBP",quality))return QString();
                return "data:image/webp;base64,"+QString::fromLatin1(data.toBase64());
            };
            auto thumb=encoded(360,240,73);auto full=encoded(640,360,82);
            if(thumb.isEmpty()||full.isEmpty())return fail("无法生成 WebP 缩略图");
            auto target=image.size().boundedTo({640,360})==image.size()?image.size():image.size().scaled(640,360,Qt::KeepAspectRatio);
            auto bounded=[&](QSize box){auto size=image.size();return size.boundedTo(box)==size?size:size.scaled(box,Qt::KeepAspectRatio);};
            auto liteSize=bounded({420,236}),tiny=bounded({208,120});
            return QJsonObject{{"liteFull",encoded(420,236,65)},{"liteWidth",liteSize.width()},{"liteHeight",liteSize.height()},
                {"liteThumb",encoded(208,120,60)},{"liteThumbWidth",tiny.width()},{"liteThumbHeight",tiny.height()},{"width",target.width()},{"height",target.height()},{"thumb",thumb},{"full",full},{"source","manual"}};
    }
public:
    Admin(QString dir,bool qa):base(dir),testing(qa),store(QSharedPointer<native::Store>::create(dir)){
        prefs.beginGroup(QString::fromLatin1(QCryptographicHash::hash(base.toUtf8(),QCryptographicHash::Sha256).toHex()));
        exportFolder=QDir::toNativeSeparators(QDir::cleanPath(native::defaultExportDir(base)));
        if(!testing){
            const auto last=prefs.value("exportFolder").toString();
            if(!last.isEmpty()&&QFileInfo(last).isDir())exportFolder=last;
        }
        QTimer::singleShot(0,this,[this]{reload("本地游戏库");});
    }
    int rowCount(const QModelIndex &parent={})const override{return parent.isValid()?0:rows.size();}
    int total()const{return games.size();}
    int pending()const{return nPending;}
    int missing()const{return nMissing;}
    int lowres()const{return nLow;}
    int selected()const{return picks.size();}
    bool simple()const{return true;}
    int motion()const{return 1;}
    enum Role { GameId=Qt::UserRole+1,Caption,Serial,SourceLine,TagLine,Thumb,Tone,Pending };
    QHash<int,QByteArray> roleNames()const override{return {{GameId,"gameId"},{Caption,"caption"},{Serial,"serial"},{SourceLine,"sourceLine"},{TagLine,"tagLine"},{Thumb,"thumb"},{Tone,"tone"},{Pending,"pending"}};}
    QVariant data(const QModelIndex &idx,int role)const override{
        if(idx.row()<0||idx.row()>=rows.size())return {};
        const auto &g=games.at(rows.at(idx.row()));
        switch(role){
        case GameId:return g.id;case Caption:return g.name;case Serial:return g.serial;
        case SourceLine:return g.sourceLine;case TagLine:return g.tagLine;case Thumb:return g.thumb;
        case Tone:return g.tone;case Pending:return g.pending;
        default:return {};
        }
    }
    Q_INVOKABLE QVariantMap shareGame(const QVariantMap &input) const {
        if(input.isEmpty())return {};
        auto pub=native::publicData({{"games",native::Arr{QJsonObject::fromVariantMap(input)}}},
            {{"viewer",QJsonObject::fromVariantMap(settings.value("viewer").toMap())}});
        const auto row=pub["games"].toArray().first().toObject();
        const auto src=row["source"].toString();
        QStringList labels;for(const auto &key:native::tags)labels+=native::words(row[key]);
        labels.removeDuplicates();
        auto local=[&](const QString &key){
            QString path=row["cover"][key].toString();
            return path.isEmpty()?QString():QUrl::fromLocalFile(base+"/site/"+path).toString();
        };
        auto platforms=row["platforms"].toArray();
        return {{"download",row["download"].toVariant()},{"number",row["legacyId"].toVariant().toString()},{"name",row["name"].toString()},
            {"aliases",native::words(row["aliases"]).join(" · ")},{"tags",labels.join("  ·  ")},
            {"source",sources.value(sourceIds.indexOf(src),src)},{"summary",row["summary"].toString()},
            {"note",row["note"].toString()},{"full",row["remoteCover"].toString()},
            {"backup",local("full")},{"thumb",local("thumb")},
            {"platform",platforms.size()>1?"PC + 安卓":platforms.contains("android")?"安卓":"PC"}};
    }
    Q_INVOKABLE QVariantList shareSelection() const {
        QVariantList list;
        QSet<QString> left=picks;
        auto add=[&](const Row &row){
            if(left.remove(row.id))list.append(shareGame(row.data.toVariantMap()));
        };
        for(auto i:allRows)add(games.at(i));
        if(!left.isEmpty())for(const auto &row:games)add(row);
        return list;
    }
    Q_INVOKABLE QVariantMap get(int r)const{
        return r<0||r>=rows.size()?QVariantMap{}:games.at(rows.at(r)).data.toVariantMap();
    }
    Q_INVOKABLE void filter(QString q,int view,int sort,QString p,QString src,QStringList tags,int size){
        if(q==query&&view==section&&sort==ordering&&p==platform&&src==source&&tags==facets&&size==perPage&&pageIndex==0)return;
        query=q;section=view;ordering=sort;platform=p;source=src;facets=tags;
        perPage=qBound(0,size,100);pageIndex=0;rebuild();
    }
    Q_INVOKABLE void go(int page){
        showPage(page);
    }
    Q_INVOKABLE void reshuffle(){ranks.clear();if(ordering==9)rebuild();}
    Q_INVOKABLE bool picked(const QString &id)const{return picks.contains(id);}
    Q_INVOKABLE void selectMatches(){
        const int before=picks.size();
        picks.reserve(qMax(qsizetype(allRows.size()),picks.size()));
        for(int i:std::as_const(allRows))picks.insert(games.at(i).id);
        if(before==picks.size())return;
        // Only instantiated delegates observe selection changes.

        emit selection();
    }
    Q_INVOKABLE void toggle(int r){
        if(r<0||r>=rows.size())return;
        auto id=games.at(rows.at(r)).id;if(!picks.remove(id))picks.insert(id);
        emit selection();
    }
    Q_INVOKABLE void select(int kind,int first=0,int last=-1){
        if(!kind&&picks.isEmpty())return;
        if(!kind)picks.clear();else for(int i=qMax(0,first);i<rows.size()&&(last<0||i<=last);++i){
            const auto &id=games.at(rows.at(i)).id;if(kind!=2||!picks.remove(id))picks.insert(id);
        }
        // Only instantiated delegates observe selection changes.
        emit selection();
    }
    Q_INVOKABLE QVariantMap single()const{
        if(picks.size()==1)for(const auto &g:games)if(picks.contains(g.id))return g.data.toVariantMap();
        return {};
    }
    Q_INVOKABLE void cancelSuggestions(){
        if(cancelBatch)cancelBatch->store(true);
        info("正在完成当前请求，随后停止",true);
    }
    Q_INVOKABLE void suggestMany(bool automatic,int limit,int scope){
        if(busy||testing||(scope==0&&picks.isEmpty()))return;
        QStringList ids;
        for(const auto &g:std::as_const(games)){
            if(g.pending)continue;
            if(scope==0&&!picks.contains(g.id))continue;
            if((scope==1||scope==2)&&!g.data["summary"].toString().trimmed().isEmpty())continue;
            if(scope==2&&g.data["website"].toString().isEmpty())continue;
            ids<<g.id;
            if(limit>0&&ids.size()>=limit)break;
        }
        if(ids.isEmpty()){info("没有符合条件的作品，已有待审建议的作品会跳过");return;}
        if(!settings.value("ai").toMap().value("hasKey").toBool()){info("请先设置 API Key");return;}
        batchActive=true;cancelBatch=std::make_shared<std::atomic_bool>(false);
        info("正在准备批量补全…",true);
        auto watcher=new QFutureWatcher<QString>(this);
        connect(watcher,&QFutureWatcher<QString>::finished,this,[this,watcher]{
            batchActive=false;cancelBatch.reset();auto note=watcher->result();watcher->deleteLater();reload(note);
        });
        watcher->setFuture(QtConcurrent::run([this,db=store,ids,stop=cancelBatch,automatic]{
            int ok=0;QString issue;
            try{
                for(const auto &id:ids){
                    if(stop->load())break;
                    auto message=QString("AI 补全   %1 / %2    ·   %3").arg(ok+1).arg(ids.size()).arg(id);
                    QMetaObject::invokeMethod(this,[this,message]{info(message,true);},Qt::QueuedConnection);
                    db->perform("ai/suggest",{{"id",id}});
                    if(automatic)db->perform("ai/apply",{{"id",id}});
                    ++ok;
                }
            }catch(const QString &err){issue=err;}catch(...){issue="接口异常";}
            return QString("已%1 %2 部").arg(automatic?"采纳":"生成建议").arg(ok)
                +(issue.isEmpty()?QString(stop->load()?"，已停止":""):"，已暂停 · "+issue);
        }));
    }
    Q_INVOKABLE void suggest(){
        if(picks.size()==1)post("ai/suggest",{{"id",*picks.cbegin()}});
    }
    Q_INVOKABLE void bulk(QString action,QVariantMap payload){
        if(busy||picks.isEmpty())return;
        info("正在更新选中作品…",true);
        request("games/bulk","POST",{{"action",action},{"ids",QJsonArray::fromStringList(picks.values())},{"payload",QJsonObject::fromVariantMap(payload)}},
            [this](QJsonObject r){select(0);reload(QString("已更新 %1 部作品").arg(r["changed"].toInt()));});
    }
    // Read a misidentified table only on first use. Never write the old workspace.
    Q_INVOKABLE QVariantMap recoverSheet(){
        QFile file(base+"/data/admin-workspace.json");
        if(!file.open(QIODevice::ReadOnly)||file.size()>32*1024*1024)return {};
        auto doc=QJsonDocument::fromJson(file.readAll()).object();
        auto items=doc["drafts"].toArray();
        auto text=doc["text"].toString().replace("\r\n","\n");
        if(items.size()!=1||!doc["covers"].toArray().isEmpty()||text.size()>500000)return {};
        auto row=items.first().toObject();
        auto header=text.section('\n',0,0).trimmed();
        if(!row["legacyId"].toString().isEmpty()||row["name"].toString().trimmed()!=header||
           !header.startsWith("编号\t名称\t类型")||!text.contains('\n'))return {};
        auto key=QString::fromLatin1(QCryptographicHash::hash(text.toUtf8(),QCryptographicHash::Sha256).toHex());
        return {{"text",text},{"key",key},{"source",row["source"].toString()},
                {"handled",read("recoveredSheet",QString()).toString()==key}};
    }
    Q_INVOKABLE void importDrafts(){
        if(busy)return;
        info("正在读取经典版草稿…",true);
        request("local/drafts","GET",{},[this](QJsonObject r){
            auto items=r["items"].toArray();
            emit classicDrafts(items.toVariantList());
            info(QString("已复制 %1 份经典版草稿，请核对后入库").arg(items.size()));
        });
    }
    Q_INVOKABLE QString conflicts(const QVariantList &list,const QString &editing=QString())const{
        // Limit matches to the current form and retain one example for each collision.
        struct Check{QString nameKey,numberKey,label;};
        QList<Check> checks;
        QHash<QString,QString> names,numbers;
        for(const auto &v:list){
            const auto d=v.toMap();
            const QString name=d.value("name").toString().trimmed(),serial=d.value("legacyId").toString().trimmed();
            const auto nameKey=name.simplified().toCaseFolded();
            const auto numberKey=native::sourceNumberKey(d.value("source").toString(),serial);
            checks.append(Check{nameKey,numberKey,QString("草稿 %1   #%2   %3").arg(checks.size()+1).arg(serial,name)});
            names.insert(nameKey,{});numbers.insert(numberKey,{});
        }
        QString priorName,priorNumber;
        for(const auto &g:games){
            const auto nameKey=g.name.simplified().toCaseFolded();
            const auto numberKey=native::sourceNumberKey(g.src,g.serial);
            if(!editing.isEmpty()&&g.id==editing){
                priorName=nameKey;priorNumber=numberKey;continue;
            }
            auto n=names.find(nameKey),id=numbers.find(numberKey);
            if(n==names.end()&&id==numbers.end())continue;
            const auto label=QString("%1   #%2   %3   ·   %4").arg(g.id,g.serial,g.name,sources.value(sourceIds.indexOf(g.src),g.src));
            if(n!=names.end()&&n.value().isEmpty())n.value()=label;
            if(id!=numbers.end()&&id.value().isEmpty())id.value()=label;
        }
        QStringList lines;
        for(const auto &d:std::as_const(checks)){
            auto &name=names[d.nameKey],&number=numbers[d.numberKey];
            const bool sameName=!name.isEmpty()&&priorName!=d.nameKey;
            const bool sameNumber=!number.isEmpty()&&priorNumber!=d.numberKey;
            if(sameName||sameNumber){
                QString text=d.label;
                if(sameName&&sameNumber&&name==number)text+="\n    同名同号   "+number;
                else{
                    if(sameNumber)text+="\n    同来源同号   "+number;
                    if(sameName)text+="\n    同名   "+name;
                }
                lines<<text;
            }
            if(name.isEmpty())name=d.label;
            if(number.isEmpty())number=d.label;
        }
        return lines.join("\n\n");
    }
    Q_INVOKABLE void saveDrafts(QVariantList list,bool allow){
        if(busy||list.isEmpty())return;
        if(list.size()>500){info("每次最多保存 500 份草稿");return;}
        info("正在处理草稿和封面…",true);
        request("games/add","POST",{{"_drafts",true},{"entries",QJsonArray::fromVariantList(list)},{"allowDuplicates",allow},
            {"checkNumbers",true},{"allowNumbers",allow}},[this](QJsonObject r){
            const auto skipped=r["skipped"].toArray();
            emit draftsDone(skipped.toVariantList());
            reload(QString("已入库 %1 部 · 保留 %2 份未保存的草稿").arg(r["added"].toArray().size()).arg(skipped.size()));
        });
    }
    Q_INVOKABLE void commit(QVariantMap fields,QString path,bool allow=false){
        if(busy)return;
        auto id=fields.take("id").toString();auto body=QJsonObject::fromVariantMap(fields);
        if(body["name"].toString().contains("\t")&&body["name"].toString().trimmed().startsWith("编号")){info("检测到表头，请使用批量添加");return;}
        if(body["name"].toString().trimmed().isEmpty()||body["legacyId"].toString().trimmed().isEmpty()){info("请填写名称和编号");return;}
        if(!fields.value("rating").toString().isEmpty()){
            bool ok=false;double n=fields.value("rating").toDouble(&ok);
            if(!ok||n<0||n>10){info("评分须为 0 到 10");return;}
        }
        info("正在保存…",true);
        if(id.isEmpty())request("games/add","POST",{{"entries",QJsonArray{body}},{"allowDuplicates",allow},
            {"checkNumbers",true},{"allowNumbers",allow}},[this,path](QJsonObject data){
            QString added=data["added"].toArray().at(0).toString();
            if(added.isEmpty()){info("未保存 · "+data["skipped"].toArray().first().toObject()["reason"].toString());return;}
            emit accepted();reload("已保存，观众目录已更新");
        },path);
        else request("games/"+id,"PUT",body,[this](QJsonObject){emit accepted();reload("已保存，观众目录已更新");},path);
    }
    Q_INVOKABLE void saveReview(QString id,QString rating,QString review,bool recommend){
        if(busy||id.isEmpty())return;
        info("正在保存评价…",true);
        request("games/"+id,"PUT",{{"publicReview",review},{"rating",rating},{"recommended",recommend}},
                [this](QJsonObject){reload("评价已保存");});
    }
    Q_INVOKABLE QString sameNumber(QString serial,QString src)const{
        const auto index=firstByNumber.value(native::sourceNumberKey(src,serial),-1);
        if(index<0)return {};
        const auto &g=games.at(index);
        return g.id+"  "+g.name;
    }
    Q_INVOKABLE void batch(QVariantList list,bool allow,bool allowNumbers=false){
        if(busy||list.isEmpty())return;
        info("正在导入…",true);
        request("games/add","POST",{{"_drafts",true},{"entries",QJsonArray::fromVariantList(list)},{"allowDuplicates",allow},
            {"checkNumbers",true},{"allowNumbers",allowNumbers}},[this](QJsonObject r){
            auto skipped=r["skipped"].toArray();emit batchDone(skipped.toVariantList());reload(QString("已导入 %1 部 · 跳过 %2 部").arg(r["added"].toArray().size()).arg(skipped.size()));
        });
    }

    Q_INVOKABLE void browse(QString page,QString number){
        if(busy||testing||!ready)return;
        QUrl u(page.trimmed(),QUrl::StrictMode);
        if(number.trimmed().isEmpty()){info("请先填写游戏编号");return;}
        auto host=u.host().toLower();
        if(native::url(page).isEmpty()||!host.contains('.')||host.endsWith(".local")||host.endsWith(".localhost")||
           host.endsWith(".internal")||!QHostAddress(host).isNull()||u.port(u.scheme()=="https"?443:80)!=(u.scheme()=="https"?443:80)){
            info("请填写公开网站的完整详情页地址");return;
        }
        info("请手动验证，页面稳定后自动读取",true);
        QPointer<Admin> self(this);
        openArticle(QGuiApplication::focusWindow(),u,[self,page,number](QJsonObject article,QString message){
            if(!self)return;
            if(!message.isEmpty()){self->info(message);return;}
            self->info("正在整理网页资料…",true);
            self->request("ai/website","POST",{{"url",page},{"number",number},{"rendered",article}},[self](QJsonObject result){
                if(self){self->info("已读取验证后的页面，请核对草稿");emit self->extracted(result.toVariantMap());}
            });
        });
    }
    Q_INVOKABLE int translateSummary(QString summary){
        if(!ready||testing||summary.trimmed().isEmpty())return 0;
        auto serial=++translationSerial;
        auto watcher=new QFutureWatcher<QPair<QString,QString>>(this);
        connect(watcher,&QFutureWatcherBase::finished,this,[this,watcher,serial]{
            const auto reply=watcher->result();watcher->deleteLater();
            emit translated(serial,reply.first,reply.second);
        });
        watcher->setFuture(QtConcurrent::run([dir=base,summary]() -> QPair<QString,QString>{
            try{
                const auto prefs=native::json(dir+"/data/settings.json",true).object();
                auto result=native::assistant("ai/translate",{{"summary",summary}},{},prefs);
                return {result["translation"].toString(),{}};
            }catch(const QString &problem){return {{},problem};}
            catch(...){return {{},"翻译失败，原文已保留"};}
        }));
        return serial;
    }
    Q_INVOKABLE QVariantMap splitHashtags(const QString &text)const{
        return native::separateTags(text,native::enabledLabels(QJsonObject::fromVariantMap(settings.value("taxonomy").toMap()))).toVariantMap();
    }
    Q_INVOKABLE QStringList imageLinks(QString html,QStringList urls,QString text)const{
        return native::imageLinks(html,urls,text);
    }
    Q_INVOKABLE void previewCandidate(QString url){
        if(busy||!ready||url.isEmpty())return;
        info("正在读取候选图片…",true);
        request("cover/local","POST",{{"url",url}},[this,url](QJsonObject r){
            info("点击设为封面或加入预览");emit candidateReady(url,r["localImage"].toString());
        });
    }
    Q_INVOKABLE void forgetExportPassword(){
        if(!testing){prefs.remove("exportCardSecret");prefs.sync();}
    }
    Q_INVOKABLE QString exportPassword() const {
        if(!testing){
            auto bytes=prefs.value("exportCardSecret").toByteArray();
            if(!bytes.isEmpty()){
                auto pass=QString::fromUtf8(cards::protect(bytes,false));
                if(pass.size()>=4&&pass.size()<=128)return pass;
            }
        }
        return {};
    }
    Q_INVOKABLE void post(QString path,QVariantMap args){
        static const QSet<QString> routes={"cover/list","cover/local","settings","taxonomy","taxonomy/reset","ai/test","ai/parse-games","ai/website","ai/suggest","ai/apply","ai/dismiss","restore","export"};
        if(!ready||busy||!routes.contains(path))return;
        if(path=="export"){
            exporting=true;exportPercent=0;exportStage="准备导出";emit exportChanged();
            if(args.value("output").toString().isEmpty())args["output"]=exportFolder;
        }
        info(path=="export"?"正在生成卡片包…":"正在处理…",true);
        request(path,"POST",QJsonObject::fromVariantMap(args),[this,path,pass=args.value("packPassword").toString(),plain=args.value("publicPackage").toBool(),remember=args.value("rememberPassword",true).toBool()](QJsonObject r){
            if(path=="export"){
                auto message=QString(plain?"已导出免密卡片包   ·   %1 部作品，%2 部有本地封面":"已导出加密卡片包   ·   %1 部作品，%2 部有本地封面").arg(r["count"].toInt()).arg(r["covered"].toInt());
                if(!testing&&!plain&&!remember)forgetExportPassword();
                if(!testing&&!plain&&remember){
                    const auto wrapped=cards::protect(pass.toUtf8(),true);
                    if(wrapped.isEmpty())message+="\n本机无法记住此次口令，下次导出前请重新填写。";
                    else prefs.setValue("exportCardSecret",wrapped);
                }
                for(const auto &file:r["files"].toArray())message+="\n"+file.toString();
                if(r["unavailable"].toInt())message+=QString("，%1 部本地图片丢失").arg(r["unavailable"].toInt());
                if(!r["fallback"].toString().isEmpty())message+=QString("\n复制到 %1 失败（Windows %2），成品已保留在上方目录。").arg(QDir::toNativeSeparators(r["fallback"].toString())).arg(r["copyError"].toInt());
                if(!r["alternate"].toString().isEmpty())message+="\n已保留原文件，新包另存为 "+r["alternate"].toString();
                exportFolder=QDir::toNativeSeparators(r["output"].toString());
                pendingFolder=r["fallback"].toString();pendingFiles.clear();
                if(!pendingFolder.isEmpty()){
                    for(const auto &file:r["files"].toArray())pendingFiles<<QUrl::fromLocalFile(QDir(exportFolder).filePath(file.toString()));
                    if(QFileInfo(pendingFolder).isDir())message+="\n点「复制文件」后，在打开的目标文件夹按 Ctrl+V。";
                    else pendingFolder.clear();
                }
                if(!testing&&r["fallback"].toString().isEmpty())prefs.setValue("exportFolder",exportFolder);
                exportPercent=100;exportStage="导出完成";emit exportChanged();
                lastExport=message;info(message);emit exported();
            }else if(path.startsWith("cover/")){
                info(path=="cover/list"?"已读取候选图，选择后可保存为本地封面":"封面已加载，请核对后保存");
                emit coverReady(r.toVariantMap());
            }else if(path=="ai/website"||path=="ai/parse-games"){
                info("已识别，请核对后保存");emit extracted(r.toVariantMap());
            }else if(path=="ai/test")info("AI 接口连接成功");
            else {if(path=="ai/apply"||path=="ai/dismiss")emit reviewed();reload("操作完成");}
        });
    }
    Q_INVOKABLE QString importPrompt()const{
        return native::importPrompt(native::enabledLabels(QJsonObject::fromVariantMap(settings.value("taxonomy").toMap())));
    }
    Q_INVOKABLE void copy(QString value){if(!testing)QGuiApplication::clipboard()->setText(value);}
    Q_INVOKABLE void showDir(){if(!testing)QDesktopServices::openUrl(QUrl::fromLocalFile(exportFolder));}
    Q_INVOKABLE QString selectPng(){
        if(testing||busy)return {};
        wchar_t file[32768]={};OPENFILENAMEW dlg{};dlg.lStructSize=sizeof(dlg);
        dlg.hwndOwner=GetActiveWindow();dlg.lpstrFile=file;dlg.nMaxFile=32768;
        dlg.lpstrFilter=L"PNG (*.png)\0*.png\0\0";
        dlg.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
        return GetOpenFileNameW(&dlg)?QString::fromWCharArray(file):QString();
    }
    Q_INVOKABLE QString chooseExportFolder(QString current){
        if(testing||busy)return current;
        const auto init=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
        const auto cleanup=qScopeGuard([&]{if(SUCCEEDED(init))CoUninitialize();});
        using Microsoft::WRL::ComPtr;
        ComPtr<IFileOpenDialog> picker;
        if(FAILED(CoCreateInstance(CLSID_FileOpenDialog,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&picker)))){
            info("无法打开文件夹选择窗口，可直接填写保存路径");return current;
        }
        FILEOPENDIALOGOPTIONS flags=0;
        picker->GetOptions(&flags);
        picker->SetOptions(flags|FOS_PICKFOLDERS|FOS_FORCEFILESYSTEM|FOS_PATHMUSTEXIST|FOS_DONTADDTORECENT);
        picker->SetTitle(L"选择卡片包保存位置");
        picker->SetOkButtonLabel(L"选择此文件夹");
        ComPtr<IShellItem> initial,chosen;
        const auto path=QDir::toNativeSeparators(current).toStdWString();
        if(SUCCEEDED(SHCreateItemFromParsingName(path.c_str(),nullptr,IID_PPV_ARGS(&initial))))picker->SetFolder(initial.Get());
        if(FAILED(picker->Show(GetActiveWindow()))||FAILED(picker->GetResult(&chosen)))return current;
        PWSTR file=nullptr;
        if(FAILED(chosen->GetDisplayName(SIGDN_FILESYSPATH,&file)))return current;
        const auto result=QString::fromWCharArray(file);CoTaskMemFree(file);return result;
    }
    Q_INVOKABLE bool openViewer(){
        return !testing&&QProcess::startDetached(QCoreApplication::applicationFilePath(),QStringList{"--viewer","--site",base+"/site"});
    }
    Q_INVOKABLE QString chooseBasePack(){
        if(testing)return {};
        wchar_t name[32768]={};OPENFILENAMEW dialog{};dialog.lStructSize=sizeof(dialog);
        dialog.lpstrFile=name;dialog.nMaxFile=32768;dialog.hwndOwner=GetActiveWindow();
        dialog.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
        dialog.lpstrFilter=L"上一版加密卡片包\0*.mmcards\0\0";
        if(!GetOpenFileNameW(&dialog))return {};
        return QDir::fromNativeSeparators(QString::fromWCharArray(name));
    }
    Q_INVOKABLE QString choose(bool html){
        if(testing)return {};
        wchar_t name[32768]={};OPENFILENAMEW dialog{};dialog.lStructSize=sizeof(dialog);
        dialog.lpstrFile=name;dialog.nMaxFile=32768;dialog.hwndOwner=GetActiveWindow();
        dialog.Flags=OFN_FILEMUSTEXIST|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
        dialog.lpstrFilter=html?L"网页 / 文本\0*.html;*.htm;*.txt\0\0":L"图片\0*.png;*.jpg;*.jpeg;*.webp;*.bmp\0\0";
        if(!GetOpenFileNameW(&dialog))return {};
        QString path=QString::fromWCharArray(name);
        if(!html)return path;
        QFile file(path);if(!file.open(QIODevice::ReadOnly)||file.size()>6*1024*1024){info("文件读取失败或超过 6 MB");return {};}
        auto raw=QString::fromUtf8(file.readAll());
        if(path.endsWith(".txt",Qt::CaseInsensitive))return raw;
        QTextDocument doc;doc.setHtml(raw);
        auto matches=QRegularExpression("<img[^>]*?src=[\"'](https?://[^\"']+)",QRegularExpression::CaseInsensitiveOption).globalMatch(raw);
        auto text=doc.toPlainText();
        while(matches.hasNext())text+="\n"+matches.next().captured(1);
        return text;
    }
    Q_INVOKABLE QUrl localUrl(const QString &path)const{
        if(!QDir::isAbsolutePath(path)||!QFileInfo(path).isFile())return {};
        return QUrl::fromLocalFile(path);
    }
    // No store lock or global busy state for drag-and-drop. Only the initiating
    // editor can apply the result, even when the network replies out of order.
    int nextDrop=0;
    Q_INVOKABLE int takeDrop(QUrl url){
        const int token=++nextDrop;
        using Result=QPair<QString,QString>;
        auto *watcher=new QFutureWatcher<Result>(this);
        connect(watcher,&QFutureWatcherBase::finished,this,[this,watcher,token]{
            const auto reply=watcher->result();watcher->deleteLater();
            emit droppedCover(token,reply.first,reply.second);
        });
        watcher->setFuture(QtConcurrent::run([url]()->Result{
            try{
                if(url.isLocalFile()){
                    const auto path=url.toLocalFile();
                    QFileInfo file(path);
                    native::require(file.isFile()&&file.size()>0&&file.size()<=64*1024*1024,"图片不存在、为空或超过 64 MB");
                    QImageReader reader(path);reader.setDecideFormatFromContent(true);
                    const auto size=reader.size();
                    native::require(size.isValid()&&qint64(size.width())*size.height()<=60000000,"无法读取图片或超过 6000 万像素");
                    reader.setScaledSize(size.scaled(380,380,Qt::KeepAspectRatio));
                    native::require(!reader.read().isNull(),"图片损坏，请换一张重试");
                    return {path,{}};
                }
                native::require(url.scheme()=="http"||url.scheme()=="https","请拖入本地图片或公开图片链接");
                auto result=native::assistant("cover/local",{{"url",url.toString()}},{},{});
                return {result["localImage"].toString(),{}};
            }catch(const QString &problem){return {{},problem};}
            catch(...){return {{},"读取图片失败，请换一张重试"};}
        }));
        return token;
    }
    Q_INVOKABLE QString pastedImage(){
        if(testing)return {};
        QImage img=QGuiApplication::clipboard()->image();
        if(img.isNull()){info("剪贴板中没有图片");return {};}
        auto dir=QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
        QDir().mkpath(dir);QString path=dir+"/cover-"+QUuid::createUuid().toString(QUuid::Id128)+".png";
        return img.save(path)?path:QString();
    }
    Q_INVOKABLE void remember(QString key,QVariant value){
        if(!testing){prefs.setValue(key,value);return;}
        // QA runs in a disposable catalog. Reopen the file on each call so a
        // round-trip exercises the INI encoding as well as the QML state.
        if(key=="batch"||key=="batchRows"||key=="recoveredSheet")
            QSettings(base+"/qa-batch.ini",QSettings::IniFormat).setValue(key,value);
    }
    Q_INVOKABLE QVariant read(QString key,QVariant otherwise){
        if(!testing)return prefs.value(key,otherwise);
        return QSettings(base+"/qa-batch.ini",QSettings::IniFormat).value(key,otherwise);
    }
signals:
    void classicDrafts(QVariantList items);
    void draftsDone(QVariantList skipped);
    void candidateReady(QString url,QString path);
    void simulateDrop();
    void simulateWebDrop();
    void translated(int serial,QString text,QString problem);
    void loaded();
    void droppedCover(int token,QString path,QString error);
    void coverReady(QVariantMap result);
    void changed();
    void selection();
    void state();
    void settingsChanged();
    void accepted();
    void extracted(QVariantMap result);
    void batchDone(QVariantList skipped);
    void reviewed();
    void exported();
    void exportChanged();
    void exportFailed();
};
