#pragma once
#include <QtCore>
#include "Drives.h"
#include <QGuiApplication>
#include "NameOrder.h"
#include <QClipboard>
#include <QCryptographicHash>
#include <QStyleHints>
#include <QDesktopServices>
#include <random>
#include <vector>

class Catalog final : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int pageSize READ pageSize CONSTANT)
    Q_PROPERTY(int librarySize READ librarySize NOTIFY libraryChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY resultsChanged)
    Q_PROPERTY(QString lookupInfo MEMBER lookupInfo NOTIFY resultsChanged)
    Q_PROPERTY(QString missing MEMBER missing NOTIFY resultsChanged)
    Q_PROPERTY(bool hiddenMatches MEMBER hiddenMatches NOTIFY resultsChanged)
    Q_PROPERTY(int total READ total NOTIFY resultsChanged)
    Q_PROPERTY(int page READ page NOTIFY resultsChanged)
    Q_PROPERTY(QVariantMap profile MEMBER profile NOTIFY libraryChanged)
    Q_PROPERTY(QVariantMap drives MEMBER drives NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList groups MEMBER groups NOTIFY libraryChanged)
    Q_PROPERTY(bool canOnline MEMBER canOnline NOTIFY libraryChanged)
    Q_PROPERTY(bool automaticTheme READ automaticTheme NOTIFY darkChanged)
    Q_PROPERTY(bool dark READ dark WRITE setDark NOTIFY darkChanged)
    Q_PROPERTY(bool simple READ simple NOTIFY motionChanged)
    Q_PROPERTY(int motion READ motion WRITE setMotion NOTIFY motionChanged)
    Q_PROPERTY(QStringList history MEMBER history NOTIFY localChanged)
    Q_PROPERTY(QString stats READ stats NOTIFY localChanged)
    Q_PROPERTY(QString migration MEMBER migration NOTIFY localChanged)
    Q_PROPERTY(QString siteUrl READ siteUrl NOTIFY libraryChanged)
    struct Game {
        QString id,name,number,source,keywords,thumb,full,summary,note,remote,website,created;
        QStringList aliases,tags,platforms,previews;
        QVariantList links;
        QVariantMap download;
        QList<int> facets;
        int serial=0,order=0, tone=0, nameRank=0;
        double rating=-1,aspect=9./16;
        bool pick=false;
    };
    QVector<Game> games;
    QList<int> rows,matches,naturalOrder;
    QSet<QString> favorites;
    QString migration;
    QStringList recents, history;
    QVariantMap drives,profile;
    QString recordPrefix="legacy/";
    bool freshImport=false;
    QVariantList groups;
    QSet<int> selected;
    QList<int> groupOf,counts;
    QHash<QString,QList<int>> lookup;
    QString filterText,siteDir,lookupInfo,missing;
    QByteArray rowKey;
    bool hiddenMatches=false;
    bool mobileLayout=false;
    int perPage=24;
    int section=0,ordering=8,cover=0,currentPage=0,m_motion=0;
    bool followsSystem=false,pc=false,android=false,m_dark=false,testing,canOnline=false,online=false,paged=false,ranked=false;
    QSettings prefs;
    QVector<QRect> positions;
    int maxTile=0;
    static QString norm(const QString &s){return s.normalized(QString::NormalizationForm_KC).simplified().toCaseFolded();}
    static QString web(QString s){
        if(s.isEmpty())return {};
        QUrl u(s.trimmed(),QUrl::StrictMode);
        return u.isValid()&&!u.host().isEmpty()&&u.userInfo().isEmpty()&&(u.scheme()=="https"||u.scheme()=="http")?u.toString():QString();
    }
    static QStringList strings(QJsonValue v) {
        QStringList list;
        for(auto item:v.toArray())if(item.isString()&&!item.toString().isEmpty())list<<item.toString();
        return list;
    }
    void save(const QString &key,const QVariant &value){if(!testing)prefs.setValue((key=="favorites"||key=="recent"||key=="history")?recordPrefix+key:key,value);}
    void publish(int requested=0,bool reuseRows=false){
        currentPage=paged?qBound(0,requested,qMax(0,(total()-1)/perPage)):0;
        auto next=paged?matches.mid(currentPage*perPage,perPage):matches;
        // Keep delegates for same-size pages and sort changes. Their roles change in place.
        const bool reset=!reuseRows||next.size()!=rows.size();
        if(reset)beginResetModel();
        rows=std::move(next);
        positions.clear();
        if(reset)endResetModel();
        else if(!rows.isEmpty())emit dataChanged(index(0),index(rows.size()-1),{Qt::UserRole});
        emit resultsChanged();
    }
    // Exact share codes may match more than one source. Preserve the pasted order.
    QList<int> candidates(const QString &query,QStringList &absent,QStringList &shared)const{
        static const QRegularExpression sep("[\\s,、;]+"), code("^(?:#?\\d+|g\\d+)$");
        auto tokens=query.split(sep,Qt::SkipEmptyParts);
        bool exact=query.startsWith('#')||(tokens.size()==1&&query.startsWith('g')&&code.match(query).hasMatch());
        const bool multiple=tokens.size()>1&&std::all_of(tokens.cbegin(),tokens.cend(),[](auto &s){return code.match(s).hasMatch();});
        if(!multiple&&!exact)return {};
        QString title;
        if(!multiple&&tokens.size()>1){title=query.section(' ',1);tokens={tokens.first()};}
        QList<int> out; QSet<int> seen;
        for(auto key:std::as_const(tokens)){
            if(!key.startsWith('g')&&!key.startsWith('#'))key.prepend('#');
            const auto found=lookup.value(key);
            if(found.isEmpty())absent<<key;else if(found.size()>1)shared<<key;
            for(int i:found){
                if(seen.contains(i))continue;
                const auto &g=games.at(i);
                if(!title.isEmpty()&&!norm(g.name).contains(title)&&!g.aliases.join(" ").contains(title,Qt::CaseInsensitive))continue;
                out<<i;seen.insert(i);
            }
        }
        return out;
    }
    void apply(int requested=0,bool reusePage=false){
        matches.clear();matches.reserve(games.size());
        counts.fill(0,groupOf.size());
        QString key=norm(filterText);
        auto words=key.split(' ',Qt::SkipEmptyParts);
        static const QRegularExpression codeQuery("^(?:#.*|g\\d+|(?:#?\\d+|g\\d+)(?:[\\s,、;]+(?:#?\\d+|g\\d+))+)$");
        const bool exact=codeQuery.match(key).hasMatch();
        QList<int> ids;
        QStringList absent,shared;
        lookupInfo.clear();missing.clear();hiddenMatches=false;
        if(exact)ids=candidates(key,absent,shared);
        else if(section==2)for(const auto &id:std::as_const(recents))ids.append(lookup.value(id.toCaseFolded()));
        int mask=0;
        for(int f:selected)mask|=1<<groupOf.at(f);
        const int n=exact||section==2?int(ids.size()):int(games.size());
        const QSet<QString> recentSet(recents.begin(),recents.end());
        for(int j=0;j<n;++j){
            int i=exact||section==2?ids.at(j):j;
            const auto &g=games.at(i);
            if((section==1&&!favorites.contains(g.id))||(section==2&&!recentSet.contains(g.id))||(section==3&&!g.pick))continue;
            if((pc&&!g.platforms.contains("pc"))||(android&&!g.platforms.contains("android")))continue;
            bool hasCover=!g.thumb.isEmpty()||(online&&!g.remote.isEmpty());
            if((cover==1&&!hasCover)||(cover==2&&hasCover))continue;
            if(!exact&&!std::all_of(words.cbegin(),words.cend(),[&](auto &s){return g.keywords.contains(s);}))continue;
            int miss=mask;
            if(mask)for(int f:g.facets)if(selected.contains(f))miss&=~(1<<groupOf.at(f));
            if(!miss)matches<<i;
            if(!(miss&(miss-1)))for(int f:g.facets)if(!miss||miss==(1<<groupOf.at(f)))++counts[f];
        }
        if(exact){
            hiddenMatches=ids.size()>matches.size();
            absent.removeDuplicates();shared.removeDuplicates();missing=absent.join(" ");
            QStringList tips;
            if(!absent.isEmpty())tips<<"未找到 "+absent.mid(0,4).join("、");
            if(!shared.isEmpty())tips<<shared.mid(0,3).join("、")+" 有同号作品，请核对来源";
            if(hiddenMatches)tips<<QString("%1 部被筛选隐藏").arg(ids.size()-matches.size());
            if(tips.isEmpty()&&ids.isEmpty())tips<<"编号与名称不匹配";
            lookupInfo=tips.join("  ·  ");
        }
        naturalOrder=matches;
        sortResults();
        publish(requested,reusePage);
    }
    void sortResults(){
        if(ordering==9){
            std::mt19937 rng(QRandomGenerator::global()->generate());
            std::shuffle(matches.begin(),matches.end(),rng);
        }else if(ordering){
            if((ordering==3||ordering==4)&&!ranked){
                const auto ranks=catalogNameRanks(games);
                for(int i=0;i<games.size();++i)games[i].nameRank=ranks.at(i);
                ranked=true;
            }
            std::stable_sort(matches.begin(),matches.end(),[&](int a,int b){
                const Game &x=games.at(a),&y=games.at(b);
                switch(ordering){
                case 1:return x.rating>y.rating;
                case 2:return (x.rating<0?11:x.rating)<(y.rating<0?11:y.rating);
                case 3:return x.nameRank<y.nameRank;
                case 4:return x.nameRank>y.nameRank;
                case 5:return x.order>y.order;
                case 6:return x.created==y.created?x.order<y.order:x.created<y.created;
                case 7:return x.serial<y.serial;
                default:return x.serial>y.serial;
                }
            });
        }
    }
