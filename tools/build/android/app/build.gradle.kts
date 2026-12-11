import com.android.build.api.dsl.ApplicationExtension

plugins {
    id("azurpilot.android.application")
    alias(libs.plugins.kotlin.serialization)
}

val repositoryRoot = rootDir.resolve("../../..").canonicalFile
val slimApk = providers.gradleProperty("azurpilot.slimApk").orNull == "true"
val bundleRuntime = !slimApk && providers.gradleProperty("azurpilot.bundleRuntime").orNull != "false"
val flutterUi = providers.gradleProperty("azurpilot.flutterUi").orNull != "false"
// CI 传入内置 Runtime 的 avp2 版本串，写入安装标记；空值时回退 BUILD_MANIFEST 的旧格式。
// CI injects the bundled runtime's avp2 string for the install marker; blank falls back to BUILD_MANIFEST's legacy format.
val bundledRuntimeVersion = providers.gradleProperty("azurpilot.bundledRuntimeVersion").orNull.orEmpty()
// 按需限定架构：-Pazurpilot.abi=x86_64 出单架构包，供模拟器等只想要一种 ABI 的场景。
// Optional ABI filter: -Pazurpilot.abi=x86_64 yields a single-arch APK for emulators.
val abiFilter = providers.gradleProperty("azurpilot.abi").orNull
extensions.configure<ApplicationExtension> {
    namespace = "com.azurpilot.ghio"
    buildFeatures { buildConfig = true; aidl = true }
    defaultConfig.buildConfigField("String", "AZURPILOT_RUNTIME_VERSION", "\"$bundledRuntimeVersion\"")
    sourceSets.getByName("main").apply {
        kotlin.directories.clear()
        val kotlinLayers = if (flutterUi) listOf("ui/android", "core", "coreml", "coredevice") else listOf("core", "coreml", "coredevice")
        kotlinLayers.forEach { kotlin.directories.add(repositoryRoot.resolve("src/$it").path) }
        manifest.srcFile(repositoryRoot.resolve("src/core/AndroidManifest.xml"))
        res.directories.clear()
        res.directories.add(repositoryRoot.resolve("src/core/resources").path)
        assets.directories.clear()
        listOf("core", "coreml").forEach { assets.directories.add(repositoryRoot.resolve("src/$it/assets").path) }
        assets.directories.add(layout.buildDirectory.dir("generated/runtimeAssets").get().asFile.path)
        aidl.directories.clear()
        aidl.directories.add(repositoryRoot.resolve("src/coredevice/aidl").path)
        aidl.directories.add(repositoryRoot.resolve("src/core/aidl").path)
        jniLibs.directories.add(repositoryRoot.resolve("src/core/runtime/proot-libs").path)
    }
    sourceSets.getByName("test").kotlin.directories.apply { clear(); add(repositoryRoot.resolve("test/coredevice/unit").path) }
    sourceSets.getByName("androidTest").apply {
        kotlin.directories.apply { clear(); add(repositoryRoot.resolve("test/android/device").path) }
        manifest.srcFile(repositoryRoot.resolve("test/android/AndroidManifest.xml"))
    }
    defaultConfig.externalNativeBuild.cmake.arguments += "-DANDROID_STL=c++_shared"
    if (abiFilter != null) {
        defaultConfig.ndk.abiFilters += listOf(abiFilter)
        // Flutter 插件会自行回填 ABI 列表，ndk 过滤拦不住打包，这里在打包层硬排除。
        // The Flutter plugin re-adds ABIs; ndk filters alone cannot stop packaging, so exclude at packaging level.
        val allAbis = listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64")
        packaging.jniLibs.excludes += allAbis.filter { it != abiFilter }.map { "lib/$it/**" }
    }
    externalNativeBuild.cmake { path = rootDir.resolve("native/CMakeLists.txt"); version = "3.22.1" }
    androidResources.noCompress += listOf("xz", "mnn")
    if (!bundleRuntime) androidResources.ignoreAssetsPatterns += "rootfs.tar.xz"
}
tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    exclude("**/adb/**", "**/hidden-api/**")
}

val syncRuntimeAssets = tasks.register<Copy>("syncRuntimeAssets") {
    group = "build"
    description = "Sync runtime Python overlays and seeds into APK assets."
    from(repositoryRoot.resolve("runtime/overlays")) { include("*.py") }
    from(repositoryRoot.resolve("runtime/seeds")) { include("deploy-azurpilot.yaml", "seed_azurpilot.py") }
    into(layout.buildDirectory.dir("generated/runtimeAssets/overlays"))
}
tasks.named("preBuild") { dependsOn(syncRuntimeAssets) }

val verifyBundledAzurPilotRuntime = tasks.register("verifyBundledAzurPilotRuntime") {
    doLast {
        check(repositoryRoot.resolve("src/core/assets/rootfs/rootfs.tar.xz").isFile) { "Build the runtime image first." }
        check(repositoryRoot.resolve("src/core/assets/rootfs/BUILD_MANIFEST").isFile) { "Runtime BUILD_MANIFEST is missing." }
    }
}
if (bundleRuntime) tasks.matching { it.name.startsWith("assemble") || it.name.startsWith("package") }.configureEach { dependsOn(verifyBundledAzurPilotRuntime) }

dependencies {
    if (flutterUi) implementation(project(":flutter"))
    implementation(project(":adb-runtime"))
    compileOnly(project(":hidden-api"))
    implementation(libs.hidden.api.bypass)
    implementation(libs.shizuku.api)
    implementation(libs.shizuku.provider)
    implementation(libs.libsu)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.appcompat)
    implementation(libs.androidx.biometric)
    implementation(libs.androidx.glance)
    implementation(libs.androidx.glance.appwidget)
    implementation(libs.androidx.glance.material3)
    implementation(libs.okhttp)
    implementation(libs.okhttp.dnsoverhttps)
    implementation(libs.nanohttpd)
    implementation(libs.nanohttpd.websocket)
    implementation(libs.stream.webrtc.android)
    implementation(libs.androidx.camera.camera2)
    implementation(libs.androidx.camera.lifecycle)
    implementation(libs.androidx.camera.view)
    implementation(libs.lottie)
    implementation(libs.zxing.core)
    implementation(libs.koin.android)
    implementation(libs.timber)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.commons.compress)
    implementation(libs.tukaani.xz)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.junit)
    androidTestImplementation(libs.androidx.test.runner)
}
