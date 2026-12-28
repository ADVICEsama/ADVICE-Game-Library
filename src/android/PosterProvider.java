package cn.maomao.library.viewer;

import android.content.*;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.*;

// One read grant per exported PNG. Never expose the cards or other app storage.
public final class PosterProvider extends ContentProvider {
    static final String AUTHORITY="cn.maomao.library.viewer.poster";
    static File file(Context c,String name) {
        if(name==null||!name.matches("[a-f0-9]{32}\\.png"))throw new IllegalArgumentException();
        return new File(new File(c.getCacheDir(),"posters"),name);
    }
    private File resolve(Uri uri){
        if(!AUTHORITY.equals(uri.getAuthority())||uri.getPathSegments().size()!=1)throw new IllegalArgumentException();
        return file(getContext(),uri.getLastPathSegment());
    }
    @Override public boolean onCreate(){return true;}
    @Override public String getType(Uri uri){resolve(uri);return "image/png";}
    @Override public ParcelFileDescriptor openFile(Uri uri,String mode)throws FileNotFoundException{
        if(!"r".equals(mode))throw new FileNotFoundException();
        return ParcelFileDescriptor.open(resolve(uri),ParcelFileDescriptor.MODE_READ_ONLY);
    }
    @Override public Cursor query(Uri uri,String[] projection,String s,String[] a,String order){
        File f=resolve(uri);
        if(projection==null)projection=new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE};
        MatrixCursor cursor=new MatrixCursor(projection);
        MatrixCursor.RowBuilder row=cursor.newRow();
        for(String key:projection)row.add(OpenableColumns.DISPLAY_NAME.equals(key)?"猫猫游戏库-"+f.getName().substring(0,8)+".png":
                OpenableColumns.SIZE.equals(key)?Long.valueOf(f.length()):null);
        return cursor;
    }
    @Override public Uri insert(Uri u,ContentValues v){throw new UnsupportedOperationException();}
    @Override public int delete(Uri u,String s,String[] a){throw new UnsupportedOperationException();}
    @Override public int update(Uri u,ContentValues v,String s,String[] a){throw new UnsupportedOperationException();}
}
