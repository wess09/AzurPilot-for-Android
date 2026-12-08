// 隐藏系统 API 的编译期存根：特权进程要按这些接口反射/直调系统服务，
// 而 android.jar 不导出它们。只被 compileOnly 依赖，不进 APK
plugins {
    id("azurpilot.android.library")
}

extensions.configure<com.android.build.api.dsl.LibraryExtension> {
    namespace = "com.aliothmoon.hiddenapi"
}

extensions.configure<com.android.build.api.dsl.LibraryExtension> { sourceSets.getByName("main").apply {
    kotlin.directories.clear()
    kotlin.directories.add(rootProject.file("../../../src/coredevice/hidden-api").absolutePath)
    manifest.srcFile(rootProject.file("../../../src/coredevice/hidden-api/AndroidManifest.xml"))
}
}
