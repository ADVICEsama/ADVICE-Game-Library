#include "Drives.h"
#include "Share.h"
#include <QMimeData>
#include <QDateTime>
#include <QDesktopServices>
#include <QScopeGuard>
#ifdef POSTER_FIXTURE
#include <QTemporaryDir>
#endif
#include <algorithm>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <cmath>
#include <memory>
#include "qrcodegen.hpp"
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickImageProvider>
#include <QGuiApplication>
#include <QWindow>
#include <QClipboard>
#include <QPainter>
#include <QImageReader>
#include <QImageWriter>
#include <QTextLayout>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QBuffer>
#include <QDir>
#include <QSaveFile>
#include <QRegularExpression>
#include <QEventLoop>
#include <QTimer>
#include <QUrl>
#include <QReadWriteLock>
#include <QStandardPaths>
#include <QFileInfo>
#include <QUuid>
#ifdef Q_OS_WIN
#include <windows.h>
#include <commdlg.h>
#include <shobjidl.h>
#include <wrl/client.h>
#else
#include <QJniObject>
#endif

class PosterPreview final: public QQuickImageProvider {
    QReadWriteLock lock;
    QImage picture;
public:
    PosterPreview():QQuickImageProvider(Image){}
    void set(QImage value){QWriteLocker guard(&lock);picture=std::move(value);}
    QImage requestImage(const QString &,QSize *size,const QSize &) override {
        QReadLocker guard(&lock);
        if(size)*size=picture.size();
        return picture;
    }
};

