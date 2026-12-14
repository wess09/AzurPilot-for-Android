plugins { kotlin("jvm") version "2.3.21" }
repositories { mavenCentral() }
kotlin { jvmToolchain(25); compilerOptions.jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }
java { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
kotlin.sourceSets.getByName("main").kotlin.apply {
    setSrcDirs(listOf("../../../src/core/communication", "../../../src/core/runtime", "../../../src/core/manage", "../../../src/core/config", "../../../src/core/log", "stubs"))
    include("Protocol.kt", "WebSocketClient.kt", "PairingClient.kt", "RuntimeProcess.kt", "RuntimeInstaller.kt", "DeployFiles.kt", "RuntimeUpdateCheck.kt", "HotUpdateProgress.kt", "ReleaseClient.kt", "ReleaseVersion.kt", "MirrorChyanClient.kt", "ReleaseUrls.kt", "ArtifactDownloader.kt", "AzurPilotConfigImport.kt", "LogCleaner.kt", "LogTailReader.kt", "android/os/Process.kt")
}
kotlin.sourceSets.getByName("test").kotlin.setSrcDirs(listOf("../../../test/core"))
// These tests use the Android host configuration and run in :app:testDebugUnitTest.
kotlin.sourceSets.getByName("test").kotlin.exclude("**/ContainerDnsTest.kt", "**/SourceRestartTest.kt")
providers.gradleProperty("contractTest").orNull?.let { name ->
    require(name.matches(Regex("[A-Za-z0-9_]+")))
    kotlin.sourceSets.getByName("test").kotlin.include("**/$name.kt")
}
dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
    implementation("com.squareup.okhttp3:okhttp:5.2.1")
    implementation("org.apache.commons:commons-compress:1.27.1")
    implementation("org.tukaani:xz:1.10")
    testImplementation(kotlin("test-junit"))
    testImplementation("com.squareup.okhttp3:mockwebserver3:5.2.1")
    testImplementation("com.squareup.okhttp3:okhttp-tls:5.2.1")
}
tasks.test {
    systemProperty("test.runtime.classpath", sourceSets.test.get().runtimeClasspath.asPath)
    testLogging { events("passed", "failed") }
}
