plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}
android {
    namespace = "in.greenstarvegetable.greenstar"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    defaultConfig {
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    flavorDimensions += "role"
    productFlavors {
        create("admin") {
            dimension = "role"
            applicationId = "in.greenstarvegetable.admin"
            manifestPlaceholders["shopLabel"] = "Green Star Admin"
        }
        create("customer") {
            dimension = "role"
            applicationId = "in.greenstarvegetable.customer"
            manifestPlaceholders["shopLabel"] = "Green Star"
        }
    }
    signingConfigs {
        create("upload") {
            System.getenv("GREENSTAR_STORE")?.let { storeFile = file(it) }
            storePassword = System.getenv("GREENSTAR_PASSWORD")
            keyAlias = "greenstar"
            keyPassword = System.getenv("GREENSTAR_PASSWORD")
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("upload")
        }
    }
}
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}
flutter { source = "../.." }
