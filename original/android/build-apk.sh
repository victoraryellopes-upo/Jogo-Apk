#!/usr/bin/env bash
# Gera gta-teresina.apk a partir de dist/index.html (rode `npm run build` antes).
# Requer em $TOOLS (padrão ~/apk): jdk/ (JDK 17), aapt2, android.jar (stubs),
# deb/usr/share/android-framework-res/framework-res.apk, dl/r8-*.jar e dl/apksig-*.jar
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="${TOOLS:-$HOME/apk}"
JAVA="$TOOLS/jdk/bin"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/res/mipmap-xxxhdpi" "$W/assets" "$W/classes" "$W/dex" "$W/sign"
cp "$ROOT/android/icon.png" "$W/res/mipmap-xxxhdpi/icon.png"
cp "$ROOT/dist/index.html" "$W/assets/index.html"

"$TOOLS/aapt2" compile --dir "$W/res" -o "$W/res.zip"
"$TOOLS/aapt2" link -I "$TOOLS/deb/usr/share/android-framework-res/framework-res.apk" \
  --manifest "$ROOT/android/AndroidManifest.xml" -A "$W/assets" -o "$W/base.apk" "$W/res.zip"
"$JAVA/javac" -encoding UTF-8 -nowarn --release 8 -cp "$TOOLS/android.jar" -d "$W/classes" "$ROOT/android/MainActivity.java"
"$JAVA/java" -cp "$TOOLS"/dl/r8-*.jar com.android.tools.r8.D8 --min-api 24 --lib "$TOOLS/android.jar" \
  --output "$W/dex" $(find "$W/classes" -name '*.class')

# adiciona o dex e alinha em 4 bytes os arquivos sem compressão
python3 - "$W" <<'PY'
import sys, zipfile
w = sys.argv[1]
src = zipfile.ZipFile(w + "/base.apk")
items = [(i.filename, src.read(i), i.compress_type) for i in src.infolist()]
items.append(("classes.dex", open(w + "/dex/classes.dex", "rb").read(), zipfile.ZIP_DEFLATED))
with zipfile.ZipFile(w + "/unsigned.apk", "w") as out:
    for name, data, method in items:
        info = zipfile.ZipInfo(name)
        info.compress_type = method
        if method == zipfile.ZIP_STORED:
            offset = out.fp.tell() + 30 + len(name.encode())
            info.extra = b"\0" * ((4 - offset % 4) % 4)
        out.writestr(info, data)
PY

KS="$TOOLS/debug.keystore"
[ -f "$KS" ] || "$JAVA/keytool" -genkeypair -keystore "$KS" -storetype PKCS12 -storepass android -keypass android \
  -alias debug -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=GTA Teresina Debug" >/dev/null 2>&1
"$JAVA/javac" -encoding UTF-8 -cp "$TOOLS"/dl/apksig-*.jar -d "$W/sign" "$ROOT/android/Sign.java"
"$JAVA/java" -cp "$(echo "$TOOLS"/dl/apksig-*.jar):$W/sign" Sign "$KS" "$W/unsigned.apk" "$ROOT/gta-teresina.apk"
echo "OK: $ROOT/gta-teresina.apk"
