# Example Usage

This directory demonstrates both the CLI convention and the programmatic Dart API of **Fast Clean Generator**.

## 1. CLI Quick Start

To try the generator interactively in a temporary Flutter project:

1. Create or open a folder containing a `pubspec.yaml` with a `name:` field and copy `example/tool/schema.json` into `tool/schema.json`.
2. Run:

   ```sh
   fcg generate
   ```

3. When prompted for the JSON path, press **Enter** to use the default `tool/schema.json`.
4. Enter a feature name (e.g., `todo`) and root class name (e.g., `Todo`).

For non-interactive / CI usage:

```sh
fcg generate --headless \
  --json=tool/schema.json \
  --feature=todo \
  --class=Todo \
  --crud=list,get,add,update,delete \
  --components=all
```

## 2. Programmatic Dart API

Run [example.dart](example.dart) to invoke `GeneratorEngine` directly inside an isolated temporary directory without modifying your workspace:

```sh
dart run example/example.dart
```
