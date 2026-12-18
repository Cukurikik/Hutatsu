#!/usr/bin/env bash
# Standalone Kotlin compile check for the native god-file cluster
# (MainActivity / PhonePlayerActivity / TvPlayerActivity + their
# extension files) and everything they compile against in
# android/app/src/main/kotlin.
#
# Why: full Gradle Android builds need the Gradle distribution, the
# Gradle plugin portal and jitpack (CloudStream library). On boxes
# where those hosts are blocked (e.g. Daytona Tier 1/2 allowlist),
# this script still proves the native Kotlin compiles and dexes
# against the real android.jar (compileSdk 36), flutter.jar and the
# pinned dependency jars. It is a preparation/merge aid, NOT a
# substitute for the full Gradle compile + device test at merge.
#
# Scope, honestly: every .kt under android/app/src/main/kotlin
# EXCEPT the cloudstream package, the vendored lagradost sync
# package and MainChannelsCloudStream.kt -- those need the jitpack
# CloudStream library. Their few call sites in the compiled set are
# satisfied by signature stubs generated below (PluginHost,
# RepoManager, CsPluginLoaderActivity, SubscriptionWorker,
# CfClearance, registerCloudStreamChannel, CommonActivity,
# RepositoryManager, app.baseClient). R is likewise generated from
# the real R.* references (aapt2 R generation needs library
# resources); values are placeholders, types are Int as in real R.
#
# Required environment:
#   ANDROID_HOME   Android SDK with platforms/android-36 and
#                  build-tools/36.0.0
#   KOTLINC        kotlinc 2.2.20 binary (matches the Gradle plugin
#                  version in android/settings.gradle.kts)
#   FLUTTER_HOME   Flutter SDK (for flutter.jar)
#   GOD_DEPS_DIR   colon-separated dirs (priority order) holding the dependency jars (androidx,
#                  media3, okhttp, ktor-jvm, mlkit, cast, ...)
#                  extracted classes.jar from the pinned AARs.
#                  Newer/pinned jars must sort before stale ones;
#                  a stale okhttp 3.x jar shadows okhttp-jvm 5.x
#                  and breaks property access -- do not include it.
# Optional:
#   AUDIO_SERVICE_DIR  audio_service plugin android java sources
#   GOD_OUT_DIR        output dir (default: build/godfile-compile)
set -euo pipefail

: "${ANDROID_HOME:?set ANDROID_HOME}"
: "${KOTLINC:?set KOTLINC}"
: "${FLUTTER_HOME:?set FLUTTER_HOME}"
: "${GOD_DEPS_DIR:?set GOD_DEPS_DIR}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${GOD_OUT_DIR:-$ROOT/build/godfile-compile}"
ANDROID_JAR="$ANDROID_HOME/platforms/android-36/android.jar"
D8="$ANDROID_HOME/build-tools/36.0.0/d8"
FLUTTER_JAR="$FLUTTER_HOME/bin/cache/artifacts/engine/android-arm64/flutter.jar"
KOTLINC_LIB="$(dirname "$KOTLINC")/../lib"

