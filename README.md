# Fast Clean Generator

A Dart CLI and library code generator that accelerates Flutter development by scaffolding **Clean Architecture** layers and **GetX** state management directly from JSON schemas.

[![Dart CI](https://github.com/saeidparvizi/fast_clean_generator/actions/workflows/dart.yml/badge.svg)](https://github.com/saeidparvizi/fast_clean_generator/actions/workflows/dart.yml)
[![Pub Version](https://img.shields.io/pub/v/fast_clean_generator)](https://pub.dev/packages/fast_clean_generator)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

---

## Use with AI Agents (MCP + Agent Skills)

Stop letting AI coding agents hand-write inconsistent Clean Architecture boilerplate. `fast_clean_generator` integrates natively with modern coding assistants via **both** a built-in zero-dependency **MCP stdio server** (`fcg mcp`) and installable **Agent Skills & Rules** (`fcg ai-init`).

### 1. Connect the Built-in MCP Server (`fcg mcp`)

`fcg mcp` runs a pure Dart JSON-RPC 2.0 Model Context Protocol server over `stdio` (strictly JSON-RPC frames on `stdout`, diagnostics on `stderr`, zero extra dependencies).

Add it to your AI client's MCP config:

**Antigravity** (`~/.gemini/antigravity/mcp_config.json`)
```json
{
  "mcpServers": {
    "fast_clean_generator": {
      "command": "fcg",
      "args": ["mcp"]
    }
  }
}
```

**Cursor** (`.cursor/mcp.json`)
```json
{
  "mcpServers": {
    "fast_clean_generator": {
      "command": "fcg",
      "args": ["mcp"]
    }
  }
}
```

**Claude Code** (`.mcp.json`, or run `claude mcp add fast_clean_generator -- fcg mcp`)
```json
{
  "mcpServers": {
    "fast_clean_generator": {
      "command": "fcg",
      "args": ["mcp"]
    }
  }
}
```

**Windsurf** (`~/.codeium/windsurf/mcp_config.json`)
```json
{
  "mcpServers": {
    "fast_clean_generator": {
      "command": "fcg",
      "args": ["mcp"]
    }
  }
}
```

Exposed deterministic MCP tools (all validated strictly against `projectPath` to prevent path traversal):

| Tool | Key Arguments | Purpose |
| --- | --- | --- |
| `fcg_inspect_project` | `projectPath` | Reads `pubspec.yaml`, detects package name & HTTP client (`get` vs `dio`), lists `lib/features/`, and checks AI skill installation status. |
| `fcg_init_project` | `projectPath`, `httpClient`, `dryRun` | Scaffolds Clean Architecture core files, networking (`get` \| `dio`), `lib/main.dart`, and `pubspec.yaml` dependencies. |
| `fcg_generate_feature` | `projectPath`, `featureName`, `className`, `jsonSchema`, `crud`, `components`, `dryRun`, `force` | Generates or incrementally merges feature layers and returns exact created/updated/skipped POSIX file paths. |
| `fcg_setup_ai_skills` | `projectPath`, `targets`, `dryRun`, `force` | Installs or updates Agent Skill, Cursor rule, `AGENTS.md`, and Copilot instructions. |

### 2. Install Agent Skills & Rules (`fcg ai-init`)

Run **one command** inside your Flutter project:

```sh
fcg ai-init
```

`fcg ai-init` installs clean, idempotent instructions teaching Antigravity, Claude Code, Codex, Gemini CLI, Cursor, and GitHub Copilot to use `fcg mcp` tools and the headless CLI:

| Target | Generated File | Behavior |
| --- | --- | --- |
| `skill` | `.agents/skills/fast-clean-architecture/SKILL.md` | Open Agent Skills YAML frontmatter + `fcg mcp` and CLI workflows. |
| `cursor` | `.cursor/rules/fast-clean-architecture.mdc` | Cursor MDC rule scoped to `lib/**/*.dart`. |
| `agents` | `AGENTS.md` | Marker-guarded section (`BEGIN`/`END FAST_CLEAN_GENERATOR`); preserves existing content. |
| `copilot` | `.github/copilot-instructions.md` | Marker-guarded section; preserves existing content. |

Install only specific targets, preview without writing, or request machine-readable JSON:

```sh
fcg ai-init --target=skill,cursor --dry-run --json-output
```

### 3. Headless CLI Fallback (`--headless --json-output`)

When not connected over MCP (or in CI pipelines), agents preview and generate features deterministically using UTF-8 schema files and structured JSON output:

```sh
# 1. Preview without touching disk
fcg generate --headless --feature=todo --class=Task --crud=list,get,add,update,delete --json-file=tool/schema.json --dry-run --json-output

# 2. Generate cleanly
fcg generate --headless --feature=todo --class=Task --crud=list,get,add,update,delete --json-file=tool/schema.json --json-output
```

Every `--json-output` response emits a single valid JSON object to `stdout` (zero ANSI escape codes or banner noise) on both success and failure:

```json
{
  "ok": true,
  "version": "1.5.0",
  "command": "generate",
  "dryRun": false,
  "feature": "todo",
  "className": "Task",
  "created": ["lib/features/todo/domain/entities/task_entity.dart"],
  "updated": ["lib/core/routes/app_routes.dart"],
  "skipped": [],
  "warnings": [],
  "error": null
}
```

On failure, `ok` is `false`, `error` contains `{"code": "...", "message": "..."}`, and the process exits with code `1`.

---

## Features

- **Full Project Bootstrapping (`create`)**: Runs `flutter create` and automatically initializes Clean Architecture layers, theme, translations, and routing.
- **Core Scaffolding (`init`)**: Generates `Failure`, `ServerException`, `BaseUseCase`, `RepositoryExecutor`, `AppTheme`, `AppTranslations`, reusable widgets, and either **GetConnect** or **Dio** networking (`--http`).
- **Built-in MCP Stdio Server (`mcp`)**: Zero-dependency JSON-RPC 2.0 server exposing `fcg_inspect_project`, `fcg_init_project`, `fcg_generate_feature`, and `fcg_setup_ai_skills` with strict schemas and path-traversal protection.
- **Universal AI Onboarding (`ai-init`)**: Installs Agent Skill, Cursor MDC rule, `AGENTS.md`, and Copilot instructions in one command.
- **Complete Layer Generation (`generate`)**: Produces Domain, Data, Presentation, and Route files for each feature.
- **Recursive Nested Models**: Discovers nested JSON objects and lists of maps to generate matching Entities and Models automatically.
- **Smart GetX Integration**: Emits plural list controllers (including `get`, `add`, `update`, and `delete`), singular detail controllers, and incremental `Bindings` registration.
- **Safe Incremental Upsert Merges**: Re-running `generate` merges new CRUD operations, routes, bindings, and models into existing files. Existing non-incremental files (entities, models, use cases, pages, dialogs, forms) are skipped with a warning unless `--force` is passed.
- **Dry-Run & Machine-Readable Modes**: `--dry-run`, `--force`, `--json-file`, `--json-output`, and `--headless` power AI agents, CI/CD scripts, and IDE plugins.
- **Reserved Keyword & Edge-Case Safety**: Escapes Dart reserved keywords (e.g., `class` → `classValue`), keeps `AppRoutes` and `*_routes.dart` consistent across irregular plurals and multi-word names, and uses `package:path` for cross-platform paths.

---

## Android Studio & IntelliJ Plugin (GUI)

Prefer a graphical interface? Use the companion **Fast Clean Generator** plugin inside Android Studio or IntelliJ IDEA:

1. **Install**: Open **Settings > Plugins > Marketplace** and search for `Fast Clean Generator`.
2. **Use**: Right-click a folder (e.g., `lib/features`) and choose **Clean Architecture > Full Feature** (or Entity/Model/Repository/Controller only).
3. **Configure**: Enter your feature name, root class, JSON schema, CRUD operations, and desired components.

> Note: The plugin invokes the globally activated CLI (`fast_clean_generator` / `fcg`). Keep your global CLI updated with `dart pub global activate fast_clean_generator`.

---

## Installation

Activate the CLI globally:

```sh
dart pub global activate fast_clean_generator
```

Two command aliases are installed: `fcg` and `fast_clean_gen`.

To verify the installation:

```sh
fcg --version
```

---

## Quick Start

### 1. Create a New Flutter Project

```sh
fcg create my_awesome_app --org com.example
```

### 2. Initialize an Existing Flutter Project

Run this from your Flutter project root (where `pubspec.yaml` lives):

```sh
# Default GetConnect networking
fcg init

# Or Dio networking
fcg init --http=dio
```

Existing core files are skipped automatically to protect custom code. Only `lib/main.dart` is updated to wire `GetMaterialApp`, themes, translations, and routes.

### 3. Install AI Agent Skill & Rules

```sh
fcg ai-init
```

### 4. Generate a Feature (Interactive)

```sh
fcg generate
```

### 5. Generate a Feature (Headless / CI / AI)

```sh
fcg generate --headless \
  --json-file=tool/schema.json \
  --feature=booking \
  --class=Payment \
  --crud=list,get,add,update,delete \
  --components=all \
  --json-output
```

Inline JSON is also supported:

```sh
fcg generate --headless \
  --json='{"id": 1, "title": "Ship release", "is_completed": false}' \
  --feature=todo \
  --class=Task \
  --crud=list,get,add \
  --components=entity,model,usecase
```

---

## CLI Commands & Flags Reference

| Command | Option / Flag | Alias | Description |
| --- | --- | --- | --- |
| *(global)* | `--version` | `-v` | Print the installed version of `fast_clean_generator`. |
| *(global)* | `--help` | `-h` | Show usage help for the CLI or a subcommand. |
| `create <name>` | `--org` | `-o` | Organization identifier in reverse domain notation (e.g., `com.example`). |
| `init` | `--http` | `-n` | Networking client: `get` (default) or `dio`. |
| `mcp` | — | — | Start the built-in MCP JSON-RPC 2.0 server over `stdio` (`stdout` strictly reserved for protocol frames). |
| `ai-init` | `--target` | — | Comma-separated targets: `all` (default), `skill`, `cursor`, `copilot`, `agents`. |
| `ai-init` | `--dry-run` | — | Preview files that would be created, updated, or skipped without writing. |
| `ai-init` | `--force` | — | Overwrite existing standalone AI files (`SKILL.md`, `.cursor/rules/*.mdc`). |
| `ai-init` | `--json-output` | — | Emit a single valid JSON object to `stdout` without ANSI codes. |
| `generate` | `--json` | `-j` | Path to a JSON file or inline JSON object string (defaults to `tool/schema.json`). Mutually exclusive with `--json-file`. |
| `generate` | `--json-file` | — | Read the JSON schema strictly from a UTF-8 file path. Mutually exclusive with `--json`. |
| `generate` | `--feature` | `-f` | Feature name (e.g., `booking`, `userProfile`). Required in `--headless` / `--json-output` mode. |
| `generate` | `--class` | `-c` | Root model class name in PascalCase (e.g., `Payment`). Required in `--headless` / `--json-output` mode. |
| `generate` | `--crud` | `-m` | Comma-separated subset of `list,get,add,update,delete` (defaults to all in `--headless` mode). |
| `generate` | `--components` | `-o` | `all` or comma-separated subset of: `entity`, `model`, `usecase`/`usecases`, `repository`, `binding`/`bindings`, `remotedata`/`data`, `controller`, `page`, `form`, `route`. |
| `generate` | `--headless` | — | Run non-interactively without prompts (exits non-zero on validation or generation errors). |
| `generate` | `--dry-run` | — | Validate inputs and report planned creations, updates, and skips without writing to disk. |
| `generate` | `--force` | — | Overwrite existing non-incremental generated files (`false` skips them safely while continuing incremental merges). |
| `generate` | `--json-output` | — | Emit a single valid JSON object to `stdout` (no ANSI codes or banner) on both success and failure. |

---

## Generated Structure

```text
lib/
├── core/
│   ├── data/network/    # ApiProvider (GetConnect or Dio)
│   ├── exceptions/      # Failure & ServerException
│   ├── helpers/         # ApiHelper
│   ├── routes/          # app_pages.dart & app_routes.dart
│   ├── theme/           # AppColors & AppTheme
│   ├── translations/    # AppTranslations & en_us.dart
│   ├── use_case/        # BaseUseCase & NoParams
│   ├── utils/           # RepositoryExecutor & Utils
│   └── widgets/         # AppAppbar & AppInput
└── features/your_feature/
    ├── data/
    │   ├── data_sources/ # Remote API implementations
    │   ├── models/       # JSON serialization (fromJson / toJson / fromJsonList)
    │   └── repositories/ # Repository implementations
    ├── domain/
    │   ├── entities/     # Business entities (Equatable)
    │   ├── repositories/ # Abstract interfaces
    │   └── usecases/     # Single-responsibility CRUD use cases
    ├── presentation/
    │   ├── bindings/     # GetX dependency injection
    │   ├── controllers/  # Plural & singular GetX controllers
    │   ├── pages/        # List, detail, add, and edit screens
    │   └── widgets/      # Smart form & delete confirmation dialog
    └── routes/           # Feature route definitions
```

---

## Example JSON Schema

Save this as `tool/schema.json` (see [example/tool/schema.json](example/tool/schema.json)):

```json
{
  "id": 1,
  "title": "Complete Clean Architecture Project",
  "description": "Generate all layers using fast_clean_generator",
  "is_completed": false,
  "priority": "high",
  "due_date": "2024-12-31"
}
```

For programmatic usage in Dart (including `dryRun` and `GenerationResult`), see [example/example.dart](example/example.dart).

---

## Quality Assurance

- **Strict Static Analysis**: Passes `dart analyze --fatal-infos --fatal-warnings` with strict casts, strict inference, strict raw types, and `public_member_api_docs`.
- **Comprehensive Parallel Testing**: **122 tests** running safely in parallel (no `dart_test.yaml` serial workaround), covering helpers, CLI commands, interactive `stdin` flows, AI templates/markers, MCP JSON-RPC 2.0 protocol and subprocess E2E tests, incremental merges, edge cases, and regression fixes.
- **Generated-Code Verification**: Offline integration tests run `dart analyze --fatal-warnings` on generated GetConnect and Dio projects (including `update` CRUD, nested objects, primitive lists, irregular plurals, multi-word camelCase features, and Dart reserved keywords).
- **Cross-Platform CI/CD**: Automated GitHub Actions run formatting, strict static analysis, and parallel tests on `ubuntu-latest`, `macos-latest`, and `windows-latest`, plus `dart doc --dry-run` and `dart pub publish --dry-run` on `ubuntu-latest`.

---

## Troubleshooting & FAQ

- **`pubspec.yaml not found in current directory`**: Run `fcg init` or `fcg generate` from your Flutter project root folder.
- **`fcg: command not found`**: Ensure Dart's global bin directory (`~/.pub-cache/bin` on macOS/Linux, `%LOCALAPPDATA%\Pub\Cache\bin` on Windows) is in your `PATH`.
- **JetBrains plugin reports "Version Mismatch"**: Upgrade the global CLI with `dart pub global activate fast_clean_generator`.
- **Existing entity/model skipped during regeneration**: By default (`--force` not set), `fcg generate` preserves existing non-incremental files and emits a warning. Pass `--force` to overwrite them intentionally.
- **Empty list or nested fields in generated forms**: Nested objects and lists are intentionally preserved from `initialData` on submit rather than rendered as plain text inputs.

---

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

---

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.

---

## Support

If this tool saves you time, consider giving it a star on [GitHub](https://github.com/saeidparvizi/fast_clean_generator)!

Developed with care by [Saeid Parvizi](https://github.com/saeidparvizi)
