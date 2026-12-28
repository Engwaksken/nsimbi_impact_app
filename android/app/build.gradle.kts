import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties (git-ignored) names the upload
// keystore. Without it, release builds use the debug key (fine for phones,
// refused by Play).
val keyProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
// Notifications need Firebase's google-services.json in this folder. Without
// it the app builds and works, with notifications off.
if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

val hasUploadKey = keyProperties.getProperty("storeFile")?.let { file(it).exists() } == true

android {
    namespace = "com.nsimbi.nsimbi_impact"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The same ID as the old native app (nsimbi-android), so Play Store
        // ships this app as an update to it. The release must be signed with
        // the key Play expects for that listing, with a higher versionCode.
        applicationId = "nsimbiimpact.com"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // The old native app's last release was versionCode 16 (1.6.9).
        check(flutter.versionCode > 16) { "versionCode must be above 16, the old app's last release" }
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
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
