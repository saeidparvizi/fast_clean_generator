import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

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

/// Creates a new Flutter project and initializes it with Clean Architecture.
class CreateProjectCommand extends Command<void> {
  final ProcessRunner _processRunner;
  final InitProjectRunner _initRunner;

  @override
  String get name => 'create';

  @override
  String get description =>
      'Creates a new Flutter project and initializes it with Clean Architecture.';

  @override
  String get invocation => 'fcg create <project_name> [options]';

  /// Creates a [CreateProjectCommand] and registers its CLI options.
  ///
  /// Optional [processRunner] and [initRunner] callbacks can be supplied for
  /// testing without invoking the real `flutter` binary.
  CreateProjectCommand({
    ProcessRunner? processRunner,
    InitProjectRunner? initRunner,
  })  : _processRunner = processRunner ?? Process.run,
        _initRunner = initRunner ?? (() => InitProjectCommand().run()) {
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
      stderr.writeln(TerminalStyle.error('✕ Please provide a project name.'));
      stderr.writeln(TerminalStyle.info('Example: fcg create my_awesome_app'));
      exitCode = 1;
      return;
    }

    final projectName = rest.first.trim();
    if (!isValidDartPackageName(projectName)) {
      stderr.writeln(
        TerminalStyle.error(
          '✕ Invalid project name "$projectName". Use lowercase snake_case '
          '(e.g., my_awesome_app).',
        ),
      );
      exitCode = 1;
      return;
    }

    final org = argResults?['org'] as String?;

    print(TerminalStyle.bold('🏗️ Creating Flutter project: $projectName...'));

    // 1. Run flutter create
    final flutterArgs = ['create', projectName];
    if (org != null && org.trim().isNotEmpty) {
      flutterArgs.addAll(['--org', org.trim()]);
    }

    final result = await _processRunner('flutter', flutterArgs);

    if (result.exitCode != 0) {
      stderr.writeln(TerminalStyle.error('✕ Flutter create failed:'));
      stderr.writeln(result.stderr);
      exitCode = 1;
      return;
    }

    print(TerminalStyle.success('✓ Flutter project created.'));

    // 2. Change directory to the new project safely and restore afterwards
    final previousDir = Directory.current;
    final targetDir = Directory(p.join(previousDir.path, projectName));
    if (!targetDir.existsSync()) {
      stderr.writeln(
        TerminalStyle.error(
          '✕ Created project directory not found: ${targetDir.path}',
        ),
      );
      exitCode = 1;
      return;
    }

    try {
      Directory.current = targetDir;

      // 3. Run the Init logic
      print(
        TerminalStyle.bold('\n🛠️ Initializing Clean Architecture layers...'),
      );
      await _initRunner();
    } finally {
      Directory.current = previousDir;
    }

    print(TerminalStyle.success('\n🌟 Your project is ready!'));
    print(TerminalStyle.info('Next steps:'));
    print('  1. cd $projectName');
    print('  2. fcg generate');
  }
}
