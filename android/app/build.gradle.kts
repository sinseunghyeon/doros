import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Crashlytics (M5). google-services.json 이 있을 때만 플러그인을 붙인다.
// 없으면 Firebase 초기화가 실패해 Dart CrashReporter 가 조용히 no-op 이 된다.
// json 에는 com.rimzi.doros 와 com.rimzi.doros.crew 두 client 가 모두 있어야 한다.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

// crew 배포용 서명 키 (android/key.properties, 커밋 안 함). 없으면 debug 키로 대체.
val crewKeyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) FileInputStream(f).use { load(it) }
}
val hasCrewKey = crewKeyProps.getProperty("storeFile")?.let { file(it).exists() } == true

android {
    namespace = "com.rimzi.doros"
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
        applicationId = "com.rimzi.doros"
        // 무선 디버깅 ADB 페어링은 Android 11+(런타임 체크). 표시 전용은 그 이하도 가능.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasCrewKey) {
            create("crewRelease") {
                storeFile = file(crewKeyProps.getProperty("storeFile"))
                storePassword = crewKeyProps.getProperty("storePassword")
                keyAlias = crewKeyProps.getProperty("keyAlias")
                keyPassword = crewKeyProps.getProperty("keyPassword")
            }
        }
    }

    flavorDimensions += "dist"
    productFlavors {
        create("crew") {
            dimension = "dist"
            applicationIdSuffix = ".crew"
            signingConfig = signingConfigs.getByName(if (hasCrewKey) "crewRelease" else "debug")
        }
        create("store") {
            dimension = "dist"
            // Play 출시 전까지는 debug 키 (Play 업로드 키는 출시 때 따로 정함)
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    buildTypes {
        release {
            // 서명 키는 flavor 에서 정함 (buildType 에서 정하면 flavor 설정을 덮어씀).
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
