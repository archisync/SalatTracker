import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release credentials live outside the checkout. See compiler/README.md.
val signingDir = File(System.getenv("USERPROFILE") ?: System.getProperty("user.home"), "AndroidKeystores")
val signingPropertiesFile = signingDir.resolve("keystore.properties")
val signingProperties = Properties()
val signingPropertiesRead = runCatching {
    signingPropertiesFile.inputStream().use { signingProperties.load(it) }
}
val releaseStoreFile = signingProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }?.let {
    runCatching {
        val path = signingDir.toPath().resolve(it).toRealPath()
        path.toFile().takeIf { file -> path.startsWith(signingDir.toPath().toRealPath()) && file.isFile }
    }.getOrNull()
}
val releaseStorePassword = signingProperties.getProperty("storePassword")
val releaseKeyAlias = signingProperties.getProperty("keyAlias")
val releaseKeyPassword = signingProperties.getProperty("keyPassword") ?: releaseStorePassword
val releaseSigningError = when {
    signingPropertiesRead.isFailure -> "Cannot read release signing settings. Create $signingPropertiesFile."
    releaseStoreFile == null -> "Set storeFile in $signingPropertiesFile to a keystore inside AndroidKeystores."
    releaseStorePassword.isNullOrEmpty() || releaseKeyAlias.isNullOrBlank() ->
        "Set storePassword and keyAlias in $signingPropertiesFile."
    releaseKeyPassword.isNullOrEmpty() -> "Set keyPassword in $signingPropertiesFile or omit it to use storePassword."
    else -> null
}

android {
    namespace = "com.salattracker.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.salattracker.app"
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseStoreFile
            storePassword = releaseStorePassword
            keyAlias = releaseKeyAlias
            keyPassword = releaseKeyPassword
            signingProperties.getProperty("storeType")?.let { storeType = it }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    // One universal APK containing every ABI (no splits).
    splits {
        abi { isEnable = false }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

// AGP can otherwise produce an unsigned APK for an incomplete signing config.
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst { check(releaseSigningError == null) { releaseSigningError.orEmpty() } }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
