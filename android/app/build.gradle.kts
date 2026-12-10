plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseStore = providers.environmentVariable("DEPO_TAKIP_RELEASE_STORE_FILE").orNull
val releasePassword = providers.environmentVariable("DEPO_TAKIP_RELEASE_STORE_PASSWORD").orNull
val releaseAlias = providers.environmentVariable("DEPO_TAKIP_RELEASE_KEY_ALIAS").orNull
val releaseKeyPassword = providers.environmentVariable("DEPO_TAKIP_RELEASE_KEY_PASSWORD").orNull
val releaseInputs = listOf(releaseStore, releasePassword, releaseAlias, releaseKeyPassword)
val releaseSigningReady = releaseInputs.all { !it.isNullOrBlank() }
require(releaseSigningReady || releaseInputs.all { it == null }) {
    "Provide all four DEPO_TAKIP_RELEASE signing environment variables together."
}

android {
    namespace = "com.depotakip.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.depotakip.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (releaseSigningReady) {
        signingConfigs.create("depoRelease") {
            storeFile = file(requireNotNull(releaseStore))
            storePassword = releasePassword
            keyAlias = releaseAlias
            keyPassword = releaseKeyPassword
        }
        buildTypes.named("release") {
            signingConfig = signingConfigs.getByName("depoRelease")
        }
    }
}

flutter {
    source = "../.."
}
