#pragma once
#include "NativeData.h"
namespace native {
QStringList imageLinks(QString html,QStringList urls,QString text);
Obj separateTags(const QString &source,const Obj &tax);
Obj enabledLabels(const Obj &all);
QString importPrompt(const Obj &tax);
Obj assistant(QString,Obj,const Obj &,const Obj &);
}
