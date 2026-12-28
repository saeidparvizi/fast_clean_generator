package com.fastclean.plugin.generator

import com.intellij.execution.ExecutionException
import com.intellij.execution.configurations.GeneralCommandLine
import com.intellij.execution.process.CapturingProcessHandler
import com.intellij.openapi.application.ApplicationManager
import com.intellij.openapi.application.ModalityState
import com.intellij.openapi.fileEditor.FileEditorManager
import com.intellij.openapi.ide.CopyPasteManager
import com.intellij.openapi.progress.ProgressIndicator
import com.intellij.openapi.progress.ProgressManager
import com.intellij.openapi.progress.Task
import com.intellij.openapi.project.Project
import com.intellij.openapi.project.guessProjectDir
import com.intellij.openapi.ui.Messages
import com.intellij.openapi.vfs.LocalFileSystem
import com.intellij.openapi.vfs.VfsUtil
import com.intellij.notification.NotificationAction
import com.intellij.notification.NotificationGroupManager
import com.intellij.notification.NotificationType
import com.intellij.util.EnvironmentUtil
import java.awt.datatransfer.StringSelection
import java.io.File
import java.io.IOException
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path

/**
 * State management stack choices presented in IDE dialogs.
 */
enum class StackSelection(
    val displayLabel: String,
    val stateArg: String?,
    val blocStyleArg: String?
) {
    AUTO("Auto (from project)", null, null),
    GETX("GetX", "getx", null),
    BLOC("BLoC", "bloc", "bloc"),
    CUBIT("Cubit", "bloc", "cubit"),
    RIVERPOD("Riverpod", "riverpod", null);

    override fun toString(): String = displayLabel
}

/**
 * Lightweight Kotlin project stack detector matching CLI `StackConfig` resolution:
 * reads flat `fcg.yaml` first, then checks `dependencies:` in `pubspec.yaml`.
 */
object ProjectStackDetector {
    private val DEP_KEY_REGEX = Regex("""^([a-zA-Z0-9_]+)\s*:""")

    fun detect(projectDir: File?): StackSelection {
        if (projectDir == null || !projectDir.isDirectory) return StackSelection.AUTO

        val fcgFile = File(projectDir, "fcg.yaml")
        if (fcgFile.isFile) {
            val content = runCatching { fcgFile.readText(StandardCharsets.UTF_8) }.getOrNull()
                ?: return StackSelection.AUTO
            val map = parseFlatYaml(content)
            val state = map["state"]?.lowercase()
            val blocStyle = map["bloc_style"]?.lowercase()
            return when (state) {
                "bloc" -> if (blocStyle == "cubit") StackSelection.CUBIT else StackSelection.BLOC
                "riverpod" -> StackSelection.RIVERPOD
                "getx" -> StackSelection.GETX
                else -> StackSelection.AUTO
            }
        }

        val pubspecFile = File(projectDir, "pubspec.yaml")
        if (pubspecFile.isFile) {
            val content = runCatching { pubspecFile.readText(StandardCharsets.UTF_8) }.getOrNull()
                ?: return StackSelection.AUTO
            val deps = parseDependencies(content)
            return when {
                "flutter_bloc" in deps -> StackSelection.BLOC
                "flutter_riverpod" in deps -> StackSelection.RIVERPOD
                "get" in deps -> StackSelection.GETX
                else -> StackSelection.AUTO
            }
        }

        return StackSelection.AUTO
    }

    internal fun parseFlatYaml(raw: String): Map<String, String> {
        val result = LinkedHashMap<String, String>()
        for (line in raw.split(Regex("""\r?\n"""))) {
            val stripped = stripComment(line).trim()
            if (stripped.isEmpty()) continue
            if (line.startsWith(" ") || line.startsWith("\t")) continue
            val colon = stripped.indexOf(':')
            if (colon <= 0) continue
            val key = stripped.substring(0, colon).trim()
            var value = stripped.substring(colon + 1).trim()
            if (value.length >= 2 &&
                ((value.startsWith("\"") && value.endsWith("\"")) ||
                    (value.startsWith("'") && value.endsWith("'")))
            ) {
                value = value.substring(1, value.length - 1)
            }
            if (key.isNotEmpty() && value.isNotEmpty()) {
                result[key] = value
            }
        }
        return result
    }

    private fun stripComment(line: String): String {
        var quote: Char? = null
        for (i in line.indices) {
            val ch = line[i]
            if (quote != null) {
                if (ch == quote) quote = null
                continue
            }
            if (ch == '"' || ch == '\'') {
                quote = ch
            } else if (ch == '#') {
                return line.substring(0, i)
            }
        }
        return line
    }

    internal fun parseDependencies(pubspecContent: String): Set<String> {
        val deps = LinkedHashSet<String>()
        var inDependencies = false
        for (raw in pubspecContent.split(Regex("""\r?\n"""))) {
            val trimmed = raw.trim()
            val isTopLevel = raw.isNotEmpty() &&
                !raw.startsWith(" ") &&
                !raw.startsWith("\t") &&
                !trimmed.startsWith("#")
            if (isTopLevel) {
                inDependencies = Regex("""^dependencies:\s*(?:#.*)?$""").matches(raw)
                continue
            }
            if (inDependencies && trimmed.isNotEmpty() && !trimmed.startsWith("#")) {
                val indented = raw.startsWith("  ") || raw.startsWith("\t")
                val nested = raw.startsWith("    ") || raw.startsWith("\t\t")
                if (!indented || nested) continue
                DEP_KEY_REGEX.find(trimmed)?.groupValues?.get(1)?.let { deps.add(it) }
            }
        }
        return deps
    }
}

/**
 * Resolved CLI executable candidate and any fixed leading arguments
 * (for example, `pub global run fast_clean_generator` when using `dart`).
 */
data class CliCandidate(
    val executablePath: String,
    val prefixArgs: List<String> = emptyList(),
    val displayName: String = executablePath
)

/**
 * Result of executing a CLI process with separated standard streams.
 */
data class CliExecutionResult(
    val exitCode: Int,
    val stdout: String,
    val stderr: String,
    val commandDisplay: String,
    val executableUsed: String
) {
    val isSuccess: Boolean
        get() = exitCode == 0

    val combinedOutput: String
        get() = listOf(stderr.trim(), stdout.trim())
            .filter { it.isNotEmpty() }
            .joinToString("\n\n")
}

/**
 * Machine-readable error object inside a `--json-output` CLI response.
 */
data class CliJsonError(
    val code: String,
    val message: String
)

/**
 * Parsed `--json-output` envelope emitted by `fast_clean_generator` >= 1.4.0.
 */
data class CliJsonResponse(
    val ok: Boolean,
    val version: String? = null,
    val command: String? = null,
    val dryRun: Boolean = false,
    val feature: String? = null,
    val className: String? = null,
    val created: List<String> = emptyList(),
    val updated: List<String> = emptyList(),
    val skipped: List<String> = emptyList(),
    val warnings: List<String> = emptyList(),
    val error: CliJsonError? = null
)

/**
 * Detected spawnable CLI candidate paired with its parsed `--version` string.
 */
data class DetectedCli(
    val candidate: CliCandidate,
    val version: String?
)

/**
 * Structured result of a high-level CLI operation (`generate`, `dry-run`, `ai-init`).
 */
data class CliOperationOutcome(
    val execution: CliExecutionResult? = null,
    val jsonResponse: CliJsonResponse? = null,
    val detectedVersion: String? = null,
    val requiresUpgrade: Boolean = false,
    val cliNotFound: Boolean = false
) {
    val isSuccess: Boolean
        get() = !cliNotFound && !requiresUpgrade && execution?.isSuccess == true && (jsonResponse?.ok ?: true)
}