for f in "$ANDROID_JAR" "$D8" "$FLUTTER_JAR" \
  "$KOTLINC_LIB/kotlinx-serialization-compiler-plugin.jar"; do
  [ -f "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

mkdir -p "$OUT/classes" "$OUT/gen" "$OUT/dex"
cd "$ROOT"

# Generated R from real references + CloudStream/library-R stubs.
python3 - "$OUT/gen" <<'PY'
import re, glob, collections, sys, os
gen = sys.argv[1]
refs = collections.defaultdict(set)
for pat in ('android/app/src/main/kotlin/**/*.kt',
            'android/app/src/main/java/**/*.java'):
    for f in glob.glob(pat, recursive=True):
        if '/cloudstream/' in f or '/lagradost/' in f:
            continue
        s = open(f, encoding='utf-8', errors='ignore').read()
        for m in re.finditer(r'(?<![A-Za-z0-9_.])R\.([a-z_]+)\.([A-Za-z0-9_]+)', s):
            refs[m.group(1)].add(m.group(2))
out = ['package com.hutatsu.app', 'object R {']
n = 1
for typ in sorted(refs):
    out.append(f' object {typ} {{')
    for name in sorted(refs[typ]):
        out.append(f'  const val {name}: Int = {n}')
        n += 1
    out.append(' }')
out.append('}')
open(os.path.join(gen, 'R.kt'), 'w').write('\n'.join(out) + '\n')
print('R refs', sum(len(v) for v in refs.values()))
PY

cat > "$OUT/gen/StubsCloudStream.kt" <<'EOF'
package com.hutatsu.app.cloudstream
import android.content.Context
import androidx.appcompat.app.AppCompatActivity
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import okhttp3.Interceptor
class PluginHost(private val context: Context) {
    companion object { var onCfChallenge: ((String, String, String?) -> Unit)? = null }
}
class RepoManager(private val context: Context)
class CsPluginLoaderActivity : AppCompatActivity() {
    companion object {
        const val EXTRA_PATHS = "paths"
        var onComplete: (() -> Unit)? = null
    }
}
class SubscriptionWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result = Result.success()
}
object CfClearance { val interceptor: Interceptor = Interceptor { it.proceed(it.request()) } }
EOF
cat > "$OUT/gen/StubsChannel.kt" <<'EOF'
package com.hutatsu.app
import io.flutter.embedding.engine.FlutterEngine
internal fun MainActivity.registerCloudStreamChannel(flutterEngine: FlutterEngine) {}
EOF
cat > "$OUT/gen/StubsLagradost.kt" <<'EOF'
package com.lagradost.cloudstream3
import android.app.Activity
import okhttp3.OkHttpClient
object CommonActivity {
    var activity: Activity? = null
    fun setActivityInstance(a: Activity?) { activity = a }
}
object app { lateinit var baseClient: OkHttpClient }
EOF
cat > "$OUT/gen/StubsRepository.kt" <<'EOF'
package com.lagradost.cloudstream3.plugins
object RepositoryManager { var onRepoAdded: ((String) -> Unit)? = null }
EOF
cat > "$OUT/gen/StubsAppcompatR.kt" <<'EOF'
package androidx.appcompat
object R {
    object attr { const val colorPrimary: Int = 1 }
    object drawable { const val abc_ic_ab_back_material: Int = 2 }
}
EOF
cat > "$OUT/gen/StubsMedia3R.kt" <<'EOF'
package androidx.media3.ui
object R { object id { const val exo_content_frame: Int = 3 } }
EOF

DEPS_CP=""
IFS=: read -ra DEP_DIRS <<< "$GOD_DEPS_DIR"
for d in "${DEP_DIRS[@]}"; do DEPS_CP="$DEPS_CP:$(ls "$d"/*.jar | tr '\n' ':')"; done
CP="$ANDROID_JAR:$FLUTTER_JAR$DEPS_CP"

find android/app/src/main/java/com/hutatsu/app -name '*.java' > "$OUT/java.txt"
if [ -n "${AUDIO_SERVICE_DIR:-}" ]; then
  find "$AUDIO_SERVICE_DIR" -name '*.java' >> "$OUT/java.txt"
fi
find android/app/src/main/kotlin -name '*.kt' \
  ! -path '*/cloudstream/*' ! -path '*/lagradost/*' \
  ! -name 'MainChannelsCloudStream.kt' | sort > "$OUT/kt.txt"
echo "kt files: $(wc -l < "$OUT/kt.txt") java files: $(wc -l < "$OUT/java.txt")"

"$KOTLINC" -jvm-target 17 \
  -Xcontext-parameters -Xskip-metadata-version-check \
  -opt-in=kotlin.ExperimentalStdlibApi \
  -opt-in=org.koitharu.kotatsu.parsers.InternalParsersApi \
  -opt-in=kotlin.contracts.ExperimentalContracts \
  -Xplugin="$KOTLINC_LIB/kotlinx-serialization-compiler-plugin.jar" \
  -classpath "$CP" \
  -d "$OUT/classes" \
  "$OUT"/gen/*.kt @"$OUT/kt.txt" @"$OUT/java.txt"
echo "kotlinc OK: $(find "$OUT/classes" -name '*.class' | wc -l) classes"

javac -cp "$CP:$OUT/classes" -d "$OUT/classes" @"$OUT/java.txt"
echo "javac OK: $(find "$OUT/classes" -name '*.class' | wc -l) classes total"

# Dex the god-file cluster classes (Main/Phone/Tv) as a smoke check.
# shellcheck disable=SC2046
"$D8" --min-api 24 --lib "$ANDROID_JAR" --output "$OUT/dex" \
  $(find "$OUT/classes/com/hutatsu/app" -maxdepth 1 \
      \( -name 'Phone*.class' -o -name 'Tv*.class' -o -name 'Main*.class' \))
echo "d8 OK: $OUT/dex/classes.dex"
