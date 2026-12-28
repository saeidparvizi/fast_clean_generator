import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/create_project_command.dart';
import 'package:fast_clean_generator/src/helpers/cli_io.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

({CliIO io, List<String> out, List<String> err, int Function() exitCode})
    _makeTestIo() {
  final out = <String>[];
  final err = <String>[];
  int code = 0;
  final io = CliIO(
    writeln: out.add,
    write: out.add,
    writeError: err.add,
    readLine: () => null,
    setExitCode: (c) => code = c,
  );
  return (io: io, out: out, err: err, exitCode: () => code);
}

void main() {
  group('CreateProjectCommand', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_create_cmd_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('sets exitCode to 1 when project name is missing', () async {
      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          CreateProjectCommand(workingDirectory: tempDir.path, io: testIo.io),
        );
      await runner.run(['create']);
      expect(testIo.exitCode(), equals(1));
      expect(testIo.err.join('\n'), contains('provide a project name'));
    });

    test('sets exitCode to 1 for invalid project names', () async {
      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          CreateProjectCommand(workingDirectory: tempDir.path, io: testIo.io),
        );
      await runner.run(['create', 'MyInvalidApp']);
      expect(testIo.exitCode(), equals(1));
      expect(testIo.err.join('\n'), contains('Invalid project name'));
    });

    test('sets exitCode to 1 when flutter create fails', () async {
      final testIo = _makeTestIo();
      final cmd = CreateProjectCommand(
        workingDirectory: tempDir.path,
        io: testIo.io,
        processRunner: (exe, args) async =>
            ProcessResult(1, 2, '', 'flutter error'),
      );
      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'valid_app']);
      expect(testIo.exitCode(), equals(1));
      expect(testIo.err.join('\n'), contains('flutter error'));
    });

    test('sets exitCode to 1 when created directory is missing', () async {
      final testIo = _makeTestIo();
      final cmd = CreateProjectCommand(
        workingDirectory: tempDir.path,
        io: testIo.io,
        processRunner: (exe, args) async => ProcessResult(1, 0, 'ok', ''),
      );
      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'valid_app']);
      expect(testIo.exitCode(), equals(1));
      expect(testIo.err.join('\n'), contains('directory not found'));
    });

    test('passes --org and invokes initDirRunner with target dir path',
        () async {
      List<String>? capturedArgs;
      String? initTargetDir;
      final testIo = _makeTestIo();

      final cmd = CreateProjectCommand(
        workingDirectory: tempDir.path,
        io: testIo.io,
        processRunner: (exe, args) async {
          expect(exe, equals('flutter'));
          capturedArgs = args;
          Directory(p.join(tempDir.path, 'my_app')).createSync();
          return ProcessResult(1, 0, 'created', '');
        },
        initDirRunner: (targetDir) async {
          initTargetDir = targetDir;
        },
      );

      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'my_app', '--org', 'com.example']);

      expect(testIo.exitCode(), equals(0));
      expect(
        capturedArgs,
        equals(['create', 'my_app', '--org', 'com.example']),
      );
      expect(
        Directory(initTargetDir!).resolveSymbolicLinksSync(),
        equals(
          Directory(p.join(tempDir.path, 'my_app')).resolveSymbolicLinksSync(),
        ),
      );
    });

    test('runs built-in InitProjectCommand inside target directory', () async {
      final testIo = _makeTestIo();
      final cmd = CreateProjectCommand(
        workingDirectory: tempDir.path,
        io: testIo.io,
        processRunner: (exe, args) async {
          final appDir = Directory(p.join(tempDir.path, 'full_app'))
            ..createSync();
          File(p.join(appDir.path, 'pubspec.yaml'))
              .writeAsStringSync('name: full_app\n');
          return ProcessResult(1, 0, 'created', '');
        },
      );

      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'full_app']);

      expect(testIo.exitCode(), equals(0));
      expect(
        File(p.join(tempDir.path, 'full_app', 'lib', 'main.dart')).existsSync(),
        isTrue,
      );
    });
  });
}
