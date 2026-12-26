import com.android.apksig.ApkSigner;
import java.io.File;
import java.io.FileInputStream;
import java.security.KeyStore;
import java.security.PrivateKey;
import java.security.cert.X509Certificate;
import java.util.Collections;

/** java Sign keystore entrada.apk saida.apk */
public class Sign {
    public static void main(String[] a) throws Exception {
        char[] pass = "android".toCharArray();
        KeyStore ks = KeyStore.getInstance("PKCS12");
        ks.load(new FileInputStream(a[0]), pass);
        ApkSigner.SignerConfig signer = new ApkSigner.SignerConfig.Builder(
            "debug", (PrivateKey) ks.getKey("debug", pass),
            Collections.singletonList((X509Certificate) ks.getCertificate("debug"))).build();
        new ApkSigner.Builder(Collections.singletonList(signer))
            .setInputApk(new File(a[1])).setOutputApk(new File(a[2]))
            .setMinSdkVersion(24).build().sign();
    }
}
