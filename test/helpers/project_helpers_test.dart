import 'dart:io';

import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/helpers/project_helpers.dart';
import 'package:test/test.dart';

void main() {
  group('detectProjectName', () {
    late Directory tempDir;
    late String originalCwd;

    setUp(() {
      originalCwd = Directory.current.path;
      tempDir = Directory.systemTemp.createTempSync('fcg_project_helpers_');
      Directory.current = tempDir;
    });

    tearDown(() {
      Directory.current = originalCwd;
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('reads standard unquoted, quoted, and commented name fields', () {
      File('pubspec.yaml').writeAsStringSync('name: my_app\nversion: 1.0.0\n');
      expect(detectProjectName(), equals('my_app'));

      File('pubspec.yaml')
          .writeAsStringSync("name: 'quoted_app' # inline comment\n");
      expect(detectProjectName(), equals('quoted_app'));

      File('pubspec.yaml').writeAsStringSync('name: "double_quoted"\n');
      expect(detectProjectName(), equals('double_quoted'));
    });

    test('ignores indented name keys before top-level name', () {
      File('pubspec.yaml').writeAsStringSync(
        'metadata:\n  name: wrong_nested\nname: real_app\n',
      );
      expect(detectProjectName(), equals('real_app'));
    });

    test('throws ProjectException when pubspec.yaml is missing', () {
      expect(() => detectProjectName(), throwsA(isA<ProjectException>()));
    });

    test('throws ProjectException when name field is absent', () {
      File('pubspec.yaml').writeAsStringSync('version: 1.0.0\n');
      expect(() => detectProjectName(), throwsA(isA<ProjectException>()));
    });
  });
}
