pluginManagement {
    // 构建约定插件（azurpilot.*）在这个独立构建里，模块脚本只按 id 应用
    includeBuild("build-logic")
    if (providers.gradleProperty("azurpilot.flutterUi").orNull != "false") {
        val local = java.util.Properties().apply {
            val propertiesFile = file("local.properties")
            if (propertiesFile.isFile) propertiesFile.inputStream().use { load(it) }
        }
        val flutterSdk = local.getProperty("flutter.sdk")
            ?: System.getenv("FLUTTER_ROOT")
            ?: file("../../.cache/flutter-sdk").absolutePath
        check(file("$flutterSdk/packages/flutter_tools/gradle").isDirectory) {
            "Flutter SDK missing. Run tools/flutter-dev.ps1 -PrepareOnly or set FLUTTER_ROOT. " +
                "Flutter is required for all app builds."
        }
        includeBuild("$flutterSdk/packages/flutter_tools/gradle")
    }
    repositories {
        // 排在最前：本地联调时允许以 mavenLocal 里已发布的构件覆盖远端
        mavenLocal()
        // CI 优先官方插件仓库；大陆网络仍可回退 Aliyun 镜像。
        gradlePluginPortal()
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        maven {
            name = "AliyunGoogle"
            url = uri("https://maven.aliyun.com/repository/google")
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        maven {
            name = "AliyunCentral"
            url = uri("https://maven.aliyun.com/repository/central")
        }
    }
}
plugins {
    // 按需自动下载匹配的 JDK 工具链，CI 与新机器无需预装指定版本
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}
dependencyResolutionManagement {
    // Flutter 插件会声明引擎仓库；启用时仍优先使用此处的统一仓库。
    repositoriesMode.set(if (providers.gradleProperty("azurpilot.flutterUi").orNull != "false")
        RepositoriesMode.PREFER_SETTINGS else RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
        google()
        mavenCentral()
        maven {
            name = "AliyunGoogle"
            url = uri("https://maven.aliyun.com/repository/google")
        }
        maven {
            name = "AliyunCentral"
            url = uri("https://maven.aliyun.com/repository/central")
        }
        maven { url = uri("https://jitpack.io") }
    }
}

rootProject.name = "AzurPilotApp"
include(":app")
include(":adb-runtime")
include(":hidden-api")


if (providers.gradleProperty("azurpilot.flutterUi").orNull != "false") {
    val flutterProject = file("../../../src/ui/.android/Flutter")
    check(flutterProject.resolve("build.gradle").isFile) {
        "Run flutter pub get in src/ui before building the Android host."
    }
    include(":flutter")
    project(":flutter").projectDir = flutterProject
}
