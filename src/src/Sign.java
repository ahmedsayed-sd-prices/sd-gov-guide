import com.android.apksig.*;
import java.io.*;
import java.nio.file.*;
import java.security.*;
import java.security.cert.X509Certificate;
import java.util.*;
public class Sign {
  public static void main(String[] a) throws Exception {
    String pw = new String(Files.readAllBytes(Paths.get(a[1]))).trim();
    KeyStore ks = KeyStore.getInstance("JKS");
    try (InputStream in = new FileInputStream(a[0])) { ks.load(in, pw.toCharArray()); }
    PrivateKey k = (PrivateKey) ks.getKey("govguide", pw.toCharArray());
    X509Certificate c = (X509Certificate) ks.getCertificate("govguide");
    ApkSigner.SignerConfig sc = new ApkSigner.SignerConfig.Builder("govguide", k, Arrays.asList(c)).build();
    new ApkSigner.Builder(Arrays.asList(sc)).setInputApk(new File(a[2])).setOutputApk(new File(a[3])).setMinSdkVersion(21).setV1SigningEnabled(true).setV2SigningEnabled(true).build().sign();
    ApkVerifier.Result r = new ApkVerifier.Builder(new File(a[3])).setMinCheckedPlatformVersion(21).build().verify();
    System.out.println("verified=" + r.isVerified() + " v1=" + r.isVerifiedUsingV1Scheme() + " v2=" + r.isVerifiedUsingV2Scheme() + " errors=" + r.getErrors());
  }
}
