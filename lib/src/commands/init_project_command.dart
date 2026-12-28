import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../generators/core_generators.dart';
import '../helpers/cli_io.dart';
import '../helpers/file_helpers.dart';
import '../helpers/project_helpers.dart';
import '../helpers/terminal_style.dart';
import '../models/generation_result.dart';

/// Core directories created when initializing a Flutter project for Clean
/// Architecture.
List<String> coreProjectDirectories() => <String>[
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

/// Core Dart files generated during Clean Architecture project initialization.
Map<String, String> coreProjectFiles(String httpLibrary) => <String, String>{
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

/// Outcome returned by [initializeFlutterProject].
class InitProjectOutcome {
  /// Detected Dart/Flutter package name from `pubspec.yaml`.
  final String projectName;

  /// Selected HTTP networking library (`'get'` or `'dio'`).
  final String httpLibrary;

  /// Structured created, updated, skipped, and warning file lists.
  final GenerationResult result;

  /// Dependency package names added (or planned to be added) to `pubspec.yaml`.
  final List<String> addedDependencies;

  /// Creates an immutable [InitProjectOutcome].
  InitProjectOutcome({
    required this.projectName,
    required this.httpLibrary,
    required this.result,
    List<String> addedDependencies = const [],
  }) : addedDependencies = List<String>.unmodifiable(addedDependencies);
}

/// Initializes a Flutter project at [workingDirectory] with Clean Architecture
/// directories, core files, `lib/main.dart`, and `pubspec.yaml` dependencies.
///
/// When [dryRun] is `true`, plans all changes without writing to disk.
/// Optional [validatePath] is invoked before accessing each relative target
/// path so callers (such as the MCP server) can enforce containment checks.
Future<InitProjectOutcome> initializeFlutterProject({
  required String workingDirectory,
  required String httpLibrary,
  bool dryRun = false,
  void Function(String line)? log,
  void Function(String path)? validatePath,
}) async {
  final emit = log ?? (_) {};
  void checkPath(String relPath) {
    if (validatePath != null) {
      validatePath(relPath);
    }
  }

  checkPath('pubspec.yaml');
  final projectName = detectProjectName(workingDirectory: workingDirectory);

  final createdFiles = <String>[];
  final updatedFiles = <String>[];
  final skippedFiles = <String>[];
  final warnings = <String>[];
  final addedDeps = <String>[];

  // 1. Validate and create core directories
  final dirs = coreProjectDirectories();
  emit(TerminalStyle.info('\n📂 Creating Directories...'));
  for (final dir in dirs) {
    checkPath(dir);
    if (!dryRun) {
      Directory(p.join(workingDirectory, dir)).createSync(recursive: true);
    }
    emit(dryRun ? '  [dry-run] Would create dir: $dir' : '  ✓ Created: $dir');
  }

  // 2. Create core files (skip existing)
  final files = coreProjectFiles(httpLibrary);
  emit(TerminalStyle.info('\n📄 Generating Core Files...'));
  for (final entry in files.entries) {
    checkPath(entry.key);
    final posixPath = toPosixPath(entry.key);
    final fullPath = p.join(workingDirectory, entry.key);
    final file = File(fullPath);
    if (file.existsSync()) {
      skippedFiles.add(posixPath);
      emit(
        TerminalStyle.warning(
          dryRun
              ? '  [dry-run] Would skip (Already exists): ${entry.key}'
              : '  ⚠ Skipped (Already exists): ${entry.key}',
        ),
      );
      continue;
    }
    createdFiles.add(posixPath);
    if (!dryRun) {
      await writeFile(fullPath, entry.value);
    }
    emit(
      dryRun
          ? '  [dry-run] Would generate: ${entry.key}'
          : TerminalStyle.success('  ✓ Generated: ${entry.key}'),
    );
  }

  // Special handling for main.dart (overwrite default Flutter counter app)
  final mainDartPath = p.join('lib', 'main.dart');
  checkPath(mainDartPath);
  final mainPosixPath = toPosixPath(mainDartPath);
  final mainFile = File(p.join(workingDirectory, mainDartPath));
  final mainContent = CoreGenerator.generateMainDart();
  if (mainFile.existsSync()) {
    final existingMain = await mainFile.readAsString();
    if (existingMain.trimRight() == mainContent.trimRight()) {
      skippedFiles.add(mainPosixPath);
      emit(
        dryRun
            ? '  [dry-run] Would skip (unchanged): $mainDartPath'
            : '  • Skipped (unchanged): $mainDartPath',
      );
    } else {
      updatedFiles.add(mainPosixPath);
      if (!dryRun) {
        await writeFile(mainFile.path, mainContent);
      }
      emit(
        dryRun
            ? '  [dry-run] Would update: $mainDartPath (Set up GetMaterialApp)'
            : TerminalStyle.success(
                '  ✓ Updated: $mainDartPath (Set up GetMaterialApp)',
              ),
      );
    }
  } else {
    createdFiles.add(mainPosixPath);
    if (!dryRun) {
      await writeFile(mainFile.path, mainContent);
    }
    emit(
      dryRun
          ? '  [dry-run] Would create: $mainDartPath (Set up GetMaterialApp)'
          : TerminalStyle.success(
              '  ✓ Updated: $mainDartPath (Set up GetMaterialApp)',
            ),
    );
  }

  // 3. Update pubspec.yaml dependencies
  emit(TerminalStyle.info('\n📦 Updating pubspec.yaml dependencies...'));
  final pubspecFile = File(p.join(workingDirectory, 'pubspec.yaml'));
  final lines = await pubspecFile.readAsLines();
  final dependenciesToAdd = <String, String>{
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
      addedDeps.add(entry.key);
      emit(
        dryRun
            ? '  [dry-run] Would add dependency: ${entry.key}'
            : '  + Added dependency: ${entry.key}',
      );
      changed = true;
      insertOffset++;
    }
  }

  if (changed) {
    updatedFiles.add('pubspec.yaml');
    if (!dryRun) {
      await pubspecFile.writeAsString('${lines.join('\n')}\n');
    }
    emit(
      dryRun
          ? '  [dry-run] Would update: pubspec.yaml'
          : TerminalStyle.success('  ✓ pubspec.yaml updated.'),
    );
  } else {
    skippedFiles.add('pubspec.yaml');
    emit('  ℹ️ Dependencies already exist.');
  }

  return InitProjectOutcome(
    projectName: projectName,
    httpLibrary: httpLibrary,
    result: GenerationResult(
      createdFiles: createdFiles,
      updatedFiles: updatedFiles,
      skippedFiles: skippedFiles,
      warnings: warnings,
      dryRun: dryRun,
    ),
    addedDependencies: addedDeps,
  );
}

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

    await initializeFlutterProject(
      workingDirectory: rootDir,
      httpLibrary: httpLibrary,
      log: _io.writeln,
    );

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
}
