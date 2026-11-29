plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "tj.makhzan.makhzan"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "tj.makhzan.makhzan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Release signing with an explicit keystore so the SHA-1 never changes
    // (Google Sign-In checks it). CI passes the path/passwords via env
    // (secret ANDROID_KEYSTORE_BASE64); locally ~/.android/debug.keystore is used.
    signingConfigs {
        create("release") {
            val ksPath = System.getenv("MAKHZAN_KEYSTORE_PATH")
                ?: "${System.getProperty("user.home")}/.android/debug.keystore"
            storeFile = file(ksPath)
            storePassword = System.getenv("MAKHZAN_KEYSTORE_PASSWORD") ?: "android"
            keyAlias = System.getenv("MAKHZAN_KEY_ALIAS") ?: "androiddebugkey"
            keyPassword = System.getenv("MAKHZAN_KEY_PASSWORD") ?: "android"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
