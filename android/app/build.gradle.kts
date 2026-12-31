import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing from key.properties (gitignored). Falls back to debug keys
// if the file is absent, so a fresh checkout can still `flutter run`.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.feranmi.mifi_battery"
    // targetSdk is pinned at 35 per spec. compileSdk is 36 only because a
    // plugin (flutter_local_notifications) requires it; compileSdk doesn't
    // change runtime behaviour — targetSdk does — so the spec's targetSdk 35
    // (and its local-network rules) still hold.
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (uses java.time via desugaring).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.feranmi.mifi_battery"
        // Pinned per spec.
        minSdk = 26
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Stable release key so `adb install -r` updates keep working.
            // Without key.properties, fall back to debug keys for convenience.
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Required by flutter_local_notifications (java.time desugaring).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // Native 15-min background refresh (survives app close + reboot).
    implementation("androidx.work:work-runtime-ktx:2.9.1")

    // JVM unit tests for the native parse + alert logic (MifiLogic).
    testImplementation("junit:junit:4.13.2")
    // Real org.json on the unit-test classpath (the android.jar stub throws).
    testImplementation("org.json:json:20240303")
}