/**
 * Minimal, dependency-free RFC 8259 JSON parser for CLI `--json-output` envelopes.
 *
 * Avoids relying on internal IDE JSON libraries so the plugin stays binary-compatible
 * across IntelliJ Platform 2024.2 through 2026.3+.
 */
object CliJsonParser {
    private val ANSI_REGEX = Regex("\u001B\\[[;\\d]*[A-Za-z]")

    fun stripAnsi(text: String): String = ANSI_REGEX.replace(text, "")

    /**
     * Parses a `--json-output` payload into a [CliJsonResponse], returning `null`
     * when [rawOutput] is not a valid envelope object containing a boolean `ok` field.
     */
    fun parseResponse(rawOutput: String): CliJsonResponse? {
        val cleaned = stripAnsi(rawOutput).trim()
        if (!cleaned.startsWith("{") || !cleaned.endsWith("}")) {
            return null
        }

        val parsed = runCatching { JsonReader(cleaned).parseRoot() }.getOrNull()
        val root = parsed as? Map<*, *> ?: return null
        val ok = root["ok"] as? Boolean ?: return null

        val errorValue = root["error"]
        val parsedError = when (errorValue) {
            is Map<*, *> -> {
                val code = (errorValue["code"] as? String)?.takeIf { it.isNotBlank() } ?: "cli_error"
                val message = (errorValue["message"] as? String)?.takeIf { it.isNotBlank() } ?: "Unknown CLI error"
                CliJsonError(code = code, message = message)
            }
            is String -> if (errorValue.isNotBlank()) CliJsonError(code = "cli_error", message = errorValue) else null
            else -> null
        }

        return CliJsonResponse(
            ok = ok,
            version = root["version"] as? String,
            command = root["command"] as? String,
            dryRun = root["dryRun"] as? Boolean ?: false,
            feature = root["feature"] as? String,
            className = root["className"] as? String,
            created = root["created"].asStringList(),
            updated = root["updated"].asStringList(),
            skipped = root["skipped"].asStringList(),
            warnings = root["warnings"].asStringList(),
            error = parsedError
        )
    }

    private fun Any?.asStringList(): List<String> {
        val list = this as? List<*> ?: return emptyList()
        return list.mapNotNull { it as? String }
    }

    private class JsonReader(private val input: String) {
        private var pos = 0

        fun parseRoot(): Any? {
            skipWhitespace()
            val value = parseValue()
            skipWhitespace()
            if (pos != input.length) {
                throw IllegalArgumentException("Trailing characters after JSON value at index $pos")
            }
            return value
        }

        private fun parseValue(): Any? {
            skipWhitespace()
            if (pos >= input.length) {
                throw IllegalArgumentException("Unexpected end of JSON input")
            }
            return when (val ch = input[pos]) {
                '{' -> parseObject()
                '[' -> parseArray()
                '"' -> parseString()
                't' -> parseLiteral("true", true)
                'f' -> parseLiteral("false", false)
                'n' -> parseLiteral("null", null)
                '-', in '0'..'9' -> parseNumber()
                else -> throw IllegalArgumentException("Unexpected character '$ch' at index $pos")
            }
        }

        private fun parseObject(): Map<String, Any?> {
            expect('{')
            skipWhitespace()
            val map = LinkedHashMap<String, Any?>()
            if (peek() == '}') {
                pos++
                return map
            }
            while (true) {
                skipWhitespace()
                if (peek() != '"') {
                    throw IllegalArgumentException("Expected object key string at index $pos")
                }
                val key = parseString()
                skipWhitespace()
                expect(':')
                val value = parseValue()
                map[key] = value
                skipWhitespace()
                when (peek()) {
                    ',' -> pos++
                    '}' -> {
                        pos++
                        return map
                    }
                    else -> throw IllegalArgumentException("Expected ',' or '}' at index $pos")
                }
            }
        }

        private fun parseArray(): List<Any?> {
            expect('[')
            skipWhitespace()
            val list = mutableListOf<Any?>()
            if (peek() == ']') {
                pos++
                return list
            }
            while (true) {
                list.add(parseValue())
                skipWhitespace()
                when (peek()) {
                    ',' -> pos++
                    ']' -> {
                        pos++
                        return list
                    }
                    else -> throw IllegalArgumentException("Expected ',' or ']' at index $pos")
                }
            }
        }

        private fun parseString(): String {
            expect('"')
            val sb = StringBuilder()
            while (pos < input.length) {
                val ch = input[pos++]
                when {
                    ch == '"' -> return sb.toString()
                    ch == '\\' -> {
                        if (pos >= input.length) {
                            throw IllegalArgumentException("Unterminated escape sequence")
                        }
                        when (val esc = input[pos++]) {
                            '"', '\\', '/' -> sb.append(esc)
                            'b' -> sb.append('\b')
                            'f' -> sb.append('\u000C')
                            'n' -> sb.append('\n')
                            'r' -> sb.append('\r')
                            't' -> sb.append('\t')
                            'u' -> {
                                if (pos + 4 > input.length) {
                                    throw IllegalArgumentException("Invalid unicode escape at index $pos")
                                }
                                val hex = input.substring(pos, pos + 4)
                                val codeUnit = hex.toInt(16)
                                pos += 4
                                sb.append(codeUnit.toChar())
                            }
                            else -> throw IllegalArgumentException("Invalid escape '\\$esc' at index $pos")
                        }
                    }
                    ch.code < 0x20 -> throw IllegalArgumentException("Unescaped control character at index $pos")
                    else -> sb.append(ch)
                }
            }
            throw IllegalArgumentException("Unterminated JSON string")
        }

        private fun parseNumber(): Number {
            val start = pos
            if (peek() == '-') pos++
            if (pos >= input.length) throw IllegalArgumentException("Invalid number at index $start")
            if (input[pos] == '0') {
                pos++
            } else if (input[pos] in '1'..'9') {
                while (pos < input.length && input[pos] in '0'..'9') pos++
            } else {
                throw IllegalArgumentException("Invalid number at index $start")
            }

            var isFractionOrExp = false
            if (pos < input.length && input[pos] == '.') {
                isFractionOrExp = true
                pos++
                if (pos >= input.length || input[pos] !in '0'..'9') {
                    throw IllegalArgumentException("Invalid fraction at index $pos")
                }
                while (pos < input.length && input[pos] in '0'..'9') pos++
            }
            if (pos < input.length && (input[pos] == 'e' || input[pos] == 'E')) {
                isFractionOrExp = true
                pos++
                if (pos < input.length && (input[pos] == '+' || input[pos] == '-')) pos++
                if (pos >= input.length || input[pos] !in '0'..'9') {
                    throw IllegalArgumentException("Invalid exponent at index $pos")
                }
                while (pos < input.length && input[pos] in '0'..'9') pos++
            }

            val token = input.substring(start, pos)
            return if (isFractionOrExp) token.toDouble() else token.toLong()
        }

        private fun parseLiteral(literal: String, value: Any?): Any? {
            if (!input.startsWith(literal, pos)) {
                throw IllegalArgumentException("Expected '$literal' at index $pos")
            }
            pos += literal.length
            return value
        }

        private fun skipWhitespace() {
            while (pos < input.length && (input[pos] == ' ' || input[pos] == '\t' || input[pos] == '\n' || input[pos] == '\r')) {
                pos++
            }
        }