public:
    explicit Catalog(bool test):testing(test),prefs(QSettings::IniFormat,QSettings::UserScope,"MaoMaoOpen","NativePreview"){
        if(!testing){
            auto saved=prefs.value("favorites").toStringList();
            favorites=QSet<QString>(saved.begin(),saved.end());
            recents=prefs.value("recent").toStringList();history=prefs.value("history").toStringList();
            followsSystem=prefs.value("followTheme",false).toBool();
            m_dark=prefs.value("dark",false).toBool();
            auto style=QGuiApplication::styleHints();
            if(followsSystem)m_dark=style->colorScheme()==Qt::ColorScheme::Dark;
            connect(style,&QStyleHints::colorSchemeChanged,this,[this](Qt::ColorScheme scheme){
                if(followsSystem){m_dark=scheme==Qt::ColorScheme::Dark;emit darkChanged();}
            });
            m_motion=qBound(0,prefs.value("motion",prefs.value("simple",false).toBool()?1:0).toInt(),2);
        }
    }
    bool dark()const{return m_dark;}
    bool simple()const{return m_motion!=0;}
    int motion()const{return m_motion;}
    Q_INVOKABLE bool systemMotionAllowed() const;
    int librarySize()const{return int(games.size());}
    int total()const{return matches.size();}
    int pageSize()const{return perPage;}
    void setMobile(){mobileLayout=true;perPage=24;}
    void mergeLegacy(const QJsonArray &lists){
        if(lists.size()!=3||!lists[0].isArray()||!lists[1].isArray()||!lists[2].isArray()){
            migration="未能读取旧版记录，请检查系统 WebView";emit localChanged();return;
        }
        QSet<QString> valid;
        for(const auto &g:std::as_const(games))valid.insert(g.id);
        const auto before=favorites.size()+recents.size()+history.size();
        for(auto v:lists[0].toArray())if(valid.contains(v.toString()))favorites.insert(v.toString());
        for(auto v:lists[1].toArray()){
            auto id=v.toString();
            if(recents.size()<100&&valid.contains(id)&&!recents.contains(id))recents.append(id);
        }
        for(auto v:lists[2].toArray()){
            auto s=v.toString().trimmed();
            if(history.size()<10&&!s.isEmpty()&&s.size()<=120&&!history.contains(s))history.append(s);
        }
        save("favorites",QStringList(favorites.values()));save("recent",recents);save("history",history);
        auto count=favorites.size()+recents.size()+history.size()-before;
        migration=count?QString("已合并 %1 条记录，原记录保留").arg(count):QString("没有可新增的旧版记录");
        emit localChanged();apply(currentPage);
    }