namespace {
using QR=qrcodegen::QrCode;
const QColor ink("#212825"),sub("#546059"),rule("#bfc6be"),yellow("#ffef01");
QFont face(int size,bool bold=false,bool digits=false){
    QFont f;
#ifdef Q_OS_WIN
    f.setFamily(digits?"Arial":"Microsoft YaHei");
#else
    f.setFamily(digits?"sans-serif-condensed":"sans-serif");
#endif
    f.setPixelSize(size);f.setWeight(bold?QFont::Bold:QFont::Medium);
    f.setHintingPreference(QFont::PreferNoHinting);
    return f;
}
void label(QPainter &p,QRectF box,QString value,int size,bool bold=false,QColor color=ink,
           Qt::Alignment align=Qt::AlignLeft,bool digits=false){
    auto f=face(size,bold,digits);
    while(size>12 && QFontMetricsF(f).horizontalAdvance(value)>box.width())f.setPixelSize(--size);
    p.setFont(f);p.setPen(color);
    p.drawText(box,align|Qt::AlignVCenter,QFontMetricsF(f).elidedText(value,Qt::ElideRight,box.width()));
}
struct Lines {
    QList<std::shared_ptr<QTextLayout>> blocks;
    int height=0;
    void wrap(QString text,int width,int size,int step,int fullAfter,int limit=2740){
        text.replace("\r\n","\n").replace('\r','\n');
        for(auto &para:text.split('\n')){
            if(para.isEmpty()){height+=step;continue;}
            auto layout=std::make_shared<QTextLayout>(para,face(size));
            QTextOption opt;opt.setWrapMode(QTextOption::WrapAtWordBoundaryOrAnywhere);
            layout->setTextOption(opt);
            layout->beginLayout();
            while(true){
                auto line=layout->createLine();if(!line.isValid())break;
                bool span=height>=fullAfter;
                line.setLineWidth(span?1136:width);
                line.setPosition({span?qreal(width-1136):0,qreal(height)});
                height+=qMax(step,int(std::ceil(line.height())));
                if(height>limit)break;
            }
            layout->endLayout();blocks.append(layout);
            height+=6;
            if(height>limit)break;
        }
    }
    void paint(QPainter &p,int x,int y){
        p.setPen(ink);
        for(const auto &b:blocks)b->draw(&p,QPointF(x,y));
    }
};
// All geometry is in logical pixels. The PNG uses 2x resolution.
// Measure and draw with the same shaped lines, including CJK font fallback.
struct GameHeading {
    std::shared_ptr<QTextLayout> layout;
    int height=0;
    int pixels=0;
    bool below=false;
    GameHeading(const QString &name,int available,int fullWidth,bool single){
        const QString title=name.simplified();
        auto wrap=[&](int width,int px){
            pixels=px;
            layout=std::make_shared<QTextLayout>(title,face(px,true));
            QTextOption opt;opt.setWrapMode(QTextOption::WrapAtWordBoundaryOrAnywhere);
            layout->setTextOption(opt);
            layout->beginLayout();height=0;
            while(true){
                auto line=layout->createLine();
                if(!line.isValid())break;
                line.setLineWidth(width);
                line.setPosition(QPointF(0,height));
                height+=int(std::ceil(line.height()));
            }
            layout->endLayout();
        };
        // Avoid stranded words or a lone CJK character on the last line.
        // Keep the same line count and never introduce a mid-word break.
        auto balance=[&](int width){
            int count=layout->lineCount();
            if(count<2||layout->lineAt(count-1).naturalTextWidth()>width*.64)return;
            auto original=layout;
            const int originalHeight=height;
            for(int percent:{70,80,90}){
                int target=width*percent/100;
                wrap(target,pixels);
                if(layout->lineCount()!=count)continue;
                bool valid=true;
                for(int i=1;i<count;i++){
                    int pos=layout->lineAt(i).textStart();
                    auto western=[](QChar c){return c.isLetterOrNumber()&&c.unicode()<256;};
                    if(pos>0&&pos<title.size()&&western(title[pos-1])&&western(title[pos]))valid=false;
                }
                if(valid)return;
            }
            layout=original;height=originalHeight;
        };
        const int limit=single?3:2;
        for(int px=single?41:33;px>=28;--px){
            wrap(available-3,px);
            if(layout->lineCount()==1)return;
            if((layout->lineCount()==2 && height<=(single?110:94)) ||
               (limit==3 && layout->lineCount()==3 && height<=125)){
                balance(available-3);
                return;
            }
        }
        if(layout->lineCount()>limit){
            below=true;
            wrap(fullWidth-3,30);
            balance(fullWidth-3);
        }else balance(available-3);
    }
    void draw(QPainter &p,int x,int y)const{
        p.setPen(ink);
        layout->draw(&p,QPointF(x,y));
    }
};
int numberWidth(int w,const QVariantMap &game){
    return qMin(int(w*.54),int(48+game.value("number").toString().size()*72));
}
void plate(QPainter &p,int x,int y,int w,const QVariantMap &game,const GameHeading &title,int extra){
    QString no=game.value("number").toString();
    int area=numberWidth(w,game);
    int size=132;
    while(size>14&&QFontMetricsF(face(size,true,true)).horizontalAdvance(no)>area-40)--size;
    int ny=y+(title.below?0:extra/2);
    p.fillRect(x,ny+89,area,31,yellow);
    label(p,{qreal(x),qreal(ny+62),39,61},"#",52,true,ink,Qt::AlignLeft,true);
    label(p,{qreal(x+37),qreal(ny-8),qreal(area-38),137},no,size,true,ink,Qt::AlignLeft,true);
    const auto alias=game.value("aliases").toString().trimmed();
    int tx=x+area+38,tw=w-area-38;
    if(title.below){
        title.draw(p,x,y+135);
        label(p,QRect(tx,y+20,tw,90),alias.isEmpty()?game.value("source").toString()+"   /   "+game.value("platform").toString():alias,20,true,sub);
    }else{
        p.fillRect(x+area+18,ny+14,1,104,rule);
        int ty=y+(130+extra-title.height-(alias.isEmpty()?0:32))/2;
        title.draw(p,tx,ty);
        if(!alias.isEmpty())label(p,QRect(tx,ty+title.height+1,tw,31),alias,20,false,sub);
    }
}
void badges(QPainter &p,int x,int y,int width,const QVariantMap &game){
    auto tags=game.value("tags").toString().split("  ·  ",Qt::SkipEmptyParts);
    QStringList items{tags.value(0),game.value("source").toString(),game.value("platform").toString()};
    items.append(tags.mid(1));items.removeDuplicates();items.removeAll("");
    int end=x+width;
    for(int i=0;i<items.size();++i){
        int w=qBound(40,int(QFontMetricsF(face(15,true)).horizontalAdvance(items[i]))+20,130);
        if(x+w>end)break;
        if(!i)p.fillRect(x,y,w,33,yellow);
        p.setPen(i?QColor("#899587"):ink);p.drawRect(x,y,w,33);
        label(p,QRect(x+5,y,w-10,33),items[i],15,true,ink,Qt::AlignHCenter);
        x+=w+8;
    }
}
struct Drive{QString name;QR qr;};
void qrPanel(QPainter &p,int x,int y,int width,const QList<Drive> &links,QString code){
    p.fillRect(x,y,width,1,rule);
    label(p,QRect(x,y+2,152,38),"扫码进入网盘",18,true);
    if(!code.isEmpty())label(p,QRect(x+156,y+2,width-156,38),"解压码   "+code,19,true,ink,Qt::AlignRight);
    for(int i=0;i<links.size();++i){
        const auto &link=links[i];
        int row=i/3,cols=qMin(3,int(links.size())-3*row),ry=y+180*row;
        int left=x+(cols==1?(width-140)/2:(width-140)*(i%3)/(cols-1));
        label(p,QRect(left,ry+39,140,29),QFontMetricsF(face(16,true)).elidedText(link.name,Qt::ElideRight,140),16,true,ink,Qt::AlignHCenter);
        p.fillRect(left-1,ry+71,142,142,rule);
        p.fillRect(left,ry+72,140,140,Qt::white);
        int n=link.qr.getSize(),unit=280/(n+8);
        p.save();p.resetTransform();p.setRenderHint(QPainter::Antialiasing,false);
        int ox=2*left+(280-n*unit)/2,oy=2*(ry+72)+(280-n*unit)/2;
        for(int j=0;j<n;++j)for(int k=0;k<n;++k)
            if(link.qr.getModule(k,j))p.fillRect(ox+k*unit,oy+j*unit,unit,unit,Qt::black);
        p.restore();
    }
}
void paintBrand(QPainter &p,const QRect &area,const QVariantMap &options){
    auto raw=options.value("shareLogo").toString();
    QImage mark;
    if(!raw.isEmpty()&&raw.size()<=700000){
        auto b=QByteArray::fromBase64(raw.toLatin1());
        QBuffer buffer(&b);buffer.open(QIODevice::ReadOnly);
        QImageReader reader(&buffer,"png");
        const auto size=reader.size();
        if(size.isValid()&&size.width()<=2048&&size.height()<=2048)mark=reader.read();
    }
    if(mark.isNull())mark=QImage(":/share-logo.png");
    p.drawImage(QRect(area.topLeft(),mark.size().scaled(area.size(),Qt::KeepAspectRatio)),mark);
}
QList<Drive> driveCodes(const QVariantMap &drives,QString &error){
    QList<Drive> links;
    const auto entries=storage::normalize(QJsonObject::fromVariantMap(drives),false).value("entries").toArray();
    for(const auto &entry:entries){
        QString address=entry.toObject().value("url").toString(),name=entry.toObject().value("name").toString();
        if(address.isEmpty())continue;
        if(QUrl(address).scheme()!="https"||address.contains(QChar::Null)){error=name+"地址无效";return {};}
        try{
            auto qr=QR::encodeText(address.toUtf8().constData(),QR::Ecc::MEDIUM);
            if(qr.getSize()>132){error=name+"链接过长，请使用较短的分享链接";return {};}
            links.append({name,std::move(qr)});
        }catch(const std::exception &){error=name+"二维码生成失败，请检查链接";return {};}
    }
    return links;
}
QVariantMap effectiveDrives(const QVariantMap &row,const QVariantMap &defaults){
    auto result=row.value("download").toMap();
    if(!result.contains("entries"))return defaults;
    result.remove("custom");
    if(defaults.contains("shareLogo"))result["shareLogo"]=defaults.value("shareLogo");
    return result;
}
QImage compose(const QVariantMap &game,const QVariantMap &drives,const QImage &art,QString &error){
    auto links=driveCodes(drives,error);if(!error.isEmpty())return {};
    double r=art.isNull()?16./9:double(art.width())/art.height();
    bool tall=r<1.22;
    int left=tall?qBound(310,int(r*540),476):qBound(513,int(r*384),640);
    int right=left+65,width=1168-right;
    auto intro=game.value("summary").toString();
    if(intro.trimmed().isEmpty())intro=game.value("note").toString();
    bool metadata=intro.trimmed().isEmpty();
    bool extended=!metadata&&(intro.size()>185||intro.count('\n')>5||r>2.1);
    const int plateWidth=tall?width:left;
    GameHeading heading(game.value("name").toString(),plateWidth-numberWidth(plateWidth,game)-38,plateWidth,true);
    const int aliasHeight=game.value("aliases").toString().trimmed().isEmpty()?0:32;
    const int extra=heading.below?heading.height+10:qMax(0,heading.height+aliasHeight-122);
    const int top=tall?227+extra:extended?80:92;
    const int footer=links.isEmpty()?0:238+(links.size()>3?180:0);
    int artHeight=int(left/r+.5);
    int leftEnd=(tall?600:(extended?318:194)+artHeight)+extra;
    const int spanAfter=leftEnd-top+18;
    Lines text;
    if(!metadata)text.wrap(intro,width,extended?18:19,extended?27:29,spanAfter);
    bool flowing=!metadata&&text.height>spanAfter;
    int height=qMax(600,qMax(top+text.height+14+footer,leftEnd));
    if(metadata&&tall)height=qMax(height,top+178+footer);
    if(height>3000){error="简介过长，分享图超出 6000 像素高度限制。请使用文字分享。";return {};}
    QImage image(2400,height*2,QImage::Format_RGB32);
    if(image.isNull()){error="内存不足，请关闭其他应用后重试";return {};}
    image.fill(QColor("#edeee9"));
    QPainter p(&image);p.scale(2,2);
    p.setRenderHints(QPainter::Antialiasing|QPainter::SmoothPixmapTransform|QPainter::TextAntialiasing);
    QImageReader map(":/terrain.svg");map.setScaledSize({1200,750});
    auto terrain=map.read();p.setOpacity(.095);
    for(int y=0;y<height;y+=750)p.drawImage(0,y,terrain);
    p.setOpacity(1);
    p.fillRect(0,0,600,4,yellow);p.fillRect(600,0,300,4,QColor("#00d9ff"));p.fillRect(900,0,300,4,QColor("#f352ff"));
    auto logo=[&](int x,int y,int w){
        p.save();p.setCompositionMode(QPainter::CompositionMode_Multiply);
        paintBrand(p,QRect(x,y,w,w*302/1000),drives);p.restore();
    };
    int y=extended&&!tall?96:32;
    QRect area(32,y,left,tall?(flowing?leftEnd:height)-60:artHeight);
    if(art.isNull()){
        p.fillRect(area,QColor("#dce1d8"));logo(32+left/4,y+artHeight/2-left*75/1000,left/2);
    }else{
        auto size=art.size().scaled(area.size(),Qt::KeepAspectRatio);
        QRect rect(QPoint(),size);rect.moveCenter(area.center());p.drawImage(rect,art);
    }
    if(tall){
        plate(p,right,20,width,game,heading,extra);
        if(!metadata)badges(p,right,166+extra,width-164,game);
        logo(1017,159+extra,151);
    }else{
        int py=y+artHeight+(extended?12:qBound(10,(qMin(height,leftEnd+55)-y-artHeight-extra-125)/2,44));
        plate(p,32,py,left,game,heading,extra);
        if(extended){
            logo(32,23,180);label(p,QRect(228,30,left-196,42),"ADVICE's Game Library",15,true,sub,Qt::AlignRight);
            badges(p,32,py+155+extra,left,game);
            p.fillRect(right,37,7,23,yellow);label(p,QRect(right+17,26,width-17,43),"游戏简介   /   STORY",21,true);
        }else{
            if(!metadata)badges(p,right,38,width-161,game);
            logo(1017,31,151);
        }
    }
    if(metadata){
        int base=tall?166+extra:39;
        p.fillRect(right,base,7,25,yellow);
        label(p,QRect(right+19,base-9,width-170,43),"游戏资料   /   GAME",20,true);
        int dy=qBound(50,(height-base-footer-69)/3,82);
        QStringList titles{"游戏类型","支持平台","游戏标签"};
        QStringList values{game.value("source").toString(),game.value("platform").toString(),game.value("tags").toString()};
        for(int i=0;i<3;++i){
            int lineY=base+49+i*dy;
            p.fillRect(right,lineY,width,1,rule);
            label(p,QRect(right,lineY,100,dy),titles[i],16,true,sub);
            label(p,QRect(right+111,lineY,width-111,dy),values[i].isEmpty()?"—":values[i],i==2?18:23,true);
        }
    }else text.paint(p,right,top);
    if(flowing&&!links.isEmpty()){
        p.fillRect(32,height-footer,left,1,rule);
        label(p,QRect(32,height-footer+35,left,110),"#"+game.value("number").toString(),91,true,ink,Qt::AlignLeft,true);
        // The full title is already shown above. Keep the repeated footer legible.
        const auto name=game.value("name").toString();
        label(p,QRect(32,height-footer+142,left,48),QFontMetricsF(face(27,true)).elidedText(name,Qt::ElideRight,left),27,true,sub);
    }
    if(!links.isEmpty())qrPanel(p,right,height-footer,width,links,drives.value("code").toString());
    return image;
}


// Render one sheet at a time. Cover pixels never accumulate across sheets.
using Entries=QList<QVariantMap>;
using LoadArt=std::function<QImage(const QVariantMap &)>;
QImage sheet(const Entries &items,int per,int page,int pages,const QVariantMap &drives,
             const LoadArt &load,QString &error){
    if(items.isEmpty()){error="请先选择游戏";return {};}
    if(per==1)return compose(items.first(),effectiveDrives(items.first(),drives),load(items.first()),error);
    auto links=driveCodes(drives,error);
    if(!error.isEmpty())return {};
    QList<GameHeading> headings;
    QList<int> offsets;
    int foot=94;
    for(const auto &item:items){
        offsets.append(foot);
        auto &h=headings.emplaceBack(item.value("name").toString(),393,680,false);
        foot+=270+(h.below?qMax(0,h.height-34):0);
    }
    const int height=foot+(links.isEmpty()?14:242+(links.size()>3?180:0));
    if(height>4096){error="标题过长，请减少每张图的游戏数量";return {};}
    QImage image(2400,height*2,QImage::Format_RGB32);
    if(image.isNull()){error="内存不足，请减小每图数量";return {};}
    image.fill(QColor("#edeee9"));
    QPainter p(&image);p.scale(2,2);
    p.setRenderHints(QPainter::Antialiasing|QPainter::SmoothPixmapTransform|QPainter::TextAntialiasing);
    QImageReader reader(":/terrain.svg");reader.setScaledSize({1200,750});
    QImage map=reader.read();p.setOpacity(.09);
    for(int y=0;y<height;y+=750)p.drawImage(0,y,map);
    p.setOpacity(1);
    p.fillRect(0,0,600,5,yellow);p.fillRect(600,0,300,5,QColor("#00d9ff"));p.fillRect(900,0,300,5,QColor("#f352ff"));
    p.save();p.setCompositionMode(QPainter::CompositionMode_Multiply);
    paintBrand(p,QRect(32,22,166,50),drives);p.restore();
    p.fillRect(222,30,2,33,rule);
    label(p,QRect(244,20,548,52),"游戏分享    /    GAME COLLECTION",22,true);
    label(p,QRect(880,20,288,52),QString("%1  /  %2").arg(page+1,2,10,QChar('0')).arg(pages,2,10,QChar('0')),27,true,ink,Qt::AlignRight,true);
    for(int i=0;i<items.size();++i){
        const auto &item=items.at(i);
        const auto &heading=headings.at(i);
        int y=offsets.at(i);
        int extra=heading.below?qMax(0,heading.height-34):0;
        p.fillRect(32,y-4,1136,1,rule);
        QRect frame(32,y+11+extra/2,426,240);
        QImage art=load(item);
        if(art.isNull()){
            p.fillRect(frame,QColor("#dbe0d9"));
            label(p,frame,"暂无封面",24,true,sub,Qt::AlignHCenter);
        }else{
            p.fillRect(frame,QColor("#dfe3dc"));
            QRect fit(QPoint(),art.size().scaled(frame.size(),Qt::KeepAspectRatio));
            fit.moveCenter(frame.center());p.drawImage(fit,art);
        }
        p.fillRect(488,y+72,242,23,yellow);
        label(p,QRect(488,y+4,242,99),"#"+item.value("number").toString(),80,true,ink,Qt::AlignLeft,true);
        p.fillRect(751,y+22,1,64,rule);
        if(heading.below){
            badges(p,775,y+37,393,item);
            heading.draw(p,488,y+110);
            y+=extra;
        }else{
            heading.draw(p,775,y+54-heading.height/2);
            badges(p,488,y+112,680,item);
        }
        QString text=item.value("summary").toString();
        if(text.trimmed().isEmpty())text=item.value("note").toString();
        if(text.trimmed().isEmpty())text=item.value("aliases").toString();
        if(text.trimmed().isEmpty()){
            label(p,QRect(488,y+161,680,55),"按编号查找   /   #"+item.value("number").toString(),18,false,sub);
        }else{
            QFont f=face(20);QFontMetricsF fm(f);
            p.setFont(f);p.setPen(sub);
            QTextLayout layout(text.simplified(),f);QTextOption opt;
            opt.setWrapMode(QTextOption::WrapAtWordBoundaryOrAnywhere);layout.setTextOption(opt);
            layout.beginLayout();
            for(int j=0;j<3;++j){
                auto line=layout.createLine();if(!line.isValid())break;
                line.setLineWidth(680);
                if(j==2)p.drawText(QPointF(488,y+164+j*29+line.ascent()),fm.elidedText(layout.text().mid(line.textStart()),Qt::ElideRight,680));
                else line.draw(&p,QPointF(488,y+164+j*29));
            }
            layout.endLayout();
        }
    }
    if(!links.isEmpty()){
        p.fillRect(32,foot,590,1,rule);
        label(p,QRect(32,foot+25,590,50),"扫码进入网盘，按编号查找",28,true);
        QStringList numbers;
        for(const auto &item:items)numbers<<"#"+item.value("number").toString();
        label(p,QRect(32,foot+81,590,60),numbers.join("   "),29,true,ink,Qt::AlignLeft,true);
        label(p,QRect(32,foot+149,590,44),"ADVICE's Game Library   /   GAME SHARE",17,true,sub);
        qrPanel(p,652,foot,516,links,drives.value("code").toString());
    }
    return image;
}
QByteArray encode(const QImage &pic,QString &error){
    if(pic.isNull())return {};
    QByteArray bytes;QBuffer buffer(&bytes);buffer.open(QIODevice::WriteOnly);
    QImageWriter writer(&buffer,"png");
    if(!writer.write(pic)){error="PNG 编码失败";return {};}
    return bytes;
}
QString pageName(int i,int per,const Entries &items){
    QString name=QString("%1").arg(i+1,3,10,QChar('0'));
    if(per==1)name+="-#"+items.first().value("number").toString().left(40).replace(QRegularExpression("[^0-9a-zA-Z_-]"),"_");
    return name+".png";
}
QImage decode(QImageReader &reader){
    reader.setAutoTransform(true);
    auto size=reader.size();
    if(size.isEmpty()||qint64(size.width())*size.height()>32000000)return {};
    if(size.width()>1600||size.height()>2300)reader.setScaledSize(size.scaled(1600,2300,Qt::KeepAspectRatio));
    return reader.read();
}
bool savePng(const QString &path,const QByteArray &data){
    QSaveFile f(path);
    return f.open(QIODevice::WriteOnly)&&f.write(data)==data.size()&&f.commit();
}
} // namespace

