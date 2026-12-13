#!/usr/bin/env bash
# CryoPeta Android: bangun APK tanpa Gradle dari aplikasi web yang sama (index.html PWA).
#   bash android/build.sh <folder-web> [keluaran.apk]
# <folder-web> berisi index.html (dari pwa/ atau repo cryopeta-app). Versi diambil dari APP_VERSION di index.html.
# Alat: Android SDK di $ANDROID_HOME (build-tools: aapt2, d8, zipalign, apksigner; platforms/android-NN/android.jar).
#   Tanpa SDK: set AAPT2, ANDROID_JAR, dan pakai dalvik-exchange/zipalign/apksigner dari apt.
# Tanda tangan: KEYSTORE (berkas .jks/.p12), KS_PASS, KEY_ALIAS. Tanpa itu dipakai kunci sementara (APK uji saja,
# tidak bisa memperbarui instalasi yang ditandatangani kunci rilis).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WEB="$(cd "${1:?folder web}" && pwd)"
PKG=id.tragulus.cryopeta; MIN_SDK=24; TARGET_SDK=34
VER=$(grep -oP "APP_VERSION='\K[0-9.]+" "$WEB/index.html" | head -1)
[ -n "$VER" ] || { echo "APP_VERSION tidak ditemukan" >&2; exit 1; }
IFS=. read -r MA MI PA <<<"$VER"; CODE=$(( ${MA:-0}*10000 + ${MI:-0}*100 + ${PA:-0} ))
OUT="${2:-$HERE/out/cryopeta-$VER.apk}"; mkdir -p "$(dirname "$OUT")"
B="$(mktemp -d)"; trap 'rm -rf "$B"' EXIT
echo "CryoPeta Android $VER (versionCode $CODE)"

if [ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME/build-tools" ]; then
  BT="$ANDROID_HOME/build-tools/$(ls "$ANDROID_HOME/build-tools" | sort -V | tail -1)"
  AAPT2="${AAPT2:-$BT/aapt2}"; ZIPALIGN="$BT/zipalign"; APKSIGNER="$BT/apksigner"; D8="$BT/d8"
  PLAT=$(ls "$ANDROID_HOME/platforms" | grep -E '^android-[0-9]+$' | sort -V | awk -F- -v t=$TARGET_SDK '$2>=t' | head -1)
  ANDROID_JAR="${ANDROID_JAR:-$ANDROID_HOME/platforms/${PLAT:-android-$TARGET_SDK}/android.jar}"
else
  : "${AAPT2:?set AAPT2}"; : "${ANDROID_JAR:?set ANDROID_JAR}"
  ZIPALIGN=zipalign; APKSIGNER=apksigner; D8=""
fi
echo "build-tools: $AAPT2 | android.jar: $ANDROID_JAR"

# 1. aset: index.html + ikon (tanpa service worker; WebView memuat dari aset)
mkdir -p "$B/assets"
for f in index.html icon-192.png icon-512.png favicon-32.png apple-touch-icon.png; do [ -f "$WEB/$f" ] && cp "$WEB/$f" "$B/assets/"; done
cmp -s "$WEB/index.html" "$B/assets/index.html"

# 2. resource + manifest
sed "s#<manifest #<manifest package=\"$PKG\" #" "$HERE/app/AndroidManifest.xml" > "$B/AndroidManifest.xml"
"$AAPT2" compile --dir "$HERE/app/res" -o "$B/res.zip"
mkdir -p "$B/gen" "$B/classes"
"$AAPT2" link -o "$B/base.apk" -I "$ANDROID_JAR" --manifest "$B/AndroidManifest.xml" -A "$B/assets" \
  --java "$B/gen" --min-sdk-version $MIN_SDK --target-sdk-version $TARGET_SDK \
  --version-code $CODE --version-name "$VER" "$B/res.zip"

# 3. java -> dex
find "$HERE/app/java" "$B/gen" -name '*.java' > "$B/src.txt"
javac -J-Duser.language=en --release 8 -Xlint:-options -encoding UTF-8 -cp "$ANDROID_JAR" -d "$B/classes" @"$B/src.txt"
if [ -n "$D8" ] && [ -x "$D8" ]; then
  "$D8" --release --min-api $MIN_SDK --lib "$ANDROID_JAR" --output "$B" $(find "$B/classes" -name '*.class')
else
  dalvik-exchange --dex --min-sdk-version=$MIN_SDK --output="$B/classes.dex" "$B/classes"
fi
[ -s "$B/classes.dex" ] || { echo "classes.dex gagal" >&2; exit 1; }

# 4. paket, align, tanda tangan
cp "$B/base.apk" "$B/u.apk"; (cd "$B" && zip -q -X u.apk classes.dex)
"$ZIPALIGN" -p -f 4 "$B/u.apk" "$B/a.apk"
if [ -n "${KEYSTORE:-}" ] && [ -s "$KEYSTORE" ]; then
  KS="$KEYSTORE"; PW="${KS_PASS:?KS_PASS}"; AL="${KEY_ALIAS:-cryopeta}"; echo "tanda tangan: kunci rilis ($AL)"
else
  KS="$B/uji.p12"; PW=cryopeta-uji; AL=uji; echo "PERINGATAN: tanpa kunci rilis, APK ditandatangani kunci sementara (hanya untuk uji)"
  keytool -genkeypair -storetype PKCS12 -keystore "$KS" -storepass "$PW" -alias "$AL" -keyalg RSA -keysize 2048 \
    -validity 365 -dname "CN=CryoPeta Uji" >/dev/null 2>&1
fi
"$APKSIGNER" sign --ks "$KS" --ks-pass "pass:$PW" --key-pass "pass:$PW" --ks-key-alias "$AL" --min-sdk-version $MIN_SDK \
  --v1-signing-enabled true --v2-signing-enabled true --out "$OUT" "$B/a.apk"
rm -f "$OUT.idsig"
"$APKSIGNER" verify "$OUT"
echo "APK: $OUT ($(du -h "$OUT" | cut -f1))"
