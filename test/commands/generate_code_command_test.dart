import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/generate_code_command.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('GenerateCodeCommand', () {
    late Directory tempDir;
    late String originalCwd;

    setUp(() {
      originalCwd = Directory.current.path;
      tempDir = Directory.systemTemp.createTempSync('fcg_gen_cmd_');
      Directory.current = tempDir;
      File('pubspec.yaml').writeAsStringSync('name: test_app\n');
      exitCode = 0;
    });

    tearDown(() {
      exitCode = 0;
      Directory.current = originalCwd;
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('countJsonBraces ignores braces inside strings and escaped quotes',
        () {
      expect(GenerateCodeCommand.countJsonBraces('{"a": "{not a brace"}'), 0);
      expect(GenerateCodeCommand.countJsonBraces(r'{"a": "\"} still open"'), 1);
      expect(GenerateCodeCommand.countJsonBraces('{"a": {"b": 1}}'), 0);
      expect(GenerateCodeCommand.countJsonBraces('{"a": {"b": 1}'), 1);
    });

    test('validates required and malformed headless flags', () async {
      CommandRunner<void> makeRunner() =>
          CommandRunner<void>('fcg', 'test')..addCommand(GenerateCodeCommand());

      await expectLater(
        () => makeRunner().run(['generate', '--headless']),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--feature=todo',
        ]),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--feature=../evil',
          '--class=Task',
        ]),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--feature=todo',
          '--class=123Bad',
        ]),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--feature=todo',
          '--class=Task',
          '--crud=list,unknown',
        ]),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--feature=todo',
          '--class=Task',
          '--crud=,,,',
        ]),
        throwsA(isA<GenerationException>()),
      );
    });

    test('headless mode defaults to tool/schema.json and strips single quotes',
        () async {
      Directory('tool').createSync();
      File(p.join('tool', 'schema.json'))
          .writeAsStringSync('{"id": 1, "title": "Default"}');

      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(GenerateCodeCommand());
      await runner.run([
        'generate',
        '--headless',
        '--feature=todo',
        '--class=Task',
        '--components=entity',
      ]);
      expect(exitCode, equals(0));
      expect(
        File(p.join('lib', 'features', 'todo', 'domain', 'entities',
                'task_entity.dart'))
            .existsSync(),
        isTrue,
      );

      await runner.run([
        'generate',
        '--headless',
        "--json='{\"id\": 2, \"name\": \"Quoted\"}'",
        '--feature=quoted',
        '--class=Item',
        '--components=entity',
      ]);
      expect(exitCode, equals(0));
      expect(
        File(p.join('lib', 'features', 'quoted', 'domain', 'entities',
                'item_entity.dart'))
            .existsSync(),
        isTrue,
      );
    });

    test('sets non-zero exitCode when generation fails on invalid JSON',
        () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(GenerateCodeCommand());
      await runner.run([
        'generate',
        '--headless',
        '--json={broken',
        '--feature=todo',
        '--class=Task',
      ]);
      expect(exitCode, equals(1));
    });
  });

  group('CLI binary end-to-end', () {
    final cliPath = p.join(
      Directory.current.path,
      'bin',
      'fast_clean_generator.dart',
    );
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_cli_e2e_');
      File(p.join(tempDir.path, 'pubspec.yaml'))
          .writeAsStringSync('name: cli_demo\n');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('supports --version, -v, and --help with exit code 0', () async {
      for (final flag in ['--version', '-v']) {
        final result = await Process.run(
          'dart',
          [cliPath, flag],
          workingDirectory: tempDir.path,
        );
        expect(result.exitCode, equals(0));
        expect(
          result.stdout.toString().trim(),
          equals('fast_clean_generator v$kGeneratorVersion'),
        );
      }

      final help = await Process.run(
        'dart',
        [cliPath, '--help'],
        workingDirectory: tempDir.path,
      );
      expect(help.exitCode, equals(0));
      expect(help.stdout.toString(), contains('generate'));
      expect(help.stdout.toString(), contains('init'));
      expect(help.stdout.toString(), contains('create'));
    });

    test('returns exit code 1 on unknown command or failed generation',
        () async {
      final unknown = await Process.run(
        'dart',
        [cliPath, 'unknown_cmd'],
        workingDirectory: tempDir.path,
      );
      expect(unknown.exitCode, equals(1));

      final missingFlag = await Process.run(
        'dart',
        [cliPath, 'generate', '--headless'],
        workingDirectory: tempDir.path,
      );
      expect(missingFlag.exitCode, equals(1));

      final emptyDir = Directory.systemTemp.createTempSync('fcg_no_pubspec_');
      try {
        final noPubspec = await Process.run(
          'dart',
          [
            cliPath,
            'generate',
            '--headless',
            '--json={"id":1}',
            '--feature=todo',
            '--class=Task',
          ],
          workingDirectory: emptyDir.path,
        );
        expect(noPubspec.exitCode, equals(1));
      } finally {
        emptyDir.deleteSync(recursive: true);
      }
    });

    test('init and generate --headless succeed via CLI subprocess', () async {
      final initResult = await Process.run(
        'dart',
        [cliPath, 'init', '--http=dio'],
        workingDirectory: tempDir.path,
      );
      expect(initResult.exitCode, equals(0), reason: '${initResult.stderr}');

      final genResult = await Process.run(
        'dart',
        [
          cliPath,
          'generate',
          '--headless',
          '--json={"id": 1, "title": "Ship"}',
          '--feature=todo',
          '--class=Task',
          '--crud=list,get,add,update,delete',
          '--components=all',
        ],
        workingDirectory: tempDir.path,
      );
      expect(genResult.exitCode, equals(0), reason: '${genResult.stderr}');
      expect(
        File(p.join(tempDir.path, 'lib', 'features', 'todo', 'domain',
                'entities', 'task_entity.dart'))
            .existsSync(),
        isTrue,
      );
    });
  });
}
