import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.plantree.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.plantree.app"
        // HTTPS is enforced by default in Dart; allow OS cleartext transport so
        // loopback (127.0.0.1) and explicitly risk-confirmed HTTP self-hosted
        // servers work when the user opts in.
        manifestPlaceholders["planTreeCleartext"] = "true"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val keyPropertiesFile = rootProject.file("key.properties")
    val keyProperties = Properties().apply {
        if (keyPropertiesFile.isFile) {
            keyPropertiesFile.inputStream().use { load(it) }
        }
    }
    fun signingValue(envName: String, propName: String): String? =
        providers.environmentVariable(envName).orNull?.takeIf { it.isNotBlank() }
            ?: keyProperties.getProperty(propName)?.trim()?.takeIf { it.isNotEmpty() }

    val keystore = signingValue("PLANTREE_ANDROID_KEYSTORE", "storeFile")
    val releaseSigning = if (keystore == null) null else signingConfigs.create("planTreeRelease") {
        val candidate = file(keystore)
        storeFile = if (candidate.isAbsolute) candidate else rootProject.file(keystore)
        storePassword = signingValue("PLANTREE_ANDROID_STORE_PASSWORD", "storePassword")
            ?: error("Missing Android keystore storePassword")
        keyAlias = signingValue("PLANTREE_ANDROID_KEY_ALIAS", "keyAlias")
            ?: error("Missing Android keystore keyAlias")
        keyPassword = signingValue("PLANTREE_ANDROID_KEY_PASSWORD", "keyPassword")
            ?: error("Missing Android keystore keyPassword")
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".dev"
            manifestPlaceholders["planTreeCleartext"] = "true"
        }
        release {
            val preview = providers.environmentVariable("PLANTREE_ANDROID_PREVIEW_SIGNING").orNull == "true"
            if (preview) {
                applicationIdSuffix = ".preview"
                manifestPlaceholders["planTreeCleartext"] = "true"
                signingConfig = signingConfigs.getByName("debug")
            } else {
                signingConfig = releaseSigning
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
