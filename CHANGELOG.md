## 2.0.2

### Fixed
- **Nested `Entity` Serialization (`Model.fromEntity` & Safe `toJson`)**: Added recursive `factory <Name>Model.fromEntity(<Name>Entity entity)` constructors, updated `toJson()` to safely serialize both `NestedModel` and raw `NestedEntity` instances via Dart 3 pattern matching (zero `TypeError`), and updated GetX, BLoC/Cubit, and Riverpod `add`/`update` mutation payloads to call `<Name>Model.fromEntity(...).toJson()` so `Dio`/`GetConnect` never throw `JsonUnsupportedObjectError`.
- **Runtime JSON Coercion & Key Safety**: Coerced `double` / `int` fields and numeric lists safely (`(json['k'] as num?)?.toDouble()` / `.toInt()`), promoted mixed `[int, double]` lists to `List<double>` and heterogeneous lists to `List<dynamic>`, wrapped nested `Map` / `fromJsonList` entries with `Map<String, dynamic>.from(...)`, sanitized non-alphanumeric characters in `toSnakeFromKey` (preserving leading `_`), and rejected empty-identifier nested keys with `JsonSchemaException`.
- **`flutter_lints 6.0.0` Zero-Info Compliance**: Renamed `BaseUseCase<Type, Params>` to `BaseUseCase<T, Params>`, switched `RepositoryImpl` to `required this.executor,`, and removed unnecessary `\"` escapes in GetX `DeleteDialog`.
- **DI Merge Guard**: Replaced substring checks with word-boundary regex (`\b<param>\s*:`) in GetX `BindingGenerator` and `get_it` DI merging so `subOrdersUseCase:` never suppresses `ordersUseCase:`.
- **MCP `stdout` Isolation**: Wrapped `McpCommand` execution in `runZoned` redirecting stray `print()` calls to diagnostics (`stderr`) so `stdout` carries strictly valid JSON-RPC frames.
- **JetBrains / Android Studio Plugin Reliability**: Fixed modal `Preview (Dry Run)` callback hang (`ModalityState.current()`), added `user.home` fallback + enriched `PATH` injection into `GeneralCommandLine` for GUI launches, moved `ProjectStackDetector.detect` and `selectFilesToOpen` off EDT, switched CLI actions to cancelable `Task.Backgroundable` with 60s kill-on-timeout, removed `deleteOnExit()` leaks, prioritized v2 files (`_screen`, `_bloc`, `_cubit`, `_notifier`), and HTML-escaped preview version strings.

### Changed
- Synchronized the multi-stack + AI-Native SEO `<description>` across `idea_plugin/src/main/resources/META-INF/plugin.xml` and `idea_plugin/build.gradle.kts`, and removed `MARATHON_HANDOFF.md` from the repository and `.pubignore`.

## 2.0.1

### Fixed
- **Riverpod 3 Compatibility & Provider Naming**: Replaced removed `state.valueOrNull` calls in `AsyncNotifier` mutations with `ref.invalidateSelf()` (returning `Future<String?>` and calling `context.pop()` in Add/Edit screens so watching screens auto-refresh), and renamed `apiProviderProvider` to `apiClientProvider`.
- **BLoC / Cubit `part` / `part of` & Conditional Reload**: Moved generated `*_event.dart` and `*_state.dart` into canonical `part` / `part of` directives inside `*_bloc.dart` (and `*_state.dart` inside `*_cubit.dart`) so screens only import the BLoC/Cubit library, and replaced unconditional reloads after `await context.push(...)` with `final changed = await context.push<bool>(...); if (changed == true && context.mounted)`.
- **GoRouter Web-Refresh Safety**: Added a missing-data fallback view (message + Back button) in BLoC/Cubit and Riverpod `Edit*Screen` widgets when `initialItem == null` (e.g., after a browser refresh drops `state.extra`).

## 2.0.0