#ifdef Q_OS_WIN
    void readWindowsRecords();
#endif
    Q_INVOKABLE void importLegacy(){
#ifdef Q_OS_WIN
        readWindowsRecords();
#elif defined(Q_OS_ANDROID)
        if(migration=="正在读取…")return;
        migration="正在读取…";emit localChanged();
        auto context=QNativeInterface::QAndroidApplication::context();
        QJniObject::callStaticMethod<void>("cn/maomao/library/viewer/LegacyRecords","begin","(Landroid/content/Context;)V",context.object<jobject>());
        auto timer=new QTimer(this);
        connect(timer,&QTimer::timeout,this,[this,timer,n=0]()mutable{
            auto text=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/LegacyRecords","poll","()Ljava/lang/String;").toString();
            if(text.isEmpty()&&++n<65)return;
            timer->stop();timer->deleteLater();
            mergeLegacy(QJsonDocument::fromJson(text.toUtf8()).array());
        });
        timer->start(200);
#endif
    }
    int page()const{return currentPage;}
    QString siteUrl()const{if(siteDir.startsWith("image://cards/"))return siteDir;if(siteDir.startsWith(":/"))return "qrc"+siteDir+"/";return siteDir.startsWith("assets:/")?"image://library/":QUrl::fromLocalFile(siteDir+"/").toString();}
    QString stats()const{return QString("收藏 %1 部    ·    最近浏览 %2 部").arg(favorites.size()).arg(recents.size());}
    bool automaticTheme()const{return followsSystem;}
    Q_INVOKABLE void chooseTheme(int mode){
        followsSystem=mode==2;save("followTheme",followsSystem);
        m_dark=followsSystem?QGuiApplication::styleHints()->colorScheme()==Qt::ColorScheme::Dark:mode==1;
        save("dark",m_dark);emit darkChanged();
    }
    void setDark(bool v){chooseTheme(v?1:0);}
    void setMotion(int v){m_motion=v;save("motion",v);emit motionChanged();}
    bool needsNotice()const{
        return profile["adultOnly"].toBool()||!profile["notice"].toString().trimmed().isEmpty()
            ||!profile["disclaimer"].toString().trimmed().isEmpty();
    }
    QByteArray noticeToken()const{
        QJsonArray fields{"notice-v3",profile["adultOnly"].toBool(),profile["title"].toString(),profile["about"].toString(),profile["notice"].toString(),profile["disclaimer"].toString()};
        return QCryptographicHash::hash(QJsonDocument(fields).toJson(QJsonDocument::Compact),QCryptographicHash::Sha256).toHex();
    }
    bool noticeAccepted()const{return testing||!needsNotice()||prefs.value(recordPrefix+"acceptedNotice").toByteArray()==noticeToken();}
    void acceptNotice(){save(recordPrefix+"acceptedNotice",noticeToken());}
    Q_INVOKABLE int option(QString k,int def)const{return testing?def:prefs.value("ui/"+k,def).toInt();}
    Q_INVOKABLE void remember(QString k,int v){save("ui/"+k,v);}
    Q_INVOKABLE void rememberSearch(QString text){
        text=text.trimmed();if(text.isEmpty()||text.size()>120)return;
        history.removeAll(text);history.prepend(text);history=history.mid(0,10);save("history",history);emit localChanged();
    }
    Q_INVOKABLE void clearLocal(int what){
        if(what==0){history.clear();save("history",history);}
        if(what==1){recents.clear();save("recent",recents);}
        if(what==2){favorites.clear();save("favorites",QStringList());}
        emit localChanged();apply(currentPage);
    }

    bool shell=false;

    bool load(const QString &site,bool demo){
        QFile f(site+"/data/games.js");
        if(!f.open(QIODevice::ReadOnly))return false;
        return parse(site,f.readAll(),demo);
    }
    bool parse(const QString &site,QByteArray input,bool demo){
        auto bytes=input.trimmed();
        if(bytes.endsWith(';'))bytes.chop(1);
        auto doc=QJsonDocument::fromJson(bytes.mid(bytes.indexOf('=')+1)).object();
        return parseDocument(site,doc,demo);
    }
    struct Prepared {
        QByteArray key;
        QString base;
        QVector<Game> games;
        QVariantList groups;
        QList<int> groupOf;
        QHash<QString,QList<int>> lookup;
    };
    // Retain at most one small index. No cover data, local keys or user history.
    // Only reuse it after unpacking and validating the requested package again.
    static void prepareSwitch(Prepared &out,const QString &base,const QJsonObject &doc,const QByteArray &payload){
        const auto key=doc["games"].toArray().size()<=3000&&payload.size()<=2*1024*1024
            ?QCryptographicHash::hash(payload,QCryptographicHash::Sha256):QByteArray();
        if(!key.isEmpty()&&out.key==key){
            // New URLs prevent a stale cover when only image bytes have changed.
            for(auto &g:out.games){
                if(!g.thumb.isEmpty())g.thumb.replace(0,out.base.size(),base);
                if(!g.full.isEmpty())g.full.replace(0,out.base.size(),base);
            }
        }else{
            out=Prepared{};
            prepare(out,base,doc,false);
        }
        out.key=key;
    }
    bool parseDocument(const QString &site,const QJsonObject &doc,bool demo,Prepared *prepared=nullptr){
        if(!doc["games"].isArray())return false;
        if(site.startsWith("image://cards/")){
            section=currentPage=cover=0;ordering=8;pc=android=false;filterText.clear();
        }else shell=doc["emptyClient"].toBool();
        profile.clear();
        const auto raw=doc["profile"].toObject();
        {QStringList ids,qr;
        for(auto v:raw["groups"].toArray()){
            auto id=v.toString();
            if(ids.size()>=3||!QRegularExpression("^[1-9][0-9]{4,11}$").match(id).hasMatch()||ids.contains(id))continue;
            ids<<id;
            if(raw["qr"].toArray().contains(id))qr<<id;
        }
        profile["groups"]=ids;profile["qr"]=qr;}
        profile["title"]=raw["title"].toString(doc["title"].toString("猫猫游戏库")).left(32);
        profile["logo"]=raw["logo"].toString().left(700000);
        profile["about"]=raw["about"].toString().left(500);
        profile["adultOnly"]=raw["adultOnly"].toBool(false);
        profile["disclaimer"]=raw["disclaimer"].toString().left(1500);
        profile["notice"]=raw["notice"].toString().left(500);
        auto lib=QUuid(doc["libraryId"].toString());
        recordPrefix=lib.isNull()?QString("legacy/"):lib.toString(QUuid::Id128)+"/";
        if(!testing){
            const auto saved=prefs.value(recordPrefix+"favorites").toStringList();
            favorites=QSet<QString>(saved.begin(),saved.end());
            recents=prefs.value(recordPrefix+"recent").toStringList();
            history=prefs.value(recordPrefix+"history").toStringList();
        }
        if(prepared)prepared->base=siteDir;
        siteDir=site;drives=storage::normalize(doc["drives"].toObject(),false).toVariantMap();
        drives["shareLogo"]=raw["shareLogo"].toString().left(700000);
        canOnline=doc["onlineCovers"].toBool();
        online=canOnline&&option("online",1);
        paged=option("paged",mobileLayout);
        Prepared local;
        if(!prepared){
            prepare(local,siteUrl(),doc,demo);
            prepared=&local;
        }
        selected.clear();ranked=false;
        rowKey.swap(prepared->key);
        games.swap(prepared->games);groups.swap(prepared->groups);
        groupOf.swap(prepared->groupOf);lookup.swap(prepared->lookup);
        // A page of the same length can rebind its roles just like next/previous
        // page. A different length still requires a reset in publish().
        apply(0,paged&&prepared!=&local);
        freshImport=site.startsWith("image://cards/");emit libraryChanged();emit localChanged();return true;
    }
    // Value data only. Local switches can build the complete search index off the GUI thread.
    static void prepare(Prepared &out,const QString &base,const QJsonObject &doc,bool demo){
        auto &games=out.games;
        auto &groups=out.groups;
        auto &groupOf=out.groupOf;
        auto &lookup=out.lookup;
        const auto records=doc["games"].toArray();
        const bool canOnline=doc["onlineCovers"].toBool();
        lookup.reserve(2*records.size());
        games.reserve(records.size());
        const auto labels=doc["sources"].toObject();
        const QStringList titles={"来源","玩法","画面","特性","题材","资料"};
        const QStringList fields={"genres","styles","features","themes","extraTags"};
        QList<QMap<QString,int>> ids(titles.size());
        QVector<int> freq;
        auto attribute=[&](Game &g,int group,QString name){
            if(name.isEmpty())return;
            auto &map=ids[group];
            if(!map.contains(name)){map[name]=groupOf.size();groupOf<<group;freq<<0;}
            int f=map.value(name);
            if(!g.facets.contains(f)){g.facets<<f;++freq[f];}
        };
        auto image=[&](QString path){
            static const QRegularExpression valid("^media/(thumb|full|lite)/[a-zA-Z0-9_-]+\\.(webp|png|jpe?g)$");
            return !demo&&!path.isEmpty()&&valid.match(path).hasMatch()?base+path:QString();
        };
        for(auto value:records){
            const auto obj=value.toObject();Game g;
            g.id=obj["id"].toString();g.number=obj["legacyId"].toVariant().toString();
            g.serial=g.number.toInt();g.created=obj["createdAt"].toString();g.order=obj["order"].toInt(games.size());
            g.name=obj["name"].toString();g.aliases=strings(obj["aliases"]);
            QString key=obj["source"].toString();g.source=labels[key]["label"].toString(key);
            attribute(g,0,g.source);
            for(int k=0;k<fields.size();++k)for(auto s:strings(obj[fields[k]])){
                if(k<4)attribute(g,k+1,s);else attribute(g,5,"有额外标签");
                if(!g.tags.contains(s))g.tags<<s;
            }
            for(auto c:g.tags.value(0).toUcs4())g.tone=(g.tone+c)%4;
            g.platforms=strings(obj["platforms"]);if(g.platforms.isEmpty())g.platforms<<"pc";
            g.rating=obj["rating"].toDouble(-1);g.pick=obj["recommended"].toBool();
            const auto cov=obj["cover"].toObject();double w=cov["width"].toDouble(),h=cov["height"].toDouble();
            if(w>0&&h>0)g.aspect=qBound(.35,h/w,1.85);
            g.thumb=image(cov["thumb"].toString());g.full=image(cov["full"].toString());
            if(g.full.isEmpty())g.full=g.thumb;
            if(g.thumb.isEmpty())g.thumb=g.full;
            if(!demo&&canOnline){
                g.remote=web(obj["remoteCover"].toString());
                for(const auto &s:strings(obj["previewUrls"])){
                    const auto url=web(s);
                    if(!url.isEmpty()&&s!=g.remote)g.previews<<url;
                }
            }
            #ifdef Q_OS_ANDROID
            auto remoteUrl=[](const QString &url){return url.isEmpty()?QString():"image://remote/"+QString::fromLatin1(url.toUtf8().toBase64(QByteArray::Base64UrlEncoding|QByteArray::OmitTrailingEquals));};
            g.remote=remoteUrl(g.remote);for(auto &url:g.previews)url=remoteUrl(url);
            #endif
            g.note=obj["note"].toString();g.summary=obj["summary"].toString();
            if(obj["download"].toObject().value("custom").toBool())g.download=storage::normalize(obj["download"].toObject(),false).toVariantMap();
            g.website=web(obj["website"].toString());
            QStringList links;
            for(auto l:obj["links"].toArray()){
                const auto a=l.toObject();
                QString url=web(a["url"].toString(a["u"].toString(l.toString())));
                if(url.isEmpty())continue;
                QString label=a["title"].toString(a["t"].toString(QUrl(url).host()));
                g.links<<QVariant(QVariantMap{{"url",url},{"title",label}});links<<label;
            }
            if(g.rating>=0)attribute(g,5,"有评分");
            if(!g.note.isEmpty())attribute(g,5,"有评语");
            if(!g.website.isEmpty())attribute(g,5,"有网站");
            if(!g.links.isEmpty())attribute(g,5,"有链接");
            if(demo){
                static const QStringList examples={"北境列车","暮色航线","风之回廊","深海邮局","小岛纪行","星海旅人","夏日车站","云间图书馆"};
                g.name=examples[games.size()%examples.size()];g.tags={"ADV","像素"};
                g.note.clear();g.summary.clear();g.links.clear();g.aliases.clear();g.website.clear();
            }
            g.keywords=norm(QStringList{g.id,g.number,g.name,g.tags.join(" "),g.aliases.join(" "),g.source,g.note,g.summary,g.website,links.join(" ")}.join(" "));
            lookup["#"+norm(g.number)]<<games.size();lookup[g.id.toCaseFolded()]<<games.size();
            games<<std::move(g);
        }
        for(int k=0;k<ids.size();++k){
            if(ids[k].isEmpty())continue;
            auto keys=ids[k].keys();
            std::stable_sort(keys.begin(),keys.end(),[&](auto &a,auto &b){return freq[ids[k].value(a)]>freq[ids[k].value(b)];});
            QVariantList items;
            for(auto &s:keys)items<<QVariant(QVariantMap{{"label",s},{"key",ids[k].value(s)}});
            groups<<QVariant(QVariantMap{{"name",titles[k]},{"items",items}});
        }
    }
    Q_INVOKABLE int locate(const QString &id){
        for(int i=0;i<matches.size();++i)if(games[matches[i]].id==id){
            if(paged&&currentPage!=i/perPage)publish(i/perPage);
            return paged?i%perPage:i;
        }
        return -1;
    }
    Q_INVOKABLE bool reload(){return !testing&&!siteDir.startsWith("image://")&&load(siteDir,false);}
    Q_INVOKABLE int amount(int key)const{return counts.value(key);}
    int rowCount(const QModelIndex &parent={})const override{return parent.isValid()?0:rows.size();}
    QHash<int,QByteArray> roleNames()const override{return {{Qt::UserRole,"entry"}};}
    QVariant data(const QModelIndex &idx,int role)const override{
        return role==Qt::UserRole?QVariant(tile(idx.row())):QVariant();
    }
    Q_INVOKABLE QVariantMap tile(int r)const{
        if(r<0||r>=rows.size())return {};
        const auto &g=games.at(rows.at(r));
        return {{"name",g.name},{"id",g.id},{"number",g.number},{"source",g.source},
            {"tags",g.tags.join("  ·  ")},{"platform",g.platforms.size()>1?"PC + 安卓":g.platforms.contains("android")?"安卓":"PC"},
            {"tone",g.tone},{"thumb",g.thumb.isEmpty()&&online?g.remote:g.thumb},{"rating",g.rating},{"favorite",favorites.contains(g.id)}};
    }
    Q_INVOKABLE QVariantMap get(int r)const{
        auto m=tile(r);if(m.isEmpty())return m;
        const auto &g=games.at(rows.at(r));
        const auto full=online&&!g.remote.isEmpty()?g.remote:g.full;
        QStringList gallery;
        if(!full.isEmpty())gallery<<full;
        if(online)gallery.append(g.previews);
        gallery.removeDuplicates();
        m.insert("full",full);m.insert("backup",g.full);m.insert("images",gallery);
        if(!g.download.isEmpty())m.insert("download",g.download);
        m.insert("website",g.website);m.insert("links",g.links);
        m.insert("summary",g.summary);m.insert("note",g.note);m.insert("aliases",g.aliases.join(" · "));
        return m;
    }
    Q_INVOKABLE void filter(int tab,QString text,bool p,bool a,QVariantList attrs,int sort,int coverFilter,bool usePages,bool useOnline){
        QSet<int> next;
        for(auto &v:attrs)if(v.toInt()>=0&&v.toInt()<groupOf.size())next.insert(v.toInt());
        // The import already published the default page. QML also clears the
        // old controls on import. Don't rebuild all delegates a second time.
        if(std::exchange(freshImport,false)&&currentPage==0&&tab==section&&text==filterText&&pc==p&&android==a
           &&coverFilter==cover&&paged==usePages&&online==(canOnline&&useOnline)&&next==selected&&sort==ordering)return;
        const bool onlyOrder=section!=2&&tab==section&&text==filterText&&pc==p&&android==a&&coverFilter==cover&&
            paged==usePages&&online==(canOnline&&useOnline)&&next==selected&&sort!=ordering;
        section=tab;filterText=text;pc=p;android=a;cover=coverFilter;ordering=sort;
        paged=usePages;online=canOnline&&useOnline;selected=std::move(next);
        if(onlyOrder){matches=naturalOrder;sortResults();publish(0,true);}
        else apply();
    }
    Q_INVOKABLE void go(int p){
        if(paged&&qBound(0,p,qMax(0,(total()-1)/perPage))!=currentPage)publish(p,true);
    }
    Q_INVOKABLE int randomRow(){
        if(matches.isEmpty())return -1;
        int r=QRandomGenerator::global()->bounded(int(matches.size()));
        if(paged){if(r/perPage!=currentPage)go(r/perPage);r%=perPage;}
        return r;
    }
    Q_INVOKABLE void favorite(int r){
        if(r<0||r>=rows.size())return;
        QString id=games.at(rows.at(r)).id;
        if(!favorites.remove(id))favorites.insert(id);
        save("favorites",QStringList(favorites.values()));emit localChanged();
        if(section==1)apply(currentPage);else emit dataChanged(index(r),index(r),{Qt::UserRole});
    }
    Q_INVOKABLE void visit(int r){
        if(r<0||r>=rows.size())return;
        auto id=games.at(rows.at(r)).id;recents.removeAll(id);recents.prepend(id);
        if(recents.size()>100)recents.removeLast();
        save("recent",recents);emit localChanged();
    }
    // Geometry is monotonic by top edge. Only materialize tiles around the current viewport.
    Q_INVOKABLE int layoutFlow(int width,int cols){
        positions.clear();maxTile=0;
        if(width<1||cols<1)return 0;
        QVector<int> heights(cols,0);
        const int cell=width/cols;
        for(int i:rows){
            int col=int(std::min_element(heights.begin(),heights.end())-heights.begin());
            int h=mobileLayout?qRound((cell-8)*games.at(i).aspect)+78:qRound((cell-18)*games.at(i).aspect)+93;
            positions<<QRect(col*cell,heights[col],cell,h);
            heights[col]+=h;maxTile=qMax(maxTile,h);
        }
        return *std::max_element(heights.begin(),heights.end());
    }
    Q_INVOKABLE QRect rectAt(int i)const{return positions.value(i);}
    Q_INVOKABLE int firstAt(int y)const{
        auto it=std::lower_bound(positions.cbegin(),positions.cend(),y,[](const QRect &r,int value){return r.y()<value;});
        return int(it-positions.cbegin());
    }
    Q_INVOKABLE int flowBuffer()const{return maxTile;}
    Q_INVOKABLE void copy(const QString &s){if(!testing)QGuiApplication::clipboard()->setText(s);}
    Q_INVOKABLE void openLink(QString s){if(!testing&&!web(s).isEmpty())QDesktopServices::openUrl(QUrl(web(s)));}
    Q_INVOKABLE void openDrive(const QString &s){
        if(testing)return;
        const QUrl url(s.trimmed(),QUrl::StrictMode);
        if(!url.isValid()||url.scheme()!="https"||url.host().isEmpty()||!url.userInfo().isEmpty())return;
#ifdef Q_OS_ANDROID
        const auto package=storage::androidPackage(url);
        if(!package.isEmpty()&&QJniObject::callStaticMethod<jboolean>(
            "cn/maomao/library/viewer/ViewerActivity","openDrive","(Ljava/lang/String;Ljava/lang/String;)Z",
            QJniObject::fromString(url.toString(QUrl::FullyEncoded)).object<jstring>(),
            QJniObject::fromString(package).object<jstring>()))return;
#endif
        QDesktopServices::openUrl(url);
    }
    Q_INVOKABLE void search(QString s,int engine){
        static const QStringList urls={"https://www.google.com/search?q=","https://www.bing.com/search?q=","https://www.baidu.com/s?wd="};
        openLink(urls.value(engine)+QUrl::toPercentEncoding(s));
    }
    #ifndef Q_OS_ANDROID
    Q_INVOKABLE bool launch(bool admin){
        if(!admin||testing||siteDir.startsWith("image://")||siteDir.startsWith(":/"))return false;
        QString path=QCoreApplication::applicationDirPath()+"/猫猫游戏库.exe";
        return QFileInfo(path).isFile()&&QProcess::startDetached(path,QStringList{"--manager"},QCoreApplication::applicationDirPath());
    }
    #endif
signals:
    void libraryChanged();
    void resultsChanged();
    void localChanged();
    void darkChanged();
    void motionChanged();
};
