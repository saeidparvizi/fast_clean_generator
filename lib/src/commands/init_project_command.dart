import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../generators/core_generators.dart';
import '../helpers/cli_io.dart';
import '../helpers/file_helpers.dart';
import '../helpers/project_helpers.dart';
import '../helpers/terminal_style.dart';

/// Initializes an existing Flutter project with Clean Architecture scaffolding.
class InitProjectCommand extends Command<void> {
  final String? _workingDirectory;
  final CliIO _io;

  @override
  String get name => 'init';

  @override
  String get description =>
      'Initializes a new Flutter project with Clean Architecture structure and core files.';

  /// Creates an [InitProjectCommand] and registers its CLI options.
  ///
  /// Optional [workingDirectory] and [io] adapters can be provided for
  /// isolated testing without mutating global process state.
  InitProjectCommand({
    String? workingDirectory,
    CliIO? io,
  })  : _workingDirectory = workingDirectory,
        _io = io ?? CliIO() {
    argParser.addOption(
      'http',
      abbr: 'n',
      help: 'Choose the networking library to use.',
      allowed: ['get', 'dio'],
      defaultsTo: 'get',
    );
  }

  @override
  Future<void> run() async {
    final rootDir = _workingDirectory ?? Directory.current.path;

    _io.writeln(
      TerminalStyle.bold('🚀 Initializing Clean Architecture Structure...'),
    );

    final projectName = detectProjectName(workingDirectory: rootDir);
    _io.writeln(TerminalStyle.info('Project Name: $projectName'));

    final httpLibrary = argResults?['http'] as String? ?? 'get';
    _io.writeln(
      TerminalStyle.info('Networking Library: ${httpLibrary.toUpperCase()}'),
    );

    // 1. Create Core Directories
    _createDirectories(rootDir);

    // 2. Create Core Files
    await _createCoreFiles(rootDir, httpLibrary);

    // 3. Update pubspec.yaml dependencies
    await _updatePubspec(rootDir, httpLibrary);

    _io.writeln(TerminalStyle.success('\n✅ Project initialized successfully!'));
    _io.writeln(
      TerminalStyle.info('Run "flutter pub get" to install dependencies.'),
    );
    _io.writeln(
      TerminalStyle.info(
        'Then you can start generating features using "fcg generate"',
      ),
    );
  }

  void _createDirectories(String rootDir) {
    final dirs = [
      p.join('lib', 'core', 'data', 'network'),
      p.join('lib', 'core', 'exceptions'),
      p.join('lib', 'core', 'helpers'),
      p.join('lib', 'core', 'routes'),
      p.join('lib', 'core', 'use_case'),
      p.join('lib', 'core', 'utils'),
      p.join('lib', 'core', 'widgets'),
      p.join('lib', 'core', 'theme'),
      p.join('lib', 'core', 'translations'),
      p.join('lib', 'features'),
    ];

    _io.writeln(TerminalStyle.info('\n📂 Creating Directories...'));
    for (final dir in dirs) {
      Directory(p.join(rootDir, dir)).createSync(recursive: true);
      _io.writeln('  ✓ Created: $dir');
    }
  }

