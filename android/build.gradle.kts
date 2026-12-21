allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: org.gradle.api.file.Directory =
    rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

fun configureNativeTools(extension: com.android.build.api.dsl.CommonExtension) {
    extension.ndkVersion = "30.0.16248370"
    extension.buildToolsVersion = "37.0.0"
}

subprojects {
    val newSubprojectBuildDir: org.gradle.api.file.Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    // JNI and audio_decoder otherwise select Flutter's older NDK.
    plugins.withId("com.android.application") {
        extensions.getByType<com.android.build.api.variant.ApplicationAndroidComponentsExtension>()
            .finalizeDsl { configureNativeTools(it) }
    }
    plugins.withId("com.android.library") {
        extensions.getByType<com.android.build.api.variant.LibraryAndroidComponentsExtension>()
            .finalizeDsl { configureNativeTools(it) }
    }
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
