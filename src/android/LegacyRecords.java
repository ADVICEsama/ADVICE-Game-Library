package cn.maomao.library.viewer;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.webkit.WebView;
import android.webkit.WebViewClient;

// Only created on an explicit import. Use a blank, network-disabled document
// at the former viewer's origin to read its own three local storage keys.
public final class LegacyRecords {
    private static volatile String result = "";
    private static final String ORIGIN = "https://appassets.androidplatform.net/index.html";
    private static final String READ =
        "(function(){function get(k){try{var a=JSON.parse(localStorage.getItem('gg2.'+k));" +
        "return Array.isArray(a)?a:[]}catch(e){return []}}" +
        "return [get('favs'),get('recents'),get('queries')]})()";
    public static String poll() { return result; }
    public static void begin(Context context) {
        result = "";
        Handler ui = new Handler(Looper.getMainLooper());
        ui.post(() -> {
            try {
                WebView view = new WebView(context);
                Runnable timeout = () -> { result = "error"; view.destroy(); };
                ui.postDelayed(timeout, 10000);
                view.getSettings().setBlockNetworkLoads(true);
                view.getSettings().setAllowContentAccess(false);
                view.getSettings().setAllowFileAccess(false);
                view.getSettings().setDomStorageEnabled(true);
                view.getSettings().setJavaScriptEnabled(true);
                view.setWebViewClient(new WebViewClient() {
                    @Override public void onPageFinished(WebView web, String url) {
                        if (!ORIGIN.equals(url)) return;
                        web.evaluateJavascript(READ, value -> {
                            if (!result.isEmpty()) return;
                            ui.removeCallbacks(timeout);
                            result = value == null ? "error" : value;
                            ui.post(web::destroy);
                        });
                    }
                });
                view.loadDataWithBaseURL(ORIGIN, "<!doctype html><title>Import</title>", "text/html", "UTF-8", null);
            } catch (RuntimeException e) { result = "error"; }
        });
    }
}
