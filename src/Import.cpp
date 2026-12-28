#include "Import.h"
#include <QGuiApplication>
#include <QResizeEvent>
#include <QScreen>
#include <windows.h>
#include <wrl.h>
#include <WebView2.h>

using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Callback;
namespace {
class ArticleWindow final:public QWindow{
    QUrl target;
    ImportDone finish;
    bool fixture,reading=false,closed=false;
    int epoch=0;
    QString previous;
    void trace(QString value){
        if(!fixture)return;
        QFile file(QCoreApplication::applicationDirPath()+"/browser-qa.log");
        if(file.open(QIODevice::Append))file.write(value.toUtf8()+"\n");
    }
    QTimer poll;
    ComPtr<ICoreWebView2Controller> controller;
    ComPtr<ICoreWebView2> browser;
    HWND button=nullptr;
    HWND hwnd(){return reinterpret_cast<HWND>(winId());}
    bool allowed(QString address)const{
        if(fixture)return address=="about:blank"||address.startsWith("data:text/html");
        QUrl u(address,QUrl::StrictMode);
        return u.isValid()&&u.userInfo().isEmpty()&&u.host()==target.host()&&u.port()==target.port()&&
            (u.scheme()==target.scheme()||(target.scheme()=="http"&&u.scheme()=="https"));
    }
    QString current(){
        LPWSTR raw=nullptr;if(!browser||FAILED(browser->get_Source(&raw)))return {};
        auto text=QString::fromWCharArray(raw);CoTaskMemFree(raw);return text;
    }
    void end(QJsonObject data={},QString error={}){
        if(closed)return;
        trace("done "+error);closed=true;poll.stop();
        hide();
        auto done=std::move(finish);
        QTimer::singleShot(0,this,[this,done,data,error]{
            if(controller)controller->Close();
            browser.Reset();controller.Reset();done(data,error);deleteLater();
        });
    }
    void resize(){
        RECT bounds{};GetClientRect(hwnd(),&bounds);
        bounds.top=qRound(40*devicePixelRatio());
        if(button)MoveWindow(button,0,0,bounds.right,bounds.top,TRUE);
        if(controller)controller->put_Bounds(bounds);
    }
    void readPage(bool manual){
        trace("poll "+current().left(32));
        if(closed||reading||!browser||!allowed(current()))return;
        QFile file(":/page.js");if(!file.open(QIODevice::ReadOnly)){end({},"无法加载网页提取组件");return;}
        QString js=QString::fromUtf8(file.readAll());
        QPointer<ArticleWindow> self(this);auto stamp=epoch;reading=true;
        auto hr=browser->ExecuteScript(js.toStdWString().c_str(),Callback<ICoreWebView2ExecuteScriptCompletedHandler>(
            [self,stamp,manual](HRESULT status,LPCWSTR result)->HRESULT{
                if(!self||self->closed)return S_OK;
                self->reading=false;
                if(FAILED(status)||!result||stamp!=self->epoch||!self->allowed(self->current()))return S_OK;
                auto raw=QString::fromWCharArray(result);self->trace("read "+QString::number(raw.size()));if(raw.size()>2400000)return S_OK;
                auto obj=QJsonDocument::fromJson(raw.toUtf8()).object();
                if(obj.isEmpty()){self->previous.clear();return S_OK;}
                auto fingerprint=obj["title"].toString()+obj["text"].toString();
                if(manual||(obj["article"].toBool()&&self->previous==fingerprint))self->end(obj);
                else self->previous=fingerprint;
                return S_OK;
            }).Get());
        if(FAILED(hr))reading=false;
    }
    void attach(ICoreWebView2Controller *c){
        trace("controller created");controller=c;
        if(FAILED(c->get_CoreWebView2(&browser))||!browser){end({},"无法创建网页");return;}
        ComPtr<ICoreWebView2Settings> settings;
        browser->get_Settings(&settings);
        if(!settings){end({},"无法配置浏览器");return;}
        settings->put_IsWebMessageEnabled(FALSE);settings->put_AreHostObjectsAllowed(FALSE);
        settings->put_AreDevToolsEnabled(FALSE);
        ComPtr<ICoreWebView2Settings4> autofill;
        if(SUCCEEDED(settings.As(&autofill))){
            autofill->put_IsPasswordAutosaveEnabled(FALSE);autofill->put_IsGeneralAutofillEnabled(FALSE);
        }
        EventRegistrationToken token{};
        browser->add_PermissionRequested(Callback<ICoreWebView2PermissionRequestedEventHandler>(
            [](auto,ICoreWebView2PermissionRequestedEventArgs *e)->HRESULT{return e->put_State(COREWEBVIEW2_PERMISSION_STATE_DENY);}).Get(),&token);
        browser->add_NewWindowRequested(Callback<ICoreWebView2NewWindowRequestedEventHandler>(
            [](auto,ICoreWebView2NewWindowRequestedEventArgs *e)->HRESULT{return e->put_Handled(TRUE);}).Get(),&token);
        ComPtr<ICoreWebView2_4> core;
        if(FAILED(browser.As(&core))){end({},"请更新 WebView2 后再试");return;}
        core->add_DownloadStarting(Callback<ICoreWebView2DownloadStartingEventHandler>(
            [](auto,ICoreWebView2DownloadStartingEventArgs *e)->HRESULT{return e->put_Cancel(TRUE);}).Get(),&token);
        QPointer<ArticleWindow> self(this);
        browser->add_NavigationStarting(Callback<ICoreWebView2NavigationStartingEventHandler>(
            [self](auto,ICoreWebView2NavigationStartingEventArgs *e)->HRESULT{
                LPWSTR raw=nullptr;e->get_Uri(&raw);auto uri=QString::fromWCharArray(raw);CoTaskMemFree(raw);
                if(self)self->trace("navigate "+uri.left(32));
                if(!self||self->closed||!self->allowed(uri)){e->put_Cancel(TRUE);return S_OK;}
                self->epoch++;self->previous.clear();self->poll.stop();return S_OK;
            }).Get(),&token);
        browser->add_NavigationCompleted(Callback<ICoreWebView2NavigationCompletedEventHandler>(
            [self](auto,ICoreWebView2NavigationCompletedEventArgs *e)->HRESULT{
                if(!self||self->closed)return S_OK;
                BOOL ok=FALSE;e->get_IsSuccess(&ok);
                self->trace(ok?"loaded":"failed");if(ok)self->poll.start();
                else self->setTitle("页面无法打开或跳往其他网站，请核对详情页地址");
                return S_OK;
            }).Get(),&token);
        resize();controller->put_IsVisible(TRUE);
        if(fixture)browser->NavigateToString(L"<html><title>Fixture</title><article><h1>QA game</h1><p>First paragraph for local verification.</p><p>Second paragraph</p></article></html>");
        else browser->Navigate(target.toString(QUrl::FullyEncoded).toStdWString().c_str());
    }
    void resizeEvent(QResizeEvent *)override{resize();}
    void closeEvent(QCloseEvent *e)override{e->ignore();end({},"已取消读取，草稿保留");}
    bool nativeEvent(const QByteArray &,void *event,qintptr *)override{
        auto msg=static_cast<MSG*>(event);
        if(msg->message==WM_COMMAND&&LOWORD(msg->wParam)==17){readPage(true);return true;}
        return false;
    }
public:
    ArticleWindow(QWindow *owner,QUrl page,ImportDone done,bool test):target(page),finish(done),fixture(test){
        setTitle("请手动完成验证，详情页稳定后自动读取   ·   "+target.host());
        if(owner){setTransientParent(owner);setModality(Qt::WindowModal);}
        auto bounds=screen()->availableGeometry();
        QWindow::resize(qMin(1050,bounds.width()-30),qMin(760,bounds.height()-60));
        setPosition(bounds.center()-QPoint(width()/2,height()/2));
        poll.setInterval(850);connect(&poll,&QTimer::timeout,this,[this]{readPage(false);});
        trace("begin");if(test)setPosition(-4000,-4000);show();
        button=CreateWindowW(L"BUTTON",L"读取当前详情页",WS_CHILD|WS_VISIBLE|BS_PUSHBUTTON,0,0,500,40,hwnd(),(HMENU)17,GetModuleHandleW(nullptr),nullptr);
        auto folder=QDir::toNativeSeparators(QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation)+"/Article");
        QPointer<ArticleWindow> self(this);
        auto hr=CreateCoreWebView2EnvironmentWithOptions(nullptr,folder.toStdWString().c_str(),nullptr,
            Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>([self](HRESULT status,ICoreWebView2Environment *env)->HRESULT{
                if(!self||self->closed)return S_OK;
                if(FAILED(status)||!env){self->end({},"无法启动 WebView2，可改用 HTML 导入");return S_OK;}
                auto result=env->CreateCoreWebView2Controller(self->hwnd(),Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                    [self](HRESULT status,ICoreWebView2Controller *c)->HRESULT{
                        if(!self||self->closed)return S_OK;
                        if(FAILED(status)||!c)self->end({},"浏览器初始化失败");else self->attach(c);
                        return S_OK;
                    }).Get());
                if(FAILED(result))self->end({},"无法创建内置浏览器");return S_OK;
            }).Get());
        if(FAILED(hr))end({},"无法打开浏览器，请检查 WebView2 运行时");
    }
};
}
void openArticle(QWindow *owner,QUrl url,ImportDone done,bool demo){
    new ArticleWindow(owner,url,std::move(done),demo);
}
