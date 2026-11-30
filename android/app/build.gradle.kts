plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Crashlytics (M5). google-services.json 이 있을 때만 플러그인을 붙인다.
// 없으면 Firebase 초기화가 실패해 Dart CrashReporter 가 조용히 no-op 이 된다.
// json 에는 com.sinseunghyeon.doros 와 com.sinseunghyeon.doros.crew 두 client 가 모두 있어야 한다.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

android {
    namespace = "com.sinseunghyeon.doros"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        applicationId = "com.sinseunghyeon.doros"
        // 무선 디버깅 ADB 페어링은 Android 11+(런타임 체크). 표시 전용은 그 이하도 가능.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "dist"
    productFlavors {
        create("crew") {
            dimension = "dist"
            applicationIdSuffix = ".crew"
        }
        create("store") {
            dimension = "dist"
        }
    }

    buildTypes {
        release {
            // 친구 배포용: 디버그 키로 서명 (Play 스토어에 올릴 거면 별도 keystore로 교체)
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

// Kotlin 2.2 부터 kotlinOptions{} 는 에러 → compilerOptions 사용
kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}

flutter {
    source = "../.."
}
