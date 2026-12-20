import org.jetbrains.compose.desktop.application.dsl.TargetFormat

plugins {
    kotlin("jvm") version "2.3.10"
    id("org.jetbrains.compose") version "1.13.0"
    id("org.jetbrains.kotlin.plugin.compose") version "2.3.10"
}

group = "dev.anothermusic"
version = "10.3.0-beta.2"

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

tasks.matching { it.name.startsWith("package") || it.name == "createDistributable" }.configureEach {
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

sourceSets {
    main {
        resources.srcDir("../app/src/main/res/font")
    }
}

// the tests read shared/feature-spec.json, which sits next to this project
tasks.withType<Test>().configureEach {
    systemProperty("repoRoot", rootProject.projectDir.parentFile.absolutePath)
}

val addLinuxRuntimeDependencies by tasks.registering {
    group = "distribution"
    description = "Adds the Linux audio runtime dependencies to the generated Debian package."
    dependsOn("packageDeb")
    onlyIf { org.gradle.internal.os.OperatingSystem.current().isLinux }
    doLast {
        fun runCommand(vararg command: String) {
            val result = ProcessBuilder(*command).inheritIO().start().waitFor()
            check(result == 0) { "${command.joinToString(" ")} failed with exit code $result" }
        }
        val debDirectory = layout.buildDirectory.dir("compose/binaries/main/deb").get().asFile
        val deb = debDirectory.listFiles { file -> file.extension == "deb" }?.singleOrNull()
            ?: error("No Debian package was generated")
        val workDirectory = layout.buildDirectory.dir("tmp/linux-deb-dependencies").get().asFile
        delete(workDirectory)
        workDirectory.mkdirs()
        runCommand("dpkg-deb", "--raw-extract", deb.absolutePath, workDirectory.absolutePath)
        val control = workDirectory.resolve("DEBIAN/control")
        val current = control.readText()
        control.writeText(
            if (current.contains("Depends:")) {
                current.replaceFirst("Depends:", "Depends: mpv, curl,")
            } else {
                current.trimEnd() + "\nDepends: mpv, curl\n"
            }
        )
        val applications = workDirectory.resolve("usr/share/applications").apply { mkdirs() }
        applications.resolve("anothermusic.desktop").writeText(
            """
            [Desktop Entry]
            Type=Application
            Name=anotherMusic
            Comment=Sleek music player with synced lyrics and AutoMix
            Exec=/opt/anothermusic/bin/anotherMusic
            Icon=anothermusic
            Terminal=false
            Categories=AudioVideo;Audio;Player;Music;
            Keywords=music;audio;player;youtube;
            StartupWMClass=anotherMusic
            """.trimIndent() + "\n"
        )
        val iconDirectory = workDirectory.resolve("usr/share/icons/hicolor/512x512/apps").apply { mkdirs() }
        file("../assets/app-icon-512.png").copyTo(iconDirectory.resolve("anothermusic.png"), overwrite = true)
        delete(deb)
        runCommand("dpkg-deb", "--build", workDirectory.absolutePath, deb.absolutePath)
        delete(workDirectory)
    }
}

tasks.matching { it.name == "packageDeb" }.configureEach {
    finalizedBy(addLinuxRuntimeDependencies)
}

compose.desktop {
    application {
        mainClass = "dev.anothermusic.desktop.MainKt"
        nativeDistributions {
            targetFormats(TargetFormat.Deb, TargetFormat.Dmg, TargetFormat.Msi)
            packageName = "anotherMusic"
            packageVersion = "10.3.0"
            description = "anotherMusic desktop"
            modules("java.instrument", "java.management", "jdk.unsupported")
            linux {
                iconFile.set(file("../assets/app-icon-512.png"))
                packageName = "anothermusic"
                appRelease = "1"
                appCategory = "AudioVideo"
                debMaintainer = "jinkun1998 <tuongtuan2509@gmail.com>"
                menuGroup = "anotherMusic"
            }
            windows {
                iconFile.set(file("../assets/app-icon.ico"))
                console = false
                menu = true
                menuGroup = "anotherMusic"
            }
        }
    }
}
