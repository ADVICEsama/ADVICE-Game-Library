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
}
