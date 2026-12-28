# Fast Clean Generator

A Dart CLI and library code generator that accelerates Flutter development by scaffolding **Clean Architecture** layers and **GetX** state management directly from JSON schemas.

[![Dart CI](https://github.com/saeidparvizi/fast_clean_generator/actions/workflows/dart.yml/badge.svg)](https://github.com/saeidparvizi/fast_clean_generator/actions/workflows/dart.yml)
[![Pub Version](https://img.shields.io/pub/v/fast_clean_generator)](https://pub.dev/packages/fast_clean_generator)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

---

## Features

- **Full Project Bootstrapping (`create`)**: Runs `flutter create` and automatically initializes Clean Architecture layers, theme, translations, and routing.
- **Core Scaffolding (`init`)**: Generates `Failure`, `ServerException`, `BaseUseCase`, `RepositoryExecutor`, `AppTheme`, `AppTranslations`, reusable widgets, and either **GetConnect** or **Dio** networking (`--http`).
- **Complete Layer Generation (`generate`)**: Produces Domain, Data, Presentation, and Route files for each feature.
- **Recursive Nested Models**: Discovers nested JSON objects and lists of maps to generate matching Entities and Models automatically.
- **Smart GetX Integration**: Emits plural list controllers, singular detail controllers, and incremental `Bindings` registration.
- **Incremental Upsert Merges**: Re-running `generate` merges new CRUD operations, routes, bindings, and models into existing files instead of clobbering them.
- **Interactive & Headless Modes**: Guided terminal prompts for local workflows plus `--headless` flags for CI/CD scripts and IDE plugins.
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

### 3. Generate a Feature (Interactive)

```sh
fcg generate
```

### 4. Generate a Feature (Headless / CI)

```sh
fcg generate --headless \
  --json=tool/schema.json \
  --feature=booking \
  --class=Payment \
  --crud=list,get,add,update,delete \
  --components=all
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
| `generate` | `--json` | `-j` | Path to a JSON file or inline JSON object string (defaults to `tool/schema.json`). |
| `generate` | `--feature` | `-f` | Feature name (e.g., `booking`, `userProfile`). Required in `--headless` mode. |
| `generate` | `--class` | `-c` | Root model class name in PascalCase (e.g., `Payment`). Required in `--headless` mode. |
| `generate` | `--crud` | `-m` | Comma-separated subset of `list,get,add,update,delete` (defaults to all in `--headless` mode). |
| `generate` | `--components` | `-o` | `all` or comma-separated subset of: `entity`, `model`, `usecase`/`usecases`, `repository`, `binding`/`bindings`, `remotedata`/`data`, `controller`, `page`, `form`, `route`. |
| `generate` | `--headless` | — | Run non-interactively without prompts (exits non-zero on validation or generation errors). |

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

For programmatic usage in Dart, see [example/example.dart](example/example.dart).

---

## Quality Assurance

- **Strict Static Analysis**: Passes `dart analyze --fatal-infos --fatal-warnings` with strict casts, strict inference, strict raw types, and `public_member_api_docs`.
- **Comprehensive Testing**: **92 tests** (~93.5% line coverage across executable `lib/` files) covering helpers, CLI commands, end-to-end subprocess runs, incremental merges, edge cases, and regression fixes.
- **Generated-Code Verification**: Offline integration tests run `dart analyze --fatal-warnings` on generated GetConnect and Dio projects (including nested objects, primitive lists, irregular plurals, multi-word camelCase features, and Dart reserved keywords).
- **CI/CD**: Automated GitHub Actions verify formatting, strict static analysis, tests, Dartdoc, and `pub publish --dry-run`.

---

## Troubleshooting & FAQ

- **`pubspec.yaml not found in current directory`**: Run `fcg init` or `fcg generate` from your Flutter project root folder.
- **`fcg: command not found`**: Ensure Dart's global bin directory (`~/.pub-cache/bin` on macOS/Linux, `%LOCALAPPDATA%\Pub\Cache\bin` on Windows) is in your `PATH`.
- **JetBrains plugin reports "Version Mismatch"**: Upgrade the global CLI with `dart pub global activate fast_clean_generator`.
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
