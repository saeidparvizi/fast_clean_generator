import org.jetbrains.intellij.platform.gradle.TestFrameworkType
import org.jetbrains.intellij.platform.gradle.IntelliJPlatformType

plugins {
    id("java")
    id("org.jetbrains.kotlin.jvm") version "1.9.21"
    id("org.jetbrains.intellij.platform") version "2.1.0"
}

group = "com.fastclean"
version = "2.0.1"

repositories {
    mavenCentral()
    intellijPlatform {
        defaultRepositories()
    }
}

dependencies {
    intellijPlatform {
        // Target 2024.2.1 as a stable base for building
        intellijIdeaCommunity("2024.2.1") 
        
        bundledPlugin("com.intellij.java")
        
        // Plugin IDs for Dart and Flutter
        plugin("Dart", "242.21829.3")
        plugin("io.flutter", "82.0.2")
        
        instrumentationTools()
        
        // Add test framework
        testFramework(TestFrameworkType.Platform)

        // Added for verifyPlugin task
        pluginVerifier()
    }
    
    testImplementation("org.junit.jupiter:junit-jupiter:5.10.0")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
    
    // Explicitly add JUnit 4 for IntelliJ Test Framework compatibility
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.opentest4j:opentest4j:1.3.0")
}

intellijPlatform {
    pluginConfiguration {
        id.set("com.fastclean.generator")
        name.set("Fast Clean Generator")
        version.set("2.0.1")
        
        vendor {
            name.set("Saeid Parvizi")
            email.set("saeidparvizi@gmail.com")
            url.set("https://github.com/saeidparvizi")
        }
        
        description.set("""
            Multi-stack AI-native code generator for Flutter Clean Architecture supporting <b>GetX</b>, <b>BLoC / Cubit</b> (with Dart 3 sealed states &amp; <code>get_it</code>), and zero-codegen <b>Riverpod</b> (<code>AsyncNotifier</code> + <code>go_router</code>).
            <br><br>
            <b>Important Requirement:</b><br>
            To use this plugin, you must have the CLI package installed on your system. Run the following command in your terminal:<br>
            <code>dart pub global activate fast_clean_generator</code>
            <br><br>
            <b>Key Features:</b>
            <ul>
                <li>Multi-stack initialization (<code>fcg init</code>) for GetX, BLoC, Cubit, and Riverpod with <code>fcg.yaml</code> config</li>
                <li>Auto-detected State Management dropdown in Generate Feature dialog</li>
                <li>Recursive Class Generation for deep JSON schemas</li>
                <li>Unified Network Layer (Dio/GetConnect supported)</li>
                <li>Safe shell-free CLI execution with UTF-8 <code>--json-file</code> temp schemas</li>
                <li>Dry-Run Preview tree and one-click Copy CLI Command for AI prompts</li>
                <li>Structured <code>--json-output</code> notifications and auto-open of newly created files</li>
                <li>Stack-aware <code>fcg ai-init</code> setup for Agent Skills, Cursor rules, <code>AGENTS.md</code>, and Copilot instructions</li>
                <li>Granular control over component generation (Entity, Model, Repository, etc.)</li>
            </ul>
        """.trimIndent())

        changeNotes.set("""
            <h3>2.0.1</h3>
            <ul>
                <li><b>Riverpod 3 Compatibility:</b> Replaced removed <code>state.valueOrNull</code> mutations with <code>ref.invalidateSelf()</code> and renamed <code>apiProviderProvider</code> to <code>apiClientProvider</code>.</li>
                <li><b>BLoC / Cubit Polish:</b> Switched generated events and states to canonical <code>part</code> / <code>part of</code> directives inside <code>*_bloc.dart</code> / <code>*_cubit.dart</code> and guarded list reloads with <code>context.push&lt;bool&gt;</code> (<code>changed == true &amp;&amp; context.mounted</code>).</li>
                <li><b>GoRouter Web-Refresh Safety:</b> Added a clean missing-data fallback view with a Back button in <code>Edit*Screen</code> when <code>initialItem == null</code>.</li>
            </ul>
            <h3>2.0.0</h3>
            <ul>
                <li><b>Multi-Stack Engine:</b> Full support for <b>GetX</b> (default), <b>BLoC / Cubit</b> (Dart 3 sealed events/states + <code>get_it</code> + <code>go_router</code>), and zero-codegen <b>Riverpod</b> (<code>AsyncNotifier</code> + pure Provider DI + <code>go_router</code>).</li>
                <li>Added automatic project stack detection from <code>fcg.yaml</code> and <code>pubspec.yaml</code>, pre-selecting the new <b>State Management</b> dropdown in the Generate Feature dialog.</li>
                <li>Added <b>Initialize Clean Architecture (fcg init)</b> IDE action with compatible HTTP client gating (disables GetConnect for non-GetX stacks).</li>
                <li>Passed <code>--state</code> and <code>--bloc-style</code> safely via <code>GeneralCommandLine</code> with v2.0.0 CLI version gating and updated Copy CLI Command output.</li>
                <li>Stack-aware <code>fcg ai-init</code> and MCP server synchronization.</li>
            </ul>
            <h3>1.5.0</h3>
            <ul>
                <li>Synchronized plugin version with <b>fast_clean_generator v1.5.0</b> (MCP server + AI-Native CLI). Retains full compatibility with CLI &gt;= 1.4.0 AI-native features and graceful fallback for older CLIs.</li>
                <li>Replaced raw shell string invocation (<code>zsh -cl</code> / <code>cmd.exe /c</code>) and <code>||</code> fallback with safe <code>GeneralCommandLine</code> explicit parameter lists.</li>
                <li>Passed inline JSON schemas via temporary UTF-8 files (<code>--json-file</code> on CLI &gt;= 1.4.0, <code>--json</code> on older CLIs) with guaranteed <code>finally</code> cleanup, eliminating Windows quoting, newline, and length bugs.</li>
                <li>Resolved CLI executables first (<code>fast_clean_generator</code>, <code>fast_clean_gen</code>, <code>fcg</code>, then <code>dart pub global run</code>) and fell back only on spawn errors — never masking non-zero exit codes.</li>
                <li>Added <code>--version</code> detection with a one-click copyable <code>dart pub global activate fast_clean_generator</code> upgrade dialog for older CLI installs.</li>
                <li>Added <code>--json-output</code> parsing for rich created/updated/skipped IDE notifications and automatic editor opening of newly created files.</li>
                <li>Added <b>Preview (Dry Run)</b> tree dialog and <b>Copy CLI Command</b> button in the Generate Feature dialog.</li>
                <li>Added <b>Setup AI Agent Skill &amp; Rules (fcg ai-init)</b> action to install <code>SKILL.md</code>, Cursor rules, <code>AGENTS.md</code>, and Copilot instructions in one click.</li>
            </ul>
        """.trimIndent())

        ideaVersion {
            sinceBuild.set("242") // Matched with IntelliJ 2024.2 base
            untilBuild.set("263.*")
        }
    }

    pluginVerification {
        ides {
            ide(IntelliJPlatformType.IntellijIdeaCommunity, "2024.2.1")
            ide(IntelliJPlatformType.IntellijIdeaCommunity, "2024.3")
        }
    }

    signing {
        certificateChain.set(providers.environmentVariable("CERTIFICATE_CHAIN"))
        privateKey.set(providers.environmentVariable("PRIVATE_KEY"))
        password.set(providers.environmentVariable("PRIVATE_KEY_PASSWORD"))
    }

    publishing {
        token.set(providers.environmentVariable("JETBRAINS_MARKETPLACE_TOKEN"))
    }
}

java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}

tasks {
    buildSearchableOptions {
        enabled = false
    }
}
