#!/usr/bin/env bash
# tcl_tv v0.1.0 - https://github.com/andyb2000/tcl_tv
# Author: Andy Brown (https://github.com/andyb2000) and contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds TV Helper with the plain Android SDK tools (aapt2, javac, d8, zipalign, apksigner). No Gradle: small, fast, and
# gentle on the build machine (capped JVM heap, low priority).
#
# Needs: Android SDK (build-tools + a platform >= 30), JDK 17+ (javac), zip.
#   ANDROID_HOME   SDK path (default ~/Android/Sdk)
#   JAVA_HOME      JDK with javac (default: the javac on PATH)
#   KEYSTORE       signing keystore (default ~/.android/debug.keystore, created if missing; password "android")
# Output: build/tv-helper.apk
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
sdk="${ANDROID_HOME:-$HOME/Android/Sdk}"
bt=$(ls -d "$sdk"/build-tools/* 2>/dev/null | sort -V | tail -1)
platform=$(ls -d "$sdk"/platforms/android-* 2>/dev/null | sort -V | tail -1)
[ -n "$bt" ] && [ -n "$platform" ] || { echo "Android SDK build-tools/platform not found under $sdk" >&2; exit 1; }
jar="$platform/android.jar"
javac="${JAVA_HOME:+$JAVA_HOME/bin/}javac"
java="${JAVA_HOME:+$JAVA_HOME/bin/}java"
keystore="${KEYSTORE:-$HOME/.android/debug.keystore}"
heap=-Xmx512m

out="$here/build"
rm -rf "$out"
mkdir -p "$out/res" "$out/gen" "$out/classes" "$out/dex"

echo "SDK: $(basename "$bt") build-tools, $(basename "$platform")"

# 1. Resources → compiled flat files → base APK + R.java
nice "$bt/aapt2" compile --dir "$here/app/res" -o "$out/res/res.zip"
nice "$bt/aapt2" link -o "$out/base.apk" -I "$jar" \
  --manifest "$here/app/AndroidManifest.xml" --java "$out/gen" \
  --min-sdk-version 30 --target-sdk-version 30 \
  "$out/res/res.zip"

# 2. Java → classes (Java 8 language level, compiled against the platform jar)
find "$here/app/src" "$out/gen" -name '*.java' > "$out/sources.txt"
nice "$javac" -J"$heap" -source 8 -target 8 -bootclasspath "$jar" -Xlint:-options -encoding UTF-8 \
  -d "$out/classes" @"$out/sources.txt"

# 3. classes → classes.dex
find "$out/classes" -name '*.class' > "$out/classfiles.txt"
nice "$java" "$heap" -cp "$bt/lib/d8.jar" com.android.tools.r8.D8 \
  --release --min-api 30 --lib "$jar" --output "$out/dex" @"$out/classfiles.txt"

# 4. Package, align, sign
cp "$out/base.apk" "$out/unsigned.apk"
(cd "$out/dex" && zip -q -X "$out/unsigned.apk" classes.dex)
"$bt/zipalign" -f -p 4 "$out/unsigned.apk" "$out/aligned.apk"

if [ ! -f "$keystore" ]; then
  echo "Creating debug keystore $keystore"
  mkdir -p "$(dirname "$keystore")"
  keytool -genkeypair -keystore "$keystore" -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000 >/dev/null
fi
nice "$java" "$heap" -jar "$bt/lib/apksigner.jar" sign --ks "$keystore" --ks-pass pass:android \
  --key-pass pass:android --out "$out/tv-helper.apk" "$out/aligned.apk"
"$java" "$heap" -jar "$bt/lib/apksigner.jar" verify "$out/tv-helper.apk"

rm -rf "$out/res" "$out/classes" "$out/dex" "$out/base.apk" "$out/unsigned.apk" "$out/aligned.apk" \
  "$out/sources.txt" "$out/classfiles.txt"
echo "Built $out/tv-helper.apk ($(stat -c %s "$out/tv-helper.apk") bytes)"
