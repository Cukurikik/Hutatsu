import java.util.Properties
import java.io.File
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // Aniyomi runtime models (Video/Hoster/Track) use kotlinx @Serializable.
    // Version scoped here (not in root settings) so it can't clash with the
    // serialization plugin version a Flutter plugin module pins for itself.
    id("org.jetbrains.kotlin.plugin.serialization") version "2.2.20"
    // Applied at the bottom only when google-services.json is present (gitignored).
    id("com.google.gms.google-services") apply false
    id("com.google.firebase.crashlytics") apply false
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is read from android/key.properties (kept out of git).
// Paket 5 preparation, fail-closed:
//  * A PRESENT but incomplete key.properties (missing/blank key, leftover
//    YOUR_* placeholder, storeFile that does not exist) fails configuration
//    immediately, naming the offending KEYS only -- values are never printed.
//  * With HUTATSU_REQUIRE_RELEASE_SIGNING=1 (or -PrequireReleaseSigning),
//    which .github/workflows/release.yml sets, an ABSENT key.properties is a
//    hard error: a release artifact must never silently fall back to the
//    shared debug key and ship as a "release".
//  * Without that flag (local `flutter run`, ordinary CI) the debug fallback
//    still works, but logs a loud warning that the artifact is debug-signed
//    and not distributable as a release.
val requireReleaseSigning =
    System.getenv("HUTATSU_REQUIRE_RELEASE_SIGNING") == "1" ||
        project.hasProperty("requireReleaseSigning")
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
var releaseStoreFile: File? = null
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    val requiredKeys = listOf("storePassword", "keyPassword", "keyAlias", "storeFile")
    val missingKeys = requiredKeys.filter {
        (keystoreProperties[it] as String?).isNullOrBlank()
    }
    require(missingKeys.isEmpty()) {
        "android/key.properties is incomplete: missing or blank " +
            missingKeys.joinToString(", ") +
            " (see android/key.properties.example; values are never printed)"
    }
    val placeholderKeys = requiredKeys.filter {
        (keystoreProperties[it] as String).trim().startsWith("YOUR_")
    }
    require(placeholderKeys.isEmpty()) {
        "android/key.properties still holds example placeholders for " +
            placeholderKeys.joinToString(", ") +
            " -- fill in the real owner keystore values (never commit them)"
    }
    val storeFileValue = (keystoreProperties["storeFile"] as String).trim()
    // Same resolution the signing config used before: relative paths are
    // relative to android/app, absolute paths are used as-is.
    releaseStoreFile =
        if (File(storeFileValue).isAbsolute) File(storeFileValue)
        else File(projectDir, storeFileValue)
    require(releaseStoreFile!!.isFile) {
        "android/key.properties storeFile does not exist -- point it at the " +
            "owner release keystore (absolute path, no ~)"
    }
} else if (requireReleaseSigning) {
    require(false) {
        "HUTATSU_REQUIRE_RELEASE_SIGNING=1 but android/key.properties is " +
            "absent -- refusing to build a release artifact with debug " +
            "signing (Paket 5: supply the owner keystore + secrets first)"
    }
} else {
    logger.warn(
        "Hutatsu: android/key.properties absent -- release/profile builds " +
            "fall back to DEBUG signing and are NOT distributable releases. " +
            "Set HUTATSU_REQUIRE_RELEASE_SIGNING=1 to fail closed instead."
    )
}

// Set HUTATSU_NO_DISCORD=1 (CI nightly) when the proprietary Discord SDK is
// absent: the AAR require becomes a warning, the JNI lib is skipped, and a
// no-op DiscordPresenceBridge (src/noDiscord) keeps MainActivity compiling.
// Dart already treats the missing channel as "presence unavailable", so the
// nightly behaves like a build with Discord disabled.
val noDiscord =
    System.getenv("HUTATSU_NO_DISCORD") == "1" || project.hasProperty("noDiscord")

