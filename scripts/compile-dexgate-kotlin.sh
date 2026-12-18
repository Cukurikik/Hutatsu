#!/usr/bin/env bash
# Standalone Kotlin compile check for the DEX loader (dexgate).
#
# Why: full Gradle Android builds need the Gradle distribution, the
# Gradle plugin portal and jitpack (CloudStream library). On boxes
# where those hosts are blocked (e.g. Daytona Tier 1/2 allowlist),
# this script still proves the loader Kotlin compiles and dexes
# against the real android.jar (compileSdk 36), flutter.jar and the
# pinned coroutines 1.11.0 jars. It is a preparation/merge aid, NOT
# a substitute for the full Gradle compile + device test at merge.
#
# Required environment:
#   ANDROID_HOME   Android SDK with platforms/android-36 and
#                  build-tools/36.0.0 (sdkmanager installable from
#                  dl.google.com, which Daytona can reach)
#   KOTLINC        kotlinc 2.2.20 binary (matches the Gradle plugin
#                  version in android/settings.gradle.kts)
#   FLUTTER_HOME   Flutter SDK (for flutter.jar)
#   DEX_DEPS_DIR   dir holding kotlinx-coroutines-core-jvm-1.11.0.jar
#                  and kotlinx-coroutines-android-1.11.0.jar
# Optional:
#   DEX_OUT_DIR    output dir (default: build/dexgate-compile)
set -euo pipefail

: "${ANDROID_HOME:?set ANDROID_HOME}"
: "${KOTLINC:?set KOTLINC}"
: "${FLUTTER_HOME:?set FLUTTER_HOME}"
: "${DEX_DEPS_DIR:?set DEX_DEPS_DIR}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${DEX_OUT_DIR:-$ROOT/build/dexgate-compile}"
ANDROID_JAR="$ANDROID_HOME/platforms/android-36/android.jar"
D8="$ANDROID_HOME/build-tools/36.0.0/d8"
FLUTTER_JAR="$FLUTTER_HOME/bin/cache/artifacts/engine/android-arm64/flutter.jar"
DEXGATE="$ROOT/android/app/src/main/kotlin/com/hutatsu/app/dexgate"

for f in "$ANDROID_JAR" "$D8" "$FLUTTER_JAR" \
  "$DEX_DEPS_DIR/kotlinx-coroutines-core-jvm-1.11.0.jar" \
  "$DEX_DEPS_DIR/kotlinx-coroutines-android-1.11.0.jar" \
  "$DEXGATE/DexTrust.kt" "$DEXGATE/HutatsuExtDexLoader.kt"; do
  [ -f "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

mkdir -p "$OUT/classes" "$OUT/dex"
"$KOTLINC" -jvm-target 17 \
  -classpath "$ANDROID_JAR:$FLUTTER_JAR:$DEX_DEPS_DIR/kotlinx-coroutines-core-jvm-1.11.0.jar:$DEX_DEPS_DIR/kotlinx-coroutines-android-1.11.0.jar" \
  -d "$OUT/classes" \
  "$DEXGATE/DexTrust.kt" "$DEXGATE/HutatsuExtDexLoader.kt"
echo "kotlinc OK: $(find "$OUT/classes" -name '*.class' | wc -l) classes"

# minSdk 24 is flutter.minSdkVersion on the pinned Flutter baseline.
"$D8" --min-api 24 --lib "$ANDROID_JAR" --output "$OUT/dex" \
  "$OUT"/classes/com/hutatsu/app/dexgate/*.class
echo "d8 OK: $OUT/dex/classes.dex"
