import java.io.File
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties().apply {
    if (keyPropertiesFile.isFile) {
        keyPropertiesFile.inputStream().use { load(it) }
    }
}

fun releaseSigningProp(propName: String, envName: String): String? {
    val fromFile = keyProperties.getProperty(propName)?.trim()?.takeIf { it.isNotEmpty() }
    if (fromFile != null) return fromFile
    return System.getenv(envName)?.trim()?.takeIf { it.isNotEmpty() }
}

val releaseStorePath = releaseSigningProp("storeFile", "FLUXPEER_ANDROID_KEYSTORE_PATH")
val releaseStorePassword = releaseSigningProp("storePassword", "FLUXPEER_ANDROID_STORE_PASSWORD")
val releaseKeyAlias = releaseSigningProp("keyAlias", "FLUXPEER_ANDROID_KEY_ALIAS")
val releaseKeyPassword = releaseSigningProp("keyPassword", "FLUXPEER_ANDROID_KEY_PASSWORD")

val releaseKeystoreFile: File? = releaseStorePath?.let { path ->
    val direct = File(path)
    val fromRoot = rootProject.file(path)
    val fromModule = project.file(path)
    when {
        direct.isAbsolute -> direct
        fromRoot.isFile -> fromRoot
        fromModule.isFile -> fromModule
        else -> fromRoot
    }
}

val hasAllReleaseSigningProps =
    releaseStorePath != null &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

val hasValidReleaseSigning =
    hasAllReleaseSigningProps && releaseKeystoreFile != null && releaseKeystoreFile.isFile

android {
    namespace = "dev.fluxpeer.fluxpeer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.fluxpeer.android"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "distribution"
    productFlavors {
        create("direct") {
            dimension = "distribution"
        }
        create("play") {
            dimension = "distribution"
        }
    }

    signingConfigs {
        create("release") {
            if (hasValidReleaseSigning) {
                storeFile = releaseKeystoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        getByName("debug") {
            applicationIdSuffix = ".dev"
        }
        getByName("release") {
            // Fail closed: release builds never silently fall back to the debug keystore.
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

gradle.taskGraph.whenReady {
    val wantsReleasePackage = allTasks.any { task ->
        task.project == project &&
            task.name.contains("Release") &&
            (
                task.name.startsWith("assemble") ||
                    task.name.startsWith("bundle") ||
                    task.name.startsWith("package") ||
                    task.name.startsWith("sign")
                )
    }
    if (wantsReleasePackage && !hasValidReleaseSigning) {
        val reason = when {
            !hasAllReleaseSigningProps ->
                "missing storeFile, storePassword, keyAlias, or keyPassword in android/key.properties or FLUXPEER_ANDROID_* environment variables"
            releaseKeystoreFile == null || !releaseKeystoreFile.isFile ->
                "configured keystore file does not exist: $releaseStorePath"
            else ->
                "invalid release signing configuration"
        }
        throw GradleException(
            "Android release signing is required (fail-closed; debug signing fallback is disabled): $reason. " +
                "Copy android/key.properties.example to android/key.properties or set " +
                "FLUXPEER_ANDROID_KEYSTORE_PATH, FLUXPEER_ANDROID_STORE_PASSWORD, " +
                "FLUXPEER_ANDROID_KEY_ALIAS, and FLUXPEER_ANDROID_KEY_PASSWORD.",
        )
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
    // Watchdog: periodic check that restarts the tunnel if an aggressive ROM
    // killed it (best-effort safety net on top of the foreground service).
    implementation("androidx.work:work-runtime-ktx:2.9.1")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    testImplementation("org.robolectric:robolectric:4.14.1")
    testImplementation("org.mockito:mockito-core:5.14.2")
}

// Robolectric exercises detachFd against Java 17 file-descriptor internals.
tasks.withType<Test>().configureEach {
    jvmArgs("--add-exports=java.base/jdk.internal.access=ALL-UNNAMED")
}