// Discord OAuth callback scheme is discord-<Application ID> in the
// manifest. The ID is a build input, never hardcoded: set the
// DISCORD_APPLICATION_ID env var (or -PdiscordApplicationId=...) to the
// same numeric ID passed as --dart-define=DISCORD_APPLICATION_ID=... .
// Unset = "0" (Discord disabled; only discord-0 is registered).
// See lib/core/discord/discord_config.dart for the owner setup steps.
val discordApplicationId =
    System.getenv("DISCORD_APPLICATION_ID")?.takeIf { it.isNotBlank() }
        ?: (project.findProperty("discordApplicationId") as String?)
            ?.takeIf { it.isNotBlank() }
        ?: "0"
require(
    discordApplicationId == "0" ||
        discordApplicationId.matches(Regex("[0-9]{17,20}")),
) {
    "DISCORD_APPLICATION_ID must be 0 (disabled) or a numeric " +
        "17-20 digit Discord Application ID, was: $discordApplicationId"
}

// CI nightly identity: separate package + launcher name so the nightly
// installs ALONGSIDE the release build instead of showing up as an "update"
// that overwrites it for release users.
val isNightly =
    System.getenv("HUTATSU_NIGHTLY") == "1" || project.hasProperty("nightly")

android {
    // Hutatsu rebrand: namespace is com.hutatsu.app since Tugas 5 (9 Des
    // 2026) — the Kotlin source package
    // (android/app/src/main/kotlin/com/hutatsu/app) was renamed together with
    // the Dart package (renamed to hutatsu). Namespace and applicationId are
    // independent in AGP, and both are com.hutatsu.app now, so ".MainActivity"
    // etc. resolve to the Kotlin package. Internal MethodChannel names and
    // the notification channel id use com.hutatsu.app / hutatsu prefixes.
    // See Hutatsu-exploration/REBRAND.md and TUGAS5-RENAME.md.
    namespace = "com.hutatsu.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (uses java.time APIs).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
        // The vendored Aniyomi network layer (OkHttpExtensions.parseAs) uses Kotlin
        // context parameters, a preview feature in Kotlin 2.2.x. Enabling the syntax
        // is additive — existing sources don't use it, so nothing else is affected.
        freeCompilerArgs = freeCompilerArgs + listOf(
            "-Xcontext-parameters",
            // Vendored Kotatsu parser-api contract (ronde 57) is
            // written against its own InternalParsersApi opt-in
            // and experimental contracts, exactly as upstream
            // compiles it.
            "-opt-in=org.koitharu.kotatsu.parsers.InternalParsersApi",
            "-opt-in=kotlin.contracts.ExperimentalContracts",
        )
    }

    defaultConfig {
        applicationId = "com.hutatsu.app"
        // Patrol E2E runner; extends AndroidJUnitRunner so the
        // existing Kotlin androidTest suites run unchanged.
        testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"
        testInstrumentationRunnerArguments["clearPackageData"] = "true"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Split APK per ABI (owner decision 2026-12-26): every ABI
        // Flutter 3.44.7 can actually run in release (android-arm,
        // android-arm64, android-x64) ships as its own APK, verified
        // alone. 32-bit x86 has no Flutter release
        // engine/AOT target at all, so it is deliberately absent here
        // and stripped in packaging below: shipping x86 native extras
        // (libmpv, keyframe thumbs) without libflutter/libapp would let
        // an x86 device select an incomplete ABI and crash at boot.
        // No ndk abiFilters here: --split-per-abi sets splits abi
        // filters, and AGP rejects both together. The split targets
        // above plus the packaging x86 exclude below keep exactly the
        // 3 runnable ABIs.
        resValue("string", "app_name", if (isNightly) "Hutatsu Nightly" else "Hutatsu")
        manifestPlaceholders["discordApplicationId"] = discordApplicationId
        if (noDiscord) {
            externalNativeBuild {
                cmake {
                    // Tells our CMakeLists to skip the SDK's find_package +
                    // JNI lib (the bridge below degrades via reflection).
                    arguments += "-DNO_DISCORD=ON"
                }
            }
        }
    }

    buildFeatures {
        prefab = true
        // Secondary APK extension Binder IPC: generate stubs from
        // src/main/aidl (IHutatsuExtensionService/Callback).
        aidl = true
    }
    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    // Drop ONLY 32-bit x86 native libs from every output — including the
    // prebuilt plugin lib (libmpv) that abiFilters / --target-platform do
    // NOT strip. Flutter release has no android-x86 target (only arm,
    // arm64, x64), so an x86 lib folder can never contain libflutter/
    // libapp and must not ship. x86_64 is KEPT: it is a real Flutter
    // release target and media_kit, nextlib, ML Kit translate and the
    // keyframe thumbs all ship x86_64 builds; libtorrent gets its
    // x86_64 artifact in dependencies below. Result: each split APK
    // carries exactly one of armeabi-v7a / arm64-v8a / x86_64.
    packaging {
        jniLibs {
            excludes += listOf("**/x86/**")
            // Piper voice engine: downloaded on first use (see PiperStore), so it
            // adds nothing to the APK. Names are specific to sherpa-onnx.
            excludes += listOf(
                "**/libonnxruntime.so",
                "**/libsherpa-onnx-c-api.so",
                "**/libsherpa-onnx-cxx-api.so",
            )
            // Extract native libs to the device's lib dir (extractNativeLibs=true).
            // The modern default (false = libs stay uncompressed inside the APK)
            // makes media_kit's libmpv.so lookup fail on some devices (old Android
            // 8, Fire TV) → "Cannot find libmpv.so" → media_kit never initialises
            // → boot black-screen + gray video. Extracting makes the lib reliably
            // findable on every device. Costs a little on-device storage; zero
            // functional change on devices that already worked.
            useLegacyPackaging = true
        }
        // CloudStream library (feature/extra) pulls okhttp/jspecify/etc. that
        // clash on duplicate META-INF entries — drop the non-essential ones.
        resources {
            excludes += listOf(
                "META-INF/*.kotlin_module",
                "META-INF/INDEX.LIST",
                "META-INF/io.netty.versions.properties",
                "META-INF/*.version",
                "META-INF/LICENSE*",
                "META-INF/NOTICE*",
                "META-INF/DEPENDENCIES",
                "META-INF/versions/9/OSGI-INF/MANIFEST.MF",
            )
        }
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = releaseStoreFile
                storePassword = keystoreProperties["storePassword"] as String
            }
            // Debug signed with the RELEASE key on purpose. A debug build is
            // signed with the shared debug key by default, so installing it over
            // an installed release fails on signature mismatch and the only way
            // through is `adb uninstall` - which wipes the account, history, My
            // List and every cached source. The same key means `adb install -r`
            // works and all of that survives, which is what makes a debug build
            // usable for anything that depends on real user data.
            create("debugWithReleaseKey") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = releaseStoreFile
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        // Same signature as release, so a debug build installs over the
        // installed release without an uninstall and the account survives.
        debug {
            signingConfig = if (hasReleaseKeystore)
                signingConfigs.getByName("debugWithReleaseKey")
            else
                signingConfigs.getByName("debug")
            // Nightly ((isNightly)): own package so it never overwrites release.
            if (isNightly) applicationIdSuffix = ".nightly"
            if (providers.gradleProperty("vpsSyncTestBuild").orNull == "true") {
                applicationIdSuffix = ".vpstest"
            }
        }
        // Profile is AOT like release but keeps the VM service, so it can
        // reproduce a release-only stall AND be inspected. Same release key so
        // it too installs over the release without an uninstall.
        // `named` rather than `create`: the Flutter plugin already declares
        // this build type, and `create` fails as a duplicate. `named` also
        // dodges the Kotlin `profile` source-set name collision that makes the
        // `profile {}` sugar resolve to the wrong receiver.
        named("profile") {
            signingConfig = if (hasReleaseKeystore)
                signingConfigs.getByName("debugWithReleaseKey")
            else
                signingConfigs.getByName("debug")
        }
        release {
            signingConfig = if (hasReleaseKeystore)
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")

            // Minification stays OFF: CloudStream `.cs3` plugins are external
            // DEX loaded at runtime that link BY NAME against the bundled
            // CloudStream library and its deps (jsoup, jackson, NiceHttp, …).
            // R8 renaming/stripping those classes breaks plugin loading — a repo
            // adds fine but its sources fail to install. Disabling R8 keeps every
            // linked class intact. (The bulk of the app is native libs + AOT
            // Dart, which R8 can't shrink anyway — the size win is the per-ABI
            // split, which we keep.)
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    testOptions {
        // Pull Android resources (manifests, res/) into the JVM unit-test
        // classpath so Robolectric can shadow Activity / Application / etc.
        unitTests.isIncludeAndroidResources = true
        // Patrol runs each Dart test in its own instrumentation process
        // with package data cleared between tests.
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
    }
}

