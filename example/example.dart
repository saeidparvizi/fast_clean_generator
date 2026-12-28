import 'dart:io';

import 'package:fast_clean_generator/fast_clean_generator.dart';
import 'package:path/path.dart' as p;

/// Demonstrates programmatic usage of [GeneratorEngine] inside an isolated
/// temporary project directory.
Future<void> main() async {
  final originalDir = Directory.current;
  final tempDir = Directory.systemTemp.createTempSync('fcg_example_');

  try {
    Directory.current = tempDir;

    // Minimal pubspec.yaml required by GeneratorEngine.
    File('pubspec.yaml').writeAsStringSync('name: my_flutter_app\n');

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

    final engine = GeneratorEngine();
    await engine.generate(
      jsonOrPath: schemaJson,
      rootClass: 'Todo',
      feature: 'todo',
      crudMethods: const ['list', 'get', 'add', 'update', 'delete'],
      options: GenerateOptions(
        crudMethods: const ['list', 'get', 'add', 'update', 'delete'],
      ),
    );

    final entityPath = p.join(
      tempDir.path,
      'lib',
      'features',
      'todo',
      'domain',
      'entities',
      'todo_entity.dart',
    );
    stdout.writeln('Generated entity exists: ${File(entityPath).existsSync()}');
  } on GeneratorException catch (e) {
    stderr.writeln('Generation error: $e');
    exitCode = 1;
  } finally {
    Directory.current = originalDir;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}
