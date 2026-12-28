package com.fastclean.plugin.generator

import com.fastclean.plugin.ui.DryRunPreviewDialog
import com.intellij.execution.ExecutionException
import com.intellij.execution.configurations.GeneralCommandLine
import com.intellij.testFramework.fixtures.BasePlatformTestCase
import java.io.File
import java.io.IOException
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.nio.file.Path

class CliInvokerTest : BasePlatformTestCase() {

    private fun withTempDir(block: (Path) -> Unit) {
        val dir = Files.createTempDirectory("fcg_plugin_test_")
        try {
            block(dir)
        } finally {
            dir.toFile().deleteRecursively()
        }
    }

    private fun makeExecutable(dir: Path, name: String): File {
        val file = dir.resolve(name).toFile()
        file.writeText("#!/bin/sh\nexit 0\n", StandardCharsets.UTF_8)
        file.setExecutable(true)
        return file
    }

    private fun successResult(
        stdout: String = "",
        stderr: String = "",
        exe: String = "/usr/local/bin/fast_clean_generator"
    ): CliExecutionResult = CliExecutionResult(
        exitCode = 0,
        stdout = stdout,
        stderr = stderr,
        commandDisplay = "$exe ...",
        executableUsed = exe
    )

    private fun failureResult(
        exitCode: Int = 1,
        stdout: String = "",
        stderr: String = "boom",
        exe: String = "/usr/local/bin/fast_clean_generator"
    ): CliExecutionResult = CliExecutionResult(
        exitCode = exitCode,
        stdout = stdout,
        stderr = stderr,
        commandDisplay = "$exe ...",
        executableUsed = exe
    )

    fun testBuildCommandLineUsesExplicitArgsWithoutShell() {
        val invoker = CliInvoker(project)
        val candidate = CliCandidate(executablePath = "/bin/fast_clean_generator", displayName = "fast_clean_generator")
        val cmd = invoker.buildCommandLine(
            projectPath = "/test/project",
            featureName = "booking",
            rootClassName = "Payment",
            jsonFilePath = "/tmp/schema with spaces.json",
            crudMethods = listOf("list", "get"),
            components = "entity,model",
            candidate = candidate,
            dryRun = true,
            force = true,
            jsonOutput = true,
            useJsonFileFlag = true
        )

        assertEquals("/bin/fast_clean_generator", cmd.exePath)
        assertEquals(StandardCharsets.UTF_8, cmd.charset)
        assertEquals(
            listOf(
                "generate",
                "--headless",
                "--feature=booking",
                "--class=Payment",
                "--crud=list,get",
                "--json-file",
                "/tmp/schema with spaces.json",
                "--components=entity,model",
                "--dry-run",
                "--force",
                "--json-output"
            ),
            cmd.parametersList.list
        )
        assertFalse(cmd.commandLineString.contains("zsh"))
        assertFalse(cmd.commandLineString.contains("cmd.exe"))
        assertFalse(cmd.commandLineString.contains("||"))
    }

    fun testBuildCommandLineLegacyModeUsesJsonFlagAndOmitsAiFlags() {
        val invoker = CliInvoker(project)
        val candidate = CliCandidate(
            executablePath = "/usr/bin/dart",
            prefixArgs = listOf("pub", "global", "run", "fast_clean_generator"),
            displayName = "dart pub global run fast_clean_generator"
        )
        val cmd = invoker.buildCommandLine(
            projectPath = "/test/project",
            featureName = "orders",
            rootClassName = "Order",
            jsonFilePath = "/tmp/schema.json",
            crudMethods = listOf("list"),
            components = "all",
            candidate = candidate,
            dryRun = false,
            force = false,
            jsonOutput = false,
            useJsonFileFlag = false
        )

        assertEquals(
            listOf(
                "pub", "global", "run", "fast_clean_generator",
                "generate",
                "--headless",
                "--feature=orders",
                "--class=Order",
                "--crud=list",
                "--json",
                "/tmp/schema.json",
                "--components=all"
            ),
            cmd.parametersList.list
        )
    }

    fun testBuildAiInitCommandLine() {
        val invoker = CliInvoker(project)
        val candidate = CliCandidate(executablePath = "/bin/fcg", displayName = "fcg")
        val cmd = invoker.buildAiInitCommandLine(
            projectPath = "/test/project",
            targets = listOf("skill", "cursor"),
            dryRun = true,
            force = true,
            jsonOutput = true,
            candidate = candidate
        )

        assertEquals("/bin/fcg", cmd.exePath)
        assertEquals(
            listOf("ai-init", "--target=skill,cursor", "--dry-run", "--force", "--json-output"),
            cmd.parametersList.list
        )
    }

