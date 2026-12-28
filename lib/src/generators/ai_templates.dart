import '../blueprint/stack_config.dart';
import '../strategies/strategy_registry.dart';

/// Beginning HTML comment marker guarding managed `fcg ai-init` sections.
const String kAiSectionBeginMarker = '<!-- BEGIN FAST_CLEAN_GENERATOR -->';

/// Ending HTML comment marker guarding managed `fcg ai-init` sections.
const String kAiSectionEndMarker = '<!-- END FAST_CLEAN_GENERATOR -->';

/// Returns the `.agents/skills/fast-clean-architecture/SKILL.md` content
/// tailored to [stack] (defaults to GetX when omitted).
String buildAgentSkillTemplate({StackConfig? stack}) {
  final effectiveStack = stack ?? StackConfig.defaultsFor(StateType.getx);
  final strategy = const StrategyRegistry().resolveState(effectiveStack.state);
  final stackLabel = _formatStackLabel(effectiveStack);
  final initCmd = _formatInitCommand(effectiveStack);
  final guidance = strategy.buildAiSkillGuidance();

  return '''
---
name: fast-clean-architecture
description: Scaffolds Flutter Clean Architecture features ($stackLabel, routing, DI, and recursive JSON models) deterministically using the `fcg` MCP server (`fcg mcp`) or CLI instead of hand-writing boilerplate.
---

# Fast Clean Architecture Skill (`fcg`)

**Active Project Stack:** $stackLabel

## Golden Rule
NEVER hand-write Clean Architecture boilerplate folders or files from scratch. Always use `fcg` (`fast_clean_generator`) — either via the built-in MCP server (`fcg mcp`) or the headless CLI — to scaffold and incrementally update features.

## Option A — Built-in MCP Server (`fcg mcp`) [Preferred when connected]
Use the deterministic MCP tools exposed by `fcg mcp`:
- `fcg_inspect_project`: Reads `fcg.yaml` and `pubspec.yaml`, detects package name, `stateManagement`, `httpClient`, `router`, `di`, `blocStyle`, `configSource`, lists `lib/features/`, and checks AI skill installation status.
- `fcg_init_project`: Initializes `lib/core/`, `fcg.yaml`, networking, routing, DI, `lib/main.dart`, and `pubspec.yaml` dependencies for `getx`, `bloc` (or `cubit`), or `riverpod` (supports `dryRun`).
- `fcg_generate_feature`: Generates or incrementally merges a feature from `projectPath`, `featureName`, `className`, `jsonSchema`, `crud`, `components`, optional stack overrides (`state`, `httpClient`, `router`, `blocStyle`), `dryRun`, and `force`, returning exact created/updated/skipped POSIX paths.
- `fcg_setup_ai_skills`: Installs or updates stack-aware AI skill and rule files (`targets`, optional `state`, `dryRun`, `force`).

Always run `fcg_inspect_project` first, preview changes with `dryRun: true`, then execute with `dryRun: false` (leave `force: false` unless intentionally overwriting non-incremental files).

## Option B — Headless CLI Workflow (`fcg generate --headless --json-output`)
1. **Inspect first**: Check `fcg.yaml` (if present), `pubspec.yaml`, existing folders under `lib/features/`, and `lib/core/routes/` to match project conventions.
2. **First-time setup only** (if `lib/core/` is missing):
   - Active stack command: `$initCmd`
   - Other stacks: `fcg init --state=getx --http=dio`, `fcg init --state=bloc --http=dio`, `fcg init --state=bloc --bloc-style=cubit --http=dio`, `fcg init --state=riverpod --http=dio`.
3. **Prepare a schema file**: Write the representative API JSON object to a file (for example `tool/<feature>_schema.json`). Always prefer `--json-file` over inline `--json` to avoid shell-escaping errors.
4. **Preview with `--dry-run`**:
   ```sh
   fcg generate --headless --feature <name> --class <Name> --crud <ops> --json-file <schema.json> --dry-run --json-output
   ```
5. **Generate deterministically**:
   ```sh
   fcg generate --headless --feature <name> --class <Name> --crud <ops> --json-file <schema.json> --json-output
   ```
6. **Read the JSON response**: Inspect `ok`, `created`, `updated`, `skipped`, `warnings`, and `error`.
   - Re-running merges incrementally into repositories, data sources, state holders, DI containers, and routers.
   - Only pass `--force` when intentionally overwriting existing non-incremental files (entities, models, use cases, pages, dialogs, forms).
7. **Implement custom logic**: Add domain rules, API tweaks, validation, and UI polish on top of the generated code.
8. **Verify**: Run `dart analyze` and `flutter test` after changes.

## Layer Boundaries
- **Domain** (`domain/entities`, `domain/repositories`, `domain/usecases`): Pure business entities (`Equatable`), abstract repository contracts, and `BaseUseCase` classes returning `Either<Failure, T>`.
- **Data** (`data/models`, `data/data_sources`, `data/repositories`): JSON models extending entities, remote data sources via `ApiProvider` / `ApiHelper`, and repository implementations via `RepositoryExecutor`.
$guidance

## Key Options
- `fcg.yaml`: Persists `schema_version`, `state`, `http`, `router`, `di`, and optional `bloc_style`. Precedence: CLI flags > `fcg.yaml` > `pubspec.yaml` inference > GetX default.
- `--state`: Override stack (`getx` | `bloc` | `riverpod`).
- `--bloc-style`: Override BLoC variant (`bloc` | `cubit`).
- `--http`: Override HTTP client (`dio` | `get` | `get_connect`).
- `--router`: Override routing library (`getx` | `go_router`).
- `--crud`: Comma-separated subset of `list,get,add,update,delete`.
- `--components`: `all` or comma-separated subset of `entity`, `model`, `usecase`, `repository`, `data`, `binding`, `controller`, `page`, `form`, `route`.
- `--json-file`: UTF-8 schema file path (mutually exclusive with `--json`).
- `--dry-run`: Preview planned file changes without writing to disk.
- `--force`: Overwrite existing non-incremental generated files.
- `--json-output`: Emit a single valid JSON object to stdout (no ANSI codes or banner).
''';
}