Share::Share(QQmlApplicationEngine &engine):provider(new PosterPreview){
    jobs.setMaxThreadCount(1);
    engine.addImageProvider("poster",provider);
    engine.rootContext()->setContextProperty("poster",this);
}
Share::~Share(){++generation;jobs.clear();jobs.waitForDone();}
bool Share::android() const{
#ifdef Q_OS_ANDROID
    return true;
#else
    return false;
#endif
}
void Share::close(){
    ++generation;opened=busy=exporting=false;original.clear();ordered.clear();destination.clear();jobs.clear();preview.clear();png.clear();provider->set({});emit changed();
}
QImage Share::cover(const QVariantMap &game) const{
        auto load=[&](QString path)->QImage{
            if(path.isEmpty())return {};
            QUrl url(path);
            if(path.startsWith("image://cards/")&&readCard)return readCard(path.mid(14));
            if(path.startsWith("image://remote/")&&readOnline)return readOnline(path.mid(15));
            if(path.startsWith("image://library/"))path="assets:/viewer/"+path.mid(16);
            else if(url.isLocalFile())path=url.toLocalFile();
            else if(path.startsWith("qrc:/"))path=path.mid(3);
            else if(url.scheme()=="https"||url.scheme()=="http"){
                QNetworkAccessManager net;
                QNetworkRequest request(url);
                request.setTransferTimeout(5000);
                QNetworkReply *reply=net.get(request);
                QEventLoop loop;
                QObject::connect(reply,&QNetworkReply::finished,&loop,&QEventLoop::quit);
                QObject::connect(reply,&QNetworkReply::readyRead,reply,[reply]{if(reply->bytesAvailable()>12582912)reply->abort();});
                QTimer::singleShot(6500,reply,&QNetworkReply::abort);
                if(!reply->isFinished())loop.exec();
                if(reply->error()!=QNetworkReply::NoError)return {};
                QBuffer buffer;buffer.setData(reply->readAll());buffer.open(QIODevice::ReadOnly);
                QImageReader reader(&buffer);return decode(reader);
            }else return {};
            QImageReader reader(path);return decode(reader);
        };
        QImage art;
        QStringList tried;
        for(auto field:{"full","backup","thumb"}){
            auto path=game.value(field).toString();
            if(path.isEmpty()||tried.contains(path))continue;
            tried<<path; art=load(path);if(!art.isNull())break;
        }
        return art;
}
void Share::show(QVariantMap game,QVariantMap drives){
    beginPicture(game,drives,false);
}
void Share::shareNow(QVariantMap game,QVariantMap drives){
    beginPicture(game,drives,android());
}
void Share::beginPicture(QVariantMap game,QVariantMap drives,bool direct){
    drives=effectiveDrives(game,drives);
    if(opened||game.isEmpty())return;
    opened=busy=true;
    QString no=game.value("number").toString();
    filename="猫猫游戏库-#"+no.left(40).replace(QRegularExpression("[^0-9a-zA-Z_-]"),"_")+".png";
    message="正在生成分享图…";emit changed();
    jobs.start([this,key=++generation,game,drives,direct]{
        auto art=cover(game);
        QString error;QImage miniature;QByteArray data;
        auto pic=compose(game,drives,art,error);
        if(!pic.isNull()){
            QBuffer buffer(&data);buffer.open(QIODevice::WriteOnly);
            QImageWriter writer(&buffer,"png");
            if(!writer.write(pic)){error="PNG 编码失败";data.clear();}
            else miniature=pic.scaledToWidth(1440,Qt::SmoothTransformation);
        }
        QString msg=error.isEmpty()?(art.isNull()?"未能读取封面，已用游戏库标志代替":QString("PNG   %1 × %2").arg(pic.width()).arg(pic.height())):error;
        QMetaObject::invokeMethod(this,[this,key,msg,miniature,data,direct]{
            if(key!=generation)return;
            provider->set(miniature);png=data;busy=false;message=msg;
            if(!data.isEmpty())preview="image://poster/"+QString::number(key);
            if(direct&&!data.isEmpty())output(false);
            else emit changed();
        },Qt::QueuedConnection);
    });
}
void Share::output(bool save){
    if(busy||png.isEmpty())return;
#ifdef Q_OS_WIN
    if(!save){
        auto mime=new QMimeData;
        mime->setData("image/png",png);
        mime->setImageData(QImage::fromData(png,"PNG"));
        QGuiApplication::clipboard()->setMimeData(mime);
        message="分享图已复制，可在聊天窗口粘贴";emit changed();return;
    }
    wchar_t name[32768]={};
    filename.toWCharArray(name);
    OPENFILENAMEW dialog{};dialog.lStructSize=sizeof(dialog);
    auto window=QGuiApplication::focusWindow();
    if(window)dialog.hwndOwner=reinterpret_cast<HWND>(window->winId());
    dialog.lpstrFile=name;dialog.nMaxFile=32768;dialog.lpstrDefExt=L"png";
    dialog.lpstrFilter=L"PNG 图片\0*.png\0";dialog.lpstrTitle=L"保存分享图";
    dialog.Flags=OFN_OVERWRITEPROMPT|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR;
    if(!GetSaveFileNameW(&dialog))return;
    message=savePng(QString::fromWCharArray(name),png)?"分享图已保存":"保存失败，请选择可写目录";
#else
    const auto location=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","posterCache","()Ljava/lang/String;").toString();
    if(location.isEmpty()){message="无法访问应用缓存";emit changed();return;}
    busy=true;message=save?"正在准备保存…":"正在打开系统分享…";
    jobs.start([this,key=generation.load(),location,save,data=png,name=filename]{
        auto file=QUuid::createUuid().toString(QUuid::Id128)+".png";
        QDir cache(location+"/posters");
        bool ready=cache.mkpath(".")&&savePng(cache.filePath(file),data);
        QMetaObject::invokeMethod(this,[this,key,ready,save,file,name]{
            if(key!=generation)return;
            busy=false;
            bool ok=ready&&QJniObject::callStaticMethod<jboolean>("cn/maomao/library/viewer/ViewerActivity","sendPoster",
                "(Ljava/lang/String;Ljava/lang/String;Z)Z",QJniObject::fromString(file).object<jstring>(),
                QJniObject::fromString(name).object<jstring>(),jboolean(save));
            message=ok?(save?"请选择保存位置":"请选择接收图片的应用"):(save?"无法保存图片，请重试":"无法打开系统分享，请重试");
            emit changed();
        },Qt::QueuedConnection);
    });
#endif
    emit changed();
}
#if defined(Q_OS_WIN) && defined(POSTER_FIXTURE)
int Share::check(const QString &dir){
    QDir folder(dir);QFile file(folder.filePath("test.json"));
    if(!file.open(QIODevice::ReadOnly))return 51;
    auto data=QJsonDocument::fromJson(file.readAll()).object();
    for(const auto &row:data["games"].toArray()){
        auto game=row.toObject().toVariantMap();
        if(!QRegularExpression("^[a-z0-9-]+$").match(game.value("output").toString()).hasMatch())return 53;
        QImage art(folder.filePath(game.value("image").toString()));
        QString error;
        auto pic=compose(game,data["drives"].toObject().toVariantMap(),art,error);
        if(!pic.isNull())pic.scaledToWidth(810,Qt::SmoothTransformation).save(folder.filePath(game.value("output").toString()+"-view.png"));
        if(pic.isNull()||!pic.save(folder.filePath(game.value("output").toString()+".png")))return 52;
    }
    Entries samples;
    for(auto row:data["games"].toArray()){
        auto sample=row.toObject().toVariantMap();
        sample["number"]=QString::number(1846-samples.size());
        samples<<sample;
    }
    auto load=[&](const QVariantMap &entry){return QImage(folder.filePath(entry["image"].toString()));};
    if(samples.size()<5)return 55;
    auto titles=samples.mid(0,4);
    const QStringList names={"云海列车与落日灯塔","NOVA: THE LAST TRAIN THROUGH A SEA OF CLOUDS",
                             "星の旅人〜遠い空から届いた手紙〜","星海航行日记：在极夜降临前寻找最后一座灯塔与失落的群岛（特别纪念版）"};
    for(int i=0;i<titles.size();++i){
        titles[i]["name"]=names[i];titles[i]["number"]=QString::number(81004-i);
        GameHeading h(names[i],393,680,false);
        if(h.pixels<28||h.height<1)return 66;
        for(int k=0;k<h.layout->lineCount();++k){
            auto line=h.layout->lineAt(k);
            if(line.naturalTextWidth()>line.width()+2)return 67;
        }
        if(i==1){
            QFile report(folder.filePath("title-check.txt"));
            if(report.open(QIODevice::WriteOnly))report.write(QString("NOVA: %1 px, %2 lines").arg(h.pixels).arg(h.layout->lineCount()).toUtf8());
            if(h.layout->lineCount()<2)return 68;
        }
    }
    QString titleError;
    const auto links=data["drives"].toObject().toVariantMap();
    auto preview=sheet(titles,4,1,2,links,load,titleError);
    if(preview.isNull()||!preview.save(folder.filePath("titles.png")))return 69;
    preview.scaledToWidth(1000,Qt::SmoothTransformation).save(folder.filePath("titles-view.png"));
    for(int i:{1,3}){
        auto img=compose(titles[i],links,load(titles[i]),titleError);
        if(img.isNull()||!img.scaledToWidth(980,Qt::SmoothTransformation).save(folder.filePath(QString("title-%1.png").arg(i))))return 70;
    }
    for(int size:{2,4,6}){
        QString error;
        auto img=sheet(samples.mid(0,size),size,0,2,data["drives"].toObject().toVariantMap(),load,error);
        if(img.isNull()||!img.save(folder.filePath(QString("collection-%1.png").arg(size))))return 54;
        img.scaledToWidth(820,Qt::SmoothTransformation).save(folder.filePath(QString("collection-%1-view.png").arg(size)));
    }
    QVariantList games;
    for(auto sample:samples.mid(0,5)){
        sample["full"]=QUrl::fromLocalFile(folder.filePath(sample["image"].toString())).toString();
        games<<sample;
    }
    QTemporaryDir scratch;
    if(!scratch.isValid())return 56;
    auto wait=[this](){
        QEventLoop loop;
        auto link=connect(this,&Share::changed,&loop,[&]{if(!busy)loop.quit();});
        QTimer::singleShot(30000,&loop,&QEventLoop::quit);
        if(busy)loop.exec();
        disconnect(link);
        return !busy&&!png.isEmpty();
    };
    showBatch(games,data["drives"].toObject().toVariantMap());
    if(!wait()||pages()!=2)return 57;
    turn(1);
    if(!wait())return 58;
    writePages(true,scratch.path());
    if(!wait()||done!=2)return 59;
    auto files=QDir(destination).entryList({"*.png"},QDir::Files,QDir::Name);
    if(files.size()!=2||QImageReader(destination+"/"+files.last()).size().height()!=1212)return 60;
    configure(1,2,false,false,false);
    if(!wait()||!drives.isEmpty()||ordered.first().contains("summary"))return 61;
    writePages(true,scratch.path());
    if(!wait()||done!=5)return 62;
    files=QDir(destination).entryList({"*.png"},QDir::Files,QDir::Name);
    if(files.size()!=5||files.first()!="001-#1842.png"||files.last()!="005-#1846.png")return 63;
    configure(2,1,true,true,false);
    if(!wait()||drives.contains("code")||drives.value("uc").toString().isEmpty())return 64;
    writePages(true,scratch.path());stop();jobs.waitForDone();
    if(exporting||busy||done!=0)return 65;
    close();
    QVariantList entries;
    for(int i=0;i<6;++i)entries<<QVariantMap{{"name",QString("Mirror %1").arg(i)},{"url",QString("https://example.org/%1").arg(i)}};
    auto first=games.first().toMap();
    first["download"]=QVariantMap{{"entries",entries},{"code","custom-only"}};
    games[0]=first;
    showBatch(games,links);
    if(!wait()||!split||pages()!=5||drives.value("code")!="custom-only"||drives.contains("uc"))return 71;
    configure(4,0,true,false,false);
    if(!wait()||split||pages()!=2||!drives.isEmpty()||ordered.first().contains("download"))return 72;
    close();
    return 0;
}
#endif

