#pragma once
#include <QtCore>
#include <QWindow>
using ImportDone=std::function<void(QJsonObject,QString)>;
void openArticle(QWindow *owner,QUrl url,ImportDone done,bool demo=false);
