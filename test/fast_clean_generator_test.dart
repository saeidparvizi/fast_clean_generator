import 'package:fast_clean_generator/fast_clean_generator.dart';
import 'package:test/test.dart';

void main() {
  group('Public API exports & exceptions', () {
    test('exports GeneratorEngine, GenerateOptions, and GenerationResult', () {
      final engine = GeneratorEngine();
      final options = GenerateOptions();
      final result = GenerationResult(
        createdFiles: ['lib/a.dart'],
        updatedFiles: ['lib/b.dart'],
        skippedFiles: ['lib/c.dart'],
        warnings: ['note'],
        dryRun: true,
      );

      expect(engine, isA<GeneratorEngine>());
      expect(
        options.crudMethods,
        equals(['list', 'get', 'add', 'update', 'delete']),
      );
      expect(options.generateEntity, isTrue);
      expect(options.generateModel, isTrue);
      expect(options.generateUseCases, isTrue);
      expect(options.generateRepository, isTrue);
      expect(options.generateBindings, isTrue);
      expect(options.generateRemoteData, isTrue);
      expect(options.generateController, isTrue);
      expect(options.generatePage, isTrue);
      expect(options.generateForm, isTrue);
      expect(options.generateRoute, isTrue);
      expect(options.dryRun, isFalse);
      expect(options.force, isFalse);

      expect(result.dryRun, isTrue);
      expect(
        result.toJson(),
        equals({
          'dryRun': true,
          'created': ['lib/a.dart'],
          'updated': ['lib/b.dart'],
          'skipped': ['lib/c.dart'],
          'warnings': ['note'],
        }),
      );
    });

    test('formats GeneratorException subclasses with and without details', () {
      final projectErr = ProjectException('missing pubspec');
      expect(projectErr.toString(), equals('missing pubspec'));

      final jsonErr = JsonSchemaException('invalid json', 'line 2');
      expect(jsonErr.toString(), equals('invalid json\nDetails: line 2'));

      final genErr = GenerationException('bad option', 'use list');
      expect(genErr.message, equals('bad option'));
      expect(genErr.details, equals('use list'));
      expect(genErr.toString(), equals('bad option\nDetails: use list'));
    });
  });
}
