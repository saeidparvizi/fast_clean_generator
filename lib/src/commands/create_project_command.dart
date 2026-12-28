import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../helpers/cli_io.dart';
import '../helpers/naming_helpers.dart';
import '../helpers/terminal_style.dart';
import 'init_project_command.dart';

/// Function signature for running an external process (used for testing).
typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Function signature for initializing Clean Architecture in the created
/// project directory.
typedef InitProjectRunner = Future<void> Function();

/// Function signature for initializing Clean Architecture in [targetDir]
/// without mutating [Directory.current].
typedef InitProjectDirRunner = Future<void> Function(String targetDir);

/// Creates a new Flutter project and initializes it with Clean Architecture.
class CreateProjectCommand extends Command<void> {
  final ProcessRunner _processRunner;
  final InitProjectRunner? _initRunner;
  final InitProjectDirRunner? _initDirRunner;
  final String? _workingDirectory;
  final CliIO _io;

  @override
  String get name => 'create';

  @override
  String get description =>
      'Creates a new Flutter project and initializes it with Clean Architecture.';

  @override
  String get invocation => 'fcg create <project_name> [options]';

  /// Creates a [CreateProjectCommand] and registers its CLI options.
  ///
  /// Optional [processRunner], [initDirRunner], [initRunner],
  /// [workingDirectory], and [io] callbacks can be supplied for testing
  /// without invoking the real `flutter` binary or mutating global state.
  CreateProjectCommand({
    ProcessRunner? processRunner,
    InitProjectRunner? initRunner,
    InitProjectDirRunner? initDirRunner,
    String? workingDirectory,
    CliIO? io,
  })  : _processRunner = processRunner ??
            ((exe, args) => Process.run(
                  exe,
                  args,
                  workingDirectory: workingDirectory ?? Directory.current.path,
                )),
        _initRunner = initRunner,
        _initDirRunner = initDirRunner,
        _workingDirectory = workingDirectory,
        _io = io ?? CliIO() {
    argParser.addOption(
      'org',
      abbr: 'o',
      help:
          'The organization responsible for your new Flutter project, in reverse domain name notation.',
      valueHelp: 'com.example',
    );
  }

  @override
  Future<void> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      _io.writeError(TerminalStyle.error('✕ Please provide a project name.'));
      _io.writeError(TerminalStyle.info('Example: fcg create my_awesome_app'));
      _io.setExitCode(1);
      return;
    }

    final projectName = rest.first.trim();
    if (!isValidDartPackageName(projectName)) {
      _io.writeError(
        TerminalStyle.error(
          '✕ Invalid project name "$projectName". Use lowercase snake_case '
          '(e.g., my_awesome_app).',
        ),
      );
      _io.setExitCode(1);
      return;
    }

    final org = argResults?['org'] as String?;

    _io.writeln(
      TerminalStyle.bold('🏗️ Creating Flutter project: $projectName...'),
    );

    // 1. Run flutter create
    final flutterArgs = ['create', projectName];
    if (org != null && org.trim().isNotEmpty) {
      flutterArgs.addAll(['--org', org.trim()]);
    }

    final result = await _processRunner('flutter', flutterArgs);

    if (result.exitCode != 0) {
      _io.writeError(TerminalStyle.error('✕ Flutter create failed:'));
      _io.writeError('${result.stderr}');
      _io.setExitCode(1);
      return;
    }

    _io.writeln(TerminalStyle.success('✓ Flutter project created.'));

    // 2. Resolve the created project directory without mutating cwd when possible
    final baseDir = _workingDirectory ?? Directory.current.path;
    final targetDir = Directory(p.join(baseDir, projectName));
    if (!targetDir.existsSync()) {
      _io.writeError(
        TerminalStyle.error(
          '✕ Created project directory not found: ${targetDir.path}',
        ),
      );
      _io.setExitCode(1);
      return;
    }

    _io.writeln(
      TerminalStyle.bold('\n🛠️ Initializing Clean Architecture layers...'),
    );
    final initDirRunner = _initDirRunner;
    final initRunner = _initRunner;
    if (initDirRunner != null) {
      await initDirRunner(targetDir.path);
    } else if (initRunner != null) {
      final previousDir = Directory.current;
      try {
        Directory.current = targetDir;
        await initRunner();
      } finally {
        Directory.current = previousDir;
      }
    } else {
      await InitProjectCommand(
        workingDirectory: targetDir.path,
        io: _io,
      ).run();
    }

    _io.writeln(TerminalStyle.success('\n🌟 Your project is ready!'));
    _io.writeln(TerminalStyle.info('Next steps:'));
    _io.writeln('  1. cd $projectName');
    _io.writeln('  2. fcg generate');
  }
}
