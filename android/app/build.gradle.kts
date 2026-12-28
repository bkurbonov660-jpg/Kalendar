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

val resolvedStorePath = envStorePath ?: keystoreProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }
val resolvedStorePass = envStorePass ?: keystoreProperties.getProperty("storePassword")?.takeIf { it.isNotBlank() }
val resolvedKeyPass = envKeyPass ?: keystoreProperties.getProperty("keyPassword")?.takeIf { it.isNotBlank() }
val resolvedKeyAlias = envKeyAlias ?: keystoreProperties.getProperty("keyAlias")?.takeIf { it.isNotBlank() }

val resolvedStoreFile: File? = when {
    envStorePath != null -> {
        val f = File(envStorePath)
        if (f.isAbsolute) f else File(rootProject.projectDir.parentFile, envStorePath)
    }
    !keystoreProperties.getProperty("storeFile").isNullOrBlank() -> {
        val propPath = keystoreProperties.getProperty("storeFile")!!
        val f = File(propPath)
        if (f.isAbsolute) f else rootProject.file(propPath)
    }
    else -> null
}

val hasReleaseKeystore = !resolvedStorePath.isNullOrBlank() &&
    !resolvedStorePass.isNullOrBlank() &&
    !resolvedKeyPass.isNullOrBlank() &&
    !resolvedKeyAlias.isNullOrBlank()

val allowDebugSigning =
    project.findProperty("allowDebugSigning")?.toString()?.toBoolean() == true

val releaseArtifactTasks = setOf(
    "assembleRelease",
    "bundleRelease",
    "packageRelease",
    "signReleaseBundle",
    "installRelease",
)

gradle.taskGraph.whenReady {
    val wantsReleaseArtifact = allTasks.any { task ->
        task.project == project && (
            task.name in releaseArtifactTasks ||
                (task.name.startsWith("packageRelease") &&
                    !task.name.contains("Resources") &&
                    !task.name.contains("Assets"))
            )
    }
    if (wantsReleaseArtifact) {
        if (!hasReleaseKeystore) {
            if (!allowDebugSigning) {
                throw GradleException(
                    "Release signing credentials are missing. Provide android/key.properties or ANDROID_KEYSTORE_PATH/ANDROID_STORE_PASSWORD/ANDROID_KEY_PASSWORD/ANDROID_KEY_ALIAS, or pass -PallowDebugSigning=true for local testing."
                )
            }
        } else if (resolvedStoreFile == null || !resolvedStoreFile.exists()) {
            throw GradleException(
                "Release keystore file not found: ${resolvedStoreFile?.absolutePath ?: resolvedStorePath}"
            )
        }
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
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = resolvedStoreFile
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
