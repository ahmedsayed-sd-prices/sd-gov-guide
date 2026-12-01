# WebView APK build kit (no Android SDK, proven 30 Nov 2026)

This is the exact workflow used to build and host the Sudan prices APK. It turns any
hosted web app (PWA) into a signed Android APK using only Java 11 plus four downloaded
tools. The app's content updates come from the web app inside the WebView, so users
never reinstall for content changes; only native shell changes need a new APK and the
user's install approval.

## 1. One-time tool setup (about 60 MB total)

```bash
mkdir -p /tmp/apk && cd /tmp/apk
M=https://dl.google.com/android/maven2/com/android/tools
curl -sL -o plat.zip   https://dl.google.com/android/repository/platform-34-ext7_r02.zip
unzip -q -o plat.zip 'android-*/android.jar'          # gives ./android-34/android.jar
curl -sL -o aapt2.jar  $M/build/aapt2/8.5.0-11315950/aapt2-8.5.0-11315950-linux.jar
curl -sL -o r8.jar     $M/r8/8.5.35/r8-8.5.35.jar
curl -sL -o apksig.jar $M/build/apksig/8.5.0/apksig-8.5.0.jar
curl -sL -o ecj.jar    https://repo1.maven.org/maven2/org/eclipse/jdt/ecj/3.33.0/ecj-3.33.0.jar
unzip -o -q aapt2.jar aapt2 && chmod +x aapt2 && ./aapt2 version
```

Notes:
- `javac` exists in the workspace but failed on this code path; ecj works. Use ecj.
- r8 8.5.x is chosen because Java here is 11 (r8 9.x wants newer).
- If your run's versions differ, check `.../maven-metadata.xml` under each path.

## 2. Signing key (once per app, keep it forever)

Generate the password without printing it, keep both files outside the repo, and never
send them in messages or commit them:

```bash
mkdir -p /downloads/keys   # per-app: use a distinct name, e.g. keys-<appname>
python3 -c "import secrets;open('/downloads/keys/pw','w').write(secrets.token_urlsafe(24))"
keytool -genkeypair -v -keystore /downloads/keys/ks.jks -alias <appname> \
  -keyalg RSA -keysize 2048 -validity 10950 \
  -storepass:file /downloads/keys/pw -keypass:file /downloads/keys/pw \
  -dname "CN=<app name>"
```

The SAME key must sign every future update of that app or Android refuses the update.
Back the keystore up through the user's vault/secret-storage route if available.
Never attach ks.jks or pw to any message.

## 3. App skeleton (see template/)

```
app/AndroidManifest.xml      package, versionCode, versionName, permissions
app/res/values/strings.xml   app_name (Arabic label fine)
app/res/mipmap-*/ic_launcher.png   icons, e.g. mdpi 48, hdpi 72, xhdpi 96, xxhdpi 144, xxxhdpi 192
app/src/<pkg>/MainActivity.java    the WebView wrapper
```

Change in the template before building:
- `package` in the manifest AND the Java package/directory must match, and must be
  unique per app (e.g. `sd.prices` is taken).
- `HOME` URL in MainActivity.java, the status-bar color, the `versionCode()` returned
  by the JavascriptInterface (must equal the manifest versionCode).
- app_name in strings.xml.
- Icons: any PNG generator works; a flat colored square with a simple glyph is enough.

MainActivity behavior you get for free: offline fallback to cached pages, external
links open in the browser, downloads handed to the browser, back button navigates the
WebView history first.

## 4. Build, align, sign (every release)

```bash
cd /tmp/apk && set -e; rm -rf out && mkdir -p out/cls out/dex
./aapt2 compile --dir app/res -o out/res.zip
./aapt2 link -o out/base.apk -I android-34/android.jar \
  --manifest app/AndroidManifest.xml --min-sdk-version 21 --target-sdk-version 34 \
  --version-code <N> --version-name <X.Y> out/res.zip
java -jar ecj.jar -source 8 -target 8 -nowarn -cp android-34/android.jar \
  -d out/cls app/src/<pkg path>/MainActivity.java
java -cp r8.jar com.android.tools.r8.D8 --release --min-api 21 \
  --lib android-34/android.jar --output out/dex $(find out/cls -name '*.class')
python3 - <<'E'
import zipfile
src=zipfile.ZipFile('/tmp/apk/out/base.apk');dst=open('/tmp/apk/out/aligned.apk','wb');z=zipfile.ZipFile(dst,'w')
def add(name,data,stored):
    zi=zipfile.ZipInfo(name,(2026,11,30,0,0,0));zi.compress_type=zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED
    if stored: zi.extra=b'\0'*((-(dst.tell()+30+len(name.encode())))%4)
    z.writestr(zi,data)
for n in src.namelist(): add(n,src.read(n),src.getinfo(n).compress_type==zipfile.ZIP_STORED)
add('classes.dex',open('/tmp/apk/out/dex/classes.dex','rb').read(),False);z.close()
E
javac -cp apksig.jar -d sgn sgn/Sign.java   # once; Sign.java is in this kit
java -cp sgn:apksig.jar Sign /downloads/keys/ks.jks /downloads/keys/pw out/aligned.apk out/signed.apk
./aapt2 dump badging out/signed.apk | head -1
```

The python step is a stand-in for zipalign: it rewrites the zip so every STORED entry's
data starts on a 4-byte boundary (resources.arsc must be aligned; apksig v2 signing
verifies this). The Sign helper signs v1+v2 and immediately verifies, printing
`verified=true v1=true v2=true` on success.

## 5. Hosting + updates without reinstall

- Host the web app on GitHub Pages from the same repo (Settings > Pages > main branch,
  root). The WebView wrapper loads that URL; every web deploy reaches installed apps
  on next open. No APK rebuild for content/UI changes.
- Serve a `version.json` next to the app; the web app compares its built-in version
  constant against it and shows an in-app "update available" card with an Arabic
  changelog. Bump that version only for real changes.
- Put the APK in the repo (e.g. `app/<name>.apk`) so Pages serves it at a stable URL
  for direct download. Commit it via the GitHub web upload, like any file.
- Native shell change (new permission, new wrapper feature): bump versionCode and
  versionName, rebuild, re-sign with the SAME key, publish. Android still requires the
  user to approve the install; say so in the update notes.
- versionCode must strictly increase between APKs or Android rejects the update.

## 6. Gotchas learned the hard way

- `usesCleartextTraffic="false"` blocks http:// pages inside the WebView; keep the app https.
- `android:configChanges="orientation|screenSize|keyboardHidden|layoutDirection"` stops
  the WebView reloading on rotation.
- Service workers work in WebView (needed for offline), but require domStorage enabled.
- The APK is untested on a real device until someone installs it; say that plainly in reports.
- /tmp is wiped between sessions: re-download the four tools each build day (step 1),
  keep only the keystore and app skeleton under /downloads.