### Added
- **Multi-Stack Clean Architecture Engine (`--state getx|bloc|riverpod`)**:
  - **`getx` (default)**: 100% backward compatible with v1.x (`GetxController`, `Bindings`, `GetPage`, `GetConnect` or `Dio`).
  - **`bloc` (`flutter_bloc` + `get_it` + `go_router`)**: Dart 3 `sealed class` Events and States extending `Equatable`, optional `--bloc-style cubit` lightweight Cubit mode, `BlocProvider`/`BlocConsumer` screens with exhaustive `switch (state)` rendering, idempotent `injection_container.dart` + `*_injection.dart` DI registration, and zero `package:get/` imports.
  - **`riverpod` (`flutter_riverpod` + `go_router`)**: Zero-codegen `AsyncNotifier<List<Entity>>` with immutable `AsyncValue` transitions, pure `Provider` dependency graph (`core_providers.dart` + `*_providers.dart`), `FutureProvider.autoDispose.family` detail providers, `ConsumerWidget` screens, and zero `build_runner`, `package:get/`, or `package:get_it/` dependencies.
- **Shared `GoRouterStrategy`**: Standalone `AppRoutes`, feature `List<RouteBase>` exports, and regex-safe incremental merging into `lib/core/routes/app_router.dart` shared by BLoC/Cubit and Riverpod.
- **Unified Intermediate Representation (`FeatureBlueprint`) & Strategy Pattern**:
  - Parsed once via `SchemaParser` into immutable `FieldBlueprint`, `ModelBlueprint`, and `FeatureBlueprint` models.
  - Orchestrated through `StateManagementStrategy`, `RouterStrategy`, `HttpStrategy`, `StrategyRegistry`, `GeneratedFilePlan`, and `FilePlanExecutor`.
  - Shared state-agnostic Domain (`Entity`, `UseCase`, `Repository`), Data (`Model`, `RepositoryImpl`, constructor-injected `RemoteDataImp` for non-GetX stacks), and pure-Flutter callback-based UI (`FormWidget`, `DeleteDialog`, `Utils`) generators.
- **`fcg.yaml` Project Configuration & Auto-Detection**:
  - Zero-dependency flat YAML reader/writer (`schema_version`, `state`, `http`, `router`, `di`, optional `bloc_style`).
  - Deterministic resolution precedence: CLI flags > `fcg.yaml` > `pubspec.yaml` dependency inference (`flutter_bloc` -> `bloc`, `flutter_riverpod` -> `riverpod`, `get` -> `getx`) > GetX default.
  - Strict cross-field validation (rejects `get_connect`, `router: getx`, or `di: getx` outside GetX).
- **New CLI Flags**: Added `--state`, `--http` (`dio`, `get`, `get_connect`), `--router` (`getx`, `go_router`), and `--bloc-style` (`bloc`, `cubit`) across `fcg init` and `fcg generate`, plus `--state` on `fcg ai-init`.
- **Stack-Aware `fcg ai-init` & `fcg mcp`**:
  - `fcg_inspect_project` now returns `stateManagement`, `httpClient`, `router`, `di`, `blocStyle`, `configSource`, and `hasFcgConfig`.
  - `fcg_init_project`, `fcg_generate_feature`, and `fcg_setup_ai_skills` accept optional `state`, `httpClient`, `router`, and `blocStyle` arguments.
  - `SKILL.md`, Cursor `.mdc`, `AGENTS.md`, and Copilot instructions adapt automatically via `strategy.buildAiSkillGuidance()`.
- **JetBrains / Android Studio Plugin v2.0.0**:
  - Added `ProjectStackDetector` (`fcg.yaml` / `pubspec.yaml`) and auto-selected **State Management** dropdown in `GenerateFeatureDialog`.
  - Added **Initialize Clean Architecture (`fcg init`)** IDE action with compatible HTTP client gating.
  - Passed `--state` and `--bloc-style` safely with v2.0.0 CLI version gating and verified compatibility via IntelliJ Plugin Verifier against `IC-243.21565.193`.

