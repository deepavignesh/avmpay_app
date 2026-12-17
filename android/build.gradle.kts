import com.android.build.api.dsl.ApplicationExtension
import com.android.build.api.variant.LibraryAndroidComponentsExtension

plugins {
    id("com.android.application") apply false
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    if (name == "coinbase_wallet_sdk") {
        // AppKit's transitive plugin pins SDK 31, below its AndroidX dependencies.
        pluginManager.withPlugin("com.android.library") {
            extensions.configure<LibraryAndroidComponentsExtension> {
                finalizeDsl { library ->
                    val app = rootProject.project(":app").extensions.getByType<ApplicationExtension>()
                    library.compileSdk = app.compileSdk
                    // The published package references rules files it does not ship.
                    library.defaultConfig.consumerProguardFiles.removeAll { !it.isFile }
                    library.buildTypes.configureEach {
                        proguardFiles.removeAll { !it.isFile }
                    }
                }
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