/// Returns the `.cursor/rules/fast-clean-architecture.mdc` content tailored to
/// [stack] (defaults to GetX when omitted).
String buildCursorRuleTemplate({StackConfig? stack}) {
  final effectiveStack = stack ?? StackConfig.defaultsFor(StateType.getx);
  final strategy = const StrategyRegistry().resolveState(effectiveStack.state);
  final stackLabel = _formatStackLabel(effectiveStack);
  final guidance = strategy.buildAiSkillGuidance();

  return '''
---
description: Use fast_clean_generator (fcg) CLI to scaffold Flutter Clean Architecture layers ($stackLabel) instead of hand-writing boilerplate.
globs: ["lib/**/*.dart"]
alwaysApply: false
---

# Fast Clean Architecture (`fcg`) — $stackLabel

- NEVER hand-write Clean Architecture boilerplate folders or files from scratch (`domain/`, `data/`, `presentation/`, `routes/`).
- First inspect `fcg.yaml`, `pubspec.yaml`, `lib/features/`, and `lib/core/routes/` to match existing naming conventions.
- Always generate or incrementally extend features via the `fcg mcp` tools (`fcg_inspect_project`, `fcg_init_project`, `fcg_generate_feature`, `fcg_setup_ai_skills`) or the headless CLI using `--json-file` and `--json-output`:
  ```sh
  fcg generate --headless --feature <name> --class <Name> --crud <ops> --json-file <schema.json> --dry-run --json-output
  fcg generate --headless --feature <name> --class <Name> --crud <ops> --json-file <schema.json> --json-output
  ```
- Respect layer boundaries:
  - **Domain** (`entities`, `repositories`, `usecases`) -> **Data** (`models`, `data_sources`, `repositories`)
$guidance
- Do NOT pass `--force` unless intentionally overwriting existing non-incremental files; re-runs merge incremental files automatically.
- Verify changes with `dart analyze` and `flutter test`.
''';
}