### Changed
- Optimized `pubspec.yaml` `description` and `topics` (`clean-architecture`, `flutter`, `bloc`, `riverpod`, `code-generation`) for multi-stack discovery.
- Public library barrel (`lib/fast_clean_generator.dart`) now also exports `StackConfig`, stack enums, and blueprint IR classes without removing any v1.x exports.

### Fixed
- Eliminated `package:get/` coupling from non-GetX `RemoteData`, `Utils`, `DeleteDialog`, and translation templates.
- Fixed constructor-body regex matching in incremental BLoC/Cubit merges for `super(const Initial())` syntax.

### Compatibility
- **Zero breaking changes** for v1.x GetX projects: omitting `--state` without `fcg.yaml` or BLoC/Riverpod dependencies keeps GetX defaults intact.

## 1.5.0

### Added
- **Built-in Zero-Dependency MCP Stdio Server (`fcg mcp`)**: Implements standard Model Context Protocol JSON-RPC 2.0 over newline-delimited `stdio` using only Dart core libraries (`dart:convert`, `dart:io`) and existing generator code — no heavy third-party dependencies.
  - Supports `initialize` (negotiates MCP protocol version, returns `serverInfo: { name: "fast_clean_generator", version: "1.5.0" }`, `capabilities: { tools: {} }`), silent `notifications/initialized`, `ping`, `tools/list` (strict JSON Schemas with `additionalProperties: false`), and `tools/call` (returns MCP `content` + `isError`).
  - Strictly isolates `stdout` to JSON-RPC 2.0 frames (zero banners, logs, or ANSI codes); routes all diagnostics to `stderr`.
  - Handles malformed JSON (`-32700`), invalid UTF-8 lines (`-32700`), invalid requests (`-32600`), unknown methods (`-32601`), and invalid params / unknown tools (`-32602`) without crashing the server loop.
  - Exposes 4 deterministic tools with lexical and symlink path-traversal protection:
    - `fcg_inspect_project`: Reads `pubspec.yaml`, detects package name and HTTP client (`get` vs `dio`), lists existing `lib/features/`, and reports installed AI skill/rule status.
    - `fcg_init_project`: Scaffolds Clean Architecture core files, networking (`get` | `dio`), `lib/main.dart`, and `pubspec.yaml` dependencies (supports `dryRun`).
    - `fcg_generate_feature`: Generates or incrementally merges feature layers from a JSON schema object (supports `crud`, `components`, `dryRun`, `force`) and returns exact created/updated/skipped POSIX paths.
    - `fcg_setup_ai_skills`: Installs or updates AI skill and rule files (`targets`, `dryRun`, `force`).
- **AI Agent MCP & Skill Documentation**: Added a "Use with AI Agents (MCP + Agent Skills)" section in `README.md` with copy-pasteable MCP JSON configs for Antigravity, Cursor, Claude Code, and Windsurf.
- **JetBrains / Android Studio Plugin Sync (`v1.5.0`)**: Upgraded `idea_plugin/` to use safe `GeneralCommandLine` invocations, UTF-8 temp `--json-file` schemas with guaranteed cleanup, `--json-output` parsing, `--version` gating, Dry-Run Preview tree dialog, Copy CLI Command button, and one-click `Setup AI Agent Skill & Rules (fcg ai-init)` action.
- **JetBrains Plugin CI**: Added `.github/workflows/plugin.yml` to run `./gradlew test` and `./gradlew buildPlugin` and upload the distribution ZIP on `idea_plugin/**` changes.

### Improved
- Updated `fcg ai-init` templates (`SKILL.md`, Cursor `.mdc`, `AGENTS.md`, Copilot instructions) to reference both the built-in `fcg mcp` tools and the headless `fcg generate --headless --json-output` workflow.
- Refactored `InitProjectCommand` (`initializeFlutterProject`) and `AiInitCommand` (`installAiSkills`) to share reusable, `dryRun`-capable, stdout-silent execution helpers between CLI commands and MCP tools.
- Added protocol unit tests (`test/mcp/mcp_server_test.dart`) and real subprocess E2E tests (`test/mcp/mcp_e2e_test.dart`) asserting every emitted `stdout` line is strictly valid JSON-RPC 2.0.

