import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

val versionProps = Properties().apply {
    rootProject.file("version.properties").inputStream().use { load(it) }
}

// Build inputs that must not live in the repository: the store identity and the release signing
// credentials. A -P property wins over an environment variable, and nothing is ever read from a
// committed gradle.properties — this repository is public, so a keystore password has no file here
// it could live in. `make` fills these from the gitignored root .env; CI fills them from secrets.
// Every name carries the HEARTH_ prefix: a generic one would also match another project's signing
// settings in the machine-wide ~/.gradle/gradle.properties, and sign this app with that key.
fun buildProp(name: String): String? =
    (project.findProperty(name) as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv(name)?.takeIf { it.isNotBlank() }

val releaseKeystoreFile: File? = buildProp("HEARTH_RELEASE_KEYSTORE_PATH")?.let { path ->
    listOf(file(path), rootProject.file(path)).firstOrNull { it.exists() }
}

// The strings and the knowledge base are copied in by `make mobile-i18n mobile-kb` and are not
// tracked in git (see .gitignore). Warn rather than fail: a clean checkout must still run tests.
if (!file("src/main/assets/kb.json").exists() || !file("src/main/assets/i18n/en.json").exists() || !file("src/main/assets/body-figures.json").exists()) {
    logger.warn("mobile/android: assets missing - run `make mobile-assets` before building an APK")
}

android {
    namespace = "com.hearth"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        // The published identity comes from outside the repository, and the committed default is a
        // placeholder: `.example` is the reserved TLD, so it can never collide with a real listing,
        // and the repository stays free of a domain anyone actually owns (root CLAUDE.md,
        // "open-source ready").
        //
        // Whoever publishes sets HEARTH_APPLICATION_ID in their own .env (or as a -P flag, or a CI
        // secret) to the reverse-DNS of a domain they own. It must be right *before the first
        // upload*: Play fixes the package name permanently at that point, and it can then only be
        // replaced by a new listing with no installs, reviews or upgrade path.
        //
        // The Kotlin namespace above stays `com.hearth`: it is the R/BuildConfig package and has
        // nothing to do with store identity.
        applicationId = buildProp("HEARTH_APPLICATION_ID") ?: "example.hearth.app"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        versionCode = versionProps.getProperty("VERSION_CODE").trim().toInt()
        versionName = versionProps.getProperty("VERSION_NAME").trim()

        // Cloud backup buttons (Cloud.kt, docs/runbook/cloud-backups.md). Both off unless set, so a
        // clean checkout builds without accounts. Google needs no id in the app — only an Android
        // OAuth client for this package and signing certificate, registered by the publisher — so
        // its switch is just "that registration exists". Dropbox's app key is public by design.
        val dropboxKey = buildProp("HEARTH_DROPBOX_APP_KEY") ?: ""
        // The source code link in Settings (AGPL-3.0); the repository address is not committed, so it
        // arrives from outside like the store identity. Empty means no link.
        buildConfigField("String", "SOURCE_URL", "\"${buildProp("HEARTH_SOURCE_URL") ?: ""}\"")
        buildConfigField("boolean", "GOOGLE_DRIVE", (buildProp("HEARTH_GOOGLE_DRIVE") == "1").toString())
        buildConfigField("String", "DROPBOX_APP_KEY", "\"$dropboxKey\"")
        manifestPlaceholders["dropboxScheme"] = "db-${dropboxKey.ifEmpty { "unset" }}"
    }

    buildFeatures {
        buildConfig = true
        compose = true
    }

    signingConfigs {
        if (releaseKeystoreFile != null) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = buildProp("HEARTH_RELEASE_KEYSTORE_PASSWORD")
                keyAlias = buildProp("HEARTH_RELEASE_KEY_ALIAS")
                keyPassword = buildProp("HEARTH_RELEASE_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
        }
        release {
            // R8 shrinks and obfuscates the release (Play rates an app's code optimization and
            // limits ones below 25%). The app reads no class by name; org.json is the platform's,
            // and Compose and Play services ship their own rules. The mapping goes up with each
            // upload, so Play's crash reports stay readable.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            if (releaseKeystoreFile != null) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }

    sourceSets {
        getByName("main") { java.srcDirs("src/main/kotlin") }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
            // The unit tests read the golden backups and the web's schema from the repository.
            resources.srcDirs("../../fixtures")
        }
    }

    packaging {
        resources.excludes += setOf("META-INF/*.version")
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity)
    implementation(libs.play.services.auth)

    val composeBom = platform(libs.androidx.compose.bom)
    implementation(composeBom)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.core)
    implementation(libs.androidx.compose.ui.tooling.preview)
    debugImplementation(libs.androidx.compose.ui.tooling)

    testImplementation(libs.junit)
    // The real org.json for JVM tests; android.jar only carries stubs that throw.
    testImplementation(libs.json)
    // A real SQLite for the repository and restore tests, behind the same Sql interface as Db.
    testImplementation(libs.sqlite.jdbc)
}
