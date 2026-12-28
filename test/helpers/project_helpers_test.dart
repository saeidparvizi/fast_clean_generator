import 'dart:io';

import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/helpers/project_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('detectProjectName', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_project_helpers_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('reads standard unquoted, quoted, and commented name fields', () {
      final pubspec = File(p.join(tempDir.path, 'pubspec.yaml'));

      pubspec.writeAsStringSync('name: my_app\nversion: 1.0.0\n');
      expect(
        detectProjectName(workingDirectory: tempDir.path),
        equals('my_app'),
      );

      pubspec.writeAsStringSync("name: 'quoted_app' # inline comment\n");
      expect(
        detectProjectName(workingDirectory: tempDir.path),
        equals('quoted_app'),
      );

      pubspec.writeAsStringSync('name: "double_quoted"\n');
      expect(
        detectProjectName(workingDirectory: tempDir.path),
        equals('double_quoted'),
      );
    });

    test('ignores indented name keys before top-level name', () {
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync(
        'metadata:\n  name: wrong_nested\nname: real_app\n',
      );
      expect(
        detectProjectName(workingDirectory: tempDir.path),
        equals('real_app'),
      );
    });

    test('throws ProjectException when pubspec.yaml is missing', () {
      expect(
        () => detectProjectName(workingDirectory: tempDir.path),
        throwsA(isA<ProjectException>()),
      );
    });

    test('throws ProjectException when name field is absent', () {
      File(p.join(tempDir.path, 'pubspec.yaml'))
          .writeAsStringSync('version: 1.0.0\n');
      expect(
        () => detectProjectName(workingDirectory: tempDir.path),
        throwsA(isA<ProjectException>()),
      );
    });
  });
}
