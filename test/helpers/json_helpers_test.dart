import 'dart:io';

import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/helpers/json_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('JsonHelpers Tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_json_helpers_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('loadJson parses valid JSON string', () async {
      const jsonStr = '{"id": 1, "name": "Test"}';
      final result = await loadJson(jsonStr);
      expect(result['id'], equals(1));
      expect(result['name'], equals('Test'));
    });

    test('loadJson loads valid JSON object from file path', () async {
      final file = File(p.join(tempDir.path, 'schema.json'))
        ..writeAsStringSync('{"id": 7, "title": "FromFile"}');
      final result = await loadJson('  ${file.path}  ');
      expect(result['id'], equals(7));
      expect(result['title'], equals('FromFile'));
    });

    test('loadJson throws JsonSchemaException for invalid inputs', () async {
      await expectLater(
        () => loadJson('   '),
        throwsA(isA<JsonSchemaException>()),
      );
      await expectLater(
        () => loadJson('{"id": 1, "name": "Test"'),
        throwsA(isA<JsonSchemaException>()),
      );
      await expectLater(
        () => loadJson('[1, 2, 3]'),
        throwsA(isA<JsonSchemaException>()),
      );
      await expectLater(
        () => loadJson(p.join(tempDir.path, 'missing.json')),
        throwsA(isA<JsonSchemaException>()),
      );

      final arrayFile = File(p.join(tempDir.path, 'array.json'))
        ..writeAsStringSync('[{"id": 1}]');
      await expectLater(
        () => loadJson(arrayFile.path),
        throwsA(isA<JsonSchemaException>()),
      );

      final brokenFile = File(p.join(tempDir.path, 'broken.json'))
        ..writeAsStringSync('{not-json}');
      await expectLater(
        () => loadJson(brokenFile.path),
        throwsA(isA<JsonSchemaException>()),
      );
    });

    test('collectClasses extracts nested structures and lists of maps', () {
      final schema = {
        'id': 1,
        'profile': {
          'bio': 'hello',
          'address': {'city': 'Tehran'},
        },
        'tags': [
          {'id': 101, 'label': 'dart'},
        ],
        'empty_list': const <dynamic>[],
      };

      final out = <String, Map<String, dynamic>>{};
      final fileBase = <String, String>{};

      collectClasses(
        'User',
        schema,
        out,
        fileBase,
        jsonKeyForThisClass: 'user',
      );

      expect(out.containsKey('User'), isTrue);
      expect(out.containsKey('Profile'), isTrue);
      expect(out.containsKey('Address'), isTrue);
      expect(out.containsKey('Tags'), isTrue);
      expect(out.containsKey('EmptyList'), isFalse);

      expect(fileBase['User'], equals('user'));
      expect(fileBase['Profile'], equals('profile'));
    });

    test('collectClasses rejects nested maps with non-string keys', () {
      final schema = <String, dynamic>{
        'bad': {1: 'one'},
      };
      expect(
        () => collectClasses(
          'Root',
          schema,
          {},
          {},
          jsonKeyForThisClass: 'root',
        ),
        throwsA(isA<JsonSchemaException>()),
      );
    });

    test('loadJsonFile reads UTF-8 relative and absolute files strictly',
        () async {
      final subDir = Directory(p.join(tempDir.path, 'tool'))..createSync();
      File(p.join(subDir.path, 'unicode.json')).writeAsStringSync(
        '{"title": "سلام دنیا", "quote": "it\'s \\"quoted\\""}',
      );

      final relResult = await loadJsonFile(
        p.join('tool', 'unicode.json'),
        workingDirectory: tempDir.path,
      );
      expect(relResult['title'], equals('سلام دنیا'));
      expect(relResult['quote'], equals('it\'s "quoted"'));

      final absResult = await loadJsonFile(p.join(subDir.path, 'unicode.json'));
      expect(absResult['title'], equals('سلام دنیا'));

      await expectLater(
        () => loadJsonFile('   ', workingDirectory: tempDir.path),
        throwsA(isA<JsonSchemaException>()),
      );
      await expectLater(
        () => loadJsonFile('{"id": 1}', workingDirectory: tempDir.path),
        throwsA(isA<JsonSchemaException>()),
      );
      await expectLater(
        () => loadJsonFile(
          p.join('tool', 'missing.json'),
          workingDirectory: tempDir.path,
        ),
        throwsA(isA<JsonSchemaException>()),
      );
    });
  });
}