## 1.4.0

### Added
- **AI-Native `fcg ai-init` Command**: Installs concise, idempotent agent skills and rules for Antigravity, Claude Code, Cursor, Codex, Gemini CLI, and GitHub Copilot:
  - `.agents/skills/fast-clean-architecture/SKILL.md` (`skill` target, valid Agent Skills YAML frontmatter)
  - `.cursor/rules/fast-clean-architecture.mdc` (`cursor` target, valid Cursor MDC frontmatter)
  - `AGENTS.md` (`agents` target, marker-guarded section preserving existing user instructions)
  - `.github/copilot-instructions.md` (`copilot` target, marker-guarded section preserving existing user instructions)
  - Supports `--target` (comma-separated: `all`, `skill`, `cursor`, `copilot`, `agents`), `--dry-run`, `--force`, and `--json-output`.
- **AI-Native Flags on `fcg generate`**:
  - `--dry-run`: Runs full validation, schema parsing, and planning without writing or modifying any file on disk.
  - `--force`: Controls explicit overwrite behavior for existing non-incremental files (entities, models, use cases, pages, dialogs, forms). When `false`, existing non-incremental files are skipped safely with a warning while incremental files continue to merge.
  - `--json-file <path>`: Reads the JSON schema strictly from a UTF-8 file path (mutually exclusive with `--json`).
  - `--json-output`: Emits a single strictly valid JSON object to `stdout` (zero ANSI color codes or banner noise) on both success and error paths (`ok`, `version`, `command`, `dryRun`, `feature`, `className`, `created`, `updated`, `skipped`, `warnings`, `error`).
- **Structured `GenerationResult` API**: `GeneratorEngine.generate(...)` now returns a `GenerationResult` containing exact relative POSIX paths for `createdFiles`, `updatedFiles`, `skippedFiles`, plus `warnings` and `dryRun`.
- **Injectable `workingDirectory` and `CliIO`**: `GeneratorEngine`, `GenerateCodeCommand`, `InitProjectCommand`, `CreateProjectCommand`, `AiInitCommand`, `detectProjectName`, `loadJson`, `loadJsonFile`, `buildRepositoryContent`, `buildRepositoryImplContent`, `buildRemoteDataContent`, `generateAppRoutes`, and `generateFeatureAppPages` accept optional `workingDirectory` and I/O callbacks for isolated, deterministic execution.

### Fixed
- **List Controller `update` Method**: Generated plural list controllers now emit `update<Model>(<Model>Entity <model>)` when `update` CRUD is selected, matching the already-injected `update<Model>UseCase` constructor parameter and updating the matching item inside the `RxList`.
- **Strict-Casts Compliance in `fromJsonList`**: Generated `fromJsonList` helpers now cast each item with `as Map<String, dynamic>`.
- **Interactive Component Selection**: Answering `a` (`all`) during interactive component prompts now keeps any earlier `n` skips instead of silently flipping them back to `true`, matching the printed message (`Generating all remaining components.`).

### Improved
- Removed the serial `dart_test.yaml` (`concurrency: 1`) workaround after eliminating global `Directory.current` and `exitCode` mutations across the entire test suite; verified parallel execution reliably across consecutive runs.
- Expanded GitHub Actions CI to a cross-platform OS matrix (`ubuntu-latest`, `macos-latest`, `windows-latest`), running `dart doc --dry-run` and `dart pub publish --dry-run` on `ubuntu-latest`.
- Added comprehensive unit, interactive `stdin`, `ai-init`, `--dry-run`, `--force`, `--json-file`, `--json-output`, Dio `update` CRUD offline `dart analyze`, and CLI subprocess E2E tests.

## 1.3.0

