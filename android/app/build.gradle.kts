// build.gradle.kts для модуля app
plugins {
    id("com.android.application") // Android Application Plugin
    kotlin("android") // Kotlin Android Plugin
    id("dev.flutter.flutter-gradle-plugin") // Flutter Gradle Plugin
}

android {
    namespace = "com.example.flutter_application_1" // Пространство имен вашего приложения
    compileSdk = 35 // Обновлено до версии 35

    defaultConfig {
        applicationId = "com.example.flutter_application_1" // ID приложения
        minSdk = 21 // Минимальная версия SDK
        targetSdk = 35 // Целевая версия SDK (обновлено до 35)
        versionCode = 3 // Код версии
        versionName = "1.1.0" // Название версии

        // Включение MultiDex, если необходимо
        multiDexEnabled = true
    }

    // Настройки компиляции Java
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11 // Используем Java 11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true // Включение Core Library Desugaring
    }

    // Настройки Kotlin
    kotlinOptions {
        jvmTarget = "11" // JVM Target для Kotlin
    }

    // Настройки типов сборки
    buildTypes {
        getByName("release") { // Конфигурация для релизной сборки
            isMinifyEnabled = true // Включение сжатия кода
            isShrinkResources = true // Включение удаления неиспользуемых ресурсов
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"), // Используем стандартный файл ProGuard
                "proguard-rules.pro" // Ваш файл с правилами ProGuard
            )
            signingConfig = signingConfigs.getByName("debug") // Использование отладочного сертификата
        }
    }
}

// Добавление зависимости для Core Library Desugaring
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.3") // Версия desugar_jdk_libs
}

// Конфигурация Flutter
flutter {
    source = "../.." // Указываем путь к исходному коду Flutter как строку
}