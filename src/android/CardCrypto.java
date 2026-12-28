package cn.maomao.library.viewer;
import java.util.Base64;
import javax.crypto.*;
import javax.crypto.spec.*;

public final class CardCrypto {
    public static SecretKey restore(String encoded){return new SecretKeySpec(Base64.getDecoder().decode(encoded),"AES");}
    public static SecretKey derive(String password, String salt) throws Exception {
        PBEKeySpec spec = new PBEKeySpec(password.toCharArray(), Base64.getDecoder().decode(salt),600000,256);
        try {
            return new SecretKeySpec(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded(),"AES");
        } finally { spec.clearPassword(); }
    }
    public static byte[] open(SecretKey key, byte[] data,String aad,String nonce) {
        return run(Cipher.DECRYPT_MODE,key,data,aad,nonce);
    }
    public static byte[] seal(SecretKey key, byte[] data,String aad,String nonce) {
        return run(Cipher.ENCRYPT_MODE,key,data,aad,nonce);
    }
    private static byte[] run(int mode,SecretKey key,byte[] data,String aad,String nonce) {
        try {
            Cipher c=Cipher.getInstance("AES/GCM/NoPadding");
            c.init(mode,key,new GCMParameterSpec(128,Base64.getDecoder().decode(nonce)));
            c.updateAAD(Base64.getDecoder().decode(aad));
            return c.doFinal(data);
        } catch(Exception e){return null;}
    }
}
