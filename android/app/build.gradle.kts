import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val releaseKeyAlias = keystoreProperties.getProperty("keyAlias")?.trim()
val releaseKeyPassword = keystoreProperties.getProperty("keyPassword")?.trim()
val releaseStoreFilePath = keystoreProperties.getProperty("storeFile")?.trim()
val releaseStorePassword = keystoreProperties.getProperty("storePassword")?.trim()
val releaseStoreFile = releaseStoreFilePath?.let { file(it) }
val hasReleaseKeystore = keystorePropertiesFile.exists() &&
    !releaseKeyAlias.isNullOrEmpty() &&
    !releaseKeyPassword.isNullOrEmpty() &&
    !releaseStorePassword.isNullOrEmpty() &&
    releaseStoreFile != null &&
    releaseStoreFile.exists()

val isPlayBundleTask = gradle.startParameter.taskNames.any {
    it.contains("bundleRelease", ignoreCase = true)
}
val allowDebugReleaseSigning =
    (project.findProperty("allowDebugReleaseSigning")?.toString() == "true")
if (isPlayBundleTask && !hasReleaseKeystore && !allowDebugReleaseSigning) {
    throw GradleException(
        "Play Store release AAB requires a valid android/key.properties & keystore. " +
            "Refusing to sign bundleRelease with debug keystore."
    )
}
if (!hasReleaseKeystore) {
    logger.warn(
        "[JOTLOOK SIGNING WARNING] android/key.properties not configured; " +
            "release APK uses DEBUG keystore (Internal Testing ONLY — NOT for Play Store)."
    )
}

android {
    namespace = "com.phd.jotlook"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.phd.jotlook"
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.camera:camera-view:1.5.3")
    implementation("androidx.camera:camera-camera2:1.5.3")
    implementation("androidx.camera:camera-lifecycle:1.5.3")
    implementation("androidx.camera:camera-video:1.5.3")
}
