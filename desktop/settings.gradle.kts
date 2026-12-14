pluginManagement {
    repositories {
        // the plugin portal proxies to Maven Central, which rate limits the shared runner
        // addresses, so the mirror is asked first
        maven { setUrl("https://maven.aliyun.com/repository/public") }
        gradlePluginPortal()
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
