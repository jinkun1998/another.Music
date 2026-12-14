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
        // the androidx artifacts live on google's maven, which does not rate limit the
        // shared runner addresses
        google()
        maven { setUrl("https://maven.aliyun.com/repository/public") }
        mavenCentral()
    }
}

rootProject.name = "anotherMusicDesktop"