void Share::showBatch(QVariantList games,QVariantMap links){
    if(opened||games.isEmpty())return;
    for(const auto &entry:games){
        auto row=entry.toMap();
        if(!row.isEmpty())original.append(row);
    }
    if(original.isEmpty())return;
    originalDrives=links;opened=true;
    configure(4,0,true,true,true);
}
void Share::configure(int size,int sort,bool includeText,bool qr,bool code){
    if(!isBatch()||exporting)return;
    per=(size==1||size==2||size==6)?size:4;
    page=0;done=0;destination.clear();ordered=original;
    if(sort)std::stable_sort(ordered.begin(),ordered.end(),[sort](const auto &a,const auto &b){
        auto x=a.value("number").toString().toLongLong(),y=b.value("number").toString().toLongLong();
        return sort==1?x>y:x<y;
    });
    if(!includeText)for(auto &row:ordered){row.remove("summary");row.remove("note");}
    split=false;drives.clear();
    for(int i=0;i<ordered.size();++i){
        auto &row=ordered[i];
        if(!qr){row.remove("download");continue;}
        auto group=effectiveDrives(row,originalDrives);
        group.remove("showGlobal");
        if(!code)group.remove("code");
        if(!i)drives=group;
        else if(group!=drives&&per!=1)split=true;
        row["download"]=group;
    }
    if(split)per=1;
    renderPage();
}
void Share::turn(int index){
    if(!isBatch()||exporting||index<0||index>=pages()||index==page)return;
    page=index;renderPage();
}
void Share::renderPage(){
    busy=true;preview.clear();png.clear();message="正在生成预览…";jobs.clear();
    int key=++generation;
    jobs.start([this,key,items=ordered.mid(page*per,per),size=per,index=page,count=pages(),links=drives]{
        int missing=0;
        auto read=[&](const QVariantMap &row)->QImage{
            if(key!=generation)return {};
            auto art=cover(row);if(art.isNull())++missing;return art;
        };
        QString error;
        auto picture=sheet(items,size,index,count,links,read,error);
        if(key!=generation)return;
        auto data=encode(picture,error);
        if(key!=generation)return;
        auto thumb=picture.scaledToWidth(1440,Qt::SmoothTransformation);
        auto msg=error.isEmpty()?QString("PNG   %1 × %2").arg(picture.width()).arg(picture.height()):error;
        if(missing)msg+=QString("   ·   %1 张缺封面").arg(missing);
        QMetaObject::invokeMethod(this,[this,key,thumb,msg,data,items]{
            if(key!=generation)return;
            busy=false;message=msg;png=data;
            filename="猫猫游戏库-"+pageName(page,per,items);
            if(!png.isEmpty()){provider->set(thumb);preview="image://poster/"+QString::number(key);}
            emit changed();
        },Qt::QueuedConnection);
    });
    emit changed();
}
void Share::reveal(){
    if(!destination.isEmpty())QDesktopServices::openUrl(QUrl::fromLocalFile(destination));
}
void Share::stop(){
    if(!exporting)return;
    ++generation;exporting=false;busy=false;
    message=QString("已停止，已生成 %1 张").arg(done);emit changed();
}
void Share::exportAll(bool save){
    if(!isBatch()||busy)return;
#ifdef Q_OS_WIN
    const auto init=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    const auto cleanup=qScopeGuard([&]{if(SUCCEEDED(init))CoUninitialize();});
    using Microsoft::WRL::ComPtr;
    ComPtr<IFileOpenDialog> picker;
    if(FAILED(CoCreateInstance(CLSID_FileOpenDialog,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&picker)))){
        message="无法打开文件夹选择窗口";emit changed();return;
    }
    FILEOPENDIALOGOPTIONS flags=0;
    picker->GetOptions(&flags);
    picker->SetOptions(flags|FOS_PICKFOLDERS|FOS_FORCEFILESYSTEM|FOS_PATHMUSTEXIST|FOS_DONTADDTORECENT);
    picker->SetTitle(L"选择批量分享图的保存位置");
    ComPtr<IShellItem> chosen;
    if(FAILED(picker->Show(GetActiveWindow()))||FAILED(picker->GetResult(&chosen)))return;
    PWSTR path=nullptr;
    if(FAILED(chosen->GetDisplayName(SIGDN_FILESYSPATH,&path)))return;
    auto dir=QString::fromWCharArray(path);CoTaskMemFree(path);
    writePages(save,dir);