  Future<void> _createCoreFiles(String rootDir, String httpLibrary) async {
    _io.writeln(TerminalStyle.info('\n📄 Generating Core Files...'));

    final files = {
      p.join('lib', 'core', 'exceptions', 'failure.dart'):
          CoreGenerator.generateFailure(),
      p.join('lib', 'core', 'exceptions', 'server_exception.dart'):
          CoreGenerator.generateServerException(),
      p.join('lib', 'core', 'use_case', 'base_use_case.dart'):
          CoreGenerator.generateUseCase(),
      p.join('lib', 'core', 'utils', 'repository_executor.dart'):
          CoreGenerator.generateRepositoryExecutor(),
      p.join('lib', 'core', 'utils', 'utils.dart'):
          CoreGenerator.generateUtils(),
      p.join('lib', 'core', 'data', 'network', 'api_provider.dart'):
          httpLibrary == 'dio'
              ? CoreGenerator.generateDioProvider()
              : CoreGenerator.generateApiProvider(),
      p.join('lib', 'core', 'helpers', 'api_helper.dart'): httpLibrary == 'dio'
          ? CoreGenerator.generateDioHelper()
          : CoreGenerator.generateApiHelper(),
      p.join('lib', 'core', 'routes', 'app_routes.dart'):
          CoreGenerator.generateInitialAppRoutes(),
      p.join('lib', 'core', 'routes', 'app_pages.dart'):
          CoreGenerator.generateInitialAppPages(),
      p.join('lib', 'core', 'widgets', 'input.dart'):
          CoreGenerator.generateAppInput(),
      p.join('lib', 'core', 'widgets', 'appbar.dart'):
          CoreGenerator.generateAppAppbar(),
      p.join('lib', 'core', 'theme', 'app_colors.dart'):
          CoreGenerator.generateAppColors(),
      p.join('lib', 'core', 'theme', 'app_theme.dart'):
          CoreGenerator.generateAppTheme(),
      p.join('lib', 'core', 'translations', 'app_translations.dart'):
          CoreGenerator.generateAppTranslations(),
      p.join('lib', 'core', 'translations', 'en_us.dart'):
          CoreGenerator.generateEnUs(),
    };

    for (final entry in files.entries) {
      final fullPath = p.join(rootDir, entry.key);
      final file = File(fullPath);
      if (file.existsSync()) {
        _io.writeln(
          TerminalStyle.warning(
            '  ⚠ Skipped (Already exists): ${entry.key}',
          ),
        );
        continue;
      }
      await writeFile(fullPath, entry.value);
      _io.writeln(TerminalStyle.success('  ✓ Generated: ${entry.key}'));
    }

    // Special handling for main.dart (overwrite default Flutter counter app)
    final mainDartPath = p.join('lib', 'main.dart');
    await writeFile(
      p.join(rootDir, mainDartPath),
      CoreGenerator.generateMainDart(),
    );
    _io.writeln(
      TerminalStyle.success(
        '  ✓ Updated: $mainDartPath (Set up GetMaterialApp)',
      ),
    );
  }

  Future<void> _updatePubspec(String rootDir, String httpLibrary) async {
    _io.writeln(
        TerminalStyle.info('\n📦 Updating pubspec.yaml dependencies...'));

    final file = File(p.join(rootDir, 'pubspec.yaml'));
    if (!file.existsSync()) {
      _io.writeError(TerminalStyle.error('✕ pubspec.yaml not found!'));
      _io.setExitCode(1);
      return;
    }

    final lines = await file.readAsLines();
    final dependenciesToAdd = {
      'get': '^4.6.6',
      'dartz': '^0.10.1',
      'equatable': '^2.0.5',
      if (httpLibrary == 'dio') 'dio': '^5.4.1',
    };

    int dependenciesLineIndex = -1;
    bool inDependenciesSection = false;
    final existingDeps = <String>{};

    for (int i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final trimmed = raw.trim();
      final isTopLevelKey = raw.isNotEmpty &&
          !raw.startsWith(' ') &&
          !raw.startsWith('\t') &&
          !trimmed.startsWith('#');

      if (isTopLevelKey) {
        if (RegExp(r'^dependencies:\s*(?:#.*)?$').hasMatch(raw)) {
          dependenciesLineIndex = i;
          inDependenciesSection = true;
        } else {
          inDependenciesSection = false;
        }
        continue;
      }

      if (inDependenciesSection &&
          trimmed.isNotEmpty &&
          !trimmed.startsWith('#')) {
        for (final dep in dependenciesToAdd.keys) {
          if (RegExp('^${RegExp.escape(dep)}\\s*:').hasMatch(trimmed)) {
            existingDeps.add(dep);
          }
        }
      }
    }

    if (dependenciesLineIndex == -1) {
      lines.add('dependencies:');
      dependenciesLineIndex = lines.length - 1;
    }

    bool changed = false;
    int insertOffset = 1;
    for (final entry in dependenciesToAdd.entries) {
      if (!existingDeps.contains(entry.key)) {
        lines.insert(
          dependenciesLineIndex + insertOffset,
          '  ${entry.key}: ${entry.value}',
        );
        _io.writeln('  + Added dependency: ${entry.key}');
        changed = true;
        insertOffset++;
      }
    }

    if (changed) {
      await file.writeAsString('${lines.join('\n')}\n');
      _io.writeln(TerminalStyle.success('  ✓ pubspec.yaml updated.'));
    } else {
      _io.writeln('  ℹ️ Dependencies already exist.');
    }
  }
}
