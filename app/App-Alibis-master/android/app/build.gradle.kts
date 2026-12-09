plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.alibis"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // ID que deve coincidir com o google-services.json para o Firebase funcionar
        applicationId = "com.example.alibis.pro"
        
        minSdk = flutter.minSdkVersion 
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

android.applicationVariants.all {
    val variantName = name
    outputs.all {
        val apkOutput = this as com.android.build.gradle.internal.api.BaseVariantOutputImpl
        apkOutput.outputFileName = if (variantName == "release") {
            "alibis.apk"
        } else {
            "alibis-$variantName.apk"
        }
    }
}

val copyReleaseApkAsAlibis = tasks.register("copyReleaseApkAsAlibis") {
    doLast {
        val source = rootProject.file("../build/app/outputs/flutter-apk/app-release.apk")
        if (!source.isFile) {
            throw GradleException("Release APK not found: $source")
        }
        source.copyTo(File(source.parentFile, "alibis.apk"), overwrite = true)
    }
}

tasks.matching { it.name == "assembleRelease" }.configureEach {
    finalizedBy(copyReleaseApkAsAlibis)
}

flutter {
    source = "../.."
}

dependencies {
    add("coreLibraryDesugaring", "com.android.tools:desugar_jdk_libs:2.1.5")
}
