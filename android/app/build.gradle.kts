import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // Firebase (FCM push).
    id("com.google.gms.google-services")
    // Crashlytics — release mapping dosyalarını otomatik yükler.
    id("com.google.firebase.crashlytics")
}

// Release imzalama bilgileri (android/key.properties — repoya konmaz).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.adenababy.adena_baby"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    // Widget metinleri cihaz dilinde değil UYGULAMA dilinde çözülür (res/values-xx,
    // FeedWidgetProvider.localized). AAB dil bölmesi açıkken Play yalnız cihaz
    // dillerinin kaynaklarını kurar → uygulama dili farklıysa widget Türkçeye düşerdi.
    bundle {
        language {
            enableSplit = false
        }
    }

    compileOptions {
        // flutter_local_notifications için gerekli (java.time backport).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.adenababy.adena_baby"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // key.properties varsa release anahtarı, yoksa (CI/eksik) debug ile imzala.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // R8 release'te Firebase component registrar'larını (özellikle Crashlytics)
            // budayıp "component is not present" → Firebase.initializeApp() çökmesine
            // ve FCM token kaydının düşmesine yol açıyordu → keep kuralları uygula.
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// RevenueCat'in Amazon Appstore modülü consumer kurallarında `-dontoptimize` taşıyor;
// R8'de bu global olduğu için TÜM uygulamanın optimizasyonunu kapatıyordu → Play
// "DEX kodu optimizasyonu %0" uyarısı (son tarih Şub 2027). Amazon mağazasını
// kullanmıyoruz (Purchases yalnız Google Play ile yapılandırılıyor) → modülü dışla.
configurations.all {
    exclude(group = "com.revenuecat.purchases", module = "purchases-store-amazon")
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Widget saf mantığı (WidgetLogic) için JVM birim testleri; org.json android.jar'da
    // yalnız taslak olduğundan testte gerçek kütüphane gerekir.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20180813")
}
