#include "Catalog.h"
#include <QWindow>
#include <windows.h>
#include <wrl.h>
#include <shlwapi.h>
#include <WebView2.h>

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
constexpr auto origin=L"https://viewer.maomao.invalid/index.html";
class LocalRecords final:public QObject {
    ComPtr<ICoreWebView2Controller> controller;
    ComPtr<ICoreWebView2> web;
    std::function<void(QJsonArray)> callback;
    bool fixture=false;
    void trace(QString s){
        if(!fixture)return;
        QFile file(QCoreApplication::applicationDirPath()+"/records-qa.log");if(file.open(QIODevice::Append))file.write(s.toUtf8()+"\n");
    }
    void done(QJsonArray values={}){
        trace("arrays "+QString::number(values.size()));
        if(!callback)return;
        auto fn=std::exchange(callback,std::function<void(QJsonArray)>());
        QTimer::singleShot(0,this,[this,fn,values]{
            if(controller)controller->Close();
            web.Reset();controller.Reset();deleteLater();fn(values);
        });
    }
    void start(ICoreWebView2Environment *env,ICoreWebView2Controller *session){
        trace("controller");controller=session;controller->put_IsVisible(FALSE);
        if(FAILED(controller->get_CoreWebView2(&web))||!web){done();return;}
        QPointer<LocalRecords> self(this);
        ComPtr<ICoreWebView2Environment> localEnv(env);
        EventRegistrationToken token{};
        // Serve a blank page locally under the classic viewer origin. No catalog scripts run.
        if(FAILED(web->AddWebResourceRequestedFilter(L"*",COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL))||
            FAILED(web->add_WebResourceRequested(Callback<ICoreWebView2WebResourceRequestedEventHandler>(
            [localEnv](auto,ICoreWebView2WebResourceRequestedEventArgs *args)->HRESULT{
                ComPtr<ICoreWebView2WebResourceResponse> response;
                static constexpr char blank[]="<!doctype html><html><body></body></html>";
                ComPtr<IStream> stream;
                stream.Attach(SHCreateMemStream(reinterpret_cast<const BYTE*>(blank),sizeof(blank)-1));
                auto hr=localEnv->CreateWebResourceResponse(stream.Get(),200,L"OK",L"Content-Type: text/html\r\nCache-Control: no-store",&response);
                return FAILED(hr)?hr:args->put_Response(response.Get());
            }).Get(),&token))){done();return;}
        auto hr=web->add_NavigationCompleted(Callback<ICoreWebView2NavigationCompletedEventHandler>(
          [self](auto,ICoreWebView2NavigationCompletedEventArgs *e)->HRESULT{
            if(!self||!self->callback)return S_OK;
            BOOL ok=FALSE;e->get_IsSuccess(&ok);LPWSTR source=nullptr;
            self->web->get_Source(&source);
            bool allowed=ok&&source&&!wcscmp(source,origin);CoTaskMemFree(source);
            self->trace("navigation "+QString::number(allowed));if(!allowed){self->done();return S_OK;}
            QString script=self->fixture?"localStorage.setItem('gg2.queries','[\"QA history\"]');":"";
            script+=R"(['gg2.favs','gg2.recents','gg2.queries'].map(k=>JSON.parse(localStorage.getItem(k)||'[]')))";
            auto result=self->web->ExecuteScript(script.toStdWString().c_str(),Callback<ICoreWebView2ExecuteScriptCompletedHandler>(
              [self](HRESULT status,LPCWSTR json)->HRESULT{
                if(self)self->trace(QString::number(status)+" script result "+QString::number(json?wcslen(json):0));
                if(self)self->done(SUCCEEDED(status)&&json?QJsonDocument::fromJson(QString::fromWCharArray(json).toUtf8()).array():QJsonArray());
                return S_OK;
              }).Get());
            if(FAILED(result))self->done();
            return S_OK;
          }).Get(),&token);
        if(FAILED(hr)||FAILED(web->Navigate(origin)))done();
    }
public:
    LocalRecords(Catalog *owner,QWindow *window,QString path,bool test,std::function<void(QJsonArray)> fn)
        :QObject(owner),callback(std::move(fn)),fixture(test){
        QPointer<LocalRecords> self(this);
        QTimer::singleShot(15000,this,[this]{done();});
        auto handle=reinterpret_cast<HWND>(window->winId());
        auto hr=CreateCoreWebView2EnvironmentWithOptions(nullptr,QDir::toNativeSeparators(path).toStdWString().c_str(),nullptr,
            Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
            [self,handle](HRESULT status,ICoreWebView2Environment *env)->HRESULT{
                if(!self||!self->callback)return S_OK;
                self->trace("environment "+QString::number(status));if(!env||FAILED(status)){self->done();return S_OK;}
                ComPtr<ICoreWebView2Environment> localEnv(env);
                auto created=env->CreateCoreWebView2Controller(handle,Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                    [self,localEnv](HRESULT code,ICoreWebView2Controller *c)->HRESULT{
                        if(self&&self->callback){
                            if(FAILED(code)||!c)self->done();else self->start(localEnv.Get(),c);
                        }
                        return S_OK;
                    }).Get());
                if(FAILED(created))self->done();
                return S_OK;
            }).Get());
        trace("begin "+QString::number(hr));if(FAILED(hr))done();
    }
    ~LocalRecords(){if(controller)controller->Close();}
};
}
void Catalog::readWindowsRecords(){
    if(migration=="正在读取…")return;
    auto dir=qEnvironmentVariable("LOCALAPPDATA")+"/MaoMaoOpen/Viewer/ViewerProfile";
    if(testing){
        auto temporary=new QTemporaryDir(QCoreApplication::applicationDirPath()+"/qa-records-XXXXXX");
        if(!temporary->isValid()){migration=temporary->errorString();delete temporary;emit localChanged();return;}
        connect(this,&QObject::destroyed,[temporary]{delete temporary;});
        dir=temporary->path();
    }
    if(!QFileInfo(dir).isDir()){migration="未找到经典观众端的本机记录";emit localChanged();return;}
    QWindow *window=QGuiApplication::focusWindow();
    if(!window)window=QGuiApplication::topLevelWindows().value(0);
    if(!window){migration="窗口尚未就绪";emit localChanged();return;}
    migration="正在读取…";emit localChanged();
    new LocalRecords(this,window,dir,testing,[this](QJsonArray lists){mergeLegacy(lists);});
}
