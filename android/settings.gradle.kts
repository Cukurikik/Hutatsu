pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        // Maven Central mirror (Google-hosted) before central:
        // repo.maven.apache.org 429 killed plugin classpath
        // resolution in Native CI a01e12a2 (kotlin-stdlib POM).
        // Plugin markers still come from gradlePluginPortal;
        // their transitive POMs/artifacts resolve via mirror.
        maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2") }
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
    // Firebase: reads android/app/google-services.json at build time.
    id("com.google.gms.google-services") version "4.4.2" apply false
    // Crash reporting. Applied in app/build.gradle.kts only when
    // google-services.json is present, same as google-services itself.
    id("com.google.firebase.crashlytics") version "3.0.2" apply false
}

include(":app")
