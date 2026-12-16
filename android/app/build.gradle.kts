import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "app.lumestead.client"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.lumestead.client"
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        val dartDefinesRaw = project.findProperty("dart-defines") as String?
        var googleRedirectScheme = "app.lumestead.client"
        var derivedFromClientId = false
        if (dartDefinesRaw != null) {
            for (entry in dartDefinesRaw.split(",")) {
                val decoded = String(Base64.getDecoder().decode(entry))
                if (decoded.startsWith("LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID=")) {
                    val cid = decoded.substringAfter("=").trim()
                    if (cid.endsWith(".apps.googleusercontent.com")) {
                        val prefix = cid.removeSuffix(".apps.googleusercontent.com")
                        if (prefix.isNotEmpty()) {
                            googleRedirectScheme = "com.googleusercontent.apps.$prefix"
                            derivedFromClientId = true
                        }
                    }
                } else if (!derivedFromClientId && decoded.startsWith("LUMESTEAD_GOOGLE_ANDROID_REDIRECT_SCHEME=")) {
                    val custom = decoded.substringAfter("=").trim()
                    if (custom.isNotEmpty()) googleRedirectScheme = custom
                }
            }
        }
        manifestPlaceholders["googleAndroidRedirectScheme"] = googleRedirectScheme
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            isDebuggable = false
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // Local verification fallback when android/key.properties is absent; CI & store releases supply key.properties.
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
