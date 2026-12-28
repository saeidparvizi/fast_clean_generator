import 'dart:io';

import 'package:fast_clean_generator/fast_clean_generator.dart';
import 'package:path/path.dart' as p;

/// Demonstrates programmatic usage of [GeneratorEngine] (including dry-run
/// preview and [GenerationResult] inspection) inside an isolated temporary
/// project directory.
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

    // 1. Preview planned changes without touching disk.
    final preview = await engine.generate(
      jsonOrPath: schemaJson,
      rootClass: 'Todo',
      feature: 'todo',
      crudMethods: crud,
      options: GenerateOptions(crudMethods: crud, dryRun: true),
    );
    stdout.writeln(
      'Dry-run would create ${preview.createdFiles.length} files.',
    );

    // 2. Generate files and inspect the structured GenerationResult.
    final result = await engine.generate(
      jsonOrPath: schemaJson,
      rootClass: 'Todo',
      feature: 'todo',
      crudMethods: crud,
      options: GenerateOptions(crudMethods: crud),
    );

    stdout.writeln('Created: ${result.createdFiles.length} files');
    stdout.writeln('Updated: ${result.updatedFiles.length} files');
    stdout.writeln('Skipped: ${result.skippedFiles.length} files');
    stdout.writeln('Warnings: ${result.warnings.length}');
  } on GeneratorException catch (e) {
    stderr.writeln('Generation error: $e');
    exitCode = 1;
  } finally {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}
