pluginManagement {
    repositories {
        gradlePluginPortal()
        // Maven Central rate limits the shared runner addresses, so a mirror goes first
        maven { setUrl("https://maven.aliyun.com/repository/public") }
        mavenCentral()
        google()
    }
}

dependencyResolutionManagement {
    repositories {
        maven { setUrl("https://maven.aliyun.com/repository/public") }
        mavenCentral()
        google()
    }
}

rootProject.name = "anotherMusicDesktop"
