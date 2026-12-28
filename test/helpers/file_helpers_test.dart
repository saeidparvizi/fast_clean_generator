import 'dart:io';

import 'package:fast_clean_generator/src/helpers/file_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('file_helpers', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_file_helpers_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('writeFile creates nested directories and normalizes trailing newline',
        () async {
      final target = p.join(tempDir.path, 'a', 'b', 'sample.dart');
      await writeFile(target, 'void main() {}   \n\n');

      expect(File(target).existsSync(), isTrue);
      expect(File(target).readAsStringSync(), equals('void main() {}\n'));
    });

    test('writeFile appends unique blocks when appendIfExists is true',
        () async {
      final target = p.join(tempDir.path, 'append.txt');
      await writeFile(target, 'first block');
      await writeFile(target, 'second block', appendIfExists: true);
      await writeFile(target, 'second block', appendIfExists: true);

      expect(
        File(target).readAsStringSync(),
        equals('first block\n\nsecond block\n'),
      );
    });

    test('ensureImportOnce skips duplicate imports', () {
      const src = "import 'package:a/a.dart';\nclass A {}\n";
      expect(
        ensureImportOnce(src, "import 'package:a/a.dart';"),
        equals(src),
      );
    });

    test('ensureImportOnce inserts after last import across blank lines', () {
      const src = '// header\n'
          "import 'dart:io';\n"
          '\n'
          "import 'package:a/a.dart' as a;\n"
          '\n'
          'class Demo {}\n';
      final updated = ensureImportOnce(src, "import 'package:b/b.dart';");
      expect(
        updated,
        equals(
          '// header\n'
          "import 'dart:io';\n"
          '\n'
          "import 'package:a/a.dart' as a;\n"
          "import 'package:b/b.dart';\n"
          '\n'
          'class Demo {}\n',
        ),
      );
    });

    test('ensureImportOnce handles empty source and files without imports', () {
      expect(
        ensureImportOnce('', "import 'dart:io';"),
        equals("import 'dart:io';\n"),
      );
      expect(
        ensureImportOnce('class Bare {}\n', "import 'dart:io';"),
        equals("import 'dart:io';\nclass Bare {}\n"),
      );
    });

    test('toPosixPath normalizes separators to forward slashes', () {
      final path = p.join('lib', 'features', 'todo', 'task_entity.dart');
      expect(
        toPosixPath(path),
        equals('lib/features/todo/task_entity.dart'),
      );
      expect(
        toPosixPath('lib//features/./todo/task_entity.dart'),
        equals('lib/features/todo/task_entity.dart'),
      );
    });
  });
}
