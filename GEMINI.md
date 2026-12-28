# GEMINI.md — fast_clean_generator

Operational guidelines and architectural contract for Antigravity/Gemini agents working on **`fast_clean_generator`** v2.0.0 (Multi-Stack Flutter/Dart Clean Architecture CLI, MCP server, and JetBrains plugin supporting **GetX**, **BLoC/Cubit**, and zero-codegen **Riverpod**).

---

## 1. Architecture Map

```text
.
├── bin/
│   └── fast_clean_generator.dart       # CLI entrypoint (`fast_clean_gen` / `fcg`) using package:args CommandRunner
├── lib/
│   ├── fast_clean_generator.dart       # Public library barrel (exports GeneratorEngine, GenerateOptions, GenerationResult, StackConfig, blueprint IR, exceptions)
│   └── src/
│       ├── generate_code.dart          # Core orchestrator (`GeneratorEngine`): StackConfig -> SchemaParser -> StrategyRegistry -> FilePlanExecutor
│       ├── blueprint/                  # Intermediate Representation (IR) & config
│       │   ├── stack_config.dart            # StateType/HttpClientType/RouterType/DiType/BlocStyle, StackConfig, zero-dep fcg.yaml parser/writer, precedence resolver
│       │   ├── feature_blueprint.dart       # Immutable FieldBlueprint, ModelBlueprint, FeatureBlueprint
│       │   └── schema_parser.dart           # Single-pass schema validator & FeatureBlueprint builder
│       ├── strategies/                 # Multi-stack Strategy Pattern
│       │   ├── generated_file_plan.dart     # GeneratedFilePlan & FilePlanExecutor (dry-run, force, mergeable)
│       │   ├── state_strategy.dart          # StateManagementStrategy interface
│       │   ├── router_strategy.dart         # RouterStrategy interface
│       │   ├── http_strategy.dart           # HttpStrategy interface
│       │   ├── strategy_registry.dart       # Resolves concrete strategies from StackConfig
│       │   ├── shared/                      # State-agnostic Domain, Data, Http, GoRouter, and pure-Flutter UI generators
│       │   ├── getx/                        # GetxStateStrategy & GetxRouterStrategy (100% v1.x compatible)
│       │   ├── bloc/                        # BlocStateStrategy (Dart 3 sealed events/states, Bloc/Cubit) & get_it DI generator
│       │   └── riverpod/                    # RiverpodStateStrategy (zero-codegen AsyncNotifier + pure Provider DI)
│       ├── commands/                   # CLI subcommands
│       │   ├── ai_init_command.dart         # `fcg ai-init [--target] [--state] [--dry-run] [--force] [--json-output]`
│       │   ├── create_project_command.dart  # `fcg create <name> [--org]`
│       │   ├── init_project_command.dart    # `fcg init [--state] [--http] [--router] [--bloc-style]`
│       │   ├── generate_code_command.dart   # `fcg generate` (interactive, `--headless`, `--state`, `--http`, `--router`, `--bloc-style`, `--dry-run`, `--force`, `--json-file`, `--json-output`)
│       │   └── mcp_command.dart             # `fcg mcp` (zero-dependency JSON-RPC 2.0 stdio server)
│       ├── exceptions/
│       │   └── generator_exception.dart     # `GeneratorException`, `ProjectException`, `JsonSchemaException`, `GenerationException`
│       ├── models/
│       │   ├── generate_options.dart        # `GenerateOptions` component toggle + `dryRun`/`force` DTO
│       │   └── generation_result.dart       # `GenerationResult` (`createdFiles`, `updatedFiles`, `skippedFiles`, `warnings`, `dryRun`)
│       ├── helpers/                    # Shared pure/IO utilities
│       │   ├── cli_io.dart                  # Injectable `CliIO` stdin/stdout/stderr/exitCode adapter
│       │   ├── file_helpers.dart            # Safe file writer, `ensureImportOnce`, and `toPosixPath`
│       │   ├── json_helpers.dart            # `loadJson`, strict UTF-8 `loadJsonFile`, and recursive `collectClasses`
│       │   ├── json_output.dart             # Standardized `--json-output` envelope and error code mapping
│       │   ├── naming_helpers.dart          # Case conversion, keyword escaping, pluralization, ID detection, Dart type mapping
│       │   ├── project_helpers.dart         # `pubspec.yaml` project name detection (`workingDirectory`-aware)
│       │   └── terminal_style.dart          # ANSI terminal styling helpers
│       ├── mcp/                        # Built-in MCP stdio server (zero extra dependencies)
│       │   ├── mcp_path_guard.dart          # Lexical + symlink path-traversal guard
│       │   ├── mcp_server.dart              # JSON-RPC 2.0 stdio loop and protocol dispatch
│       │   └── mcp_tools.dart               # 4 stack-aware MCP tools (`inspect`, `init`, `generate`, `setup_ai_skills`)
│       └── generators/                 # Core & GetX template builders + stack-aware AI templates
│           ├── ai_templates.dart            # Agent Skill (`SKILL.md`), Cursor `.mdc`, and marker-guarded `AGENTS.md` / Copilot templates
│           ├── core_generators.dart         # Core scaffolding (`Failure`, `ServerException`, `BaseUseCase`, `ApiProvider`/`ApiHelper`, theme, i18n, `main.dart`)
│           ├── entity_generator.dart        # Domain entities (`Equatable`)
│           ├── model_generator.dart         # Data models (`fromJson`/`toJson`/`fromJsonList`)
│           ├── usecase_generator.dart       # Domain CRUD use cases (`dartz` `Either`)
│           ├── repository_generator.dart    # Domain repository interfaces (pure builder + incremental upsert)
│           ├── repository_impl_generator.dart # Data repository implementations (pure builder + incremental upsert)
│           ├── remote_data_generator.dart   # Remote data sources (GetConnect/Dio via `ApiProvider` & `ApiHelper`)
│           ├── bindings_generator.dart      # GetX `Bindings` (incremental upsert)
│           ├── controller_generator.dart    # GetX list (plural, incl. `update`) & single controllers (incremental upsert)
│           ├── page_generator.dart          # List & single-item screens
│           ├── add_page_generator.dart      # Add screen
│           ├── edit_page_generator.dart     # Edit screen
│           ├── form_generator.dart          # Reusable form widget (bool switches, date pickers, numeric validation)
│           ├── delete_dialog_generator.dart # Confirmation dialog + helper function
│           ├── route_generator.dart         # Feature `*_routes.dart` (incremental upsert)
│           ├── app_pages_generator.dart     # Core `lib/core/routes/app_pages.dart` updater
│           └── generate_app_routes.dart     # Core `lib/core/routes/app_routes.dart` updater
├── test/                               # Parallel-safe unit, integration, CLI, AI-init, and generated-code analysis tests
├── example/                            # Usage documentation, sample `tool/schema.json`, and programmatic example
├── .github/workflows/
│   ├── dart.yml                        # Cross-platform GitHub Actions CI matrix (`ubuntu`, `macos`, `windows`)
│   └── plugin.yml                      # JetBrains plugin Gradle test & build workflow
└── idea_plugin/                        # Companion IntelliJ / Android Studio plugin (Kotlin/Gradle — `GeneralCommandLine`, `--json-file`, Dry-Run Preview, `fcg ai-init`)
```

