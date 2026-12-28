#include "Share.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
int main(int argc,char **argv){
    QGuiApplication app(argc,argv);
    QQmlApplicationEngine engine;
    Share poster(engine);
    return argc==2?poster.check(app.arguments().last()):1;
}
