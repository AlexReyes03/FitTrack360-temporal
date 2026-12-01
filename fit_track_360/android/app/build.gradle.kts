import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Solo si ya pegaste google-services.json (checklist Firebase Auth).
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Firma de release (AUD-13). Se lee de android/key.properties, que no se versiona.
// Plantilla: android/key.properties.example. Guía: docs/android-release.md.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

// Sin key.properties la build release NO se firma en silencio con la clave de debug:
// falla. Para probar release en local o en CI sin keystore hay que pedirlo explícitamente
// con -Pft360.allowDebugSigning=true (en flutter: --android-project-arg=ft360.allowDebugSigning=true)
// o con la variable de entorno FT360_ALLOW_DEBUG_SIGNING=true. Ese artefacto no sirve para Play.
val allowDebugSigning =
    (findProperty("ft360.allowDebugSigning") as String?)?.toBoolean() == true ||
        System.getenv("FT360_ALLOW_DEBUG_SIGNING")?.toBoolean() == true

android {
    namespace = "com.example.fit_track_360"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (P3) usa java.time en Android antiguos.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.fit_track_360"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                when {
                    hasReleaseKeystore -> signingConfigs.getByName("release")
                    allowDebugSigning -> signingConfigs.getByName("debug")
                    else -> null
                }
        }
    }
}

// Corta cualquier tarea release (assembleRelease, bundleRelease, flutter build ... --release)
// antes de compilar si no hay key.properties ni permiso explícito. Debug y profile no se tocan.
val checkReleaseSigning by tasks.registering {
    val missing = !hasReleaseKeystore && !allowDebugSigning
    val propsPath = keystorePropertiesFile.path
    doLast {
        if (missing) {
            throw GradleException(
                """
                |Falta $propsPath: la build release necesita la clave de subida (upload key).
                |  1. Crea el keystore y key.properties siguiendo docs/android-release.md
                |     (plantilla: android/key.properties.example).
                |  2. Solo para pruebas locales/CI, firma con la clave de debug de forma explícita:
                |     flutter build appbundle --release --android-project-arg=ft360.allowDebugSigning=true
                |     o FT360_ALLOW_DEBUG_SIGNING=true. Ese artefacto NO sirve para Play Store.
                """.trimMargin(),
            )
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(checkReleaseSigning)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