        private fun expect(expected: Char) {
            if (pos >= input.length || input[pos] != expected) {
                throw IllegalArgumentException("Expected '$expected' at index $pos")
            }
            pos++
        }

        private fun peek(): Char = if (pos < input.length) input[pos] else '\u0000'
    }
}

/**
 * Safe, cross-platform IntelliJ Platform runner for `fast_clean_generator` / `fcg`.
 *
 * Uses [GeneralCommandLine] explicit parameter lists (never shell concatenation),
 * writes inline JSON schemas to temporary UTF-8 files passed via `--json-file`,
 * checks `--version` to enable `--json-output` / `--dry-run` / `ai-init` cleanly,
 * and falls back across executables strictly on spawn failures.
 */
class CliInvoker @JvmOverloads constructor(
    private val project: Project,
    private val osNameProvider: () -> String = { System.getProperty("os.name").orEmpty() },
    private val envProvider: () -> Map<String, String> = { defaultEnvironment() },
    private val processRunner: (GeneralCommandLine, Int) -> CliExecutionResult = ::defaultRunProcessCapturing,
    private val tempDirProvider: () -> Path? = { null },
    private val userHomeProvider: () -> String? = { System.getProperty("user.home") }
) {

    companion object {
        internal val PRIMARY_EXECUTABLES = listOf("fast_clean_generator", "fast_clean_gen", "fcg")
        internal val WINDOWS_EXTENSIONS = listOf(".exe", ".bat", ".cmd")

        const val NOTIFICATION_GROUP_ID = "Fast Clean Generator"
        const val MIN_AI_NATIVE_VERSION = "1.4.0"
        const val MIN_MULTI_STACK_VERSION = "2.0.0"
        const val UPDATE_CLI_COMMAND = "dart pub global activate fast_clean_generator"
        const val MAX_AUTO_OPEN_FILES = 5

        internal const val VERSION_TIMEOUT_MS = 5_000
        internal const val GENERATE_TIMEOUT_MS = 60_000
        internal const val OUTDATED_HEADLESS_MARKER = "Could not find an option named \"--headless\""
        internal const val OUTDATED_AI_INIT_MARKER = "Could not find a command named \"ai-init\""
        internal const val OUTDATED_JSON_OUTPUT_MARKER = "Could not find an option named \"--json-output\""
        internal const val OUTDATED_JSON_FILE_MARKER = "Could not find an option named \"--json-file\""
        internal const val OUTDATED_DRY_RUN_MARKER = "Could not find an option named \"--dry-run\""
        internal const val NOT_ACTIVATED_MARKER = "No active package fast_clean_generator"

        private val VERSION_REGEX = Regex("""\bv?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?)\b""")
        private val NEWLINE_REGEX = Regex("""\r\n|\r|\n""")

        private fun defaultEnvironment(): Map<String, String> {
            val env = LinkedHashMap<String, String>(System.getenv())
            val loginPath = EnvironmentUtil.getValue("PATH")
            if (!loginPath.isNullOrBlank()) {
                val pathKey = env.keys.firstOrNull { it.equals("PATH", ignoreCase = true) } ?: "PATH"
                val currentPath = env[pathKey].orEmpty()
                if (currentPath.isBlank()) {
                    env[pathKey] = loginPath
                } else {
                    val merged = linkedSetOf<String>()
                    currentPath.split(File.pathSeparator).filter { it.isNotBlank() }.forEach { merged.add(it) }
                    loginPath.split(File.pathSeparator).filter { it.isNotBlank() }.forEach { merged.add(it) }
                    env[pathKey] = merged.joinToString(File.pathSeparator)
                }
            }
            return env
        }

        private fun defaultRunProcessCapturing(
            commandLine: GeneralCommandLine,
            timeoutMs: Int
        ): CliExecutionResult {
            val handler = CapturingProcessHandler(commandLine)
            val output = handler.runProcess(timeoutMs, true)
            val stderrText = if (output.isTimeout) {
                listOf(output.stderr.trim(), "Process timed out after ${timeoutMs}ms.")
                    .filter { it.isNotEmpty() }
                    .joinToString("\n")
            } else {
                output.stderr
            }
            val exitCode = if (output.isTimeout) -1 else output.exitCode
            return CliExecutionResult(
                exitCode = exitCode,
                stdout = output.stdout,
                stderr = stderrText,
                commandDisplay = commandLine.commandLineString,
                executableUsed = commandLine.exePath
            )
        }

        internal fun stripAnsi(text: String): String = CliJsonParser.stripAnsi(text)

        internal fun parseCliVersion(output: String): String? {
            val cleaned = stripAnsi(output).trim()
            if (cleaned.isEmpty()) return null
            return VERSION_REGEX.find(cleaned)?.groupValues?.get(1)
        }

        /**
         * Compares two semantic version strings (ignoring build metadata).
         * Returns negative if `a < b`, `0` if equal, positive if `a > b`.
         */
        internal fun compareSemver(a: String, b: String): Int {
            val parsedA = parseSemverParts(a) ?: return -1
            val parsedB = parseSemverParts(b) ?: return 1

            for (i in 0..2) {
                val diff = parsedA.core[i].compareTo(parsedB.core[i])
                if (diff != 0) return diff
            }

            if (parsedA.preRelease.isEmpty() && parsedB.preRelease.isEmpty()) return 0
            if (parsedA.preRelease.isEmpty()) return 1
            if (parsedB.preRelease.isEmpty()) return -1

            val len = minOf(parsedA.preRelease.size, parsedB.preRelease.size)
            for (i in 0 until len) {
                val left = parsedA.preRelease[i]
                val right = parsedB.preRelease[i]
                if (left == right) continue
                val leftNum = left.toIntOrNull()
                val rightNum = right.toIntOrNull()
                return when {
                    leftNum != null && rightNum != null -> leftNum.compareTo(rightNum)
                    leftNum != null -> -1
                    rightNum != null -> 1
                    else -> left.compareTo(right)
                }
            }
            return parsedA.preRelease.size.compareTo(parsedB.preRelease.size)
        }

        private data class SemverParts(val core: List<Int>, val preRelease: List<String>)

        private fun parseSemverParts(raw: String): SemverParts? {
            val noBuild = raw.trim().removePrefix("v").substringBefore('+')
            val parts = noBuild.split('-', limit = 2)
            val core = parts[0].split('.')
            if (core.size != 3) return null
            val coreInts = core.map { it.toIntOrNull() ?: return null }
            val pre = if (parts.size == 2 && parts[1].isNotBlank()) parts[1].split('.') else emptyList()
            return SemverParts(coreInts, pre)
        }

        /**
         * Returns `true` when [version] supports AI-native CLI flags
         * (`--json-file`, `--json-output`, `--dry-run`, and `ai-init`).
         */
        internal fun supportsAiNativeCli(version: String?): Boolean {
            if (version.isNullOrBlank()) return false
            return compareSemver(version, MIN_AI_NATIVE_VERSION) >= 0
        }

        /**
         * Returns `true` when [version] supports multi-stack v2.0.0 options
         * (`--state`, `--bloc-style`, and `fcg.yaml`).
         */
        internal fun supportsMultiStackCli(version: String?): Boolean {
            if (version.isNullOrBlank()) return false
            return compareSemver(version, MIN_MULTI_STACK_VERSION) >= 0
        }

        internal fun isInlineJson(jsonSchema: String): Boolean {
            val trimmed = jsonSchema.trim()
            return trimmed.startsWith("{") || trimmed.startsWith("[")
        }

        internal fun buildUpgradeContent(detectedVersion: String?, featureLabel: String): Pair<String, String> {
            val versionNote = if (detectedVersion.isNullOrBlank()) {
                "Your installed 'fast_clean_generator' / 'fcg' CLI version could not be detected (likely older than v$MIN_AI_NATIVE_VERSION)."
            } else {
                "Your installed 'fast_clean_generator' CLI is v$detectedVersion, but $featureLabel requires v$MIN_AI_NATIVE_VERSION or newer."
            }
            return "CLI Update Required" to (
                "$versionNote\n\n" +
                    "Run this command to update:\n" +
                    UPDATE_CLI_COMMAND
                )
        }

        internal fun buildErrorDialogContent(
            result: CliExecutionResult,
            jsonResponse: CliJsonResponse? = null
        ): Pair<String, String> {
            val cleanStderr = stripAnsi(result.stderr).trim()
            val cleanStdout = stripAnsi(result.stdout).trim()
            val cleanCombined = listOf(cleanStderr, cleanStdout)
                .filter { it.isNotEmpty() }
                .joinToString("\n\n")

            if (jsonResponse?.error != null) {
                return "CLI Error (${jsonResponse.error.code})" to jsonResponse.error.message
            }

            if (cleanCombined.contains(OUTDATED_HEADLESS_MARKER) ||
                cleanCombined.contains(OUTDATED_AI_INIT_MARKER) ||
                cleanCombined.contains(OUTDATED_JSON_OUTPUT_MARKER) ||
                cleanCombined.contains(OUTDATED_JSON_FILE_MARKER) ||
                cleanCombined.contains(OUTDATED_DRY_RUN_MARKER)
            ) {
                return "Version Mismatch" to (
                    "Your global 'fast_clean_generator' / 'fcg' version is outdated.\n\n" +
                        "Please run this command in your terminal to update:\n" +
                        UPDATE_CLI_COMMAND
                    )
            }

            if (cleanCombined.contains(NOT_ACTIVATED_MARKER)) {
                return "CLI Not Activated" to (
                    "The 'fast_clean_generator' package is not globally activated.\n\n" +
                        "Please run this command in your terminal:\n" +
                        UPDATE_CLI_COMMAND + "\n\n" +
                        "--- CLI Output ---\n$cleanCombined"
                    )
            }

            val formattedOutput = when {
                cleanStderr.isNotEmpty() && cleanStdout.isNotEmpty() ->
                    "STDERR:\n$cleanStderr\n\nSTDOUT:\n$cleanStdout"
                cleanCombined.isNotEmpty() -> cleanCombined
                else -> "(no output)"
            }

            return "CLI Error" to (
                "Command failed with exit code ${result.exitCode}.\n" +
                    "Executable: ${result.executableUsed}\n\n" +
                    "--- CLI Output ---\n$formattedOutput"
                )
        }

        internal fun isUpgradeMessage(title: String): Boolean {
            return title == "CLI Update Required" || title == "Version Mismatch" || title == "CLI Not Activated" || title == "CLI Not Found"
        }

        internal fun buildNotificationContent(
            header: String,
            response: CliJsonResponse
        ): String {
            val counts = listOf(
                "Created: ${response.created.size}",
                "Updated: ${response.updated.size}",
                "Skipped: ${response.skipped.size}"
            ).joinToString(" • ")

            val lines = mutableListOf(header, counts)
            if (response.created.isNotEmpty()) {
                val preview = response.created.take(MAX_AUTO_OPEN_FILES)
                val extra = response.created.size - preview.size
                val fileList = preview.joinToString("\n") { "+ $it" }
                lines.add(if (extra > 0) "$fileList\n...and $extra more created" else fileList)
            }
            if (response.warnings.isNotEmpty()) {
                lines.add("Warnings: ${response.warnings.joinToString("; ")}")
            }
            return lines.joinToString("\n")
        }

        /**
         * Resolves safe, in-project files to open in the editor after generation,
         * prioritizing UI/controller/domain entry points and capping at [maxFiles].
         */
        internal fun selectFilesToOpen(
            projectPath: String,
            relativePaths: List<String>,
            maxFiles: Int = MAX_AUTO_OPEN_FILES
        ): List<File> {
            val baseCanonical = runCatching { File(projectPath).canonicalPath }.getOrNull() ?: return emptyList()
            val prefix = if (baseCanonical.endsWith(File.separator)) baseCanonical else baseCanonical + File.separator

            val priority = { rel: String ->
                val lower = rel.lowercase()
                when {
                    lower.endsWith("skill.md") -> 0
                    lower.endsWith("_page.dart") || lower.endsWith("_screen.dart") -> 1
                    lower.endsWith("_controller.dart") ||
                        lower.endsWith("_bloc.dart") ||
                        lower.endsWith("_cubit.dart") ||
                        lower.endsWith("_notifier.dart") -> 2
                    lower.endsWith("_entity.dart") -> 3
                    lower.endsWith("_model.dart") -> 4
                    lower.endsWith(".mdc") -> 5
                    lower.endsWith("agents.md") -> 6
                    lower.endsWith("copilot-instructions.md") -> 7
                    else -> 8
                }
            }

            return relativePaths
                .distinct()
                .sortedWith(compareBy({ priority(it) }, { it }))
                .mapNotNull { rel ->
                    val candidate = File(projectPath, rel.replace('/', File.separatorChar))
                    val canonical = runCatching { candidate.canonicalPath }.getOrNull() ?: return@mapNotNull null
                    if (!canonical.startsWith(prefix)) return@mapNotNull null
                    if (candidate.isFile) candidate else null
                }
                .take(maxFiles)
        }

        /**
         * Builds a copyable single-line `fcg generate ...` command for terminals and AI prompts.
         */
        internal fun buildCopyableCliCommand(
            featureName: String,
            rootClassName: String,
            jsonSchema: String,
            crudMethods: List<String>,
            components: String = "all",
            state: String? = null,
            blocStyle: String? = null,
            dryRun: Boolean = false,
            jsonOutput: Boolean = true,
            windows: Boolean = System.getProperty("os.name").orEmpty().lowercase().contains("win")
        ): String {
            val parts = mutableListOf(
                "fcg",
                "generate",
                "--headless",
                "--feature=${featureName.ifBlank { "<feature>" }}",
                "--class=${rootClassName.ifBlank { "<ClassName>" }}"
            )
            if (!state.isNullOrBlank()) {
                parts.add("--state=${state.trim()}")
            }
            if (!blocStyle.isNullOrBlank()) {
                parts.add("--bloc-style=${blocStyle.trim()}")
            }
            if (crudMethods.isNotEmpty()) {
                parts.add("--crud=${crudMethods.joinToString(",")}")
            }
            if (components.isNotBlank()) {
                parts.add("--components=${components.trim()}")
            }
            val trimmedJson = jsonSchema.trim()
            if (trimmedJson.isNotEmpty()) {
                if (isInlineJson(trimmedJson)) {
                    val singleLine = NEWLINE_REGEX.replace(trimmedJson, " ").replace(Regex("\\s+"), " ").trim()
                    val quoted = if (windows) {
                        "'" + singleLine.replace("'", "''") + "'"
                    } else {
                        "'" + singleLine.replace("'", "'\\''") + "'"
                    }
                    parts.add("--json=$quoted")
                } else {
                    val quotedPath = if (trimmedJson.contains(' ')) {
                        "\"${trimmedJson.replace("\"", "\\\"")}\""
                    } else {
                        trimmedJson
                    }
                    parts.add("--json-file $quotedPath")
                }
            }
            if (dryRun) {
                parts.add("--dry-run")
            }
            if (jsonOutput) {
                parts.add("--json-output")
            }
            return parts.joinToString(" ")
        }

        fun copyToClipboard(text: String) {
            CopyPasteManager.getInstance().setContents(StringSelection(text))
        }

        fun showUpgradeDialog(project: Project?, title: String, message: String) {
            val choice = Messages.showDialog(
                project,
                message,
                title,
                arrayOf("Copy Update Command", "Close"),
                0,
                Messages.getWarningIcon()
            )
            if (choice == 0) {
                copyToClipboard(UPDATE_CLI_COMMAND)
                if (project != null && !project.isDisposed) {
                    notify(
                        project = project,
                        title = "Command Copied",
                        content = "Copied to clipboard: $UPDATE_CLI_COMMAND",
                        type = NotificationType.INFORMATION
                    )
                }
            }
        }

        fun notify(
            project: Project,
            title: String,
            content: String,
            type: NotificationType,
            actions: List<NotificationAction> = emptyList()
        ) {
            if (project.isDisposed) return
            val group = NotificationGroupManager.getInstance().getNotificationGroup(NOTIFICATION_GROUP_ID)
            val notification = group.createNotification(title, content, type)
            actions.forEach { notification.addAction(it) }
            notification.notify(project)
        }
    }

    internal fun isWindows(): Boolean = osNameProvider().lowercase().contains("win")

    private fun envValue(env: Map<String, String>, key: String, windows: Boolean): String? {
        return if (windows) {
            env.entries.firstOrNull { it.key.equals(key, ignoreCase = true) }?.value
        } else {
            env[key]
        }
    }

    internal fun defaultSearchDirectories(
        env: Map<String, String> = envProvider(),
        windows: Boolean = isWindows()
    ): List<File> {
        val separator = if (windows) ";" else ":"
        val dirs = LinkedHashMap<String, File>()

        fun addDir(rawPath: String?) {
            if (rawPath.isNullOrBlank()) return
            val trimmed = rawPath.trim()
            val key = if (windows) trimmed.lowercase() else trimmed
            if (!dirs.containsKey(key)) {
                dirs[key] = File(trimmed)
            }
        }

        envValue(env, "PATH", windows)
            ?.split(separator)
            ?.forEach { addDir(it) }

        val pubCache = envValue(env, "PUB_CACHE", windows)
        if (!pubCache.isNullOrBlank()) {
            addDir(File(pubCache, "bin").path)
        }

        val userHome = userHomeProvider()?.trim()?.takeIf { it.isNotEmpty() }
        if (windows) {
            val localAppData = envValue(env, "LOCALAPPDATA", true)?.trim()?.takeIf { it.isNotEmpty() }
                ?: userHome?.let { File(File(it, "AppData"), "Local").path }
            if (localAppData != null) {
                addDir(File(File(File(localAppData, "Pub"), "Cache"), "bin").path)
            }
            val appData = envValue(env, "APPDATA", true)?.trim()?.takeIf { it.isNotEmpty() }
                ?: userHome?.let { File(File(it, "AppData"), "Roaming").path }
            if (appData != null) {
                addDir(File(File(File(appData, "Pub"), "Cache"), "bin").path)
            }
        } else {
            val home = envValue(env, "HOME", false)?.trim()?.takeIf { it.isNotEmpty() } ?: userHome
            if (home != null) {
                addDir(File(home, ".pub-cache/bin").path)
            }
        }

        return dirs.values.toList()
    }

    /**
     * Builds the environment map passed to [GeneralCommandLine], merging existing
     * variables with discovered pub-cache and `PATH` directories so shell/batch
     * wrappers (like `fcg` or `fast_clean_generator`) can locate `dart` even when
     * Android Studio is launched from the macOS Dock or Windows Start Menu.
     */
    internal fun buildProcessEnvironment(
        env: Map<String, String> = envProvider(),
        windows: Boolean = isWindows()
    ): Map<String, String> {
        val mergedEnv = LinkedHashMap<String, String>(env)
        val pathKey = if (windows) {
            mergedEnv.keys.firstOrNull { it.equals("PATH", ignoreCase = true) } ?: "PATH"
        } else {
            "PATH"
        }
        val separator = if (windows) ";" else ":"
        val pathEntries = linkedSetOf<String>()
        defaultSearchDirectories(env, windows)
            .map { it.path }
            .filter { it.isNotBlank() }
            .forEach { pathEntries.add(it) }
        if (pathEntries.isNotEmpty()) {
            mergedEnv[pathKey] = pathEntries.joinToString(separator)
        }
        return mergedEnv
    }

    private fun findExecutableInDirs(baseName: String, dirs: List<File>, windows: Boolean): File? {
        val candidateNames = if (windows) {
            WINDOWS_EXTENSIONS.map { "$baseName$it" }
        } else {
            listOf(baseName)
        }

        for (dir in dirs) {
            if (!dir.isDirectory) continue
            for (name in candidateNames) {
                val candidateFile = File(dir, name)
                val usable = if (windows) candidateFile.isFile else candidateFile.isFile && candidateFile.canExecute()
                if (usable) return candidateFile
            }
        }
        return null
    }

    /**
     * Resolves CLI execution candidates in priority order:
     * `fast_clean_generator`, `fast_clean_gen`, `fcg`, and finally
     * `dart pub global run fast_clean_generator` when `dart` is available.
     */
    fun resolveCliCandidates(searchDirs: List<File>? = null): List<CliCandidate> {
        val windows = isWindows()
        val dirs = searchDirs ?: defaultSearchDirectories(envProvider(), windows)
        val candidates = mutableListOf<CliCandidate>()
        val seenPaths = mutableSetOf<String>()

        for (name in PRIMARY_EXECUTABLES) {
            val file = findExecutableInDirs(name, dirs, windows) ?: continue
            val normalizedPath = if (windows) file.absolutePath.lowercase() else file.absolutePath
            if (seenPaths.add(normalizedPath)) {
                candidates.add(CliCandidate(executablePath = file.absolutePath, displayName = name))
            }
        }

        val dartFile = findExecutableInDirs("dart", dirs, windows)
        if (dartFile != null) {
            candidates.add(
                CliCandidate(
                    executablePath = dartFile.absolutePath,
                    prefixArgs = listOf("pub", "global", "run", "fast_clean_generator"),
                    displayName = "dart pub global run fast_clean_generator"
                )
            )
        }

        return candidates
    }

    private fun fallbackCandidate(): CliCandidate {
        val name = if (isWindows()) "fast_clean_generator.bat" else "fast_clean_generator"
        return CliCandidate(executablePath = name, displayName = "fast_clean_generator")
    }

    /**
     * Builds an explicit, shell-free [GeneralCommandLine] for `generate`.
     */
    fun buildCommandLine(
        projectPath: String,
        featureName: String,
        rootClassName: String,
        jsonFilePath: String?,
        crudMethods: List<String>,
        components: String = "all",
        state: String? = null,
        blocStyle: String? = null,
        candidate: CliCandidate? = null,
        dryRun: Boolean = false,
        force: Boolean = false,
        jsonOutput: Boolean = true,
        useJsonFileFlag: Boolean = true
    ): GeneralCommandLine {
        val target = candidate ?: resolveCliCandidates().firstOrNull() ?: fallbackCandidate()
        val args = mutableListOf<String>()
        args.addAll(target.prefixArgs)
        args.add("generate")
        args.add("--headless")
        args.add("--feature=$featureName")
        args.add("--class=$rootClassName")
        if (!state.isNullOrBlank()) {
            args.add("--state=${state.trim()}")
        }
        if (!blocStyle.isNullOrBlank()) {
            args.add("--bloc-style=${blocStyle.trim()}")
        }
        if (crudMethods.isNotEmpty()) {
            args.add("--crud=${crudMethods.joinToString(",")}")
        }
        if (!jsonFilePath.isNullOrBlank()) {
            if (useJsonFileFlag) {
                args.add("--json-file")
                args.add(jsonFilePath)
            } else {
                args.add("--json")
                args.add(jsonFilePath)
            }
        }
        if (components.isNotBlank()) {
            args.add("--components=${components.trim()}")
        }
        if (dryRun) {
            args.add("--dry-run")
        }
        if (force) {
            args.add("--force")
        }
        if (jsonOutput) {
            args.add("--json-output")
        }

        return GeneralCommandLine()
            .withWorkDirectory(File(projectPath))
            .withCharset(StandardCharsets.UTF_8)
            .withParentEnvironmentType(GeneralCommandLine.ParentEnvironmentType.CONSOLE)
            .withEnvironment(buildProcessEnvironment())
            .withExePath(target.executablePath)
            .withParameters(args)
    }

    /**
     * Builds an explicit, shell-free [GeneralCommandLine] for `init`.
     */
    fun buildInitCommandLine(
        projectPath: String,
        state: String = "getx",
        blocStyle: String? = null,
        httpClient: String = "get",
        candidate: CliCandidate? = null
    ): GeneralCommandLine {
        val target = candidate ?: resolveCliCandidates().firstOrNull() ?: fallbackCandidate()
        val args = mutableListOf<String>()
        args.addAll(target.prefixArgs)
        args.add("init")
        args.add("--state=${state.trim()}")
        if (state.trim() == "bloc" && !blocStyle.isNullOrBlank()) {
            args.add("--bloc-style=${blocStyle.trim()}")
        }
        args.add("--http=${httpClient.trim()}")

        return GeneralCommandLine()
            .withWorkDirectory(File(projectPath))
            .withCharset(StandardCharsets.UTF_8)
            .withParentEnvironmentType(GeneralCommandLine.ParentEnvironmentType.CONSOLE)
            .withEnvironment(buildProcessEnvironment())
            .withExePath(target.executablePath)
            .withParameters(args)
    }

    /**
     * Builds an explicit, shell-free [GeneralCommandLine] for `ai-init`.
     */
    fun buildAiInitCommandLine(
        projectPath: String,
        targets: List<String> = listOf("all"),
        dryRun: Boolean = false,
        force: Boolean = false,
        jsonOutput: Boolean = true,
        candidate: CliCandidate? = null
    ): GeneralCommandLine {
        val target = candidate ?: resolveCliCandidates().firstOrNull() ?: fallbackCandidate()
        val args = mutableListOf<String>()
        args.addAll(target.prefixArgs)
        args.add("ai-init")
        if (targets.isNotEmpty()) {
            args.add("--target=${targets.joinToString(",")}")
        }
        if (dryRun) {
            args.add("--dry-run")
        }
        if (force) {
            args.add("--force")
        }
        if (jsonOutput) {
            args.add("--json-output")
        }

        return GeneralCommandLine()
            .withWorkDirectory(File(projectPath))
            .withCharset(StandardCharsets.UTF_8)
            .withParentEnvironmentType(GeneralCommandLine.ParentEnvironmentType.CONSOLE)
            .withEnvironment(buildProcessEnvironment())
            .withExePath(target.executablePath)
            .withParameters(args)
    }

    /**
     * Builds an explicit, shell-free [GeneralCommandLine] for `--version`.
     */
    fun buildVersionCommandLine(
        projectPath: String? = null,
        candidate: CliCandidate? = null
    ): GeneralCommandLine {
        val target = candidate ?: resolveCliCandidates().firstOrNull() ?: fallbackCandidate()
        val commandLine = GeneralCommandLine()
            .withCharset(StandardCharsets.UTF_8)
            .withParentEnvironmentType(GeneralCommandLine.ParentEnvironmentType.CONSOLE)
            .withEnvironment(buildProcessEnvironment())
            .withExePath(target.executablePath)
            .withParameters(target.prefixArgs + listOf("--version"))
        if (!projectPath.isNullOrBlank()) {
            commandLine.withWorkDirectory(File(projectPath))
        }
        return commandLine
    }

    /**
     * Executes the first spawnable candidate and returns its result directly.
     * Falls back to subsequent candidates ONLY when spawning throws [ExecutionException]
     * or [IOException] — never when a launched CLI exits with a non-zero exit code.
     */
    internal fun executeWithFallback(
        candidates: List<CliCandidate>,
        commandBuilder: (CliCandidate) -> GeneralCommandLine,
        timeoutMs: Int = GENERATE_TIMEOUT_MS
    ): Pair<CliCandidate, CliExecutionResult>? {
        if (candidates.isEmpty()) return null

        var lastSpawnError: Exception? = null
        for (candidate in candidates) {
            val commandLine = commandBuilder(candidate)
            try {
                return candidate to processRunner(commandLine, timeoutMs)
            } catch (e: ExecutionException) {
                lastSpawnError = e
            } catch (e: IOException) {
                lastSpawnError = e
            }
        }

        if (lastSpawnError != null) {
            throw lastSpawnError
        }
        return null
    }

    /**
     * Probes `--version` using candidate fallback strictly on spawn errors.
     * Returns the first spawnable candidate paired with its parsed semver string
     * (or `null` version if the CLI exited non-zero or printed an unparseable string).
     */
    internal fun detectCli(
        timeoutMs: Int = VERSION_TIMEOUT_MS,
        projectPath: String? = null,
        candidates: List<CliCandidate> = resolveCliCandidates()
    ): DetectedCli? {
        if (candidates.isEmpty()) return null
        return try {
            val (candidate, result) = executeWithFallback(
                candidates = candidates,
                commandBuilder = { buildVersionCommandLine(projectPath = projectPath, candidate = it) },
                timeoutMs = timeoutMs
            ) ?: return null
            val version = if (result.isSuccess) parseCliVersion(result.stdout) else null
            DetectedCli(candidate = candidate, version = version)
        } catch (_: ExecutionException) {
            null
        } catch (_: IOException) {
            null
        }
    }

    /**
     * Queries the installed CLI version string using `--version`.
     */
    fun detectCliVersion(
        timeoutMs: Int = VERSION_TIMEOUT_MS,
        projectPath: String? = null,
        candidates: List<CliCandidate> = resolveCliCandidates()
    ): String? = detectCli(timeoutMs, projectPath, candidates)?.version

    /**
     * Writes [jsonSchema] to a temporary UTF-8 file and guarantees deletion in `finally`.
     */
    internal fun <T> withTempSchemaFile(jsonSchema: String, block: (Path) -> T): T {
        val dir = tempDirProvider()
        val tempFile = if (dir != null) {
            Files.createTempFile(dir, "fast_clean_schema_", ".json")
        } else {
            Files.createTempFile("fast_clean_schema_", ".json")
        }
        return try {
            Files.writeString(tempFile, jsonSchema, StandardCharsets.UTF_8)
            block(tempFile)
        } finally {
            runCatching { Files.deleteIfExists(tempFile) }
        }
    }

    private fun <T> withResolvedJsonPath(jsonSchema: String, block: (String?) -> T): T {
        val trimmed = jsonSchema.trim()
        if (trimmed.isEmpty()) {
            return block(null)
        }
        if (!isInlineJson(trimmed)) {
            return block(trimmed)
        }
        return withTempSchemaFile(trimmed) { tempFile ->
            block(tempFile.toAbsolutePath().toString())
        }
    }

    /**
     * Runs `generate` synchronously (call off the EDT) with full version detection,
     * UTF-8 temp file passing, and structured JSON output parsing when CLI >= 1.4.0.
     */
    internal fun executeGenerate(
        projectPath: String,
        featureName: String,
        rootClassName: String,
        jsonSchema: String,
        crudMethods: List<String>,
        components: String = "all",
        state: String? = null,
        blocStyle: String? = null,
        dryRun: Boolean = false,
        force: Boolean = false,
        candidates: List<CliCandidate> = resolveCliCandidates()
    ): CliOperationOutcome {
        if (candidates.isEmpty()) {
            return CliOperationOutcome(cliNotFound = true)
        }

        val detected = detectCli(projectPath = projectPath, candidates = candidates)
        val effectiveCandidates = if (detected != null) listOf(detected.candidate) else candidates
        val aiNativeSupported = supportsAiNativeCli(detected?.version)
        val multiStackSupported = supportsMultiStackCli(detected?.version)

        if (dryRun && !aiNativeSupported) {
            return CliOperationOutcome(
                detectedVersion = detected?.version,
                requiresUpgrade = true
            )
        }
        if ((!state.isNullOrBlank() || !blocStyle.isNullOrBlank()) && !multiStackSupported) {
            return CliOperationOutcome(
                detectedVersion = detected?.version,
                requiresUpgrade = true
            )
        }

        val pair = withResolvedJsonPath(jsonSchema) { jsonFilePath ->
            executeWithFallback(
                candidates = effectiveCandidates,
                commandBuilder = { candidate ->
                    buildCommandLine(
                        projectPath = projectPath,
                        featureName = featureName,
                        rootClassName = rootClassName,
                        jsonFilePath = jsonFilePath,
                        crudMethods = crudMethods,
                        components = components,
                        state = if (multiStackSupported) state else null,
                        blocStyle = if (multiStackSupported) blocStyle else null,
                        candidate = candidate,
                        dryRun = dryRun,
                        force = force,
                        jsonOutput = aiNativeSupported,
                        useJsonFileFlag = aiNativeSupported
                    )
                }
            )
        } ?: return CliOperationOutcome(cliNotFound = true)

        val execution = pair.second
        val parsed = if (aiNativeSupported) CliJsonParser.parseResponse(execution.stdout) else null
        return CliOperationOutcome(
            execution = execution,
            jsonResponse = parsed,
            detectedVersion = detected?.version
        )
    }

    /**
     * Runs `fcg init` synchronously (call off the EDT) with version gating for
     * multi-stack v2.0.0 options (`--state`, `--bloc-style`).
     */
    internal fun executeInit(
        projectPath: String,
        state: String = "getx",
        blocStyle: String? = null,
        httpClient: String = "get",
        candidates: List<CliCandidate> = resolveCliCandidates()
    ): CliOperationOutcome {
        if (candidates.isEmpty()) {
            return CliOperationOutcome(cliNotFound = true)
        }

        val detected = detectCli(projectPath = projectPath, candidates = candidates)
        val multiStackSupported = supportsMultiStackCli(detected?.version)
        if ((state != "getx" || !blocStyle.isNullOrBlank()) && !multiStackSupported) {
            return CliOperationOutcome(
                detectedVersion = detected?.version,
                requiresUpgrade = true
            )
        }

        val effectiveCandidates = if (detected != null) listOf(detected.candidate) else candidates
        val pair = executeWithFallback(
            candidates = effectiveCandidates,
            commandBuilder = { candidate ->
                buildInitCommandLine(
                    projectPath = projectPath,
                    state = state,
                    blocStyle = blocStyle,
                    httpClient = httpClient,
                    candidate = candidate
                )
            }
        ) ?: return CliOperationOutcome(cliNotFound = true)

        return CliOperationOutcome(
            execution = pair.second,
            detectedVersion = detected?.version
        )
    }

    /**
     * Runs `ai-init` synchronously (call off the EDT) with CLI >= 1.4.0 version gating.
     */
    internal fun executeAiInit(
        projectPath: String,
        targets: List<String> = listOf("all"),
        dryRun: Boolean = false,
        force: Boolean = false,
        candidates: List<CliCandidate> = resolveCliCandidates()
    ): CliOperationOutcome {
        if (candidates.isEmpty()) {
            return CliOperationOutcome(cliNotFound = true)
        }

        val detected = detectCli(projectPath = projectPath, candidates = candidates)
        if (detected == null || !supportsAiNativeCli(detected.version)) {
            return CliOperationOutcome(
                detectedVersion = detected?.version,
                requiresUpgrade = true
            )
        }

        val pair = executeWithFallback(
            candidates = listOf(detected.candidate),
            commandBuilder = { candidate ->
                buildAiInitCommandLine(
                    projectPath = projectPath,
                    targets = targets,
                    dryRun = dryRun,
                    force = force,
                    jsonOutput = true,
                    candidate = candidate
                )
            }
        ) ?: return CliOperationOutcome(cliNotFound = true)

        val execution = pair.second
        val parsed = CliJsonParser.parseResponse(execution.stdout)
        return CliOperationOutcome(
            execution = execution,
            jsonResponse = parsed,
            detectedVersion = detected.version
        )
    }

    fun generateFeature(
        featureName: String,
        rootClassName: String,
        jsonSchema: String,
        crudMethods: List<String>,
        components: String = "all",
        state: String? = null,
        blocStyle: String? = null,
        force: Boolean = false
    ) {
        val projectPath = project.guessProjectDir()?.path ?: return
        val application = ApplicationManager.getApplication()
        ProgressManager.getInstance().run(
            object : Task.Backgroundable(project, "Generating feature '$featureName'...", true) {
                override fun run(indicator: ProgressIndicator) {
                    indicator.isIndeterminate = true
                    try {
                        val outcome = executeGenerate(
                            projectPath = projectPath,
                            featureName = featureName,
                            rootClassName = rootClassName,
                            jsonSchema = jsonSchema,
                            crudMethods = crudMethods,
                            components = components,
                            state = state,
                            blocStyle = blocStyle,
                            dryRun = false,
                            force = force
                        )
                        val filesToOpen = if (outcome.isSuccess && outcome.jsonResponse != null) {
                            selectFilesToOpen(projectPath, outcome.jsonResponse.created)
                        } else {
                            emptyList()
                        }
                        application.invokeLater {
                            handleOperationOutcome(
                                projectPath = projectPath,
                                successHeader = "Feature '$featureName' generated successfully!",
                                featureLabel = if (!state.isNullOrBlank()) "Multi-stack generation (--state)" else "Structured generation output (--json-output)",
                                outcome = outcome,
                                filesToOpen = filesToOpen
                            )
                        }
                    } catch (e: Exception) {
                        application.invokeLater {
                            if (project.isDisposed) return@invokeLater
                            Messages.showErrorDialog(project, "Critical Error: ${e.message}", "Error")
                        }
                    }
                }
            }
        )
    }

    /**
     * Runs `fcg init` off the EDT with progress UI, refreshes VFS, and notifies cleanly.
     */
    fun initProject(
        state: String = "getx",
        blocStyle: String? = null,
        httpClient: String = "get"
    ) {
        val projectPath = project.guessProjectDir()?.path ?: return
        val application = ApplicationManager.getApplication()
        ProgressManager.getInstance().run(
            object : Task.Backgroundable(project, "Initializing Clean Architecture ($state)...", true) {
                override fun run(indicator: ProgressIndicator) {
                    indicator.isIndeterminate = true
                    try {
                        val outcome = executeInit(
                            projectPath = projectPath,
                            state = state,
                            blocStyle = blocStyle,
                            httpClient = httpClient
                        )
                        val filesToOpen = if (outcome.isSuccess && outcome.jsonResponse != null) {
                            selectFilesToOpen(projectPath, outcome.jsonResponse.created)
                        } else {
                            emptyList()
                        }
                        application.invokeLater {
                            handleOperationOutcome(
                                projectPath = projectPath,
                                successHeader = "Clean Architecture initialized ($state, $httpClient)!",
                                featureLabel = "Multi-stack project initialization ('fcg init --state')",
                                outcome = outcome,
                                filesToOpen = filesToOpen
                            )
                        }
                    } catch (e: Exception) {
                        application.invokeLater {
                            if (project.isDisposed) return@invokeLater
                            Messages.showErrorDialog(project, "Critical Error: ${e.message}", "Error")
                        }
                    }
                }
            }
        )
    }

    /**
     * Runs a non-destructive `--dry-run --json-output` preview off the EDT and delivers
     * the [CliOperationOutcome] to [onComplete] on the EDT using the caller's [ModalityState]
     * so callbacks fire immediately while modal dialogs remain open.
     */
    fun previewFeatureAsync(
        featureName: String,
        rootClassName: String,
        jsonSchema: String,
        crudMethods: List<String>,
        components: String = "all",
        state: String? = null,
        blocStyle: String? = null,
        onComplete: (CliOperationOutcome) -> Unit
    ) {
        val projectPath = project.guessProjectDir()?.path
        if (projectPath == null) {
            onComplete(CliOperationOutcome(cliNotFound = true))
            return
        }
        val application = ApplicationManager.getApplication()
        val modalityState = ModalityState.current()
        application.executeOnPooledThread {
            val outcome = try {
                executeGenerate(
                    projectPath = projectPath,
                    featureName = featureName,
                    rootClassName = rootClassName,
                    jsonSchema = jsonSchema,
                    crudMethods = crudMethods,
                    components = components,
                    state = state,
                    blocStyle = blocStyle,
                    dryRun = true
                )
            } catch (e: Exception) {
                CliOperationOutcome(
                    execution = CliExecutionResult(
                        exitCode = -1,
                        stdout = "",
                        stderr = e.message ?: "Unexpected error during dry-run preview.",
                        commandDisplay = "",
                        executableUsed = ""
                    )
                )
            }
            application.invokeLater({ onComplete(outcome) }, modalityState)
        }
    }

    /**
     * Runs `fcg ai-init --target=<targets> --json-output` off the EDT with progress UI,
     * refreshes VFS, opens newly created AI instruction files, and displays a rich IDE notification.
     */
    fun setupAiSkills(
        targets: List<String> = listOf("all"),
        force: Boolean = false
    ) {
        val projectPath = project.guessProjectDir()?.path ?: return
        val application = ApplicationManager.getApplication()
        ProgressManager.getInstance().run(
            object : Task.Backgroundable(project, "Installing AI skills & rules (fcg ai-init)...", true) {
                override fun run(indicator: ProgressIndicator) {
                    indicator.isIndeterminate = true
                    try {
                        val outcome = executeAiInit(
                            projectPath = projectPath,
                            targets = targets,
                            dryRun = false,
                            force = force
                        )
                        val filesToOpen = if (outcome.isSuccess && outcome.jsonResponse != null) {
                            selectFilesToOpen(projectPath, outcome.jsonResponse.created)
                        } else {
                            emptyList()
                        }
                        application.invokeLater {
                            handleOperationOutcome(
                                projectPath = projectPath,
                                successHeader = "AI agent skills and rules installed!",
                                featureLabel = "AI Agent Skill setup ('fcg ai-init')",
                                outcome = outcome,
                                filesToOpen = filesToOpen
                            )
                        }
                    } catch (e: Exception) {
                        application.invokeLater {
                            if (project.isDisposed) return@invokeLater
                            Messages.showErrorDialog(project, "Critical Error: ${e.message}", "Error")
                        }
                    }
                }
            }
        )
    }

    private fun handleOperationOutcome(
        projectPath: String,
        successHeader: String,
        featureLabel: String,
        outcome: CliOperationOutcome,
        filesToOpen: List<File> = emptyList()
    ) {
        if (project.isDisposed) return

        when {
            outcome.cliNotFound -> {
                showUpgradeDialog(
                    project,
                    "CLI Not Found",
                    "Could not locate 'fast_clean_generator', 'fast_clean_gen', 'fcg', or 'dart' on your PATH.\n\n" +
                        "Please install the CLI package by running:\n" +
                        UPDATE_CLI_COMMAND
                )
            }
            outcome.requiresUpgrade -> {
                val (title, message) = buildUpgradeContent(outcome.detectedVersion, featureLabel)
                showUpgradeDialog(project, title, message)
            }
            outcome.isSuccess -> {
                val response = outcome.jsonResponse
                refreshAndOpenFiles(projectPath, filesToOpen)

                if (response != null) {
                    val content = buildNotificationContent(successHeader, response)
                    val actions = mutableListOf<NotificationAction>()
                    if (filesToOpen.isNotEmpty()) {
                        actions.add(NotificationAction.createSimple("Open Created Files") {
                            openIoFiles(filesToOpen)
                        })
                    }
                    notify(
                        project = project,
                        title = "Fast Clean Generator",
                        content = content,
                        type = if (response.warnings.isEmpty()) NotificationType.INFORMATION else NotificationType.WARNING,
                        actions = actions
                    )
                } else {
                    val updateAction = if (!supportsAiNativeCli(outcome.detectedVersion)) {
                        listOf(NotificationAction.createSimple("Copy Update Command") {
                            copyToClipboard(UPDATE_CLI_COMMAND)
                        })
                    } else {
                        emptyList()
                    }
                    val suffix = if (!supportsAiNativeCli(outcome.detectedVersion)) {
                        "\nTip: Update to CLI >= $MIN_AI_NATIVE_VERSION for dry-run preview, JSON output, and fcg ai-init."
                    } else {
                        ""
                    }
                    notify(
                        project = project,
                        title = "Fast Clean Generator",
                        content = successHeader + suffix,
                        type = NotificationType.INFORMATION,
                        actions = updateAction
                    )
                }
            }
            else -> {
                val execution = outcome.execution ?: return
                val (title, message) = buildErrorDialogContent(execution, outcome.jsonResponse)
                if (isUpgradeMessage(title)) {
                    showUpgradeDialog(project, title, message)
                } else {
                    Messages.showErrorDialog(project, message, title)
                }
            }
        }
    }

    private fun refreshAndOpenFiles(projectPath: String, ioFiles: List<File>) {
        val projectVFile = VfsUtil.findFileByIoFile(File(projectPath), false)
        if (projectVFile != null) {
            VfsUtil.markDirtyAndRefresh(true, true, true, projectVFile)
        }
        if (ioFiles.isEmpty()) return
        LocalFileSystem.getInstance().refreshIoFiles(ioFiles, true, false) {
            ApplicationManager.getApplication().invokeLater {
                if (project.isDisposed) return@invokeLater
                openIoFiles(ioFiles)
            }
        }
    }

    private fun openIoFiles(ioFiles: List<File>) {
        val editorManager = FileEditorManager.getInstance(project)
        val localFs = LocalFileSystem.getInstance()
        ioFiles.forEach { file ->
            val vFile = localFs.findFileByIoFile(file)
            if (vFile != null && vFile.isValid) {
                editorManager.openFile(vFile, true)
            }
        }
    }
}