    fun testTempJsonFilePassedViaJsonFileAndDeletedOnSuccess() = withTempDir { tempDir ->
        val schema = "{\n  \"name\": \"سعید\",\n  \"expr\": \"%PATH% & | 'quoted' \\\"double\\\"\"\n}"
        var capturedTempFile: Path? = null
        var capturedContent: String? = null
        val candidate = CliCandidate(executablePath = "/bin/fast_clean_generator", displayName = "fast_clean_generator")

        val invoker = CliInvoker(
            project = project,
            tempDirProvider = { tempDir },
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v1.4.0\n")
                } else {
                    val idx = cmd.parametersList.list.indexOf("--json-file")
                    assertTrue("Expected --json-file flag", idx >= 0 && idx + 1 < cmd.parametersList.list.size)
                    val path = Path.of(cmd.parametersList.list[idx + 1])
                    capturedTempFile = path
                    capturedContent = Files.readString(path, StandardCharsets.UTF_8)
                    assertTrue(cmd.parametersList.list.contains("--json-output"))
                    successResult(
                        stdout = """{"ok":true,"version":"1.4.0","command":"generate","dryRun":false,"feature":"user","className":"User","created":["lib/features/user/domain/entities/user_entity.dart"],"updated":[],"skipped":[],"warnings":[],"error":null}"""
                    )
                }
            }
        )

        val outcome = invoker.executeGenerate(
            projectPath = tempDir.toString(),
            featureName = "user",
            rootClassName = "User",
            jsonSchema = schema,
            crudMethods = listOf("list", "get"),
            components = "entity",
            candidates = listOf(candidate)
        )

        assertTrue(outcome.isSuccess)
        assertNotNull(capturedTempFile)
        assertEquals(schema, capturedContent)
        assertFalse("Temp JSON file must be deleted after success", Files.exists(capturedTempFile!!))
        assertEquals(listOf("lib/features/user/domain/entities/user_entity.dart"), outcome.jsonResponse?.created)
    }

    fun testTempJsonFileDeletedOnNonZeroExit() = withTempDir { tempDir ->
        var capturedTempFile: Path? = null
        val candidate = CliCandidate(executablePath = "/bin/fast_clean_generator", displayName = "fast_clean_generator")

        val invoker = CliInvoker(
            project = project,
            tempDirProvider = { tempDir },
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v1.5.0")
                } else {
                    val idx = cmd.parametersList.list.indexOf("--json-file")
                    capturedTempFile = Path.of(cmd.parametersList.list[idx + 1])
                    assertTrue(Files.exists(capturedTempFile!!))
                    failureResult(
                        exitCode = 1,
                        stdout = """{"ok":false,"version":"1.5.0","command":"generate","dryRun":false,"error":{"code":"json_schema_error","message":"Invalid JSON syntax"}}"""
                    )
                }
            }
        )

        val outcome = invoker.executeGenerate(
            projectPath = tempDir.toString(),
            featureName = "bad",
            rootClassName = "Bad",
            jsonSchema = "{\"broken\": true}",
            crudMethods = listOf("list"),
            candidates = listOf(candidate)
        )

        assertFalse(outcome.isSuccess)
        assertEquals(1, outcome.execution?.exitCode)
        assertEquals("json_schema_error", outcome.jsonResponse?.error?.code)
        assertEquals("Invalid JSON syntax", outcome.jsonResponse?.error?.message)
        assertNotNull(capturedTempFile)
        assertFalse("Temp JSON file must be deleted after failure", Files.exists(capturedTempFile!!))
    }

    fun testTempJsonFileDeletedOnSpawnException() = withTempDir { tempDir ->
        var capturedTempFile: Path? = null
        val candidate = CliCandidate(executablePath = "/bin/broken", displayName = "broken")

        val invoker = CliInvoker(
            project = project,
            tempDirProvider = { tempDir },
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    throw IOException("cannot spawn")
                }
                val idx = cmd.parametersList.list.indexOf("--json-file")
                    .takeIf { it >= 0 } ?: cmd.parametersList.list.indexOf("--json")
                capturedTempFile = if (idx >= 0) Path.of(cmd.parametersList.list[idx + 1]) else null
                assertNotNull("Expected temp JSON file to exist during spawn attempt", capturedTempFile)
                assertTrue(Files.exists(capturedTempFile!!))
                throw ExecutionException("permission denied")
            }
        )

        try {
            invoker.executeGenerate(
                projectPath = tempDir.toString(),
                featureName = "user",
                rootClassName = "User",
                jsonSchema = "{\"id\": 1}",
                crudMethods = listOf("list"),
                candidates = listOf(candidate)
            )
            fail("Expected ExecutionException to be rethrown")
        } catch (_: ExecutionException) {
            // Expected
        }

        assertNotNull(capturedTempFile)
        assertFalse("Temp JSON file must be deleted after spawn exception", Files.exists(capturedTempFile!!))
        val remaining = Files.list(tempDir).use { it.toList() }
        assertTrue("No temp schema files should remain, found: $remaining", remaining.isEmpty())
    }

    fun testFilePathJsonSchemaDoesNotCreateTempFile() = withTempDir { tempDir ->
        val candidate = CliCandidate(executablePath = "/bin/fcg", displayName = "fcg")
        var receivedArgs: List<String> = emptyList()

        val invoker = CliInvoker(
            project = project,
            tempDirProvider = { tempDir },
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v1.4.0")
                } else {
                    receivedArgs = cmd.parametersList.list
                    successResult(stdout = """{"ok":true,"created":[],"updated":[],"skipped":[],"warnings":[]}""")
                }
            }
        )

        invoker.executeGenerate(
            projectPath = tempDir.toString(),
            featureName = "user",
            rootClassName = "User",
            jsonSchema = "tool/schema.json",
            crudMethods = listOf("list"),
            candidates = listOf(candidate)
        )

        val idx = receivedArgs.indexOf("--json-file")
        assertEquals("tool/schema.json", receivedArgs[idx + 1])
        val remaining = Files.list(tempDir).use { it.toList() }
        assertTrue(remaining.isEmpty())
    }

    fun testJsonOutputParsingSuccessAndErrorAndMalformed() {
        val successPayload = "\u001B[32m\u001B[0m" +
            """{"ok":true,"version":"1.5.0","command":"generate","dryRun":true,"feature":"booking","className":"Payment","created":["a/b.dart","c/d.dart"],"updated":["e.dart"],"skipped":["f.dart"],"warnings":["skipped existing"],"error":null}"""
        val parsedOk = CliJsonParser.parseResponse(successPayload)
        assertNotNull(parsedOk)
        assertTrue(parsedOk!!.ok)
        assertEquals("1.5.0", parsedOk.version)
        assertEquals("generate", parsedOk.command)
        assertTrue(parsedOk.dryRun)
        assertEquals("booking", parsedOk.feature)
        assertEquals("Payment", parsedOk.className)
        assertEquals(listOf("a/b.dart", "c/d.dart"), parsedOk.created)
        assertEquals(listOf("e.dart"), parsedOk.updated)
        assertEquals(listOf("f.dart"), parsedOk.skipped)
        assertEquals(listOf("skipped existing"), parsedOk.warnings)
        assertNull(parsedOk.error)

        val errorPayload = """{"ok":false,"version":"1.4.0","command":"ai-init","dryRun":false,"error":{"code":"project_error","message":"Missing \"pubspec.yaml\"\nLine 2 \u0633"}}"""
        val parsedErr = CliJsonParser.parseResponse(errorPayload)
        assertNotNull(parsedErr)
        assertFalse(parsedErr!!.ok)
        assertEquals("project_error", parsedErr.error?.code)
        assertEquals("Missing \"pubspec.yaml\"\nLine 2 س", parsedErr.error?.message)

        val stringErrorPayload = """{"ok":false,"error":"legacy error string"}"""
        val parsedStrErr = CliJsonParser.parseResponse(stringErrorPayload)
        assertEquals("cli_error", parsedStrErr?.error?.code)
        assertEquals("legacy error string", parsedStrErr?.error?.message)

        assertNull(CliJsonParser.parseResponse("plain text output"))
        assertNull(CliJsonParser.parseResponse("""{"foo":"bar"}"""))
        assertNull(CliJsonParser.parseResponse("""{"ok":true} trailing"""))
        assertNull(CliJsonParser.parseResponse("{not valid json}"))
    }

    fun testNonZeroExitCodeNeverFallsBackToSecondaryBinary() {
        val primary = CliCandidate("/bin/fast_clean_generator", displayName = "fast_clean_generator")
        val secondary = CliCandidate("/bin/fcg", displayName = "fcg")
        val invoked = mutableListOf<String>()

        val invoker = CliInvoker(
            project = project,
            processRunner = { cmd, _ ->
                invoked.add(cmd.exePath)
                failureResult(exitCode = 1, stderr = "invalid schema", exe = cmd.exePath)
            }
        )

        val result = invoker.executeWithFallback(
            candidates = listOf(primary, secondary),
            commandBuilder = { GeneralCommandLine(it.executablePath, "generate") }
        )

        assertNotNull(result)
        assertEquals(listOf("/bin/fast_clean_generator"), invoked)
        assertEquals(1, result!!.second.exitCode)
        assertEquals("/bin/fast_clean_generator", result.first.executablePath)
    }

    fun testFallbackOccursOnlyWhenPrimaryCannotBeSpawned() {
        val primary = CliCandidate("/bin/fast_clean_generator", displayName = "fast_clean_generator")
        val secondary = CliCandidate("/bin/fcg", displayName = "fcg")
        val tertiary = CliCandidate(
            "/bin/dart",
            prefixArgs = listOf("pub", "global", "run", "fast_clean_generator"),
            displayName = "dart pub global run fast_clean_generator"
        )
        val invoked = mutableListOf<String>()

        val invoker = CliInvoker(
            project = project,
            processRunner = { cmd, _ ->
                invoked.add(cmd.exePath)
                when (cmd.exePath) {
                    "/bin/fast_clean_generator" -> throw IOException("No such file")
                    "/bin/fcg" -> throw ExecutionException("Not executable")
                    else -> successResult(stdout = "fast_clean_generator v1.4.0", exe = cmd.exePath)
                }
            }
        )

        val detected = invoker.detectCli(candidates = listOf(primary, secondary, tertiary))
        assertNotNull(detected)
        assertEquals(listOf("/bin/fast_clean_generator", "/bin/fcg", "/bin/dart"), invoked)
        assertEquals("/bin/dart", detected!!.candidate.executablePath)
        assertEquals("1.4.0", detected.version)
    }

    fun testVersionParsingAndSemverComparison() {
        assertEquals("1.4.0", CliInvoker.parseCliVersion("fast_clean_generator v1.4.0\n"))
        assertEquals("1.5.0", CliInvoker.parseCliVersion("\u001B[36mfast_clean_generator 1.5.0\u001B[0m"))
        assertEquals("1.4.0-beta.1", CliInvoker.parseCliVersion("v1.4.0-beta.1"))
        assertNull(CliInvoker.parseCliVersion("no version here"))
        assertNull(CliInvoker.parseCliVersion(""))

        assertTrue(CliInvoker.compareSemver("1.10.0", "1.9.9") > 0)
        assertTrue(CliInvoker.compareSemver("1.4.0-beta.1", "1.4.0") < 0)
        assertEquals(0, CliInvoker.compareSemver("1.4.0+build.1", "1.4.0"))

        assertFalse(CliInvoker.supportsAiNativeCli(null))
        assertFalse(CliInvoker.supportsAiNativeCli("1.2.7"))
        assertFalse(CliInvoker.supportsAiNativeCli("1.3.0"))
        assertFalse(CliInvoker.supportsAiNativeCli("1.4.0-alpha.1"))
        assertTrue(CliInvoker.supportsAiNativeCli("1.4.0"))
        assertTrue(CliInvoker.supportsAiNativeCli("1.5.0"))
        assertTrue(CliInvoker.supportsAiNativeCli("2.0.0"))
    }

    fun testVersionProbeNonZeroDoesNotFallBack() {
        val primary = CliCandidate("/bin/fast_clean_generator", displayName = "fast_clean_generator")
        val secondary = CliCandidate("/bin/fcg", displayName = "fcg")
        val invoked = mutableListOf<String>()

        val invoker = CliInvoker(
            project = project,
            processRunner = { cmd, _ ->
                invoked.add(cmd.exePath)
                failureResult(exitCode = 1, stderr = "Could not find an option named \"--version\"")
            }
        )

        val detected = invoker.detectCli(candidates = listOf(primary, secondary))
        assertNotNull(detected)
        assertEquals(listOf("/bin/fast_clean_generator"), invoked)
        assertNull(detected!!.version)
    }

    fun testOlderCliUsesLegacyModeForGenerateAndGatesDryRunAndAiInit() = withTempDir { tempDir ->
        val candidate = CliCandidate("/bin/fast_clean_generator", displayName = "fast_clean_generator")
        val generateArgs = mutableListOf<List<String>>()

        val invoker = CliInvoker(
            project = project,
            tempDirProvider = { tempDir },
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v1.3.0")
                } else {
                    generateArgs.add(cmd.parametersList.list)
                    successResult(stdout = "Generated!")
                }
            }
        )

        val genOutcome = invoker.executeGenerate(
            projectPath = tempDir.toString(),
            featureName = "orders",
            rootClassName = "Order",
            jsonSchema = "{\"id\": 1}",
            crudMethods = listOf("list"),
            dryRun = false,
            candidates = listOf(candidate)
        )
        assertTrue(genOutcome.isSuccess)
        assertEquals("1.3.0", genOutcome.detectedVersion)
        assertNull(genOutcome.jsonResponse)
        assertEquals(1, generateArgs.size)
        assertTrue(generateArgs[0].contains("--json"))
        assertFalse(generateArgs[0].contains("--json-file"))
        assertFalse(generateArgs[0].contains("--json-output"))

        val dryRunOutcome = invoker.executeGenerate(
            projectPath = tempDir.toString(),
            featureName = "orders",
            rootClassName = "Order",
            jsonSchema = "{\"id\": 1}",
            crudMethods = listOf("list"),
            dryRun = true,
            candidates = listOf(candidate)
        )
        assertFalse(dryRunOutcome.isSuccess)
        assertTrue(dryRunOutcome.requiresUpgrade)
        assertEquals("1.3.0", dryRunOutcome.detectedVersion)
        assertEquals(1, generateArgs.size) // Not invoked

        val aiInitOutcome = invoker.executeAiInit(
            projectPath = tempDir.toString(),
            targets = listOf("all"),
            candidates = listOf(candidate)
        )
        assertFalse(aiInitOutcome.isSuccess)
        assertTrue(aiInitOutcome.requiresUpgrade)
        assertEquals(1, generateArgs.size) // Not invoked
    }

    fun testAiInitExecutesAndParsesStructuredOutputOnCli140Plus() = withTempDir { tempDir ->
        val candidate = CliCandidate("/bin/fcg", displayName = "fcg")
        val invoker = CliInvoker(
            project = project,
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v1.4.0")
                } else {
                    assertEquals(listOf("ai-init", "--target=all", "--json-output"), cmd.parametersList.list)
                    successResult(
                        stdout = """{"ok":true,"version":"1.4.0","command":"ai-init","dryRun":false,"created":[".agents/skills/fast-clean-architecture/SKILL.md","AGENTS.md"],"updated":[".github/copilot-instructions.md"],"skipped":[],"warnings":[],"error":null}"""
                    )
                }
            }
        )

        val outcome = invoker.executeAiInit(
            projectPath = tempDir.toString(),
            targets = listOf("all"),
            candidates = listOf(candidate)
        )
        assertTrue(outcome.isSuccess)
        assertEquals(2, outcome.jsonResponse?.created?.size)
        assertEquals(1, outcome.jsonResponse?.updated?.size)
    }

    fun testResolveCliCandidatesPriorityAndWindowsExtensions() = withTempDir { tempDir ->
        val unixDir = Files.createDirectory(tempDir.resolve("unix"))
        makeExecutable(unixDir, "fcg")
        makeExecutable(unixDir, "fast_clean_generator")
        makeExecutable(unixDir, "dart")
        val nonExec = unixDir.resolve("fast_clean_gen").toFile()
        nonExec.writeText("not executable")
        nonExec.setExecutable(false)

        val unixInvoker = CliInvoker(
            project = project,
            osNameProvider = { "Mac OS X" },
            envProvider = { mapOf("PATH" to unixDir.toString()) }
        )
        val unixCandidates = unixInvoker.resolveCliCandidates()
        assertEquals(
            listOf("fast_clean_generator", "fcg", "dart pub global run fast_clean_generator"),
            unixCandidates.map { it.displayName }
        )

        val winDir = Files.createDirectory(tempDir.resolve("win"))
        winDir.resolve("fcg.bat").toFile().writeText("@echo off\n")
        winDir.resolve("fast_clean_gen.cmd").toFile().writeText("@echo off\n")
        winDir.resolve("dart.exe").toFile().writeText("")

        val winInvoker = CliInvoker(
            project = project,
            osNameProvider = { "Windows 11" },
            envProvider = { mapOf("Path" to winDir.toString()) }
        )
        val winCandidates = winInvoker.resolveCliCandidates()
        assertEquals(
            listOf("fast_clean_gen", "fcg", "dart pub global run fast_clean_generator"),
            winCandidates.map { it.displayName }
        )
    }

    fun testUxHelpersUpgradeMessageNotificationCopyCommandAndFileSelection() = withTempDir { tempDir ->
        val (upgradeTitle, upgradeMsg) = CliInvoker.buildUpgradeContent("1.3.0", "Dry-Run Preview")
        assertEquals("CLI Update Required", upgradeTitle)
        assertTrue(upgradeMsg.contains("dart pub global activate fast_clean_generator"))
        assertTrue(CliInvoker.isUpgradeMessage(upgradeTitle))

        val (outdatedTitle, outdatedMsg) = CliInvoker.buildErrorDialogContent(
            failureResult(stderr = "Could not find an option named \"--json-output\"")
        )
        assertEquals("Version Mismatch", outdatedTitle)
        assertTrue(outdatedMsg.contains(CliInvoker.UPDATE_CLI_COMMAND))

        val posixCmd = CliInvoker.buildCopyableCliCommand(
            featureName = "booking",
            rootClassName = "Payment",
            jsonSchema = "{\n  \"title\": \"O'Reilly\"\n}",
            crudMethods = listOf("list", "add"),
            components = "all",
            dryRun = true,
            jsonOutput = true,
            windows = false
        )
        assertTrue(posixCmd.contains("fcg generate --headless --feature=booking --class=Payment"))
        assertTrue(posixCmd.contains("--json='{ \"title\": \"O'\\''Reilly\" }'"))
        assertTrue(posixCmd.contains("--dry-run --json-output"))

        val winCmd = CliInvoker.buildCopyableCliCommand(
            featureName = "booking",
            rootClassName = "Payment",
            jsonSchema = "{\"title\": \"O'Reilly\"}",
            crudMethods = listOf("list"),
            windows = true
        )
        assertTrue(winCmd.contains("--json='{\"title\": \"O''Reilly\"}'"))

        val pageFile = tempDir.resolve("lib/features/user/presentation/user_page.dart").toFile()
        val entityFile = tempDir.resolve("lib/features/user/domain/user_entity.dart").toFile()
        pageFile.parentFile.mkdirs()
        entityFile.parentFile.mkdirs()
        pageFile.writeText("// page")
        entityFile.writeText("// entity")

        val selected = CliInvoker.selectFilesToOpen(
            projectPath = tempDir.toString(),
            relativePaths = listOf(
                "../escape.dart",
                "lib/features/user/domain/user_entity.dart",
                "lib/features/user/presentation/user_page.dart",
                "lib/missing.dart"
            )
        )
        assertEquals(listOf(pageFile.canonicalFile, entityFile.canonicalFile), selected.map { it.canonicalFile })

        val response = CliJsonResponse(
            ok = true,
            version = "1.5.0",
            feature = "booking",
            className = "Payment",
            created = listOf("lib/a/b.dart", "lib/a/c.dart"),
            updated = listOf("lib/routes.dart"),
            skipped = listOf("lib/old.dart"),
            warnings = listOf("Skipped existing")
        )
        val notification = CliInvoker.buildNotificationContent("Generated!", response)
        assertTrue(notification.contains("Created: 2 • Updated: 1 • Skipped: 1"))
        assertTrue(notification.contains("+ lib/a/b.dart"))
        assertTrue(notification.contains("Warnings: Skipped existing"))

        val treeRoot = DryRunPreviewDialog.buildTreeRoot(response)
        assertEquals("Dry-Run Preview — booking (Payment)", treeRoot.userObject)
        assertEquals(4, treeRoot.childCount)
        assertEquals("Create (2)", treeRoot.getChildAt(0).toString())
        assertEquals("Update (1)", treeRoot.getChildAt(1).toString())
        assertEquals("Skip (1)", treeRoot.getChildAt(2).toString())
        assertEquals("Warnings (1)", treeRoot.getChildAt(3).toString())
    }

    fun testMultiStackFlagsAndCopyableCommand() {
        val invoker = CliInvoker(project)
        val candidate = CliCandidate(executablePath = "/bin/fcg", displayName = "fcg")

        val genCmd = invoker.buildCommandLine(
            projectPath = "/test/project",
            featureName = "catalog",
            rootClassName = "Category",
            jsonFilePath = "/tmp/cat.json",
            crudMethods = listOf("list", "add"),
            components = "all",
            state = "bloc",
            blocStyle = "cubit",
            candidate = candidate,
            dryRun = false,
            force = false,
            jsonOutput = true,
            useJsonFileFlag = true
        )
        assertEquals(
            listOf(
                "generate",
                "--headless",
                "--feature=catalog",
                "--class=Category",
                "--state=bloc",
                "--bloc-style=cubit",
                "--crud=list,add",
                "--json-file",
                "/tmp/cat.json",
                "--components=all",
                "--json-output"
            ),
            genCmd.parametersList.list
        )

        val initBlocCmd = invoker.buildInitCommandLine(
            projectPath = "/test/project",
            state = "bloc",
            blocStyle = "cubit",
            httpClient = "dio",
            candidate = candidate
        )
        assertEquals(
            listOf("init", "--state=bloc", "--bloc-style=cubit", "--http=dio"),
            initBlocCmd.parametersList.list
        )

        val initRiverpodCmd = invoker.buildInitCommandLine(
            projectPath = "/test/project",
            state = "riverpod",
            blocStyle = "cubit", // ignored for non-bloc
            httpClient = "dio",
            candidate = candidate
        )
        assertEquals(
            listOf("init", "--state=riverpod", "--http=dio"),
            initRiverpodCmd.parametersList.list
        )

        val copyCmd = CliInvoker.buildCopyableCliCommand(
            featureName = "catalog",
            rootClassName = "Category",
            jsonSchema = "{\"id\": 1}",
            crudMethods = listOf("list"),
            state = "bloc",
            blocStyle = "cubit",
            windows = false
        )
        assertTrue(copyCmd.contains("--state=bloc --bloc-style=cubit"))
    }

    fun testProjectStackDetectorPrecedenceAndDevDepsSafety() = withTempDir { tempDir ->
        assertEquals(StackSelection.AUTO, ProjectStackDetector.detect(tempDir.toFile()))

        // dev_dependencies must NOT trigger inference
        tempDir.resolve("pubspec.yaml").toFile().writeText(
            """
            name: demo
            dependencies:
              flutter:
                sdk: flutter
            dev_dependencies:
              flutter_bloc: ^8.1.6
              flutter_riverpod: ^2.5.1
            """.trimIndent()
        )
        assertEquals(StackSelection.AUTO, ProjectStackDetector.detect(tempDir.toFile()))

        // dependencies inference
        tempDir.resolve("pubspec.yaml").toFile().writeText(
            """
            name: demo
            dependencies:
              flutter_riverpod: ^2.5.1
            """.trimIndent()
        )
        assertEquals(StackSelection.RIVERPOD, ProjectStackDetector.detect(tempDir.toFile()))

        // fcg.yaml overrides pubspec.yaml (with comments & quotes)
        tempDir.resolve("fcg.yaml").toFile().writeText(
            """
            # project config
            schema_version: 2 # inline
            state: "bloc"
            bloc_style: 'cubit'
            http: dio
            """.trimIndent()
        )
        assertEquals(StackSelection.CUBIT, ProjectStackDetector.detect(tempDir.toFile()))
    }

    fun testMultiStackVersionGatingAndExecuteInit() = withTempDir { tempDir ->
        val candidate = CliCandidate("/bin/fcg", displayName = "fcg")

        assertFalse(CliInvoker.supportsMultiStackCli("1.5.0"))
        assertTrue(CliInvoker.supportsMultiStackCli("2.0.0"))
        assertTrue(CliInvoker.supportsMultiStackCli("2.1.0"))

        val oldInvoker = CliInvoker(
            project = project,
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v1.5.0")
                } else {
                    throw AssertionError("Should not invoke init for non-getx on CLI v1.5.0")
                }
            }
        )
        val gatedInit = oldInvoker.executeInit(
            projectPath = tempDir.toString(),
            state = "riverpod",
            httpClient = "dio",
            candidates = listOf(candidate)
        )
        assertTrue(gatedInit.requiresUpgrade)
        assertFalse(gatedInit.isSuccess)

        val gatedGen = oldInvoker.executeGenerate(
            projectPath = tempDir.toString(),
            featureName = "todo",
            rootClassName = "Task",
            jsonSchema = "{}",
            crudMethods = listOf("list"),
            state = "bloc",
            candidates = listOf(candidate)
        )
        assertTrue(gatedGen.requiresUpgrade)

        val capturedArgs = mutableListOf<List<String>>()
        val v2Invoker = CliInvoker(
            project = project,
            processRunner = { cmd, _ ->
                if (cmd.parametersList.list == listOf("--version")) {
                    successResult(stdout = "fast_clean_generator v2.0.0")
                } else {
                    capturedArgs.add(cmd.parametersList.list)
                    successResult(stdout = "initialized")
                }
            }
        )
        val okInit = v2Invoker.executeInit(
            projectPath = tempDir.toString(),
            state = "bloc",
            blocStyle = "cubit",
            httpClient = "dio",
            candidates = listOf(candidate)
        )
        assertTrue(okInit.isSuccess)
        assertEquals(
            listOf("init", "--state=bloc", "--bloc-style=cubit", "--http=dio"),
            capturedArgs.single()
        )
    }

    fun testFallbackDiscoveryWhenPathIsEmptyOnUnixAndWindows() = withTempDir { tempDir ->
        val unixHome = Files.createDirectory(tempDir.resolve("unix_home"))
        val unixPubBin = Files.createDirectories(unixHome.resolve(".pub-cache/bin"))
        val unixBin = makeExecutable(unixPubBin, "fcg")

        val unixFromHomeEnv = CliInvoker(
            project = project,
            osNameProvider = { "Mac OS X" },
            envProvider = { mapOf("PATH" to "", "HOME" to unixHome.toString()) },
            userHomeProvider = { null }
        )
        val unixCandidates = unixFromHomeEnv.resolveCliCandidates()
        assertEquals(listOf("fcg"), unixCandidates.map { it.displayName })
        assertEquals(unixBin.absolutePath, unixCandidates.single().executablePath)
        assertTrue(
            unixFromHomeEnv.buildProcessEnvironment()["PATH"].orEmpty()
                .contains(unixPubBin.toFile().path)
        )

        val unixFromUserHomeProp = CliInvoker(
            project = project,
            osNameProvider = { "Mac OS X" },
            envProvider = { emptyMap() },
            userHomeProvider = { unixHome.toString() }
        )
        assertEquals(
            listOf(unixBin.absolutePath),
            unixFromUserHomeProp.resolveCliCandidates().map { it.executablePath }
        )

        val winLocal = Files.createDirectory(tempDir.resolve("win_local"))
        val winLocalBin = Files.createDirectories(winLocal.resolve("Pub/Cache/bin"))
        val winBat = winLocalBin.resolve("fast_clean_generator.bat").toFile().apply {
            writeText("@echo off\n", StandardCharsets.UTF_8)
        }
        val winRoaming = Files.createDirectory(tempDir.resolve("win_roaming"))
        val winRoamingBin = Files.createDirectories(winRoaming.resolve("Pub/Cache/bin"))
        val winRoamingFcg = winRoamingBin.resolve("fcg.bat").toFile().apply {
            writeText("@echo off\n", StandardCharsets.UTF_8)
        }

        val winInvoker = CliInvoker(
            project = project,
            osNameProvider = { "Windows 11" },
            envProvider = {
                mapOf(
                    "PATH" to "",
                    "LOCALAPPDATA" to winLocal.toString(),
                    "APPDATA" to winRoaming.toString()
                )
            },
            userHomeProvider = { null }
        )
        val winCandidates = winInvoker.resolveCliCandidates()
        assertEquals(
            listOf(winBat.absolutePath, winRoamingFcg.absolutePath),
            winCandidates.map { it.executablePath }
        )
        val winEnvPath = winInvoker.buildProcessEnvironment()["PATH"].orEmpty()
        assertTrue(winEnvPath.contains(winLocalBin.toFile().path))
        assertTrue(winEnvPath.contains(winRoamingBin.toFile().path))
    }

    fun testSelectFilesToOpenPrioritizesV2ScreensBlocCubitAndNotifier() = withTempDir { tempDir ->
        val screen = tempDir.resolve("lib/features/orders/presentation/pages/orders_screen.dart").toFile()
        val bloc = tempDir.resolve("lib/features/orders/presentation/bloc/order_bloc.dart").toFile()
        val cubit = tempDir.resolve("lib/features/orders/presentation/cubit/order_cubit.dart").toFile()
        val notifier = tempDir.resolve("lib/features/orders/presentation/notifiers/order_notifier.dart").toFile()
        val entity = tempDir.resolve("lib/features/orders/domain/entities/order_entity.dart").toFile()
        val other = tempDir.resolve("lib/features/orders/routes/orders_routes.dart").toFile()
        listOf(screen, bloc, cubit, notifier, entity, other).forEach {
            it.parentFile.mkdirs()
            it.writeText("// file", StandardCharsets.UTF_8)
        }

        val selected = CliInvoker.selectFilesToOpen(
            projectPath = tempDir.toString(),
            relativePaths = listOf(
                "lib/features/orders/routes/orders_routes.dart",
                "lib/features/orders/domain/entities/order_entity.dart",
                "lib/features/orders/presentation/notifiers/order_notifier.dart",
                "lib/features/orders/presentation/cubit/order_cubit.dart",
                "lib/features/orders/presentation/bloc/order_bloc.dart",
                "lib/features/orders/presentation/pages/orders_screen.dart"
            )
        )
        assertEquals(
            listOf(screen, bloc, cubit, notifier, entity).map { it.canonicalFile },
            selected.map { it.canonicalFile }
        )
    }

    fun testBuildCommandLineIncludesEnrichedPathAndUnicodeProjectPath() = withTempDir { tempDir ->
        val spacedDir = Files.createDirectories(tempDir.resolve("My Flutter App (تست)"))
        val unixHome = Files.createDirectories(tempDir.resolve("home_dir"))
        val pubBin = Files.createDirectories(unixHome.resolve(".pub-cache/bin"))
        val invoker = CliInvoker(
            project = project,
            osNameProvider = { "Mac OS X" },
            envProvider = { mapOf("HOME" to unixHome.toString()) },
            userHomeProvider = { unixHome.toString() }
        )
        val cmd = invoker.buildCommandLine(
            projectPath = spacedDir.toString(),
            featureName = "orders",
            rootClassName = "Order",
            jsonFilePath = spacedDir.resolve("schema.json").toString(),
            crudMethods = listOf("list"),
            candidate = CliCandidate(pubBin.resolve("fcg").toString(), displayName = "fcg")
        )
        assertEquals(spacedDir.toFile(), cmd.workDirectory)
        assertTrue(cmd.environment["PATH"].orEmpty().contains(pubBin.toFile().path))
    }
}