flutter {
    source = "../.."
}

// CloudStream plugins built against the pre-release API inline newer kotlinx
// runtime calls straight into their own dex. FourKHDHub/HDhub4u (and other
// recently-rebuilt Phisher plugins) call kotlinx.coroutines BuildersKt.runBlockingK,
// which only exists from coroutines 1.11.0 — the transitive resolve is 1.10.2, so
// they fail to load ("cs_load_failed / needs a newer app version"). 1.11.0 is a
// backward-compatible superset (still has runBlocking etc.); force it on every
// configuration so the plugin classpath actually links. Plain `implementation`
// only wins the version graph, not the dexed classpath under the build cache.
configurations.configureEach {
    resolutionStrategy {
        force("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
        force("org.jetbrains.kotlinx:kotlinx-coroutines-core-jvm:1.11.0")
        force("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
        // NewPipeExtractor pulls protobuf-javalite 4.35.0 whose classes
        // duplicate Firebase protolite-well-known-types; pin the version
        // Firebase itself resolves so checkDebugDuplicateClasses passes.
        force("com.google.protobuf:protobuf-javalite:3.25.5")
    }
}

// ── CloudStream extension support (feature/extra) ─────────────────────────────
// Bundles the CloudStream runtime so .cs3 plugins can be DexClassLoaded against
// it. GPL-3.0 — see docs/cloudstream-integration-spec.md §7.
dependencies {
    // Phone remote QR pairing scanner (Apache-2.0, see NOTICE.md).
    implementation("com.journeyapps:zxing-android-embedded:4.3.0")
    implementation("com.google.zxing:core:3.5.3")
    // Selaras patrol 4.11.0 (api runner 1.5.1 + espresso-core 3.5.0 di
    // debugRuntimeClasspath): AGP consistent resolution mengunci
    // androidTest ke versi runtime, jadi runner/ext-junit lebih baru
    // di sini menggagalkan checkDebugAndroidTestAarMetadata
    // (Patrol nightly 52174447439). Naikkan bersama patrol, bukan sendiri.
    androidTestImplementation("androidx.test:runner:1.5.1")
    androidTestImplementation("androidx.test.ext:junit:1.1.5")
    androidTestUtil("androidx.test:orchestrator:1.5.1")
    val discordSdk = rootProject.file("discord-sdk/discord_partner_sdk.aar")
    if (noDiscord) {
        logger.warn("HUTATSU_NO_DISCORD: skipping proprietary Discord SDK.")
    } else {
        require(discordSdk.exists()) {
            "Discord SDK missing: run python3 tool/setup_discord_sdk.py /path/to/DiscordSocialSdk-1.10.19337.zip"
        }
        implementation(files(discordSdk))
    }
    implementation("com.github.recloudstream.cloudstream:library:v4.8.0")
    // Jackson is already on the RUNTIME classpath (CloudStream library transitive
    // dep). compileOnly lets our clean-room DataStore reference JsonMapper for the
    // plugin-settings API without duplicating Jackson at runtime. Same version.
    compileOnly("com.fasterxml.jackson.module:jackson-module-kotlin:2.13.1")
    // okhttp is on the runtime classpath via NiceHttp (CloudStream transitive),
    // which requires 5.3.2 — so that's what actually resolves regardless of what
    // we declare. Pinned to 5.3.2 to match reality; compileOnly lets our
    // clean-room CloudflareKiller implement Interceptor without bundling a copy.
    compileOnly("com.squareup.okhttp3:okhttp:5.3.2")
    // okhttp-dnsoverhttps powers the opt-in in-app DNS (Doh.kt → DnsOverHttps).
    // Matches the okhttp 5.3.2 the CloudStream/NiceHttp graph resolves.
    implementation("com.squareup.okhttp3:okhttp-dnsoverhttps:5.3.2")
    // okhttp-brotli provides okhttp3.brotli.BrotliInterceptor AND (5.x only) the
    // okhttp3.brotli.Brotli DecompressionAlgorithm object. Current Mihon/Aniyomi
    // extensions reference these in their <init>; a version older than the core
    // dies with NoClassDefFoundError (Asura Scans needs okhttp3.brotli.Brotli,
    // absent from 4.12.0). Pinned to 5.3.2 to match the core okhttp the app
    // already resolves. R8 is off (isMinifyEnabled = false) so it isn't stripped.
    implementation("com.squareup.okhttp3:okhttp-brotli:5.3.2")
    // okhttp-zstd (okhttp 5.2+) provides okhttp3.zstd.Zstd — the other half of the
    // new CompressionInterceptor(Brotli, Zstd). Extensions like Asura Scans wire
    // both, so without this they NoClassDefFoundError on okhttp3.zstd.Zstd. Same
    // 5.3.2 as the core; R8 off so it's kept.
    implementation("com.squareup.okhttp3:okhttp-zstd:5.3.2")
    // NiceHttp (the `app` global Requests type) is a runtime-transitive dep of
    // the CloudStream library; compileOnly lets PluginHost set app.baseClient to
    // attach our cookie jar without bundling NiceHttp twice. Same version.
    compileOnly("com.github.Blatzar:NiceHttp:0.4.17")
    // AppCompat + Material: required at runtime so a plugin's own settings UI
    // resolves — plugins cast the Context to androidx.appcompat.app.AppCompatActivity
    // and show com.google.android.material BottomSheetDialogFragment/AlertDialog.
    // Only the dedicated CloudStreamSettingsActivity uses these themes; the
    // Flutter UI keeps its own theme, so this doesn't affect the main app.
    implementation("androidx.appcompat:appcompat:1.7.0")
    // Precompiled extension settings can host Compose without changing our UI.
    runtimeOnly(platform("androidx.compose:compose-bom:2026.03.00"))
    runtimeOnly("androidx.compose.material3:material3")
    runtimeOnly("androidx.compose.ui:ui")
    runtimeOnly("androidx.activity:activity-compose:1.10.1")
    // Cloudflare Turnstile parity with Mihon: setUserAgent() uses WebSettingsCompat
    // to set Sec-CH-UA client-hint metadata matching the spoofed UA, so the hints
    // don't contradict it and flag the WebView as a bot.
    implementation("androidx.webkit:webkit:1.11.0")
    implementation("com.google.android.material:material:1.12.0")
    // SAF DocumentFile — used to check if a content:// download still exists.
    // RoundedPolygon/Morph from Material 3 Expressive shapes, used by the native
    // phone player's loading indicator. Tiny (no Compose runtime) and already in
    // the dependency graph; declared explicitly so the compile classpath can't
    // lose it when an unrelated transitive dep changes.
    implementation("androidx.graphics:graphics-shapes:1.0.1")
    implementation("androidx.documentfile:documentfile:1.0.1")
    // RecyclerView 1.3.2 (transitive default is 1.1.0, which lacks
    // ViewHolder.getBindingAdapterPosition() — added in 1.2.0). Newer CS plugin
    // settings UIs (e.g. StremioAddon's addon-list) call it and would otherwise
    // crash with NoSuchMethodError. Only the CS settings screens use RecyclerView
    // natively (the Flutter UI doesn't), so this is backward-compatible + isolated.
    implementation("androidx.recyclerview:recyclerview:1.3.2")
    // Core library desugaring — required by flutter_local_notifications.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
    // Background "new episode" checks for CloudStream sources (CloudStream's own
    // mechanism): a native periodic worker re-runs PluginHost.load() + notifies.
    implementation("androidx.work:work-runtime-ktx:2.9.1")
    // Google Cast Framework: Chromecast support with the default media receiver.
    implementation("com.google.android.gms:play-services-cast-framework:21.5.0")
    implementation("androidx.mediarouter:mediarouter:1.6.0")

    // Manga-page OCR uses Google Play services' unbundled recognizers, so the
    // script models are installed on demand instead of being packaged in the APK.
    implementation("com.google.android.gms:play-services-mlkit-text-recognition:19.0.1")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition-chinese:16.0.1")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition-devanagari:16.0.1")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition-japanese:16.0.1")
    implementation("com.google.android.gms:play-services-mlkit-text-recognition-korean:16.0.1")
    // Translation language models are downloaded by ML Kit after reader consent.
    implementation("com.google.mlkit:translate:17.0.3")

    // Torrent streaming engine (native libtorrent). One artifact per ABI;
    // every split APK carries its own ABI, so x86_64
    // must be declared too or torrenting would die on x64 devices. The
    // x86 artifact exists upstream but is NOT declared: no Flutter
    // release engine runs on 32-bit x86 (see packaging above).
    implementation("org.libtorrent4j:libtorrent4j:2.1.0-31")
    implementation("org.libtorrent4j:libtorrent4j-android-arm64:2.1.0-31")
    implementation("org.libtorrent4j:libtorrent4j-android-arm:2.1.0-31")
    implementation("org.libtorrent4j:libtorrent4j-android-x86_64:2.1.0-31")
    // Tiny local HTTP server that streams the downloading file to the player.
    implementation("org.nanohttpd:nanohttpd:2.3.1")

    // ── Aniyomi anime-extension runtime (feature/aniyomi) ─────────────────────────
    // Vendored eu.kanade.tachiyomi.animesource + network compile/run against these.
    // Apache-2.0 — see docs/licenses/aniyomi-extensions-lib-NOTICE.md. okhttp/okio,
    // jsoup, androidx.preference, kotlinx-coroutines and kotlinx-serialization-json
    // are already on the classpath via CloudStream/plugins, so only these are new:
    implementation("io.reactivex:rxjava:1.3.8")             // rx.Observable — RxJava-1 legacy fallback API
    implementation("uy.kohesive.injekt:injekt-core:1.16.1") // uy.kohesive.injekt DI (Maven Central; same as upstream)
    // parseAs()/decodeFromJsonResponse() decode JSON straight off the OkHttp
    // BufferedSource — this is the only kotlinx-serialization piece not already present.
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json-okio:1.9.0")
    // MANGA Plus (and other Shueisha sources) speak protobuf, not JSON: they ask
    // Injekt for a ProtoBuf instance, and Injekt resolves the type by REFLECTION
    // (FullTypeReference -> getGenericSuperclass -> Class.forName). With the class
    // absent that threw inside the extension's static initialiser, on a coroutine
    // the extension launched itself — nothing of ours could catch it, so searching
    // with MANGA Plus installed killed the whole app. Same version line as the
    // json artifacts above so the serialization core stays consistent.
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-protobuf:1.9.0")
    // CloudStream (v4.8.0/pre-release) added Ktor, and plugins' extractors now use
    // it for URL parsing — e.g. HDhub4u/FourKHDHub's VidStack calls
    // io.ktor.http.URLUtilsKt/Url/URLProtocol/CodecsKt. This build shipped no Ktor,
    // so those extractors throw NoClassDefFoundError at loadLinks time → "No playable
    // source" (the source loads fine in CloudStream, which has Ktor). We pin 3.2.x,
    // NOT CloudStream's 3.5.0: 3.5.0 requires kotlin-stdlib 2.3.x and drags the whole
    // graph forward, which our pinned Kotlin 2.2.20 compiler can't read (broke the
    // vendored Aniyomi code). 3.2.x's stdlib floor is ≤2.2.x so there's no upward
    // pull — compile stays clean. The 4 io.ktor.http URL classes the plugins use are
    // stable across all 3.x, so the plugin (built vs 3.5.0) runs fine against 3.2.x.
    // runtimeOnly: only the dex-loaded plugin uses Ktor, never our own Kotlin.
    runtimeOnly("io.ktor:ktor-http:3.2.3")
    // ── IReader novel-extension runtime (ronde 54) ──────────────────────────────
    // IReader extensions compile against ireader.core.source (vendored in
    // this app) with Ktor client + Ksoup as compileOnly, so the host must
    // provide them at runtime. Ktor stays on the 3.2.x line already pinned
    // above for stdlib compatibility; the OkHttp engine reuses the okhttp
    // already on the classpath. Ksoup is the fleeksoft HTML parser the
    // upstream source-api uses (com.fleeksoft.ksoup.nodes.Document).
    implementation("io.ktor:ktor-client-core:3.2.3")
    implementation("io.ktor:ktor-client-okhttp:3.2.3")
    implementation("io.ktor:ktor-client-content-negotiation:3.2.3")
    implementation("io.ktor:ktor-serialization-kotlinx-json:3.2.3")
    implementation("com.fleeksoft.ksoup:ksoup:0.2.6")
    // androidx.preference backs ConfigurableAnimeSource.setupPreferenceScreen (the
    // PreferenceScreen typealias). Present transitively at runtime; declared here so
    // it's also on the compile classpath. Same version already resolved.
    implementation("androidx.preference:preference-ktx:1.2.1")

    // ── Unit-test harness for AniyomiInjektModulesTest ────────────────────────────
    // Robolectric provides a fake Android environment on the JVM so
    // ApplicationProvider.getApplicationContext() resolves without a device.
    // Pinned to SDK 34 via @Config on the test class (Robolectric 4.12.2's max).
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.12.2")
    testImplementation("androidx.test:core:1.5.0")
    testImplementation("androidx.test:core-ktx:1.5.0")
    // injekt-core is already on the implementation classpath and therefore
    // visible to testImplementation transitively — no extra declaration needed.

    // ExoPlayer, powering both the fully-native TV player (TvPlayerActivity) and
    // the legacy Flutter platform-view TV player (ExoPlayerView). 1.7.1 is the
    // floor required by the prebuilt nextlib FFmpeg extension below; it's a stable
    // release CloudStream ships even newer (1.9.x), and — unlike the earlier
    // revert — the black screen it was blamed for is now known to be the Flutter
    // platform-view compositing, not the media3 version. The phone player
    // (media_kit/mpv) doesn't use media3 at all, so this never touches mobile.
    implementation("androidx.media3:media3-exoplayer:1.7.1")
    implementation("androidx.media3:media3-exoplayer-hls:1.7.1")
    // DASH + SmoothStreaming so streams in those containers play (e.g. some
    // CloudStream movie sources like MovieBox). Without the DASH module,
    // DefaultMediaSourceFactory throws when it meets a .mpd stream.
    implementation("androidx.media3:media3-exoplayer-dash:1.7.1")
    implementation("androidx.media3:media3-exoplayer-smoothstreaming:1.7.1")
    implementation("androidx.media3:media3-ui:1.7.1")
    implementation("androidx.media3:media3-database:1.7.1")
    // Prebuilt FFmpeg software AUDIO decoders (Dolby AC3/E-AC3, DTS) — the exact
    // artifact CloudStream uses, straight off Maven Central (native .so bundled,
    // no source build). Version pairs with media3 1.7.1; nextlib 0.9.0 predates
    // the text-renderer crash later versions carry, so plain NextRenderersFactory
    // works (no Fixed* patch needed). Consumed ONLY by TvPlayerActivity, and only
    // when the user opts into software decoding (default off, like CloudStream —
    // whose own code disables it on TV by default "because of crashes"). Never
    // touches the phone player or the Flutter platform-view player.
    implementation("io.github.anilbeesetti:nextlib-media3ext:1.7.1-0.9.0")
}

// google-services.json is gitignored (see android/.gitignore). Dart already
// no-ops Analytics/FCM when Firebase.initializeApp() fails, so a missing file
// must not fail the Gradle build — same idea as falling back when
// key.properties is absent. Drop the real file at android/app/google-services.json
// (Firebase console → Project settings → Android app) to turn Firebase on.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    // Crashlytics only makes sense with a Firebase project behind it, so it
    // rides the same condition — a fork without google-services.json still
    // builds rather than failing on a missing plugin.
    apply(plugin = "com.google.firebase.crashlytics")
}