#else
    if(!save&&pages()>100){message="一次最多发送 100 张图片，可改用合图或保存全部";emit changed();return;}
    auto dir=QJniObject::callStaticObjectMethod("cn/maomao/library/viewer/ViewerActivity","posterCache","()Ljava/lang/String;").toString();
    if(dir.isEmpty()){message="无法访问应用缓存";emit changed();return;}
    writePages(save,dir+"/posters");
#endif
}
void Share::writePages(bool save,QString folder){
    QString name="猫猫游戏库-"+QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss-zzz");
#ifdef Q_OS_WIN
    if(!QDir(folder).mkdir(name)){message="无法创建文件夹，请选择可写位置";emit changed();return;}
    folder=QDir(folder).filePath(name);destination=folder;
#else
    if(!QDir().mkpath(folder)){message="无法创建缓存目录";emit changed();return;}
#endif
    busy=exporting=true;done=0;message="正在生成分享图…";
    int key=++generation;
    jobs.start([this,key,save,folder,items=ordered,links=drives,size=per,count=pages(),current=page,cached=png,name]{
        QString error;QStringList files,names;
        auto read=[&](const QVariantMap &row){return key==generation?cover(row):QImage();};
        for(int i=0;i<count&&generation==key;++i){
            auto group=items.mid(i*size,size);
            QByteArray data;
            if(i==current&&!cached.isEmpty())data=cached;
            else{
                auto image=sheet(group,size,i,count,links,read,error);
                if(key!=generation)return;
                data=encode(image,error);
            }
            if(!error.isEmpty()||data.isEmpty())break;
            QString file=pageName(i,size,group);names<<file;
#ifdef Q_OS_ANDROID
            file=QUuid::createUuid().toString(QUuid::Id128)+".png";
#endif
            if(key!=generation)return;
            if(!savePng(QDir(folder).filePath(file),data)){error="写入失败，请检查可用空间和目录权限";break;}
            files<<file;
            QMetaObject::invokeMethod(this,[this,key,i]{
                if(key!=generation)return;
                done=i+1;message=QString("正在生成   %1 / %2").arg(done).arg(pages());emit changed();
            },Qt::QueuedConnection);
        }
        QMetaObject::invokeMethod(this,[this,key,save,error,files,names,name]{
            if(key!=generation)return;
            busy=exporting=false;
            if(!error.isEmpty())message=QString("第 %1 张未完成 · ").arg(done+1)+error;
            else{
#ifdef Q_OS_WIN
                message=QString("已保存 %1 张分享图").arg(done);
#else
                bool ok=QJniObject::callStaticMethod<jboolean>("cn/maomao/library/viewer/ViewerActivity","sendPages",
                    "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Z)Z",
                    QJniObject::fromString(files.join('|')).object<jstring>(),QJniObject::fromString(names.join('|')).object<jstring>(),
                    QJniObject::fromString(name).object<jstring>(),jboolean(save));
                message=ok?(save?"请选择保存文件夹":"请选择分享应用"):"无法打开系统选择器";
#endif
            }
            emit changed();
        },Qt::QueuedConnection);
    });
    emit changed();
}