---

## 2. CLI Stability Contract (Zero Breaking Changes)

All changes MUST remain **100% backwards-compatible**:

- **Binaries** (`pubspec.yaml` `executables:`): `fast_clean_gen` and `fcg` → `bin/fast_clean_generator.dart`.
- **Subcommands**:
  - `create <project_name>` with `--org` / `-o`
  - `init` with `--http` / `-n` (`get` | `dio`, default: `get`)
  - `ai-init` with:
    - `--target` (`all` [default], `skill`, `cursor`, `copilot`, `agents`; comma-separated)
    - `--dry-run`, `--force`, `--json-output`
  - `mcp` (newline-delimited JSON-RPC 2.0 stdio server; `stdout` strictly reserved for protocol frames)
  - `generate` with:
    - `--json` / `-j` (file path or inline JSON object string; defaults to `tool/schema.json`)
    - `--json-file` (UTF-8 JSON file path; mutually exclusive with `--json`)
    - `--feature` / `-f` (camelCase feature name, e.g., `booking`)
    - `--class` / `-c` (PascalCase root class name, e.g., `Payment`)
    - `--crud` / `-m` (comma-separated subset of `list,get,add,update,delete`)
    - `--components` / `-o` (`all` or comma-separated: `entity`, `model`, `usecase`/`usecases`, `repository`, `binding`/`bindings`, `remotedata`/`data`, `controller`, `page`, `form`, `route`)
    - `--headless` (non-interactive flag; keep exact flag name and `args` error text `"Could not find an option named \"--headless\""` compatible with the JetBrains plugin version check)
    - `--dry-run` (preview planned file changes without writing to disk)
    - `--force` (overwrite existing non-incremental files; default `false` skips them safely while continuing incremental merges)
    - `--json-output` (emit a single valid JSON object to `stdout` with no ANSI codes or banner on both success and failure)
- **Public Dart API** (`lib/fast_clean_generator.dart`): Preserve `GeneratorEngine`, `GenerateOptions`, `GenerationResult`, `GeneratorException`, `ProjectException`, `JsonSchemaException`, and `GenerationException` signatures and default values.
- **Generated Output Paths**: Keep `lib/core/...` and `lib/features/<feature>/{domain,data,presentation,routes}/...` directory layouts intact.
- **Exit Codes**: `0` for success; non-zero (`1`) for usage, validation, project, JSON, or generation failures.
- **Versioning**: Never bump `version` in `pubspec.yaml` or run `git commit`, `git push`, `git tag`, or `dart pub publish` (only `--dry-run`) unless explicitly requested.

---

## 3. Coding, Documentation & Testing Standards

