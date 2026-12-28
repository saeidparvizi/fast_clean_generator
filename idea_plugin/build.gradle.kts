import org.jetbrains.intellij.platform.gradle.TestFrameworkType
import org.jetbrains.intellij.platform.gradle.IntelliJPlatformType

plugins {
    id("java")
    id("org.jetbrains.kotlin.jvm") version "1.9.21"
    id("org.jetbrains.intellij.platform") version "2.1.0"
}

group = "com.fastclean"
version = "2.0.2"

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
        version.set("2.0.2")
        
        vendor {
            name.set("Saeid Parvizi")
            email.set("saeidparvizi@gmail.com")
            url.set("https://github.com/saeidparvizi")
        }
        
        description.set("""
            Flutter Clean Architecture generator for BLoC, Cubit, Riverpod 3, and GetX—with Dry-Run preview, Agent Skills (<code>fcg ai-init</code>), and built-in MCP server (<code>fcg mcp</code>).
            <br><br>
            <b>Multi-Stack Support:</b>
            <ul>
                <li><b>BLoC &amp; Cubit:</b> Canonical <code>part</code> / <code>part of</code> Dart 3 sealed events/states, <code>get_it</code> DI, and <code>go_router</code> with conditional reload.</li>
                <li><b>Riverpod (2.x &amp; 3.x):</b> Zero-codegen <code>AsyncNotifier</code> with <code>ref.invalidateSelf()</code>, pure <code>Provider</code> DI, and <code>go_router</code>.</li>
                <li><b>GetX:</b> Full v1.x-compatible controllers, bindings, <code>GetPage</code> routes, and <code>Dio</code> or <code>GetConnect</code> networking.</li>
            </ul>
            <b>AI-Native Workflow:</b>
            <ul>
                <li><b>Agent Skills (<code>fcg ai-init</code>):</b> One-click setup for <code>SKILL.md</code>, Cursor rules (<code>.mdc</code>), <code>AGENTS.md</code>, and GitHub Copilot instructions tailored to your stack.</li>
                <li><b>Built-in MCP Server (<code>fcg mcp</code>):</b> Zero-dependency JSON-RPC 2.0 stdio server exposing deterministic inspect, init, generate, and AI-setup tools.</li>
            </ul>
            <b>IDE Productivity Features:</b>
            <ul>
                <li><b>Project Initialization (<code>fcg init</code>):</b> Scaffold core Clean Architecture layers, <code>fcg.yaml</code>, and dependencies with compatible HTTP client gating.</li>
                <li><b>Dry-Run Preview:</b> Non-destructive tree preview before writing files, plus one-click Copy CLI Command for terminals and AI prompts.</li>
                <li><b>Web-Safe GoRouter:</b> Missing-data fallback view with Back navigation on <code>Edit*Screen</code> after browser refreshes.</li>
                <li><b>Cross-Platform GUI PATH Discovery:</b> Automatically resolves <code>fast_clean_generator</code> / <code>fcg</code> / <code>dart</code> from login <code>PATH</code> and pub-cache bin directories on macOS, Linux, and Windows.</li>
            </ul>
            <b>Quick Start:</b>
            <br>
            Install or update the CLI: <code>dart pub global activate fast_clean_generator</code>
            <br>
            Links: <a href="https://pub.dev/packages/fast_clean_generator">pub.dev</a> · <a href="https://github.com/saeidparvizi/fast_clean_generator">GitHub</a> · <a href="https://github.com/saeidparvizi/fast_clean_generator/issues">Issues</a>
        """.trimIndent())

        changeNotes.set("""
            <h3>2.0.2</h3>
            <ul>
                <li><b>Safe Nested Entity Serialization:</b> Added recursive <code>Model.fromEntity(...)</code> factories, pattern-matched <code>toJson()</code> handling both <code>Model</code> and raw <code>Entity</code> instances, and switched GetX, BLoC/Cubit, and Riverpod mutation payloads to <code>Model.fromEntity(...).toJson()</code>.</li>
                <li><b>Runtime JSON Coercion &amp; Key Safety:</b> Safe <code>num</code>-to-<code>double</code>/<code>int</code> casts, mixed numeric list promotion, <code>Map&lt;String, dynamic&gt;.from(...)</code> wrapping, sanitized <code>toSnakeFromKey</code>, and rejection of empty-identifier nested keys.</li>
                <li><b><code>flutter_lints 6.0.0</code> Clean Output:</b> Zero errors, warnings, or infos across all 5 real Flutter 3.47.9 stacks (including BLoC 9.1.2, Riverpod 3.5.0, GoRouter 18.2.1, GetIt 9.3.0, and Equatable 3.0.0).</li>
                <li><b>DI Merge &amp; MCP Hardening:</b> Word-boundary UseCase param checks in GetX/<code>get_it</code> DI merging and <code>runZoned</code> stdout isolation in <code>fcg mcp</code>.</li>
                <li><b>Android Studio / JetBrains Reliability:</b> Fixed modal Dry-Run Preview callback hang (<code>ModalityState.current()</code>), enriched GUI <code>PATH</code> discovery with <code>user.home</code> fallback, moved stack detection and file selection off EDT, switched actions to cancelable <code>Task.Backgroundable</code> with 60s kill-on-timeout, removed <code>deleteOnExit()</code> leaks, and prioritized v2 files on auto-open.</li>
            </ul>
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
