allprojects {
    repositories {
        google()
        // Maven Central mirror before central (429 Native CI
        // a01e12a2); same artifacts, Google-hosted copy.
        maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2") }
        mavenCentral()
        // AY6: JitPack hanya untuk grup yang benar-benar dipakai
        // (CloudStream library + NiceHttp, inti plugin in-process,
        // plus transitifnya NewPipeExtractor/nanojson/quickjs yang
        // hanya terbit via JitPack — review40: tanpa ketiganya di
        // filter, runner bersih gagal resolve walau cache lokal
        // hijau; guard memparse lockfile agar grup baru tertangkap).
        // Tanpa exclusiveContent, koordinat apa pun yang tidak ada di
        // Google/Maven Central dicoba ke JitPack — permukaan
        // dependency-confusion yang tidak perlu. Artefak JitPack
        // dibangun dari tag GitHub yang bisa dipindah pemilik repo;
        // checksum-nya dipin di gradle/verification-metadata.xml.
        exclusiveContent {
            forRepository {
                maven { url = uri("https://jitpack.io") }
            }
            filter {
                includeGroupByRegex("com\\.github\\.recloudstream(\\..*)?")
                includeGroup("com.github.Blatzar")
                includeGroup("com.github.teamnewpipe")
                includeGroup("com.github.TeamNewPipe")
                includeGroup("com.github.fast-development.android-js-runtimes")
            }
        }
    }
    // AY6: bekukan graf transitif. Versi langsung memang eksak di
    // app/build.gradle.kts, tetapi transitifnya bisa berubah tanpa
    // diff repo. Lockfile per proyek (gradle.lockfile) adalah
    // catatan hasil resolusi; perbarui sadar lewat
    // `./gradlew :app:dependencies --write-locks` lalu review diff.
    // Hanya konfigurasi yang benar-benar dikirim/diuji unit:
    // lockAllConfigurations terbukti memecah debugAndroidTest
    // (runner 1.6.2 langsung vs 1.5.1 consistent-resolution dari
    // debugRuntimeClasspath, dan konfigurasi androidTest runtime
    // tidak ter-resolve task `dependencies` sehingga lock-nya
    // kosong). androidTest + metadata di luar lock, seperti
    // sebelum AY6; graf rilis/debug/profile + unit test terkunci.
    val lockedConfigurations = setOf(
        "debugCompileClasspath", "debugRuntimeClasspath",
        "releaseCompileClasspath", "releaseRuntimeClasspath",
        "profileCompileClasspath", "profileRuntimeClasspath",
        "debugUnitTestCompileClasspath", "debugUnitTestRuntimeClasspath",
        "releaseUnitTestCompileClasspath", "releaseUnitTestRuntimeClasspath",
    )
    configurations.configureEach {
        if (name in lockedConfigurations) {
            resolutionStrategy.activateDependencyLocking()
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
