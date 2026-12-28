import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/ai_init_command.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/generators/ai_templates.dart';
import 'package:fast_clean_generator/src/helpers/cli_io.dart';
import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final RegExp _ansiPattern = RegExp(r'\x1B\[[0-9;]*m');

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
  group('AiInitCommand', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_ai_init_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('installs all targets with valid frontmatter and guarded sections',
        () async {
      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: testIo.io),
        );

      await runner.run(['ai-init']);
      expect(testIo.exitCode(), equals(0));

      final skillFile = File(
        p.join(
          tempDir.path,
          '.agents',
          'skills',
          'fast-clean-architecture',
          'SKILL.md',
        ),
      );
      final cursorFile = File(
        p.join(
          tempDir.path,
          '.cursor',
          'rules',
          'fast-clean-architecture.mdc',
        ),
      );
      final agentsFile = File(p.join(tempDir.path, 'AGENTS.md'));
      final copilotFile = File(
        p.join(tempDir.path, '.github', 'copilot-instructions.md'),
      );

      expect(skillFile.existsSync(), isTrue);
      expect(cursorFile.existsSync(), isTrue);
      expect(agentsFile.existsSync(), isTrue);
      expect(copilotFile.existsSync(), isTrue);

      final skill = skillFile.readAsStringSync();
      expect(skill, startsWith('---\n'));
      expect(skill, contains('name: fast-clean-architecture'));
      expect(skill, contains('description: '));
      expect(skill, contains('fcg mcp'));
      expect(skill, contains('fcg_inspect_project'));
      expect(skill, contains('fcg_init_project'));
      expect(skill, contains('fcg_generate_feature'));
      expect(skill, contains('fcg_setup_ai_skills'));
      expect(skill, contains('fcg generate --headless'));
      expect(skill, contains('--json-file'));
      expect(skill, contains('--json-output'));
      expect(skill, contains('NEVER hand-write'));

      final cursor = cursorFile.readAsStringSync();
      expect(cursor, startsWith('---\n'));
      expect(cursor, contains('description: '));
      expect(cursor, contains('globs: ["lib/**/*.dart"]'));
      expect(cursor, contains('alwaysApply: false'));
      expect(cursor, contains('fcg generate --headless'));

      for (final file in [agentsFile, copilotFile]) {
        final content = file.readAsStringSync();
        expect(content, contains(kAiSectionBeginMarker));
        expect(content, contains(kAiSectionEndMarker));
        expect(content, contains('fcg generate --headless'));
      }
    });

    test('preserves custom user text outside markers idempotently', () async {
      const agentsHeader = '# Team Rules\n\nAlways write tests.\n';
      const agentsFooter = '\n## Release Notes\nKeep CHANGELOG updated.\n';
      final agentsPath = p.join(tempDir.path, 'AGENTS.md');
      File(agentsPath).writeAsStringSync(
        '$agentsHeader\n$kAiSectionBeginMarker\nOLD STALE BLOCK\n$kAiSectionEndMarker\n$agentsFooter',
      );

      const copilotExisting =
          '# Existing Copilot Rules\nUse Riverpod for legacy widgets.\n';
      final copilotPath =
          p.join(tempDir.path, '.github', 'copilot-instructions.md');
      File(copilotPath)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(copilotExisting);

      final io1 = _makeTestIo();
      final runner1 = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: io1.io),
        );
      await runner1
          .run(['ai-init', '--target=agents,copilot', '--json-output']);

      final parsed1 = jsonDecode(io1.out.join('\n')) as Map<String, dynamic>;
      expect(parsed1['ok'], isTrue);
      expect(
        parsed1['updated'],
        equals(['AGENTS.md', '.github/copilot-instructions.md']),
      );

      final updatedAgents = File(agentsPath).readAsStringSync();
      expect(updatedAgents, startsWith(agentsHeader));
      expect(updatedAgents, endsWith(agentsFooter));
      expect(updatedAgents, isNot(contains('OLD STALE BLOCK')));
      expect(updatedAgents, contains('fcg generate --headless'));

      final updatedCopilot = File(copilotPath).readAsStringSync();
      expect(updatedCopilot, startsWith(copilotExisting));
      expect(updatedCopilot, contains(kAiSectionBeginMarker));
      expect(updatedCopilot, contains(kAiSectionEndMarker));

      // Second run must be a no-op (both skipped, user text untouched).
      final io2 = _makeTestIo();
      final runner2 = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: io2.io),
        );
      await runner2
          .run(['ai-init', '--target=agents,copilot', '--json-output']);
      final parsed2 = jsonDecode(io2.out.join('\n')) as Map<String, dynamic>;
      expect(parsed2['ok'], isTrue);
      expect(parsed2['updated'], isEmpty);
      expect(
        parsed2['skipped'],
        equals(['AGENTS.md', '.github/copilot-instructions.md']),
      );
      expect(File(agentsPath).readAsStringSync(), equals(updatedAgents));
      expect(File(copilotPath).readAsStringSync(), equals(updatedCopilot));
    });

    test('leaves files untouched and warns when markers are malformed',
        () async {
      final agentsPath = p.join(tempDir.path, 'AGENTS.md');
      const brokenContent = '# Header\n$kAiSectionBeginMarker\nmissing end\n';
      File(agentsPath).writeAsStringSync(brokenContent);

      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: testIo.io),
        );
      await runner.run(['ai-init', '--target=agents', '--json-output']);

      final parsed = jsonDecode(testIo.out.join('\n')) as Map<String, dynamic>;
      expect(parsed['ok'], isTrue);
      expect(parsed['skipped'], equals(['AGENTS.md']));
      expect((parsed['warnings'] as List), isNotEmpty);
      expect(File(agentsPath).readAsStringSync(), equals(brokenContent));
    });

    test('--dry-run creates zero files and reports planned creations',
        () async {
      final testIo = _makeTestIo();
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: testIo.io),
        );
      await runner.run(['ai-init', '--dry-run', '--json-output']);

      final rawOut = testIo.out.join('\n');
      expect(_ansiPattern.hasMatch(rawOut), isFalse);
      final parsed = jsonDecode(rawOut) as Map<String, dynamic>;
      expect(parsed['ok'], isTrue);
      expect(parsed['version'], equals(kGeneratorVersion));
      expect(parsed['command'], equals('ai-init'));
      expect(parsed['dryRun'], isTrue);
      expect(
        parsed['created'],
        equals([
          '.agents/skills/fast-clean-architecture/SKILL.md',
          '.cursor/rules/fast-clean-architecture.mdc',
          'AGENTS.md',
          '.github/copilot-instructions.md',
        ]),
      );
      expect(tempDir.listSync(), isEmpty);
    });

    test('respects --force for standalone skill and cursor rule files',
        () async {
      final skillFile = File(
        p.join(
          tempDir.path,
          '.agents',
          'skills',
          'fast-clean-architecture',
          'SKILL.md',
        ),
      )
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('# custom skill\n');

      // Without --force: skips and warns.
      final ioSkip = _makeTestIo();
      final runnerSkip = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioSkip.io),
        );
      await runnerSkip.run(['ai-init', '--target=skill', '--json-output']);
      final skippedJson =
          jsonDecode(ioSkip.out.join('\n')) as Map<String, dynamic>;
      expect(
        skippedJson['skipped'],
        equals(['.agents/skills/fast-clean-architecture/SKILL.md']),
      );
      expect((skippedJson['warnings'] as List), isNotEmpty);
      expect(skillFile.readAsStringSync(), equals('# custom skill\n'));

      // With --force: overwrites.
      final ioForce = _makeTestIo();
      final runnerForce = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioForce.io),
        );
      await runnerForce
          .run(['ai-init', '--target=skill', '--force', '--json-output']);
      final forcedJson =
          jsonDecode(ioForce.out.join('\n')) as Map<String, dynamic>;
      expect(
        forcedJson['updated'],
        equals(['.agents/skills/fast-clean-architecture/SKILL.md']),
      );
      expect(
        skillFile.readAsStringSync(),
        contains('name: fast-clean-architecture'),
      );
    });

    test('validates --target and emits valid JSON error with --json-output',
        () async {
      final ioErr = _makeTestIo();
      final runnerErr = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioErr.io),
        );
      await runnerErr.run(['ai-init', '--target=unknown', '--json-output']);
      expect(ioErr.exitCode(), equals(1));
      final raw = ioErr.out.join('\n');
      expect(_ansiPattern.hasMatch(raw), isFalse);
      final parsed = jsonDecode(raw) as Map<String, dynamic>;
      expect(parsed['ok'], isFalse);
      expect(parsed['command'], equals('ai-init'));
      expect((parsed['error'] as Map)['code'], equals('generation_error'));

      final ioThrow = _makeTestIo();
      final runnerThrow = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioThrow.io),
        );
      await expectLater(
        () => runnerThrow.run(['ai-init', '--target=,,,']),
        throwsA(isA<GenerationException>()),
      );
    });

    test('supports CLI subprocess execution with --json-output', () async {
      final cliPath = p.join(
        Directory.current.path,
        'bin',
        'fast_clean_generator.dart',
      );
      final result = await Process.run(
        'dart',
        [cliPath, 'ai-init', '--target=cursor,agents', '--json-output'],
        workingDirectory: tempDir.path,
      );
      expect(result.exitCode, equals(0), reason: '${result.stderr}');
      final stdoutText = result.stdout.toString();
      expect(_ansiPattern.hasMatch(stdoutText), isFalse);
      final parsed = jsonDecode(stdoutText) as Map<String, dynamic>;
      expect(parsed['ok'], isTrue);
      expect(parsed['command'], equals('ai-init'));
      expect(
        parsed['created'],
        equals([
          '.cursor/rules/fast-clean-architecture.mdc',
          'AGENTS.md',
        ]),
      );
    });

    test('prints human-readable summaries for create, dry-run, skip, and warn',
        () async {
      // Dry-run create
      final ioDry = _makeTestIo();
      final runnerDry = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioDry.io),
        );
      await runnerDry.run(['ai-init', '--dry-run']);
      expect(
        ioDry.out.join('\n'),
        contains('Dry-run summary: 4 create, 0 update, 0 skip.'),
      );

      // Actual create
      final ioCreate = _makeTestIo();
      final runnerCreate = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioCreate.io),
        );
      await runnerCreate.run(['ai-init']);
      expect(
        ioCreate.out.join('\n'),
        contains('AI instructions installed successfully!'),
      );

      // Second run: unchanged skips across standalone and marker-guarded files
      final ioSkip = _makeTestIo();
      final runnerSkip = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioSkip.io),
        );
      await runnerSkip.run(['ai-init']);
      expect(
        ioSkip.out.join('\n'),
        contains('Skipped (unchanged)'),
      );

      // Force update on customized standalone file + malformed marker warning
      final skillFile = File(
        p.join(
          tempDir.path,
          '.agents',
          'skills',
          'fast-clean-architecture',
          'SKILL.md',
        ),
      )..writeAsStringSync('# outdated\n');
      File(p.join(tempDir.path, 'AGENTS.md'))
          .writeAsStringSync('$kAiSectionEndMarker\n$kAiSectionBeginMarker\n');

      final ioDryWarn = _makeTestIo();
      final runnerDryWarn = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioDryWarn.io),
        );
      await runnerDryWarn.run(['ai-init', '--dry-run', '--target=skill']);
      expect(
        ioDryWarn.out.join('\n'),
        contains('Would skip (exists; pass --force to overwrite)'),
      );

      final ioForce = _makeTestIo();
      final runnerForce = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioForce.io),
        );
      await runnerForce.run(['ai-init', '--force', '--target=skill,agents']);
      expect(ioForce.out.join('\n'), contains('Updated:'));
      expect(ioForce.out.join('\n'), contains('Malformed'));
      expect(
        skillFile.readAsStringSync(),
        contains('name: fast-clean-architecture'),
      );

      // Human-mode skip on existing customized standalone file
      skillFile.writeAsStringSync('# custom\n');
      final ioSkipCustom = _makeTestIo();
      final runnerSkipCustom = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioSkipCustom.io),
        );
      await runnerSkipCustom.run(['ai-init', '--target=skill']);
      expect(
        ioSkipCustom.out.join('\n'),
        contains('Skipped (exists; pass --force to overwrite)'),
      );
    });

    test('composes stack-aware AI templates for getx, bloc/cubit, and riverpod',
        () async {
      // BLoC + Cubit detected from fcg.yaml
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: bloc_demo\ndependencies:\n  flutter_bloc: ^8.1.6\n',
      );
      File(p.join(tempDir.path, 'fcg.yaml')).writeAsStringSync(
        'schema_version: 2\nstate: bloc\nhttp: dio\nrouter: go_router\ndi: get_it\nbloc_style: cubit\n',
      );

      final ioBloc = _makeTestIo();
      final runnerBloc = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioBloc.io),
        );
      await runnerBloc.run(['ai-init', '--force']);
      final skillBloc = File(
        p.join(
          tempDir.path,
          '.agents',
          'skills',
          'fast-clean-architecture',
          'SKILL.md',
        ),
      ).readAsStringSync();
      expect(skillBloc, contains('BLoC (cubit)'));
      expect(skillBloc, contains('part of'));
      expect(skillBloc, contains('context.push<bool>'));
      expect(skillBloc, contains('sealed class'));
      expect(skillBloc, contains('get_it'));
      expect(skillBloc, contains('go_router'));

      // Riverpod override via --state=riverpod
      final ioRiverpod = _makeTestIo();
      final runnerRiverpod = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioRiverpod.io),
        );
      await runnerRiverpod.run(['ai-init', '--force', '--state=riverpod']);
      final skillRiverpod = File(
        p.join(
          tempDir.path,
          '.agents',
          'skills',
          'fast-clean-architecture',
          'SKILL.md',
        ),
      ).readAsStringSync();
      expect(skillRiverpod, contains('Riverpod (AsyncNotifier)'));
      expect(skillRiverpod, contains('apiClientProvider'));
      expect(skillRiverpod, contains('ref.invalidateSelf()'));
      expect(skillRiverpod, contains('ref.watch'));
      expect(skillRiverpod, contains('AsyncValue'));
      final agentsRiverpod =
          File(p.join(tempDir.path, 'AGENTS.md')).readAsStringSync();
      expect(agentsRiverpod, contains('Riverpod (AsyncNotifier)'));
      final cursorRiverpod = File(
        p.join(
          tempDir.path,
          '.cursor',
          'rules',
          'fast-clean-architecture.mdc',
        ),
      ).readAsStringSync();
      expect(cursorRiverpod, contains('Riverpod (AsyncNotifier)'));

      // Explicit GetX override
      final ioGetx = _makeTestIo();
      final runnerGetx = CommandRunner<void>('fcg', 'test')
        ..addCommand(
          AiInitCommand(workingDirectory: tempDir.path, io: ioGetx.io),
        );
      await runnerGetx.run(['ai-init', '--force', '--state=getx']);
      final skillGetx = File(
        p.join(
          tempDir.path,
          '.agents',
          'skills',
          'fast-clean-architecture',
          'SKILL.md',
        ),
      ).readAsStringSync();
      expect(skillGetx, contains('GetX'));
      expect(skillGetx, contains('Bindings'));
      expect(skillGetx, contains('GetPage'));
    });
  });
}