### Dart/Flutter Style
- Follow `analysis_options.yaml` (`package:lints/recommended.yaml` + strict rules + `public_member_api_docs`).
- Format every file with `dart format .`.
- Always use `package:path` (`p.join`, `p.normalize`, `p.basename`) for **filesystem** paths so macOS, Linux, and Windows behave identically.
- Keep Dart `package:` import URIs, generated URL paths, and `GenerationResult` / `--json-output` paths strictly POSIX (`/`).
- Avoid adding new runtime dependencies to `pubspec.yaml` (keep the CLI lightweight: `path`, `json_annotation`, `args` only).
- Do not leave dead/commented-out code inside generators.

### Generated Code Quality Bar
- Every file emitted by a generator must:
  - Have zero unused, duplicate, or invalid imports.
  - Compile cleanly under Dart 3 null-safety with no deprecated APIs.
  - Escape Dart reserved keywords (e.g., `class` → `classValue`, `default` → `defaultValue`) in identifiers, fields, and local variables.
  - Keep `AppRoutes` constants, `*_routes.dart` variable names, `app_pages.dart` spreads, and screen references 100% consistent across single-word, multi-word, and irregular-plural class/feature names.
  - Be cleanly formatted and pass syntax verification (and `dart analyze` when validated against stub/real Flutter dependencies).

### Dartdoc (`///`)
- Document all public libraries, classes, constructors, methods, getters, fields, and top-level functions in `lib/`.
- Follow Effective Dart rules:
  - Use `///` only (never `/** ... */`).
  - Start with a concise single-sentence summary ending in a period.
  - Use noun phrases for properties, `"Whether ..."` for booleans, and third-person verbs for functions/methods.
  - Never use Javadoc tags (`@param`, `@return`, `@throws`); use `[symbol]` links for in-scope identifiers and backticks for literals/keywords.
  - Place doc comments before `@override` annotations.
  - Label every fenced code block (e.g., ```` ```dart ````, ```` ```sh ````).

### Testing
- Mirror `lib/` under `test/` with `*_test.dart` files using `package:test`.
- Test filesystem operations strictly inside `Directory.systemTemp` using injected `workingDirectory` and `CliIO` — never mutate process-global `Directory.current` or `exitCode` so `dart test` runs safely in parallel (no `dart_test.yaml` needed).
- Cover happy paths, incremental merges, reserved keywords, multi-level nesting, invalid inputs, missing `pubspec.yaml`, cross-platform paths, exit codes, interactive `stdin` flows, AI templates/markers, `--dry-run`/`--force`/`--json-file`/`--json-output`, and generated-code validity.
- Target **≥ 95%** line coverage across `lib/`.

---

## 4. Pre-Release Verification Gates

Run these commands sequentially before handing off or releasing:

```sh
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos --fatal-warnings
dart test
dart doc --dry-run
dart pub publish --dry-run
```

Confirm:
- Formatting reports `0 changed`.
- Static analysis reports `No issues found!`.
- All unit, integration, CLI, AI-init, and generated-code verification tests pass in parallel.
- `dart doc --dry-run` reports `0 warnings and 0 errors`.
- `dart pub publish --dry-run` reports `Package has 0 warnings.` and does NOT include internal files (`GEMINI.md`, `idea_plugin/`, `coverage/`, `build/`).

---

## 5. JetBrains Plugin Synchronization Checklist (`idea_plugin/`)

The `idea_plugin/` module wraps the CLI via `CliInvoker.kt` and `GenerateFeatureDialog.kt`. Whenever modifying CLI behavior, verify every item below (read-only audit unless plugin build/verification is explicitly in scope):

- [ ] Subcommand name `generate` and global entrypoints (`dart pub global run fast_clean_generator`, `fcg`) still match `CliInvoker.kt`.
- [ ] All flags sent by the plugin (`--headless`, `--feature`, `--class`, `--crud`, `--json`, `--components`) preserve exact names and semantics.
- [ ] All component values emitted by `GenerateFeatureDialog.kt` (`all`, `entity`, `model`, `usecase`, `repository`, `data`, `binding`, `controller`, `page`, `form`, `route`) remain supported.
- [ ] All CRUD values (`list`, `get`, `add`, `update`, `delete`) remain supported.
- [ ] Non-zero exit codes accurately reflect generation failures so the plugin never displays a false "Success" dialog.
- [ ] Generated file paths still live under the project root so `VfsUtil.markDirtyAndRefresh` picks up changes.
- [ ] Version in `pubspec.yaml` and `idea_plugin/build.gradle.kts` (`version` & `pluginConfiguration.version`) stay synchronized at release time.
- [ ] `plugin.xml` description and `CliInvokerTest.kt` assertions match current CLI capabilities.

---

## 6. Repository Hygiene

- Keep `GEMINI.md`, `MARATHON_HANDOFF.md`, `V2_MARATHON_HANDOFF.md`, `idea_plugin/`, `coverage/`, `doc/`, and `build/` listed in `.pubignore` so they are excluded from `pub.dev` archives. Never add `test/` to `.pubignore`.
- Never commit secrets, tokens, or IDE build artifacts.
- Never run destructive git commands or publish commands automatically.
