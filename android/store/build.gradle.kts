// The Android store plugin (see src). Versions follow Godot 4.6.3's own
// Android template (platform/android/java/app/config.gradle), which builds
// this library into the app. The RevenueCat version also stands in
// client/addons/bb_store/export_plugin.gd; change both.
plugins {
    id("com.android.library") version "8.6.1"
    id("org.jetbrains.kotlin.android") version "2.1.21"
}

android {
    namespace = "com.talmeshali.bigbusiness.store"
    compileSdk = 36
    defaultConfig { minSdk = 24 }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    compileOnly("org.godotengine:godot:4.6.3.stable")
    // Not packed into the library: the export plugin adds it to the app.
    compileOnly("com.revenuecat.purchases:purchases:10.14.1")
}
