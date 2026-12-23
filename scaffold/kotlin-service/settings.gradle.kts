rootProject.name = "__NAME__"

pluginManagement {
    repositories {
        // Projeto payin/libs/kotlin-commons, com leitura sem credencial. O Gradle não aceita o caminho codificado.
        maven("https://gitlab.localtest.me/api/v4/projects/__COMMONS_ID__/packages/maven") {
            content { includeGroupByRegex("payin\\..*") }
        }
        gradlePluginPortal()
        mavenCentral()
    }
}

dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories {
        maven("https://gitlab.localtest.me/api/v4/projects/__COMMONS_ID__/packages/maven") {
            content { includeGroupByRegex("payin\\..*") }
        }
        mavenCentral()
    }
}
