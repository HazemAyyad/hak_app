import com.android.build.api.variant.LibraryAndroidComponentsExtension

allprojects {
    repositories {
        google()
        mavenCentral()
    }

    // The app uses Agora for voice calls. Keep the Flutter Iris bridge and
    // use the Android voice SDK at the native version requested by the plugin.
    configurations.configureEach {
        exclude(group = "io.agora.rtc", module = "full-screen-sharing")
        resolutionStrategy.eachDependency {
            if (requested.group == "io.agora.rtc" && requested.name == "full-sdk") {
                useTarget("io.agora.rtc:voice-sdk:${requested.version}")
                because("Haq uses only Agora voice calls on Android")
            }
        }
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
}
subprojects {
    project.evaluationDependsOn(":app")
    // Use the same complete NDK as the application for native plugin builds.
    plugins.withId("com.android.library") {
        extensions.configure<LibraryAndroidComponentsExtension> {
            finalizeDsl { android -> android.ndkVersion = "27.0.12077973" }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
