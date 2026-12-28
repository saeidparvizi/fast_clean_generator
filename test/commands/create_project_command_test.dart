import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/create_project_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('CreateProjectCommand', () {
    late Directory tempDir;
    late String originalCwd;

    setUp(() {
      originalCwd = Directory.current.path;
      tempDir = Directory.systemTemp.createTempSync('fcg_create_cmd_');
      Directory.current = tempDir;
      exitCode = 0;
    });

    tearDown(() {
      exitCode = 0;
      Directory.current = originalCwd;
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('sets exitCode to 1 when project name is missing', () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(CreateProjectCommand());
      await runner.run(['create']);
      expect(exitCode, equals(1));
    });

    test('sets exitCode to 1 for invalid project names', () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(CreateProjectCommand());
      await runner.run(['create', 'MyInvalidApp']);
      expect(exitCode, equals(1));
    });

    test('sets exitCode to 1 when flutter create fails', () async {
      final cmd = CreateProjectCommand(
        processRunner: (exe, args) async =>
            ProcessResult(1, 2, '', 'flutter error'),
      );
      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'valid_app']);
      expect(exitCode, equals(1));
    });

    test('sets exitCode to 1 when created directory is missing', () async {
      final cmd = CreateProjectCommand(
        processRunner: (exe, args) async => ProcessResult(1, 0, 'ok', ''),
      );
      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'valid_app']);
      expect(exitCode, equals(1));
    });

    test('passes --org, invokes initRunner inside new dir, and restores cwd',
        () async {
      List<String>? capturedArgs;
      String? initCwd;

      final cmd = CreateProjectCommand(
        processRunner: (exe, args) async {
          expect(exe, equals('flutter'));
          capturedArgs = args;
          Directory(p.join(Directory.current.path, 'my_app')).createSync();
          return ProcessResult(1, 0, 'created', '');
        },
        initRunner: () async {
          initCwd = Directory.current.path;
        },
      );

      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['create', 'my_app', '--org', 'com.example']);

      expect(exitCode, equals(0));
      expect(
          capturedArgs, equals(['create', 'my_app', '--org', 'com.example']));
      expect(
        Directory(initCwd!).resolveSymbolicLinksSync(),
        equals(
          Directory(p.join(tempDir.path, 'my_app')).resolveSymbolicLinksSync(),
        ),
      );
      expect(
        Directory.current.resolveSymbolicLinksSync(),
        equals(tempDir.resolveSymbolicLinksSync()),
      );
    });
  });
}
