package cn.maomao.library.viewer;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.URL;
import javax.net.ssl.HttpsURLConnection;

// Android trust store and HTTPS. No WebView, cookies or login state.
public final class RemoteImage {
    public static byte[] read(String address) {
        HttpsURLConnection c = null;
        try {
            URL u = new URL(address);
            if (!"https".equals(u.getProtocol()) || u.getUserInfo()!=null) return null;
            c = (HttpsURLConnection)u.openConnection();
            c.setConnectTimeout(4500);
            c.setReadTimeout(6000);
            c.setRequestProperty("Accept","image/*");
            if(c.getResponseCode()!=200 || c.getContentLength()>12582912) return null;
            try (InputStream in=c.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()) {
                byte[] b=new byte[8192];
                for(int n;(n=in.read(b))!=-1;){
                    if(out.size()+n>12582912)return null;
                    out.write(b,0,n);
                }
                return out.toByteArray();
            }
        } catch(Exception ignored) {return null;}
        finally { if(c!=null)c.disconnect(); }
    }
    public static int postCards(String address, String body, String path) {
        HttpsURLConnection c = null;
        try {
            URL url = new URL(address);
            if (!"https".equals(url.getProtocol()) || url.getUserInfo()!=null) return 0;
            c = (HttpsURLConnection)url.openConnection();
            c.setInstanceFollowRedirects(false);
            c.setUseCaches(false);
            c.setConnectTimeout(10000);
            c.setReadTimeout(15000);
            c.setRequestMethod("POST");
            c.setRequestProperty("Content-Type","application/json");
            c.setRequestProperty("Accept-Encoding","identity");
            byte[] data = body.getBytes("UTF-8");
            c.setDoOutput(true);
            c.setFixedLengthStreamingMode(data.length);
            try (java.io.OutputStream out=c.getOutputStream()) { out.write(data); }
            int status=c.getResponseCode(), limit=97*1024*1024;
            if(status!=200)return status;
            if(c.getContentLength()>limit)return 413;
            long deadline=android.os.SystemClock.elapsedRealtime()+120000;
            try (InputStream in=c.getInputStream(); java.io.FileOutputStream file=new java.io.FileOutputStream(path)) {
                byte[] buffer=new byte[65536];
                for(int n;(n=in.read(buffer))!=-1;){
                    if(android.os.SystemClock.elapsedRealtime()>deadline)return -1;
                    if((limit-=n)<0)return 413;
                    file.write(buffer,0,n);
                }
            }
            return 200;
        } catch (java.net.SocketTimeoutException | java.net.SocketException | java.net.UnknownHostException e) {
            return -1;
        } catch (Exception ignored) { return 0; }
        finally { if(c!=null)c.disconnect(); }
    }
}
