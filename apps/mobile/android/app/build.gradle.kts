import java.util.Properties
import javax.xml.parsers.DocumentBuilderFactory
import org.gradle.maven.MavenModule
import org.gradle.maven.MavenPomArtifact
import org.w3c.dom.Element

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The release upload key; git-ignored. storeFile is an absolute path.
val keyPropertiesFile = rootProject.file("key.properties")

android {
    namespace = "org.rsapps.rewizyta"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.rsapps.rewizyta"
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
        if (keyPropertiesFile.exists()) {
            val keyProperties = Properties()
            keyPropertiesFile.reader(Charsets.UTF_8).use { keyProperties.load(it) }
            fun required(key: String) =
                keyProperties.getProperty(key)?.takeIf { it.isNotBlank() }
                    ?: throw GradleException("key.properties: missing $key")

            create("release") {
                storeFile = file(required("storeFile"))
                storePassword = required("storePassword")
                keyAlias = required("keyAlias")
                keyPassword = required("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without key.properties the debug key signs, so `flutter run --release` works.
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Raise it when raising posthog_flutter, to the version tried with that release.
    implementation("com.posthog:posthog-android") { version { strictly("4.7.1") } }
    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}

// Writes apps/mobile/licenses/android.txt, the licences of the Maven libraries the release ships,
// for `flutter: licenses:` in pubspec.yaml. The texts come from apps/mobile/licenses/android/.
tasks.register("androidLicenses") {
    val licences = rootProject.file("../licenses")
    doLast {
        val graph =
            configurations.getByName("releaseRuntimeClasspath").incoming.resolutionResult
        // allComponents silently lacks what did not resolve.
        val unresolved = graph.allDependencies.filterIsInstance<UnresolvedDependencyResult>()
        if (unresolved.isNotEmpty()) {
            throw GradleException("Unresolved: " + unresolved.joinToString { it.requested.displayName })
        }
        // Plugin projects are Dart packages; io.flutter is covered by the engine's licences.
        val modules =
            graph.allComponents
                .map { it.id }
                .filterIsInstance<ModuleComponentIdentifier>()
                .filter { it.group != "io.flutter" }

        fun Element.children(tag: String): List<Element> =
            (0 until childNodes.length)
                .map { childNodes.item(it) }
                .filterIsInstance<Element>()
                .filter { it.tagName == tag }

        fun Element.child(tag: String): String =
            children(tag).firstOrNull()?.textContent?.trim().orEmpty()

        fun pom(group: String, artifact: String, version: String): Element {
            val file =
                dependencies
                    .createArtifactResolutionQuery()
                    .forModule(group, artifact, version)
                    .withArtifacts(MavenModule::class.java, MavenPomArtifact::class.java)
                    .execute()
                    .resolvedComponents
                    .flatMap { it.getArtifacts(MavenPomArtifact::class.java) }
                    .filterIsInstance<ResolvedArtifactResult>()
                    .singleOrNull()
                    ?.file
                    ?: throw GradleException("No POM for $group:$artifact:$version")
            return DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).documentElement
        }

        // The (name, url) pairs of a POM, or of its closest parent that has any.
        fun licencesOf(project: Element): List<Pair<String, String>> {
            val own =
                project
                    .children("licenses")
                    .flatMap { it.children("license") }
                    .map { it.child("name") to it.child("url") }
            if (own.isNotEmpty()) return own
            val parent = project.children("parent").firstOrNull() ?: return own
            return licencesOf(
                pom(parent.child("groupId"), parent.child("artifactId"), parent.child("version")),
            )
        }

        val apacheUrl = Regex("""https?://(www\.)?apache\.org/licenses/LICENSE-2\.0(\.txt|\.html)?""")
        val apacheNames =
            setOf(
                "Apache-2.0",
                "Apache 2.0",
                "Apache License, Version 2.0",
                "The Apache License, Version 2.0",
                "The Apache Software License, Version 2.0",
            )
        val separator = "-".repeat(80)
        val failures = mutableListOf<String>()
        val entries =
            modules.mapNotNull { id ->
                val name = "${id.group}:${id.module}"
                var file =
                    listOf("${id.group}.${id.module}.txt", "${id.group}.txt")
                        .map { licences.resolve("android/$it") }
                        .firstOrNull { it.isFile }
                if (file == null) {
                    val declared = licencesOf(pom(id.group, id.module, id.version))
                    val apache =
                        declared.isNotEmpty() &&
                            declared.all { (title, url) ->
                                title in apacheNames || apacheUrl.matches(url)
                            }
                    if (!apache) {
                        val given =
                            declared.joinToString { (title, url) -> "$title $url".trim() }
                                .ifEmpty { "none" }
                        failures +=
                            "$name: the POM gives: $given. Add licenses/android/${id.group}.${id.module}.txt"
                        return@mapNotNull null
                    }
                    file = licences.resolve("android/Apache-2.0.txt")
                }
                // Outer blank lines only: the first line of the Apache text is indented.
                val text =
                    file.readText()
                        .replace("\r\n", "\n")
                        .split("\n")
                        .dropWhile { it.isBlank() }
                        .dropLastWhile { it.isBlank() }
                        .joinToString("\n")
                if (text.isEmpty() || separator in text.split("\n")) {
                    failures += "${file.name}: empty, or holds the line that separates two entries"
                }
                name to text
            }
        if (failures.isNotEmpty()) {
            throw GradleException(failures.distinct().sorted().joinToString("\n"))
        }

        licences.resolve("android.txt").writeText(
            entries
                .groupBy({ it.second }, { it.first })
                .map { (text, names) -> names.sorted().joinToString("\n") + "\n\n" + text }
                .sorted()
                .joinToString("\n$separator\n", postfix = "\n"),
        )
    }
}
