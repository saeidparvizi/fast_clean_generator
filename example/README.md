# Example Usage

This directory demonstrates both the multi-stack CLI workflow (`GetX`, `BLoC`/`Cubit`, `Riverpod`) and the programmatic Dart API of **Fast Clean Generator v2.0.0**.

## 1. CLI Quick Start

To try the generator in a temporary Flutter project:

1. Create or open a folder containing a `pubspec.yaml` with a `name:` field and copy `example/tool/schema.json` into `tool/schema.json`.
2. Initialize your chosen stack (writes `fcg.yaml`, core files, and dependencies):

   ```sh
   # GetX (default)
   fcg init --state=getx --http=dio

   # BLoC (Dart 3 sealed events/states + get_it + go_router)
   fcg init --state=bloc --http=dio

   # Cubit variant
   fcg init --state=bloc --bloc-style=cubit --http=dio

   # Riverpod (zero-codegen AsyncNotifier + pure Provider DI + go_router)
   fcg init --state=riverpod --http=dio
   ```

3. Generate a feature interactively (`fcg generate`) or headlessly:

   ```sh
   fcg generate --headless \
     --json-file=tool/schema.json \
     --feature=todo \
     --class=Todo \
     --crud=list,get,add,update,delete \
     --components=all \
     --json-output
   ```

   Override the stack for a single run using `--state=bloc --bloc-style=cubit` or `--state=riverpod`.

## 2. Programmatic Dart API

Run [example.dart](example.dart) to invoke `GeneratorEngine` across GetX, BLoC, and Riverpod inside an isolated temporary directory without modifying your workspace:

```sh
dart run example/example.dart
```
