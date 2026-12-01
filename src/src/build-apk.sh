#!/bin/bash
# Rebuild signed APK. Needs /tmp/apk tools (see PRICES-KIT-BUILD-GUIDE.md step 1) and keystore in /downloads/keys-govguide (ks.jks, pw) restored from the private repo.
# Layout expected: $P/app/{AndroidManifest.xml,res/values/strings.xml,res/mipmap-*/ic_launcher.png,src/sd/govguide/MainActivity.java}
# Icons: regenerate PNGs from icon.svg shape (PIL script in HANDOFF.md) if missing.
# Bump --version-code and the number returned by versionCode() in MainActivity for every new APK; sign with the SAME key.
set -e; cd /tmp/apk; P=/downloads/gg/apk; VC=${1:?versionCode}; VN=${2:?versionName}
rm -rf out && mkdir -p out/cls out/dex
./aapt2 compile --dir $P/app/res -o out/res.zip
./aapt2 link -o out/base.apk -I android-34/android.jar --manifest $P/app/AndroidManifest.xml --min-sdk-version 21 --target-sdk-version 34 --version-code $VC --version-name $VN out/res.zip
java -jar ecj.jar -source 8 -target 8 -nowarn -cp android-34/android.jar -d out/cls $P/app/src/sd/govguide/MainActivity.java
java -cp r8.jar com.android.tools.r8.D8 --release --min-api 21 --lib android-34/android.jar --output out/dex $(find out/cls -name '*.class')
python3 - <<'PY'
import zipfile
src=zipfile.ZipFile('/tmp/apk/out/base.apk');dst=open('/tmp/apk/out/aligned.apk','wb');z=zipfile.ZipFile(dst,'w')
def add(name,data,stored):
    zi=zipfile.ZipInfo(name,(2026,11,30,0,0,0));zi.compress_type=zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED
    if stored: zi.extra=b'\0'*((-(dst.tell()+30+len(name.encode())))%4)
    z.writestr(zi,data)
for n in src.namelist(): add(n,src.read(n),src.getinfo(n).compress_type==zipfile.ZIP_STORED)
add('classes.dex',open('/tmp/apk/out/dex/classes.dex','rb').read(),False);z.close()
PY
mkdir -p sgn && java -jar ecj.jar -source 8 -target 8 -nowarn -cp apksig.jar -d sgn $P/../../kit/apk-build-kit/Sign.java 2>/dev/null || true
java -cp sgn:apksig.jar Sign /downloads/keys-govguide/ks.jks /downloads/keys-govguide/pw out/aligned.apk out/signed.apk
./aapt2 dump badging out/signed.apk | head -1
