#!/usr/bin/env bash
# Hutatsu server CI — sequential, resource-capped pipeline for the
# 2 vCPU / 8 GB Prized box (hutatsu-build).
#
# ORDER IS DELIBERATELY SEQUENTIAL (Analyze -> Test -> Build debug APK).
# On 2 vCPU / 7.6 GiB RAM, running the test suite and the Gradle build at
# the same time blows CPU and RAM: Gradle alone already OOM-killed once
# when gradle.properties asked for -Xmx8G (box Fase 2). Do NOT parallelize
# jobs or add matrix shards here — stability first, speed second.
# (The GitHub CI workflow keeps the same order for the same reason.)
#
# Resource caps (owner decision 2026-12-09):
#   GRADLE_OPTS  -Xmx3072m, workers.max=2, daemon=false
#   flutter test --concurrency=2 (one worker per core)
#   timeouts: Analyze 10m, Test 45m, Build 30m (see TEST TIMEOUT NOTE)
#   one run at a time via lockfile; --replace cancels the old run
#   (server equivalent of CI `cancel-in-progress: true`)
#   preflight: swap + free disk; --prune cleans old build outputs
#
# TEST TIMEOUT NOTE: the owner suggested 15 minutes, but a HEALTHY full
# run is ~15-20 min on a 4-vCPU GitHub runner and slower here (2 vCPU,
# --concurrency=2) — a 15-min cap would kill healthy runs. The 45-min
# default is a HANG guard (run #17 had a test hang for 10 minutes), not a
# speed target. Override: TEST_TIMEOUT_MINUTES=15 scripts/ci-server.sh
#
# Usage (run from anywhere; the script cds to the repo root):
#   scripts/ci-server.sh [--replace] [--skip-build] [--prune]
#   --replace    kill a previous still-running invocation first
#   --skip-build stop after Test (no APK)
#   --prune      delete build/ outputs older than 7 days, then exit
#
# Env overrides: ANALYZE_TIMEOUT_MINUTES, TEST_TIMEOUT_MINUTES,
#   BUILD_TIMEOUT_MINUTES, GRADLE_XMX (default 3072m).
#
# Requires: flutter 3.44.7 + Java 17 on PATH (box Fase 1 setup).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

LOCK_FILE="/tmp/hutatsu-ci-server.lock"
REPLACE=0
SKIP_BUILD=0
PRUNE=0
for arg in "$@"; do
  case "$arg" in
    --replace) REPLACE=1 ;;
    --skip-build) SKIP_BUILD=1 ;;
    --prune) PRUNE=1 ;;
    *) echo "Argumen tak dikenal: $arg (pakai --replace, --skip-build, --prune)" >&2; exit 2 ;;
  esac
done

ANALYZE_TIMEOUT_MINUTES="${ANALYZE_TIMEOUT_MINUTES:-10}"
TEST_TIMEOUT_MINUTES="${TEST_TIMEOUT_MINUTES:-45}"
BUILD_TIMEOUT_MINUTES="${BUILD_TIMEOUT_MINUTES:-30}"

step() { echo; echo "== $1 ($(date '+%H:%M:%S')) =="; }

# --- one run at a time (server equivalent of cancel-in-progress) --------
if [ "$REPLACE" = "1" ] && [ -f "$LOCK_FILE" ]; then
  OLD_PID="$(cat "$LOCK_FILE" 2>/dev/null || true)"
  if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
    echo "Mematikan run lama (PID $OLD_PID) karena --replace ..."
    kill "$OLD_PID" 2>/dev/null || true
    for _ in 1 2 3 4 5 6; do kill -0 "$OLD_PID" 2>/dev/null || break; sleep 1; done
    kill -9 "$OLD_PID" 2>/dev/null || true
  fi
fi
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  echo "Run lain masih berjalan (lock $LOCK_FILE). Pakai --replace untuk membatalkannya." >&2
  exit 1
fi
echo $$ > "$LOCK_FILE"

# --- required tools -------------------------------------------------------
for tool in flutter java timeout flock git curl; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Tool tidak ada di PATH: $tool" >&2; exit 1; }
done

# --- preflight: RAM, swap, disk -------------------------------------------
step "Preflight (RAM / swap / disk)"
free -h
df -h "$REPO_ROOT" | tail -n 1
if [ -z "$(swapon --show 2>/dev/null)" ]; then
  echo "PERINGATAN: tidak ada swap aktif. Swap 4 GB adalah cadangan darurat"
  echo "saat lonjakan RAM. Buat dulu (butuh sudo):"
  echo "  sudo fallocate -l 4G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile"
else
  swapon --show
fi
FREE_GB="$(df --output=avail -BG "$REPO_ROOT" | tail -n 1 | tr -dc '0-9')"
if [ "$FREE_GB" -lt 5 ]; then
  echo "Disk sisa ${FREE_GB} GB (< 5 GB) — batal. Jalankan $0 --prune dulu." >&2
  exit 1
fi

