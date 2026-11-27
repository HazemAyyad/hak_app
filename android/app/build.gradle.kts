import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Added only during final Firebase activation. Source-only development works
// without creating a Firebase project or committing its configuration.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

val haqDefines = (project.findProperty("dart-defines") as? String).orEmpty().split(",")
    .filter { it.isNotBlank() }.mapNotNull {
        runCatching { String(Base64.getDecoder().decode(it)).split("=", limit = 2) }.getOrNull()
    }.filter { it.size == 2 }.associate { it[0] to it[1] }

android {
    namespace = "com.haqfoundation.haq_app"
    compileSdk = flutter.compileSdkVersion
    // Reuse the stable NDK already installed for the other Flutter projects.
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    // Fixed device-validation fixtures are available in profile/debug only.
    sourceSets.maybeCreate("profile").java.srcDir("src/debug/kotlin")

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.haqfoundation.haq_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "facebook_app_id", haqDefines["HAQ_FACEBOOK_APP_ID"] ?: "0")
        resValue("string", "facebook_client_token", haqDefines["HAQ_FACEBOOK_CLIENT_TOKEN"] ?: "unconfigured")
        manifestPlaceholders["haqFacebookAutoInit"] = (
            haqDefines["HAQ_FACEBOOK_APP_ID"]?.matches(Regex("[1-9][0-9]*")) == true &&
            !haqDefines["HAQ_FACEBOOK_CLIENT_TOKEN"].isNullOrBlank()
        ).toString()
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core-location-altitude:1.0.1")
}
