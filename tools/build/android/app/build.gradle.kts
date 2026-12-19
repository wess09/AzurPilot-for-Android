import com.android.build.api.dsl.ApplicationExtension

plugins {
    id("azurpilot.android.application")
    id("azurpilot.android.compose")
    alias(libs.plugins.kotlin.serialization)
}

val repositoryRoot = rootDir.resolve("../../..").canonicalFile
val flutterUi = providers.gradleProperty("azurpilot.flutterUi").orNull != "false"
// 按需限定架构：-Pazurpilot.abi=x86_64 出单架构包，供模拟器等只想要一种 ABI 的场景。
// Optional ABI filter: -Pazurpilot.abi=x86_64 yields a single-arch APK for emulators.
val easyTierOnly = providers.gradleProperty("azurpilot.easyTierOnly").orNull == "true"
val easyTierIpv4Only = providers.gradleProperty("azurpilot.easyTierIpv4Only").orNull == "true"
val abiFilter = providers.gradleProperty("azurpilot.abi").orNull
extensions.configure<ApplicationExtension> {
    namespace = "com.azurpilot.ghio"
    buildFeatures { buildConfig = true; aidl = true }
    defaultConfig.buildConfigField("boolean", "EASYTIER_ONLY", "false")
    defaultConfig.buildConfigField("boolean", "EASYTIER_IPV4_ONLY", "false")
    if (easyTierOnly) {
        buildTypes.getByName("debug") {
            applicationIdSuffix = ".easytier"
            manifestPlaceholders["appLabel"] = if (easyTierIpv4Only) "AP · EasyTier IPv4" else "AP · EasyTier"
            buildConfigField("boolean", "EASYTIER_ONLY", "true")
            buildConfigField("boolean", "EASYTIER_IPV4_ONLY", easyTierIpv4Only.toString())
        }
    }
    sourceSets.getByName("main").apply {        kotlin.directories.clear()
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
        jniLibs.directories.add(repositoryRoot.resolve("src/core/runtime/easytier").path)
    }
    sourceSets.getByName("test").kotlin.directories.apply {
        clear()
        add(repositoryRoot.resolve("test/coredevice/unit").path)
        add(repositoryRoot.resolve("test/core/update").path)
    }
    sourceSets.getByName("androidTest").apply {
        kotlin.directories.apply { clear(); add(repositoryRoot.resolve("test/android/device").path) }
        manifest.srcFile(repositoryRoot.resolve("test/android/AndroidManifest.xml"))
    }
    // EasyTier ships as a PIE executable. Preserve the upstream release bytes.
    packaging.jniLibs.keepDebugSymbols += "**/libeasytier*.so"
    if (abiFilter == null) {
        sourceSets.getByName("main").jniLibs.directories.add(
            layout.buildDirectory.dir("generated/easytierCompat").get().asFile.path
        )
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
    // 纯净 APK：OCR 权重（~128MB MNN）不随包内置，只保留 manifest/样张/许可；
    // 权重随 Runtime 归档分发，宿主安装 Runtime 时复制进自己的模型库。
    // Pure APK: OCR weights (~128MB MNN) never ship in the APK; only the manifest,
    // sample, and license stay. Weights ride the runtime archive and are copied into
    // the host's own model store when the runtime is installed.
    androidResources.ignoreAssetsPatterns += listOf("rootfs.tar.xz", "*.mnn")
}
tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    exclude("**/adb/**", "**/hidden-api/**")
}

// Some x86 emulators install only the ARM64 directory from universal APKs.
// Their native bridge runs JNI but cannot execute the standalone ARM64 binary.
if (abiFilter == null) {
    val syncEasyTierCompat = tasks.register<Sync>("syncEasyTierCompat") {
        from(repositoryRoot.resolve("src/core/runtime/easytier/x86_64/libeasytier.so"))
        rename { "libeasytier_x86_64.so" }
        into(layout.buildDirectory.dir("generated/easytierCompat/arm64-v8a"))
    }
    tasks.named("preBuild") { dependsOn(syncEasyTierCompat) }
}

val syncRuntimeAssets = tasks.register<Copy>("syncRuntimeAssets") {
    group = "build"
    description = "Sync runtime Python overlays and seeds into APK assets."
    from(repositoryRoot.resolve("runtime/overlays")) { include("*.py") }
    from(repositoryRoot.resolve("runtime/seeds")) { include("deploy-azurpilot.yaml", "seed_azurpilot.py") }
    into(layout.buildDirectory.dir("generated/runtimeAssets/overlays"))
}
tasks.named("preBuild") { dependsOn(syncRuntimeAssets) }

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