### Added
- Added `--version` (`-v`) CLI flag to print the installed generator version.
- Added a runnable programmatic usage example in `example/example.dart` and `CONTRIBUTING.md`.

### Fixed
- **Form Generator**: Fixed compile errors when JSON schemas contain primitive lists (e.g., `List<String>`) by preserving values from `initialData` instead of generating invalid `TextEditingController` bindings; improved empty-schema handling and string-literal escaping (`'`, `$`, `\`).
- **Routing & AppPages**: Unified `AppRoutes` constants, `*_routes.dart` variable names, `app_pages.dart` spreads, and screen references across irregular plurals, multi-word class names, and Dart reserved keywords.
- **Route Merging**: Fixed substring-collision bugs when detecting existing screen imports and `AppRoutes` entries, fixed single-line `pages => []; }` updates in `AppPages`, and preserved legacy route variable names when already present.
- **Generated Code Cleanliness**: Removed unused imports in generated `RepositoryImpl`, `RemoteData`, `Binding`, and screen templates; fixed concatenated imports in `repository_executor.dart`; added `update()` calls in generated list controllers so `GetBuilder` screens rebuild reliably.
- **CLI & Project Initialization**:
  - Fixed `init` YAML parsing so entries in `dev_dependencies` no longer prevent adding required packages to `dependencies`.
  - Fixed multiline JSON brace counting when braces appear inside JSON string values.
  - Restricted `delete_*_dialog.dart` generation to when page generation is enabled, and ensured list controllers are generated when only `update` CRUD is selected.
  - Returned non-zero exit codes (`1`) on validation, generation, missing `pubspec.yaml`, and `create` errors instead of exiting silently with `0`.

### Improved
- Migrated filesystem path handling across CLI commands and generators to `package:path` for better cross-platform compatibility.
- Added stricter validation for `--feature`, `--class`, and `--crud` arguments.
- Enabled strict Dart static analysis (`strict-casts`, `strict-inference`, `strict-raw-types`, `public_member_api_docs`) and completed Dartdoc documentation across all public APIs.
- Expanded automated test coverage with CLI E2E tests and offline `dart analyze --fatal-warnings` verification on generated GetConnect and Dio projects.
- Updated `pubspec.yaml` metadata (`description`, `issue_tracker`, `topics`), `README.md`, and CI quality gates.

## 1.2.7

- **Dart & Flutter Compatibility**: Updated SDK dependencies and `lints` package (to ^5.0.0) for seamless compatibility with Dart 3.x and modern Flutter SDKs.
- **Clean Architecture & Code Hygiene**: Resolved Dart analyzer warnings regarding unnecessary library name directives.
- **Optimized Package Distribution**: Introduced `.pubignore` to exclude IDE plugin build files, test caches, and git metadata, reducing pub.dev package size.
- **Version Bump**: Synced CLI and IDE plugin versions to 1.2.7.

## 1.2.6

- **Extended IDE Compatibility**: Updated `until-build` to support IntelliJ/Android Studio 2026.2 (build 262+) and 2026.3.
- **Version Bump**: Synced CLI and IDE plugin versions to 1.2.6.

## 1.2.5

- **Full Deprecation Fix**: Replaced `ProcessAdapter` with `ProcessListener` and `basePath` with `guessProjectDir()`.
- **Builder Pattern Compliance**: Migrated `GeneralCommandLine` property setters to builder-style `with...` methods.
- **Enhanced Compatibility**: Guaranteed zero deprecated API usages for IntelliJ/Android Studio up to 2026.1.

## 1.2.4

- **Zero Warning Guarantee**: Completely eliminated all deprecated API warnings for IntelliJ/Android Studio 2024, 2025, and 2026.
- **VFS Reliability**: Switched to `VfsUtil.findFileByIoFile` for more robust file system refreshes after generation.
- **GeneralCommandLine Fixes**: Replaced deprecated `setWorkDirectory` with modern `withWorkDirectory`.

## 1.2.3

- **Plugin Stability**: Switched to `DumbAwareAction` to allow generation during indexing.
- **Modern API Compliance**: Updated `GeneralCommandLine` and `ProjectDir` access to eliminate deprecated API warnings for IntelliJ 2024.2+.

## 1.2.2

- **Bug Fixes**: Resolved route injection issue in `AppPages`.
- **Improved ID Handling**: Enhanced identification logic for custom ID fields (e.g., `booking_id`).
- **Standardized Property Access**: Ensured all generated UI properties use consistent camelCase naming.
- **Plugin Compatibility**: Resolved deprecated API usages for IntelliJ/Android Studio 2024.2+.

## 1.2.1

- **Headless Mode Support**: Added CLI flags (`--json`, `--feature`, etc.) and a `--headless` mode to allow non-interactive code generation, enabling integration with IDE plugins and CI/CD pipelines.

## 1.2.0

- **Full Project Creation**: Introduced `fcg create` command to bootstrap a brand new Flutter project with Clean Architecture already configured.
- **Advanced Scaffolding**: Added automatic setup for Theme management (`app_colors`, `app_theme`) and Internationalization (`app_translations`, `en_us`).
- **Network Layer Unification**: Redesigned `ApiProvider` using Composition to ensure 100% compatibility with both GetConnect and Dio.
- **Enhanced Core UI**: Modernized `AppAppbar` and `AppInput` to be production-ready with standard Flutter parameters.
- **Critical Stability Fixes**: Resolved all type mismatches in generated Forms (especially for Date fields) and aligned base class naming conventions.
- **Stress Tested**: Verified the entire generation pipeline with 51 comprehensive tests covering deeply nested JSON and reserved keyword edge cases.

## 1.1.0

- **New `init` Command**: Scaffolds a full Clean Architecture project structure with essential core files (`BaseUseCase`, `Failure`, `RepositoryExecutor`, etc.).
- **Recursive Class Generation**: Automatically generates all nested Entities and Models from a single JSON schema.
- **Safe Generation Engine**: The `init` command now detects existing files and skips them to protect your custom logic.
- **Smart Primitive Lists**: Full support for basic type lists (`List<String>`, `List<int>`, etc.) in code generation.
- **Enhanced Reliability**: Improved regex-based code injection for Bindings and Controllers to ensure perfect syntax during incremental updates.

## 1.0.5

- **Fixed Critical Re-generation Bug**: Bindings and Controllers now correctly merge new parameters and methods without breaking syntax or losing existing code.
- **Smart Primitive List Handling**: Automatically detects and handles lists of basic types (`List<String>`, `List<int>`, etc.) in Entities and Models.
- **Enhanced Code Injection**: Added a more robust Regex-based engine for injecting code into existing files, ensuring all closing braces and parentheses are preserved.
- **Improved Testing**: Added more than 8 new integration tests covering complex incremental generation scenarios.
- **Clean Architecture Refinement**: Removed unused date-string detection logic to keep the core lean and standard-compliant.

## 1.0.4

- Added a professional ASCII logo on startup.
- Enhanced JSON input handling to support multiline pasting directly in the terminal.

## 1.0.3

- Update default JSON path from `tool/model.json` to `tool/schema.json` for better professional convention.
- Sync example directory with new `schema.json` naming.

## 1.0.2

- Add documentation comments (Dartdoc) to public API.
- Add an example directory with a sample JSON schema.
- Improve package score on pub.dev.

## 1.0.1

- Fix repository URL mismatch in pubspec.yaml.
- Update documentation and meta information.

## 1.0.0

- Initial professional release as **fast_clean_generator**.
- Complete Clean Architecture layer generation (Data, Domain, Presentation).
- Full CRUD support (List, Get, Add, Update, Delete).
- Integrated GetX state management with plural/singular controller support.
- Automated routing updates for `app_routes.dart` and `app_pages.dart`.
- Interactive CLI with step-by-step prompts.
- Added comprehensive unit and integration tests.
- Standardized project structure and error handling.
