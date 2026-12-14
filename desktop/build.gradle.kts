import org.jetbrains.compose.desktop.application.dsl.TargetFormat

plugins {
    kotlin("jvm") version "2.3.10"
    id("org.jetbrains.compose") version "1.13.0"
    id("org.jetbrains.kotlin.plugin.compose") version "2.3.10"
}

group = "dev.anothermusic"
version = "0.1.0"

kotlin {
    // a machine with another jdk can build with -PjvmToolchain=21
    jvmToolchain(providers.gradleProperty("jvmToolchain").orNull?.toInt() ?: 17)
}

// The shared core travels with the app, so a shipped build carries it.
val coreBinaryName = if (System.getProperty("os.name").contains("Windows")) {
    "anotherMusicCoreService.exe"
} else {
    "anotherMusicCoreService"
}
val coreBinary = rootProject.file("../core-service/.build/release/$coreBinaryName")
val windowsSwiftRuntime = if (System.getProperty("os.name").contains("Windows")) {
    val root = System.getenv("LOCALAPPDATA")?.let { File(it, "Programs/Swift/Runtimes") }
    root?.listFiles()
        ?.filter { File(it, "usr/bin/swiftCore.dll").exists() }
        ?.maxByOrNull { it.lastModified() }
        ?.resolve("usr/bin")
} else {
    null
}

tasks.matching { it.name.startsWith("package") }.configureEach {
    doLast {
        if (!coreBinary.exists()) return@doLast
        val binaries = layout.buildDirectory.dir("compose/binaries/main/app").get().asFile
        val appFolder = binaries.walkTopDown().firstOrNull {
            it.isDirectory && it.name == "app" && it.listFiles()?.any { file -> file.name.endsWith(".jar") } == true
        } ?: return@doLast
        val target = File(appFolder, coreBinaryName)
        coreBinary.copyTo(target, overwrite = true)
        target.setExecutable(true)
        windowsSwiftRuntime?.listFiles { file -> file.extension.equals("dll", ignoreCase = true) }
            ?.forEach { runtime -> runtime.copyTo(File(appFolder, runtime.name), overwrite = true) }
        if (System.getProperty("os.name").contains("Windows")) {
            val mpv = System.getenv("PATH").orEmpty()
                .split(File.pathSeparator)
                .asSequence()
                .map { File(it, "mpv.exe") }
                .firstOrNull { it.exists() }
            mpv?.copyTo(File(appFolder, "mpv.exe"), overwrite = true)
            mpv?.parentFile?.resolve("vulkan-1.dll")?.takeIf { it.exists() }
                ?.copyTo(File(appFolder, "vulkan-1.dll"), overwrite = true)
        }
    }
}

configurations.all {
    // The icon set is published on its own version line and drags an older ui with it.
    resolutionStrategy {
        eachDependency {
            // The icon set has its own version line and stops at 1.7.x, so it stays.
            if (requested.group.startsWith("androidx.compose") &&
                requested.group != "androidx.compose.material" &&
                requested.version != null) {
                useVersion("1.13.0")
            }
        }
    }
}

dependencies {
    implementation("org.jetbrains.compose.ui:ui:1.13.0")
    implementation("org.jetbrains.compose.foundation:foundation:1.13.0")
    implementation("org.jetbrains.compose.material3:material3:1.13.0")
    implementation("androidx.compose.material:material-icons-extended-desktop:1.7.8")
    implementation("net.java.dev.jna:jna:5.14.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-swing:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")

    testImplementation(kotlin("test"))
}

// the tests read shared/feature-spec.json, which sits next to this project
tasks.withType<Test>().configureEach {
    systemProperty("repoRoot", rootProject.projectDir.parentFile.absolutePath)
}

compose.desktop {
    application {
        mainClass = "dev.anothermusic.desktop.MainKt"
        nativeDistributions {
            targetFormats(TargetFormat.Deb, TargetFormat.Dmg, TargetFormat.Msi)
            packageName = "anotherMusic"
            packageVersion = "1.0.0"
            description = "another.Music desktop"
            modules("java.instrument", "java.management", "jdk.unsupported")
        }
    }
}
