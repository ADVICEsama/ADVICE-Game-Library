#pragma once
#include <QQuickWindow>
#include <QQuickItem>
#include <QCoreApplication>
#include <QMouseEvent>
#include <QKeyEvent>
#include <QWheelEvent>
#include <QDir>
#include <QTimer>

// Only registered for explicit QA runs. Send through Qt's normal window hit testing.
class PointerProbe final : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE void key(QQuickWindow *win,int key,int mods=0){
        if(!win){QCoreApplication::exit(79);return;}
        for(auto type:{QEvent::KeyPress,QEvent::KeyRelease}){
            QKeyEvent event(type,key,Qt::KeyboardModifiers::fromInt(mods));
            QCoreApplication::sendEvent(win,&event);
        }
    }
    Q_INVOKABLE void send(QQuickItem *target, int delta=0, int pixel=0){
        if(!target||!target->window()){QCoreApplication::exit(81);return;}
        auto *w=target->window();
        auto p=target->mapToScene(target->boundingRect().center());
        auto global=w->mapToGlobal(p.toPoint());
        if(delta||pixel){
            QWheelEvent wheel(p,global,QPoint(0,pixel),QPoint(0,delta),Qt::NoButton,Qt::NoModifier,Qt::NoScrollPhase,false);
            QCoreApplication::sendEvent(w,&wheel);
        }else{
            for(auto type:{QEvent::MouseButtonPress,QEvent::MouseButtonRelease}){
                QMouseEvent click(type,p,global,Qt::LeftButton,type==QEvent::MouseButtonPress?Qt::LeftButton:Qt::NoButton,Qt::NoModifier);
                QCoreApplication::sendEvent(w,&click);
            }
        }
    }
    Q_INVOKABLE void hover(QQuickItem *item,int x,int y){
        if(!item||!item->window()){QCoreApplication::exit(74);return;}
        auto *w=item->window();
        auto p=item->mapToScene(QPointF(x,y));
        QMouseEvent move(QEvent::MouseMove,p,w->mapToGlobal(p.toPoint()),Qt::NoButton,Qt::NoButton,Qt::NoModifier);
        QCoreApplication::sendEvent(w,&move);
    }
    Q_INVOKABLE void rightClick(QQuickItem *item){
        if(!item||!item->window()){QCoreApplication::exit(74);return;}
        auto w=item->window();
        auto p=item->mapToScene(item->boundingRect().center());
        for(auto type:{QEvent::MouseButtonPress,QEvent::MouseButtonRelease}){
            QMouseEvent click(type,p,w->mapToGlobal(p.toPoint()),Qt::RightButton,type==QEvent::MouseButtonPress?Qt::RightButton:Qt::NoButton,Qt::NoModifier);
            QCoreApplication::sendEvent(w,&click);
        }
    }
    Q_INVOKABLE void corner(QQuickWindow *w,int dx,int dy){
        const auto origin=QPointF(w->width()-3,w->height()-3);
        for(int i=0;i<=5;++i){
            auto p=origin+QPointF(dx,dy)*(qMin(i,4)/4.);
            QMouseEvent e(i==0?QEvent::MouseButtonPress:i==5?QEvent::MouseButtonRelease:QEvent::MouseMove,
                p,w->mapToGlobal(p.toPoint()),i==0||i==5?Qt::LeftButton:Qt::NoButton,i==5?Qt::NoButton:Qt::LeftButton,Qt::NoModifier);
            QCoreApplication::sendEvent(w,&e);
        }
    }
    Q_INVOKABLE void swipe(QQuickItem *item,int dx,int dy){
        auto w=item->window();
        auto start=item->mapToScene(item->boundingRect().center());
        for(int i=0;i<=13;++i)QTimer::singleShot(i*15,w,[=]{
            auto p=start+QPointF(dx,dy)*(qMin(i,12)/12.);
            QMouseEvent move(i==0?QEvent::MouseButtonPress:i==13?QEvent::MouseButtonRelease:QEvent::MouseMove,
                p,w->mapToGlobal(p.toPoint()),i==0||i==13?Qt::LeftButton:Qt::NoButton,i==13?Qt::NoButton:Qt::LeftButton,Qt::NoModifier);
            move.setTimestamp(10000+i*15);
            QCoreApplication::sendEvent(w,&move);
        });
    }
    Q_INVOKABLE void dragBar(QQuickItem *bar,bool down){
        if(!bar||!bar->window()){QCoreApplication::exit(79);return;}
        auto win=bar->window();
        auto handle=bar->property("contentItem").value<QQuickItem*>();
        if(!handle){QCoreApplication::exit(78);return;}
        auto start=handle->mapToScene(handle->boundingRect().center());
        auto end=bar->mapToScene(QPointF(bar->width()/2,down?bar->height():0));
        for(int i=0;i<=25;++i){
            auto point=start+(end-start)*(qMin(i,24)/24.);
            QMouseEvent move(i==0?QEvent::MouseButtonPress:i==25?QEvent::MouseButtonRelease:QEvent::MouseMove,
              point,win->mapToGlobal(point.toPoint()),i==0||i==25?Qt::LeftButton:Qt::NoButton,
              i==25?Qt::NoButton:Qt::LeftButton,Qt::NoModifier);
            QCoreApplication::sendEvent(win,&move);
        }
    }
    Q_INVOKABLE bool shot(QQuickWindow *w,int step){
        if(!w||step<0||step>99)return false;
        return w->grabWindow().save(QDir(QCoreApplication::applicationDirPath()).filePath(QString("design-%1.png").arg(step)));
    }
    Q_INVOKABLE void capture(QQuickWindow *w, bool admin){
        w->grabWindow().save(QDir(QCoreApplication::applicationDirPath()).filePath(QString(admin?"batch":"menu")+(w->width()<1100?"-small-qa.png":"-qa.png")));
    }
};
