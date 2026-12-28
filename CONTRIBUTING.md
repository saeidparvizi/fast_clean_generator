# Contributing to fast_clean_generator

Thank you for your interest in contributing to **fast_clean_generator**!

## Development Setup

1. Clone the repository and install dependencies:

   ```sh
   git clone https://github.com/saeidparvizi/fast_clean_generator.git
   cd fast_clean_generator
   dart pub get
   ```

2. Run the full verification suite before opening a pull request:

   ```sh
   dart format --output=none --set-exit-if-changed .
   dart analyze --fatal-infos --fatal-warnings
   dart test
   dart doc --dry-run
   dart pub publish --dry-run
   ```

## Guidelines

- **Backwards Compatibility**: Do not introduce breaking changes to CLI commands, flags, defaults, generated directory layouts, or public Dart exports in `lib/fast_clean_generator.dart`.
- **Cross-Platform Paths**: Use `package:path` (`p.join`, `p.normalize`) for all filesystem paths and keep Dart `package:` imports strictly POSIX (`/`).
- **Documentation**: Add Effective Dart `///` doc comments to all public declarations in `lib/`.
- **Testing**: Mirror `lib/` under `test/`, isolate filesystem tests inside `Directory.systemTemp`, and restore `Directory.current` and delete temp directories in `tearDown`.
- **JetBrains Plugin (`idea_plugin/`)**: If you change any CLI subcommand, flag, component alias, or error format, check `idea_plugin/` for contract alignment (see `GEMINI.md` for the checklist).

## Pull Requests

- Keep changes focused and small.
- Describe the problem, fix, and verification output in your PR description.
- Do not bump the package version or commit generated artifacts unless explicitly coordinating a release.
