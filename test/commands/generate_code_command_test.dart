import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/generate_code_command.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/helpers/cli_io.dart';
import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final RegExp _ansiPattern = RegExp(r'\x1B\[[0-9;]*m');

({CliIO io, List<String> out, List<String> err, int Function() exitCode})
    _makeTestIo({List<String> inputLines = const []}) {
  final out = <String>[];
  final err = <String>[];
  int index = 0;
  int code = 0;
  final io = CliIO(
    writeln: out.add,
    write: out.add,
    writeError: err.add,
    readLine: () {
      if (index >= inputLines.length) return null;
      return inputLines[index++];
    },
    setExitCode: (c) => code = c,
  );
  return (io: io, out: out, err: err, exitCode: () => code);
}

void main() {
  group('GenerateCodeCommand', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_gen_cmd_');
      File(p.join(tempDir.path, 'pubspec.yaml'))
          .writeAsStringSync('name: test_app\n');
    });

    tearDown(() {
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
      CommandRunner<void> makeRunner() => CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(
            workingDirectory: tempDir.path,
            io: _makeTestIo().io,
          ),
        );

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
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--json={"id": 1}',
          '--json-file=tool/schema.json',
          '--feature=todo',
          '--class=Task',
        ]),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        () => makeRunner().run([
          'generate',
          '--headless',
          '--json-file=   ',
          '--feature=todo',
          '--class=Task',
        ]),
        throwsA(isA<GenerationException>()),
      );
    });

    test('headless mode defaults to tool/schema.json and strips single quotes',
        () async {
      final toolDir = Directory(p.join(tempDir.path, 'tool'))..createSync();
      File(p.join(toolDir.path, 'schema.json'))
          .writeAsStringSync('{"id": 1, "title": "Default"}');

      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(
            workingDirectory: tempDir.path,
            io: testIo.io,
          ),
        );
      await runner.run([
        'generate',
        '--headless',
        '--feature=todo',
        '--class=Task',
        '--components=entity',
      ]);
      expect(testIo.exitCode(), equals(0));
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'todo',
            'domain',
            'entities',
            'task_entity.dart',
          ),
        ).existsSync(),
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
      expect(testIo.exitCode(), equals(0));
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'quoted',
            'domain',
            'entities',
            'item_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );
    });

    test('--dry-run leaves project directory completely untouched', () async {
      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(
            workingDirectory: tempDir.path,
            io: testIo.io,
          ),
        );
      await runner.run([
        'generate',
        '--headless',
        '--dry-run',
        '--json={"id": 1, "title": "Preview"}',
        '--feature=todo',
        '--class=Task',
        '--crud=list,get',
      ]);

      expect(testIo.exitCode(), equals(0));
      expect(Directory(p.join(tempDir.path, 'lib')).existsSync(), isFalse);
      final out = testIo.out.join('\n');
      expect(out, contains('Dry-run summary:'));
      expect(out, contains('[dry-run] Would create:'));
    });

    test('--force controls overwriting existing non-incremental files',
        () async {
      final io1 = _makeTestIo();
      final runner1 = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: io1.io),
        );
      await runner1.run([
        'generate',
        '--headless',
        '--json={"id": 1, "title": "V1"}',
        '--feature=todo',
        '--class=Task',
        '--components=entity',
      ]);

      final entityFile = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'todo',
          'domain',
          'entities',
          'task_entity.dart',
        ),
      );
      entityFile.writeAsStringSync('// custom edit\n');

      // Without --force: skips and warns.
      final ioSkip = _makeTestIo();
      final runnerSkip = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: ioSkip.io),
        );
      await runnerSkip.run([
        'generate',
        '--headless',
        '--json-output',
        '--json={"id": 1, "title": "V2"}',
        '--feature=todo',
        '--class=Task',
        '--components=entity',
      ]);
      final skipJson =
          jsonDecode(ioSkip.out.join('\n')) as Map<String, dynamic>;
      expect(skipJson['ok'], isTrue);
      expect(
        skipJson['skipped'],
        equals(['lib/features/todo/domain/entities/task_entity.dart']),
      );
      expect((skipJson['warnings'] as List), isNotEmpty);
      expect(entityFile.readAsStringSync(), equals('// custom edit\n'));

      // With --force: overwrites and lists file in updated.
      final ioForce = _makeTestIo();
      final runnerForce = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: ioForce.io),
        );
      await runnerForce.run([
        'generate',
        '--headless',
        '--force',
        '--json-output',
        '--json={"id": 1, "title": "V2"}',
        '--feature=todo',
        '--class=Task',
        '--components=entity',
      ]);
      final forceJson =
          jsonDecode(ioForce.out.join('\n')) as Map<String, dynamic>;
      expect(forceJson['ok'], isTrue);
      expect(
        forceJson['updated'],
        equals(['lib/features/todo/domain/entities/task_entity.dart']),
      );
      expect(entityFile.readAsStringSync(), contains('class TaskEntity'));
    });

    test('--json-file handles nested objects, lists, quotes, and Unicode',
        () async {
      final schemaFile = File(p.join(tempDir.path, 'complex_schema.json'))
        ..writeAsStringSync(
          jsonEncode({
            'id': 42,
            'title': 'سلام دنیا — "quoted" & \'single\'',
            'tags': ['dart', 'فلاتر'],
            'scores': [1, 2, 3],
            'author': {
              'name': 'Saeid',
              'links': [
                {'label': 'site', 'url': 'https://example.com'},
              ],
            },
          }),
        );

      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: testIo.io),
        );
      await runner.run([
        'generate',
        '--headless',
        '--json-file=${schemaFile.path}',
        '--feature=articles',
        '--class=Article',
        '--crud=list,get,add,update,delete',
        '--json-output',
      ]);

      expect(testIo.exitCode(), equals(0));
      final rawOut = testIo.out.join('\n');
      expect(_ansiPattern.hasMatch(rawOut), isFalse);
      final parsed = jsonDecode(rawOut) as Map<String, dynamic>;
      expect(parsed['ok'], isTrue);
      expect(parsed['version'], equals(kGeneratorVersion));
      expect(parsed['command'], equals('generate'));
      expect(parsed['dryRun'], isFalse);
      expect(parsed['feature'], equals('articles'));
      expect(parsed['className'], equals('Article'));
      expect(parsed['error'], isNull);
      expect(
        parsed['created'],
        contains('lib/features/articles/domain/entities/author_entity.dart'),
      );
      expect(
        parsed['created'],
        contains('lib/features/articles/domain/entities/links_entity.dart'),
      );
      expect(
        parsed['created'],
        contains(
          'lib/features/articles/presentation/controllers/articles_controller.dart',
        ),
      );
    });

    test('sets non-zero exitCode when generation fails on invalid JSON',
        () async {
      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: testIo.io),
        );
      await runner.run([
        'generate',
        '--headless',
        '--json={broken',
        '--feature=todo',
        '--class=Task',
      ]);
      expect(testIo.exitCode(), equals(1));
    });

    test('--json-output emits valid JSON error envelope on failure', () async {
      // Mutual exclusion with --json and --json-file
      final ioMutex = _makeTestIo();
      final runnerMutex = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: ioMutex.io),
        );
      await runnerMutex.run([
        'generate',
        '--headless',
        '--json-output',
        '--json={"id": 1}',
        '--json-file=missing.json',
        '--feature=todo',
        '--class=Task',
      ]);
      expect(ioMutex.exitCode(), equals(1));
      final mutexRaw = ioMutex.out.join('\n');
      expect(_ansiPattern.hasMatch(mutexRaw), isFalse);
      final mutexJson = jsonDecode(mutexRaw) as Map<String, dynamic>;
      expect(mutexJson['ok'], isFalse);
      expect(mutexJson['command'], equals('generate'));
      expect((mutexJson['error'] as Map)['code'], equals('generation_error'));

      // Missing --json-file
      final ioMissing = _makeTestIo();
      final runnerMissing = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(
            workingDirectory: tempDir.path,
            io: ioMissing.io,
          ),
        );
      await runnerMissing.run([
        'generate',
        '--headless',
        '--json-output',
        '--json-file=does_not_exist.json',
        '--feature=todo',
        '--class=Task',
      ]);
      expect(ioMissing.exitCode(), equals(1));
      final missingRaw = ioMissing.out.join('\n');
      expect(_ansiPattern.hasMatch(missingRaw), isFalse);
      final missingJson = jsonDecode(missingRaw) as Map<String, dynamic>;
      expect(missingJson['ok'], isFalse);
      expect(
        (missingJson['error'] as Map)['code'],
        equals('json_schema_error'),
      );

      // Missing --feature without --headless in --json-output mode
      final ioNoFeature = _makeTestIo();
      final runnerNoFeature = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(
            workingDirectory: tempDir.path,
            io: ioNoFeature.io,
          ),
        );
      await runnerNoFeature.run([
        'generate',
        '--json-output',
        '--json={"id": 1}',
      ]);
      expect(ioNoFeature.exitCode(), equals(1));
      final noFeatureJson =
          jsonDecode(ioNoFeature.out.join('\n')) as Map<String, dynamic>;
      expect(noFeatureJson['ok'], isFalse);
      expect(
        (noFeatureJson['error'] as Map)['code'],
        equals('generation_error'),
      );
    });

    test('supports full interactive stdin flow with multiline JSON & retries',
        () async {
      final testIo = _makeTestIo(
        inputLines: [
          '{"id": 1,',
          '"title": "Interactive"}',
          '', // empty required feature -> retry
          'BadFeature', // invalid camelCase -> retry
          'notes', // valid feature
          'note', // invalid PascalCase -> retry
          'Note', // valid class
          '9,x', // invalid CRUD -> retry
          '1,4', // list, update
          'y', // Entity
          'n', // Model
          'a', // All remaining
        ],
      );
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: testIo.io),
        );

      await runner.run(['generate']);
      expect(testIo.exitCode(), equals(0));
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'notes',
            'domain',
            'entities',
            'note_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'notes',
            'data',
            'models',
            'note_model.dart',
          ),
        ).existsSync(),
        isFalse,
      );
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'notes',
            'presentation',
            'controllers',
            'notes_controller.dart',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        testIo.out.join('\n'),
        contains('This field is required.'),
      );
      expect(
        testIo.out.join('\n'),
        contains('Invalid camelCase format.'),
      );
    });

    test('supports interactive default schema, CRUD 0/empty, and quit cancel',
        () async {
      final toolDir = Directory(p.join(tempDir.path, 'tool'))..createSync();
      File(p.join(toolDir.path, 'schema.json'))
          .writeAsStringSync('{"id": 1, "name": "Default"}');

      final ioDefault = _makeTestIo(
        inputLines: [
          '', // default tool/schema.json
          'orders',
          'Order',
          '0', // all CRUD
          'n', 'n', 'n', 'n', 'n', 'n', 'n', 'n', 'n', 'n',
        ],
      );
      final runner1 = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(
            workingDirectory: tempDir.path,
            io: ioDefault.io,
          ),
        );
      await runner1.run(['generate']);
      expect(ioDefault.exitCode(), equals(0));
      expect(
        ioDefault.out.join('\n'),
        contains('Using default value: tool/schema.json'),
      );

      final ioQuit = _makeTestIo(
        inputLines: [
          '{"id": 1}',
          'orders',
          'Order',
          'q',
        ],
      );
      final runner2 = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          GenerateCodeCommand(workingDirectory: tempDir.path, io: ioQuit.io),
        );
      await runner2.run(['generate']);
      expect(ioQuit.exitCode(), equals(1));
      expect(ioQuit.err.join('\n'), contains('cancelled'));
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
      expect(help.stdout.toString(), contains('ai-init'));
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

      final badFlagJson = await Process.run(
        'dart',
        [cliPath, 'generate', '--headless', '--json-output', '--bogus-flag'],
        workingDirectory: tempDir.path,
      );
      expect(badFlagJson.exitCode, equals(1));
      final badJson =
          jsonDecode(badFlagJson.stdout.toString()) as Map<String, dynamic>;
      expect(badJson['ok'], isFalse);
      expect((badJson['error'] as Map)['code'], equals('usage_error'));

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
            '--json-output',
          ],
          workingDirectory: emptyDir.path,
        );
        expect(noPubspec.exitCode, equals(1));
        final noPubspecJson =
            jsonDecode(noPubspec.stdout.toString()) as Map<String, dynamic>;
        expect(noPubspecJson['ok'], isFalse);
        expect(
          (noPubspecJson['error'] as Map)['code'],
          equals('project_error'),
        );
      } finally {
        emptyDir.deleteSync(recursive: true);
      }
    });

    test('init and generate --headless --json-output succeed via subprocess',
        () async {
      final initResult = await Process.run(
        'dart',
        [cliPath, 'init', '--http=dio'],
        workingDirectory: tempDir.path,
      );
      expect(initResult.exitCode, equals(0), reason: '${initResult.stderr}');

      File(p.join(tempDir.path, 'schema.json'))
          .writeAsStringSync('{"id": 1, "title": "Ship سلام"}');

      final dryRun = await Process.run(
        'dart',
        [
          cliPath,
          'generate',
          '--headless',
          '--dry-run',
          '--json-output',
          '--json-file=schema.json',
          '--feature=todo',
          '--class=Task',
          '--crud=list,get,add,update,delete',
          '--components=all',
        ],
        workingDirectory: tempDir.path,
      );
      expect(dryRun.exitCode, equals(0), reason: '${dryRun.stderr}');
      final dryJson =
          jsonDecode(dryRun.stdout.toString()) as Map<String, dynamic>;
      expect(dryJson['ok'], isTrue);
      expect(dryJson['dryRun'], isTrue);
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'todo',
            'domain',
            'entities',
            'task_entity.dart',
          ),
        ).existsSync(),
        isFalse,
      );

      final genResult = await Process.run(
        'dart',
        [
          cliPath,
          'generate',
          '--headless',
          '--json-output',
          '--json-file=schema.json',
          '--feature=todo',
          '--class=Task',
          '--crud=list,get,add,update,delete',
          '--components=all',
        ],
        workingDirectory: tempDir.path,
      );
      expect(genResult.exitCode, equals(0), reason: '${genResult.stderr}');
      final genText = genResult.stdout.toString();
      expect(_ansiPattern.hasMatch(genText), isFalse);
      final genJson = jsonDecode(genText) as Map<String, dynamic>;
      expect(genJson['ok'], isTrue);
      expect(genJson['dryRun'], isFalse);
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'todo',
            'domain',
            'entities',
            'task_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );
    });
  });
}
