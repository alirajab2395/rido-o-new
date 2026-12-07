plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // Uncomment after google-services.json is added (see FIREBASE_SETUP.md):
    // id("com.google.gms.google-services")
}

android {
    namespace = "com.ridoo.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ridoo.app"
        // minSdk 21: wide device support, including older 32-bit phones.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    lint {
        // lintVitalAnalyzeRelease crashes on firebase_core (AGP 9.3.1 lint bug:
        // NoSuchMethodError List.removeLast() on Java 17) — skip lint on release builds.
        checkReleaseBuilds = false
    }

    buildTypes {
        release {
            // NOTE: release signing needs a real keystore (see BUILD_NOTES.md).
            // Until the keystore exists, CI signs with the debug keystore
            // only for testing — never upload a debug-signed APK to the
            // Play Store.
            signingConfig = signingConfigs.getByName("debug")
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
