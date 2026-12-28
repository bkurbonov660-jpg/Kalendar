import java.io.File
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasKeyProperties = keystorePropertiesFile.exists()
if (hasKeyProperties) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

val envStorePath = System.getenv("ANDROID_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
val envStorePass = System.getenv("ANDROID_STORE_PASSWORD")?.takeIf { it.isNotBlank() }
val envKeyPass = System.getenv("ANDROID_KEY_PASSWORD")?.takeIf { it.isNotBlank() }
val envKeyAlias = System.getenv("ANDROID_KEY_ALIAS")?.takeIf { it.isNotBlank() }

val resolvedStorePath = envStorePath ?: keystoreProperties.getProperty("storeFile")
val resolvedStorePass = envStorePass ?: keystoreProperties.getProperty("storePassword")
val resolvedKeyPass = envKeyPass ?: keystoreProperties.getProperty("keyPassword")
val resolvedKeyAlias = envKeyAlias ?: keystoreProperties.getProperty("keyAlias")

val hasReleaseKeystore = !resolvedStorePath.isNullOrBlank() &&
    !resolvedStorePass.isNullOrBlank() &&
    !resolvedKeyPass.isNullOrBlank() &&
    !resolvedKeyAlias.isNullOrBlank()

val allowDebugSigning =
    project.findProperty("allowDebugSigning")?.toString()?.toBoolean() == true

gradle.taskGraph.whenReady {
    val wantsReleaseArtifact = allTasks.any { task ->
        task.name.contains("Release", ignoreCase = true) &&
            (task.name.startsWith("assemble") ||
                task.name.startsWith("bundle") ||
                task.name.startsWith("package"))
    }
    if (wantsReleaseArtifact && !hasReleaseKeystore && !allowDebugSigning) {
        throw GradleException(
            "Release signing credentials are missing. Provide android/key.properties or ANDROID_KEYSTORE_PATH/ANDROID_STORE_PASSWORD/ANDROID_KEY_PASSWORD/ANDROID_KEY_ALIAS, or pass -PallowDebugSigning=true for local testing."
        )
    }
}

android {
    namespace = "com.ritm.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ritm.app"
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val path = resolvedStorePath!!
                val f = File(path)
                storeFile = if (f.isAbsolute) f else file(path)
                keyAlias = resolvedKeyAlias
                keyPassword = resolvedKeyPass
                storePassword = resolvedStorePass
            }
        }
    }

    buildTypes {
        release {
            // Enable R8 code shrinking, obfuscation, and resource stripping.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Uses permanent release keystore when configured (env vars or android/key.properties).
            // Release artifact tasks fail in taskGraph.whenReady if absent unless -PallowDebugSigning=true.
            signingConfig = if (hasReleaseKeystore) {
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