/// Returns the marker-guarded Markdown section for `AGENTS.md` and
/// `.github/copilot-instructions.md`, tailored to [stack].
String buildGuardedInstructionsBlock({StackConfig? stack}) {
  final effectiveStack = stack ?? StackConfig.defaultsFor(StateType.getx);
  final strategy = const StrategyRegistry().resolveState(effectiveStack.state);
  final stackLabel = _formatStackLabel(effectiveStack);
  final initCmd = _formatInitCommand(effectiveStack);
  final guidance = strategy.buildAiSkillGuidance();

  return '''
$kAiSectionBeginMarker
## Flutter Clean Architecture Code Generation (`fcg`)

**Active Stack:** $stackLabel

- **Do NOT hand-write Clean Architecture boilerplate** (`domain/`, `data/`, `presentation/`, `routes/`). Always use the `fast_clean_generator` (`fcg`) CLI.
- Before generating, inspect `fcg.yaml`, `pubspec.yaml`, `lib/features/`, and `lib/core/routes/`.
- If `lib/core/` is not yet initialized, run `$initCmd`.
- Preview first, then generate using `fcg mcp` (`fcg_inspect_project` -> `fcg_generate_feature` with `dryRun: true` then `false`) or the headless CLI with a UTF-8 schema file and structured JSON output:
  ```sh
  fcg generate --headless --feature <name> --class <Name> --crud <ops> --json-file <schema.json> --dry-run --json-output
  fcg generate --headless --feature <name> --class <Name> --crud <ops> --json-file <schema.json> --json-output
  ```
- Re-running merges incrementally into repositories, data sources, state holders, DI containers, and routers. Only pass `--force` when intentionally overwriting existing non-incremental files.
- Keep layer boundaries strict (Domain -> Data -> Presentation -> Routes):
$guidance
- Run `dart analyze` and `flutter test` after edits.
$kAiSectionEndMarker''';
}

String _formatStackLabel(StackConfig stack) {
  final stateLabel = stack.state == StateType.bloc
      ? 'BLoC (${stack.effectiveBlocStyle.wireName})'
      : stack.state == StateType.riverpod
          ? 'Riverpod (AsyncNotifier)'
          : 'GetX';
  return '$stateLabel | HTTP: `${stack.http.wireName}` | Router: `${stack.router.wireName}` | DI: `${stack.di.wireName}`';
}

String _formatInitCommand(StackConfig stack) {
  if (stack.state == StateType.getx) {
    return stack.http == HttpClientType.dio
        ? 'fcg init --http=dio'
        : 'fcg init';
  }
  if (stack.state == StateType.bloc &&
      stack.effectiveBlocStyle == BlocStyle.cubit) {
    return 'fcg init --state=bloc --bloc-style=cubit --http=dio';
  }
  return 'fcg init --state=${stack.state.wireName} --http=dio';
}

/// Merges [guardedBlock] into [existingContent] strictly between
/// [kAiSectionBeginMarker] and [kAiSectionEndMarker].
///
/// Preserves all text outside the markers untouched. If markers are missing,
/// appends [guardedBlock] cleanly. If markers are malformed (unpaired or
/// inverted), leaves [existingContent] unchanged and returns a warning.
({String content, String? warning}) mergeMarkerSection({
  required String existingContent,
  required String guardedBlock,
}) {
  final normalizedBlock = guardedBlock.trimRight();
  if (existingContent.isEmpty) {
    return (content: '$normalizedBlock\n', warning: null);
  }

  final beginIndex = existingContent.indexOf(kAiSectionBeginMarker);
  final endIndex = existingContent.indexOf(kAiSectionEndMarker);

  if (beginIndex == -1 && endIndex == -1) {
    return (
      content: '${existingContent.trimRight()}\n\n$normalizedBlock\n',
      warning: null,
    );
  }

  if (beginIndex != -1 && endIndex != -1 && beginIndex < endIndex) {
    final before = existingContent.substring(0, beginIndex);
    final after = existingContent.substring(
      endIndex + kAiSectionEndMarker.length,
    );
    return (
      content: '$before$normalizedBlock$after',
      warning: null,
    );
  }

  return (
    content: existingContent,
    warning:
        'Malformed FAST_CLEAN_GENERATOR marker block detected; left file untouched.',
  );
}
