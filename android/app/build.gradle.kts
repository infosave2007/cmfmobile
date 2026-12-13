import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties (see key.properties.example) or
// the KEYSTORE_* environment variables (CI). Absent both, release builds
// fall back to the debug key so `flutter run --release` keeps working.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

fun signingValue(key: String, env: String): String? =
    keystoreProperties.getProperty(key) ?: System.getenv(env)

val releaseStoreFile = signingValue("storeFile", "KEYSTORE_PATH")
val releaseStorePassword = signingValue("storePassword", "KEYSTORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "KEY_PASSWORD")
val hasReleaseSigning = releaseStoreFile != null &&
    releaseStorePassword != null &&
    releaseKeyAlias != null &&
    releaseKeyPassword != null

android {
    namespace = "ai.cortiq.cmf_mobile"

    packaging {
        jniLibs {
            // The NPU module's DSP half is a Hexagon ELF, not ARM: the NDK's
            // strip cannot read it. Libraries stay uncompressed in the APK
            // (no legacy packaging: extracting them all would add their full
            // size to the installed app); MainActivity copies this one file
            // out for the DSP, which can only read a real file.
            keepDebugSymbols += setOf("**/libcortiq_hvx_skel.so")
        }
    }
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ai.cortiq.cmf_mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            // Keep integration tests separate from the installed store app.
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
        }
        // Flutter makes `profile` out of `debug` before the suffix above is
        // set, so without this a profile build (tool/bench) would carry the
        // store app's name and could only replace it.
        getByName("profile") {
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
        }
        release {
            // No applicationIdSuffix here, ever: Play rejects the bundle with
            // "APK has the wrong package name", and the workflow's rerun
            // rebuilds from the same source, so it fails identically. A
            // side-by-side test install belongs in the debug type or a
            // flavor, not in the type the store upload is built from.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
