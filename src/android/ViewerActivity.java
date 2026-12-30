package cn.maomao.library.viewer;
import android.view.*;
import android.content.Intent;
import android.os.Bundle;
import org.qtproject.qt.android.bindings.QtActivity;

public final class ViewerActivity extends QtActivity {
    private static volatile String picked="";
    private static volatile boolean high=true;
    private static volatile ViewerActivity current;
    private static final int IMPORT=3845, SAVE_POSTER=3846;
    private static String saving;
    private static final int EXPORT_CARDS=3848, PICK_COVER=3849;
    private static final java.util.concurrent.atomic.AtomicReference<String> editResult=
        new java.util.concurrent.atomic.AtomicReference<>("");
    private static String pendingPath;
    public static String takeEditResult(){return editResult.getAndSet("");}
    public static String documentName(String uri){
        String field=android.provider.OpenableColumns.DISPLAY_NAME;
        try(android.database.Cursor c=current.getContentResolver().query(android.net.Uri.parse(uri),new String[]{field},null,null,null)){
            if(c!=null&&c.moveToFirst()&&!c.isNull(0))return c.getString(0);
        }catch(Exception ignored){}
        return "";
    }
    public static void editDocument(String path,String name){
        ViewerActivity a=current;
        if(a==null){editResult.set("error");return;}
        a.runOnUiThread(()->{
            boolean cover=path.isEmpty(),password=":password".equals(path),opening=cover||password;
            pendingPath=path;
            try{
                Intent i=new Intent(opening?Intent.ACTION_OPEN_DOCUMENT:Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE).setType(password?"*/*":cover?"image/*":"application/octet-stream");
                if(!opening)i.putExtra(Intent.EXTRA_TITLE,name);
                a.startActivityForResult(i,opening?PICK_COVER:EXPORT_CARDS);
            }catch(Exception e){pendingPath=null;editResult.set("error");}
        });
    }
    private void writeCards(String path,android.net.Uri dest){
        try(java.io.InputStream in=new java.io.FileInputStream(path);
            java.io.OutputStream out=getContentResolver().openOutputStream(dest,"wt")){
            byte[] buffer=new byte[65536];
            for(int n;(n=in.read(buffer))!=-1;)out.write(buffer,0,n);
        }catch(Exception e){editResult.set("error");return;}
        editResult.set("ok");
    }
    private static final int SAVE_PAGES=3847;
    private static String[] pageIds,pageNames;
    private static String albumName;
    // Both buttons use the system chooser. Only the selected app receives temporary read access.
    private void sharePictures(String[] ids,String title){
        java.util.ArrayList<android.net.Uri> uris=new java.util.ArrayList<>();
        android.content.ClipData clip=null;
        for(String id:ids){
            android.net.Uri uri=new android.net.Uri.Builder().scheme("content").authority(PosterProvider.AUTHORITY).appendPath(id).build();
            uris.add(uri);
            if(clip==null)clip=android.content.ClipData.newUri(getContentResolver(),title,uri);
            else clip.addItem(new android.content.ClipData.Item(uri));
        }
        Intent send=new Intent(ids.length>1?Intent.ACTION_SEND_MULTIPLE:Intent.ACTION_SEND)
            .setType("image/png").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        if(ids.length>1)send.putParcelableArrayListExtra(Intent.EXTRA_STREAM,uris);
        else send.putExtra(Intent.EXTRA_STREAM,uris.get(0));
        send.setClipData(clip);
        Intent chooser=Intent.createChooser(send,"分享到其他应用");
        chooser.setClipData(clip);
        chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        startActivity(chooser);
    }
    public static boolean sendPages(String rawIds,String rawNames,String album,boolean save){
        ViewerActivity act=current;
        if(act==null)return false;
        String[] ids=rawIds.split("[|]"),names=rawNames.split("[|]");
        if(ids.length!=names.length||ids.length==0)return false;
        for(String id:ids)if(!PosterProvider.file(act,id).isFile())return false;
        java.io.File[] previous=PosterProvider.file(act,ids[0]).getParentFile().listFiles();
        if(previous!=null)for(java.io.File old:previous)
            if(old.isFile()&&System.currentTimeMillis()-old.lastModified()>86400000L)old.delete();
        act.runOnUiThread(()->{
            try{
                if(save){
                    pageIds=ids;pageNames=names;albumName=album;
                    act.startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE),SAVE_PAGES);
                    return;
                }
                act.sharePictures(ids,album);
            }catch(Exception e){act.status("无法打开系统选择器");}
        });
        return true;
    }
    private void saveAlbum(android.net.Uri tree,String[] ids,String[] names,String album){
        int saved=0;
        try{
            android.content.ContentResolver resolver=getContentResolver();
            android.net.Uri root=android.provider.DocumentsContract.buildDocumentUriUsingTree(tree,android.provider.DocumentsContract.getTreeDocumentId(tree));
            android.net.Uri folder=android.provider.DocumentsContract.createDocument(resolver,root,android.provider.DocumentsContract.Document.MIME_TYPE_DIR,album);
            if(folder==null)throw new java.io.IOException();
            for(int i=0;i<ids.length;i++){
                android.net.Uri dest=android.provider.DocumentsContract.createDocument(resolver,folder,"image/png",names[i]);
                if(dest==null)throw new java.io.IOException();
                try(java.io.InputStream in=new java.io.FileInputStream(PosterProvider.file(this,ids[i]));
                    java.io.OutputStream out=resolver.openOutputStream(dest,"wt")){
                    byte[] buffer=new byte[65536];int len;
                    while((len=in.read(buffer))!=-1)out.write(buffer,0,len);
                }
                saved++;
            }
            status("已保存 "+saved+" 张分享图");
        }catch(Exception e){status("已保存 "+saved+" 张，请检查剩余空间和文件夹权限");}
    }
    private void status(String text){
        runOnUiThread(()->android.widget.Toast.makeText(this,text,android.widget.Toast.LENGTH_SHORT).show());
    }
    public static boolean openDrive(String link,String packageName){
        ViewerActivity act=current;
        if(act==null||act.isFinishing()||act.isDestroyed())return false;
        android.net.Uri uri=android.net.Uri.parse(link);
        act.runOnUiThread(()->{
            Intent view=new Intent(Intent.ACTION_VIEW,uri).addCategory(Intent.CATEGORY_BROWSABLE);
            try{
                act.startActivity(view.setPackage(packageName));
            }catch(android.content.ActivityNotFoundException|SecurityException unavailable){
                // Retry the original share URL without restricting it to one app.
                try{
                    act.startActivity(view.setPackage(null));
                }catch(android.content.ActivityNotFoundException|SecurityException noHandler){
                    act.status("未能打开网盘，请复制链接后重试");
                }
            }
        });
        return true;
    }
    public static String posterCache(){
        ViewerActivity act=current;
        return act==null?"":act.getCacheDir().getAbsolutePath();
    }
    public static boolean sendPoster(String id,String name,boolean save){
        ViewerActivity act=current;
        if(act==null)return false;
        java.io.File file=PosterProvider.file(act,id);
        if(!file.isFile())return false;
        java.io.File[] previous=file.getParentFile().listFiles();
        if(previous!=null)for(java.io.File old:previous)
            if(old.isFile()&&System.currentTimeMillis()-old.lastModified()>86400000L)old.delete();
        act.runOnUiThread(()->{
            try{
                if(save){
                    saving=id;
                    Intent create=new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("image/png").putExtra(Intent.EXTRA_TITLE,name);
                    act.startActivityForResult(create,SAVE_POSTER);
                }else{
                    act.sharePictures(new String[]{id},name);
                }
            }catch(Exception e){act.status("未能打开系统选择器");}
        });
        return true;
    }
    private static final java.util.concurrent.atomic.AtomicReference<String> incoming=new java.util.concurrent.atomic.AtomicReference<>("");
    public static String takeIncoming(){return incoming.getAndSet("");}
    private void accept(Intent i){
        if(i==null)return;
        try {
            android.net.Uri uri=null;
            if(Intent.ACTION_VIEW.equals(i.getAction()))uri=i.getData();
            if(Intent.ACTION_SEND.equals(i.getAction()))uri=i.getParcelableExtra(Intent.EXTRA_STREAM);
            if(uri==null && i.getClipData()!=null && i.getClipData().getItemCount()>0 && (Intent.ACTION_VIEW.equals(i.getAction()) || Intent.ACTION_SEND.equals(i.getAction())))uri=i.getClipData().getItemAt(0).getUri();
            if(uri!=null && "content".equals(uri.getScheme()) && uri.getAuthority()!=null
                && !uri.getAuthority().startsWith(getPackageName()))incoming.set(uri.toString());
        } catch(RuntimeException ignored){}
    }
    @Override public void onCreate(Bundle b){super.onCreate(b);current=this;updateRate();if(b==null)accept(getIntent());}
    @Override public void onNewIntent(Intent i){current=this;accept(i);setIntent(i);super.onNewIntent(i);}
    @Override public void onResume(){current=this;super.onResume();}
    public static boolean copyPack(String uri,String path){
        ViewerActivity a=current;
        if(a==null || !uri.startsWith("content://"))return false;
        try(java.io.InputStream in=a.getContentResolver().openInputStream(android.net.Uri.parse(uri));
            java.io.FileOutputStream out=new java.io.FileOutputStream(path)){
            byte[] buf=new byte[65536];int total=0;
            for(int n;(n=in.read(buf))!=-1;){
                total+=n;if(total>97*1024*1024)return false;
                out.write(buf,0,n);
            }
            return total>28;
        } catch(Exception e){return false;}
    }
    @Override public void onDestroy(){if(current==this)current=null;super.onDestroy();}
    @Override public void onWindowFocusChanged(boolean focus){super.onWindowFocusChanged(focus);if(focus)updateRate();}
    private void updateRate(){
        Display d=getWindowManager().getDefaultDisplay();
        if(d==null)return;
        Display.Mode now=d.getMode();
        float rate=0;
        if(high) for(Display.Mode mode:d.getSupportedModes()){
            if(mode.getPhysicalWidth()==now.getPhysicalWidth()&&mode.getPhysicalHeight()==now.getPhysicalHeight())
                rate=Math.max(rate,mode.getRefreshRate());
        }
        WindowManager.LayoutParams attr=getWindow().getAttributes();
        if(attr.preferredRefreshRate!=rate){attr.preferredRefreshRate=rate;getWindow().setAttributes(attr);}
    }
    public static void setHigh(boolean enabled){
        high=enabled;ViewerActivity a=current;if(a!=null)a.runOnUiThread(a::updateRate);
    }
    public static String result(){return picked;}
    public static void selectPack(){
        picked="";
        ViewerActivity a=current;
        if(a==null){picked="-";return;}
        a.runOnUiThread(()->{
            try{
                Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE);
                a.startActivityForResult(i,IMPORT);
            }catch(Exception e){picked="-";}
        });
    }
    @Override public void onActivityResult(int req,int rc,Intent data){
        if(req==EXPORT_CARDS||req==PICK_COVER){
            String path=pendingPath;
            pendingPath=null;
            if(path==null)return;
            android.net.Uri uri=data==null?null:data.getData();
            if(rc!=RESULT_OK||uri==null)editResult.set("cancel");
            else if(!"content".equals(uri.getScheme()))editResult.set("error");
            else if(req==PICK_COVER)editResult.set(uri.toString());
            else new Thread(()->writeCards(path,uri)).start();
            return;
        }
        if(req==SAVE_PAGES){
            String[] ids=pageIds,names=pageNames;String album=albumName;
            pageIds=null;pageNames=null;albumName=null;
            if(rc==RESULT_OK&&data!=null&&data.getData()!=null&&ids!=null)
                new Thread(()->saveAlbum(data.getData(),ids,names,album)).start();
            return;
        }
        if(req==SAVE_POSTER){
            String id=saving;saving=null;
            if(rc==RESULT_OK&&data!=null&&data.getData()!=null){
                new Thread(()->{
                    try{
                        try(java.io.InputStream in=new java.io.FileInputStream(PosterProvider.file(this,id));
                            java.io.OutputStream out=getContentResolver().openOutputStream(data.getData(),"wt")){
                            byte[] buf=new byte[32768];int len;
                            while((len=in.read(buf))!=-1)out.write(buf,0,len);
                        }
                        status("分享图已保存");
                    }catch(Exception e){status("保存失败，请重新选择位置");}
                }).start();
            }
            return;
        }
        if(req!=IMPORT){super.onActivityResult(req,rc,data);return;}
        picked=rc==RESULT_OK && data!=null && data.getData()!=null && "content".equals(data.getData().getScheme()) ? data.getData().toString():"-";
    }
}
