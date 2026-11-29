plugins {
    id("com.android.library")
    id("kotlin-android")
}

android {
    namespace = "com.sinseunghyeon.doros.platform"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 24
    }

    flavorDimensions += "dist"
    productFlavors {
        create("crew") {
            dimension = "dist"
        }
        create("store") {
            dimension = "dist"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    "crewImplementation"("com.github.MuntashirAkon:libadb-android:3.1.1")
    "crewImplementation"("com.github.MuntashirAkon:sun-security-android:1.1")
    "crewImplementation"("org.conscrypt:conscrypt-android:2.5.3")
    "crewImplementation"("org.lsposed.hiddenapibypass:hiddenapibypass:4.3")
}