# --- prune mode: clean old build outputs, then exit ------------------------
if [ "$PRUNE" = "1" ]; then
  step "Prune: hapus build/ lebih tua dari 7 hari"
  if [ -d "$REPO_ROOT/build" ]; then
    find "$REPO_ROOT/build" -mindepth 1 -maxdepth 1 -mtime +7 -print -exec rm -rf -- {} + || true
  fi
  du -sh "$HOME/.gradle" "$REPO_ROOT/build" 2>/dev/null || true
  df -h "$REPO_ROOT" | tail -n 1
  echo "Prune selesai."
  exit 0
fi

# --- resource caps ----------------------------------------------------------
# daemon=false: no Gradle daemon keeps RAM after the build. With no daemon
# the build runs in the launcher JVM, so GRADLE_OPTS sets the heap.
# -Dorg.gradle.jvmargs is belt-and-braces: android/gradle.properties still
# says -Xmx8G (upstream default for big machines; that 8G daemon is what
# OOM-killed the box in Fase 2), and a system property overrides the file
# if a daemon ever starts despite daemon=false.
export GRADLE_OPTS="-Xmx${GRADLE_XMX:-3072m} -Dorg.gradle.workers.max=2 -Dorg.gradle.daemon=false -Dorg.gradle.jvmargs=-Xmx${GRADLE_XMX:-3072m} -XX:MaxMetaspaceSize=1G"
export HUTATSU_NO_DISCORD=1
echo "GRADLE_OPTS=$GRADLE_OPTS"
echo "Test concurrency=2, timeouts: analyze ${ANALYZE_TIMEOUT_MINUTES}m / test ${TEST_TIMEOUT_MINUTES}m / build ${BUILD_TIMEOUT_MINUTES}m"

# --- dependencies -----------------------------------------------------------
step "Install dependencies (flutter pub get)"
flutter pub get
# pubspec.lock must come from git, not be rewritten by pub get on the box.
if ! git diff --quiet -- pubspec.lock; then
  echo "pubspec.lock berubah sesudah pub get — repo tidak konsisten, batal:" >&2
  git diff -- pubspec.lock | head -n 20 >&2
  exit 1
fi

# --- QuickJS native library for tests (same logic as .github/workflows/ci.yml)
step "Provide QuickJS native library for tests"
PUB_CACHE_DIR="${PUB_CACHE:-$HOME/.pub-cache}/hosted/pub.dev"
SO="$(find "$PUB_CACHE_DIR" -path '*/flutter_js-*/linux/shared/libquickjs_c_bridge_plugin.so' -print -quit 2>/dev/null || true)"
if [ -z "$SO" ]; then
  SO="$(find "$PUB_CACHE_DIR"/flutter_js-* -name 'libquickjs_c_bridge_plugin.so' -print -quit 2>/dev/null || true)"
fi
if [ -z "$SO" ]; then
  echo "Not in pub cache; fetching the same prebuilt blob from upstream flutter_js"
  TMP_QJS="$(mktemp -d)"
  SO="$TMP_QJS/libquickjs_c_bridge_plugin.so"
  curl -fsSL -o "$SO" "https://raw.githubusercontent.com/abner/flutter_js/c3d4bba92278577c6cc73e7b10a69b358f23768b/linux/shared/libquickjs_c_bridge_plugin.so"
  echo "38e8e9fd71bb040ef3bfb26b32b8866687be20492c1f03ed0c31578abeecf9da  $SO" | sha256sum -c -
fi
if [ ! -f "$SO" ]; then
  echo "libquickjs_c_bridge_plugin.so not found (pub cache or upstream fallback)" >&2
  exit 1
fi
echo "QuickJS bridge for tests: $SO"
ls -l "$SO"
export LIBQUICKJSC_TEST_PATH="$SO"

# --- Analyze (sequential step 1) --------------------------------------------
step "Analyze"
timeout "$((ANALYZE_TIMEOUT_MINUTES * 60))" flutter analyze --no-fatal-infos

# --- Test (sequential step 2) ----------------------------------------------
# --concurrency=2: one test worker per core. timeout is a hang guard, not
# a speed target (see TEST TIMEOUT NOTE at the top of this file).
step "Test (--concurrency=2)"
timeout "$((TEST_TIMEOUT_MINUTES * 60))" flutter test --concurrency=2

# --- Build debug APK (sequential step 3) ------------------------------------
if [ "$SKIP_BUILD" = "1" ]; then
  echo "Build dilewati (--skip-build)."
  exit 0
fi
step "Build debug APKs per ABI"
timeout "$((BUILD_TIMEOUT_MINUTES * 60))" flutter build apk --debug --split-per-abi --target-platform=android-arm,android-arm64,android-x64

step "Hasil"
for abi in armeabi-v7a arm64-v8a x86_64; do
  APK="build/app/outputs/flutter-apk/app-$abi-debug.apk"
  ls -lh "$APK"
  sha256sum "$APK"
done
df -h "$REPO_ROOT" | tail -n 1
echo "Selesai $(date '+%H:%M:%S') — Analyze + Test + Build berurutan, hijau."
