package cn.maomao.library.viewer;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import java.security.KeyStore;
import java.util.Base64;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;

public final class LocalVault {
    private static final String ID="maomao.cards.v1";
    public static synchronized String protect(String input,boolean wrap) {
        try {
            KeyStore store=KeyStore.getInstance("AndroidKeyStore");
            store.load(null);
            if(!store.containsAlias(ID)){
                if(!wrap)return null;
                KeyGenerator kg=KeyGenerator.getInstance("AES","AndroidKeyStore");
                kg.init(new KeyGenParameterSpec.Builder(ID,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setKeySize(256).build());
                kg.generateKey();
            }
            SecretKey key=(SecretKey)store.getKey(ID,null);
            Cipher c=Cipher.getInstance("AES/GCM/NoPadding");
            byte[] data=Base64.getDecoder().decode(input),out;
            if(wrap){
                c.init(Cipher.ENCRYPT_MODE,key);
                byte[] iv=c.getIV(),encrypted=c.doFinal(data);
                if(iv.length!=12)return null;
                out=java.nio.ByteBuffer.allocate(12+encrypted.length).put(iv).put(encrypted).array();
            }else{
                if(data.length!=60)return null;
                c.init(Cipher.DECRYPT_MODE,key,new GCMParameterSpec(128,data,0,12));
                out=c.doFinal(data,12,data.length-12);
            }
            return Base64.getEncoder().encodeToString(out);
        } catch(Exception e){return null;}
    }
}
