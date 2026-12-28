import 'dart:io';

import 'package:fast_clean_generator/fast_clean_generator.dart';
import 'package:path/path.dart' as p;

/// Demonstrates programmatic multi-stack usage of [GeneratorEngine] (GetX,
/// BLoC/Cubit, and zero-codegen Riverpod), including dry-run preview and
/// [GenerationResult] inspection inside an isolated temporary project.
Future<void> main() async {
  final tempDir = Directory.systemTemp.createTempSync('fcg_example_');

  try {
    // Minimal pubspec.yaml required by GeneratorEngine.
    File(p.join(tempDir.path, 'pubspec.yaml'))
        .writeAsStringSync('name: my_flutter_app\n');

    const schemaJson = '''
{
  "id": 1,
  "title": "Complete Clean Architecture Project",
  "description": "Generate all layers using fast_clean_generator",
  "is_completed": false,
  "priority": "high",
  "due_date": "2026-12-31",
  "tags": ["flutter", "clean-architecture"],
  "owner": {
    "name": "Saeid"
  }
}
''';

    final engine = GeneratorEngine(workingDirectory: tempDir.path);
    const crud = ['list', 'get', 'add', 'update', 'delete'];

    // 1. Preview planned GetX changes without touching disk.
    final preview = await engine.generate(
      jsonOrPath: schemaJson,
      rootClass: 'Todo',
      feature: 'todo',
      crudMethods: crud,
      options: GenerateOptions(crudMethods: crud, dryRun: true),
    );
    stdout.writeln(
      'GetX dry-run would create ${preview.createdFiles.length} files.',
    );

    // 2. Generate a BLoC feature with Dart 3 sealed states + get_it + go_router.
    final blocResult = await engine.generate(
      jsonOrPath: schemaJson,
      rootClass: 'Todo',
      feature: 'todo_bloc',
      crudMethods: crud,
      options: GenerateOptions(crudMethods: crud),
      state: StateType.bloc,
      http: HttpClientType.dio,
      router: RouterType.goRouter,
    );
    stdout.writeln(
      'BLoC created: ${blocResult.createdFiles.length} files '
      '(updated: ${blocResult.updatedFiles.length})',
    );

    // 3. Generate a zero-codegen Riverpod AsyncNotifier feature + go_router.
    final riverpodResult = await engine.generate(
      jsonOrPath: schemaJson,
      rootClass: 'Todo',
      feature: 'todo_riverpod',
      crudMethods: crud,
      options: GenerateOptions(crudMethods: crud),
      state: StateType.riverpod,
      http: HttpClientType.dio,
      router: RouterType.goRouter,
    );
    stdout.writeln(
      'Riverpod created: ${riverpodResult.createdFiles.length} files '
      '(updated: ${riverpodResult.updatedFiles.length})',
    );
  } on GeneratorException catch (e) {
    stderr.writeln('Generation error: $e');
    exitCode = 1;
  } finally {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}
