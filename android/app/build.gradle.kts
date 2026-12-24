plugins {
    id("com.android.application")
}

android {
    namespace = "com.d51youkun.metamonfps"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.d51youkun.metamonfps"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0.0"
    }

    // Fixed debug-grade signing key committed in the repo so every CI
    // build carries the same signature: updates install over the
    // previous version and keep data. Not a private release key.
    signingConfigs {
        create("fixedDebug") {
            storeFile = file("../keystore/debug.p12")
            storePassword = "android"
            storeType = "PKCS12"
            keyAlias = "bowlingmaster200"
            keyPassword = "android"
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("fixedDebug")
        }
        release {
            signingConfig = signingConfigs.getByName("fixedDebug")
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
