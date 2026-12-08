plugins {
    id("azurpilot.android.library")
}

extensions.configure<com.android.build.api.dsl.LibraryExtension> {
    namespace = "com.azurpilot.adb"
    buildFeatures.prefab = true
    packaging.resources.merges += listOf("META-INF/LICENSE.md", "META-INF/LICENSE.txt", "META-INF/NOTICE.md")
    externalNativeBuild.cmake {
        path = rootProject.file("../../../src/coredevice/adb/native/CMakeLists.txt")
        version = "3.22.1"
    }
    defaultConfig {
        ndk.abiFilters += listOf("arm64-v8a", "x86_64")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        externalNativeBuild.cmake.arguments += "-DANDROID_STL=c++_shared"
        consumerProguardFiles("consumer-rules.pro")
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.adb.bcpkix)
    implementation(libs.adb.boringssl)
    implementation(libs.hidden.api.bypass)
    implementation(libs.timber)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.junit)
}

// 测试只从仓库 test/ 读取。 / Tests are sourced exclusively from repository test/.
extensions.configure<com.android.build.api.dsl.LibraryExtension> {
    sourceSets.getByName("test").apply {
        kotlin.directories.clear()
        kotlin.directories.add(rootProject.file("../../../test/android/adb-runtime/test/kotlin").absolutePath)
    }
    sourceSets.getByName("androidTest").apply {
        kotlin.directories.clear()
        kotlin.directories.add(rootProject.file("../../../test/android/adb-runtime/androidTest/kotlin").absolutePath)
    }
}

extensions.configure<com.android.build.api.dsl.LibraryExtension> { sourceSets.getByName("main").apply {
    kotlin.directories.clear()
    kotlin.directories.add(rootProject.file("../../../src/coredevice/adb").absolutePath)
    manifest.srcFile(rootProject.file("../../../src/coredevice/adb/AndroidManifest.xml"))
}
}
