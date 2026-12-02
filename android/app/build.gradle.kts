import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.devson.ragadl"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.devson.ragadl"
        minSdk = 25
        targetSdk = flutter.targetSdkVersion
        versionCode = 360
        versionName = "3.6.0"
        multiDexEnabled = true
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            val storeFilePath = keystoreProperties["storeFile"] as String?
            if (storeFilePath != null) {
                val appFile = file(storeFilePath)
                storeFile = if (appFile.exists()) {
                    appFile
                } else {
                    rootProject.file(storeFilePath)
                }
            }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            resValue("string", "app_name", "RagaDL Beta")
        }

        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            resValue("string", "app_name", "RagaDL")
            signingConfig = signingConfigs.getByName("release")
        }
    }

    buildFeatures {
        compose = true
    }

    applicationVariants.all {
        val variant = this
        val buildType = variant.buildType.name
        variant.outputs.all {
            val outputImpl = this as com.android.build.gradle.internal.api.BaseVariantOutputImpl
            val abi = outputImpl.filters.find { it.filterType == com.android.build.VariantOutput.ABI }?.identifier ?: "universal"
            outputImpl.outputFileName = "Ragadl-v${variant.versionName}-${abi}-${buildType}.apk"
        }
    }
}

dependencies {
    // Jetpack Compose BOM for version management
    implementation(platform("androidx.compose:compose-bom:2024.02.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.activity:activity-compose:1.8.2")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.7.0")

    // Telephoto for advanced image viewing (zoom, pan, etc.)
    implementation("me.saket.telephoto:zoomable-image-coil:0.11.2")
    implementation("me.saket.telephoto:zoomable:0.11.2")

    // Coil for image loading with Compose support
    implementation("io.coil-kt:coil-compose:2.5.0")
    implementation("io.coil-kt:coil-gif:2.5.0")

    // Accompanist for additional Compose utilities
    implementation("com.google.accompanist:accompanist-permissions:0.34.0")
    implementation("com.google.accompanist:accompanist-systemuicontroller:0.34.0")

    // Coroutines
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.7.3")
}

tasks.register("copyApksToFlutterApk") {
    doLast {
        val apkDir = layout.buildDirectory.dir("outputs/apk").get().asFile
        val flutterApkDir = layout.buildDirectory.dir("outputs/flutter-apk").get().asFile
        if (apkDir.exists()) {
            project.copy {
                from(apkDir)
                into(flutterApkDir)
                include("**/*.apk")
                eachFile {
                    path = name
                }
                includeEmptyDirs = false
            }
        }
    }
}

tasks.matching { it.name.startsWith("assemble") }.configureEach {
    finalizedBy("copyApksToFlutterApk")
}

flutter {
    source = "../.."
}