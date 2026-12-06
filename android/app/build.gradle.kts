plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

val repository = rootProject.projectDir.parentFile
val moshuResDir = layout.buildDirectory.dir("generated/moshuResources")
val sharedLicenses = layout.buildDirectory.dir("generated/moshuLicenses")

android {
    namespace = "com.codeword.moshu.android"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.codeword.moshu.android"
        minSdk = 26
        targetSdk = 35
        versionCode = 2
        versionName = "1.0.1"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    sourceSets["main"].assets.srcDir(repository.resolve("Core/Sources/MoshuCore/Resources"))
    sourceSets["main"].assets.srcDir(sharedLicenses)
    sourceSets["main"].res.srcDir(moshuResDir)
}

kotlin { jvmToolchain(17) }

tasks.withType<Test>().configureEach {
    testLogging.events("passed", "failed", "skipped")
    testLogging.showStandardStreams = true
}

val syncSharedResources by tasks.registering(Sync::class) {
    into(moshuResDir)
    from(repository.resolve("App/Fonts/NotoSerifSC-Variable.ttf")) {
        into("font")
        rename { "noto_serif_sc.ttf" }
    }
    from(repository.resolve("App/Fonts/LibreBaskerville-Variable.ttf")) {
        into("font")
        rename { "libre_baskerville.ttf" }
    }
    from(repository.resolve("App/Fonts/MaterialIcons-Regular.otf")) {
        into("font")
        rename { "material_icons.otf" }
    }
    from(repository.resolve("App/Assets.xcassets/AppIcon.appiconset/AppIcon.png")) {
        into("drawable-nodpi")
        rename { "moshu_icon.png" }
    }
    from(repository.resolve("App/Assets.xcassets/PaperGrain.imageset/paper-grain.png")) {
        into("drawable-nodpi")
        rename { "paper_grain.png" }
    }
}

val syncSharedLicenses by tasks.registering(Sync::class) {
    into(sharedLicenses)
    from(repository.resolve("App/Fonts")) { include("*.txt") }
}
tasks.named("preBuild") { dependsOn(syncSharedResources, syncSharedLicenses) }

dependencies {
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.compose.foundation:foundation:1.9.3")
    implementation("androidx.lifecycle:lifecycle-viewmodel-ktx:2.9.4")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.7.3")
    testImplementation("junit:junit:4.13.2")
}
