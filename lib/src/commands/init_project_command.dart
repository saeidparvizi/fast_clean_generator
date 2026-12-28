import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../blueprint/stack_config.dart';
import '../generators/core_generators.dart';
import '../helpers/cli_io.dart';
import '../helpers/file_helpers.dart';
import '../helpers/project_helpers.dart';
import '../helpers/terminal_style.dart';
import '../models/generation_result.dart';
import '../strategies/strategy_registry.dart';

/// Core directories created when initializing a Flutter project for Clean
/// Architecture (defaults to GetX when [state] is omitted).
List<String> coreProjectDirectories([StateType state = StateType.getx]) =>
    const StrategyRegistry().resolveState(state).coreDirectories;

/// Core Dart files generated during Clean Architecture project initialization.
///
/// Preserves the v1.x signature when only [httpLibrary] is supplied (defaulting
/// to GetX), and switches to BLoC/Cubit or Riverpod core files when [stack] is
/// provided.
Map<String, String> coreProjectFiles(
  String httpLibrary, {
  StackConfig? stack,
}) {
  final effectiveStack = stack ??
      StackConfig.defaultsFor(
        StateType.getx,
        http: HttpClientType.parse(httpLibrary),
      );
  final strategies = const StrategyRegistry().resolve(effectiveStack);

  return <String, String>{
    p.join('lib', 'core', 'exceptions', 'failure.dart'):
        CoreGenerator.generateFailure(),
    p.join('lib', 'core', 'exceptions', 'server_exception.dart'):
        CoreGenerator.generateServerException(),
    p.join('lib', 'core', 'use_case', 'base_use_case.dart'):
        CoreGenerator.generateUseCase(),
    p.join('lib', 'core', 'utils', 'repository_executor.dart'):
        CoreGenerator.generateRepositoryExecutor(),
    ...strategies.http.planCoreHttpFiles(stack: effectiveStack),
    ...strategies.router.planCoreRouterFiles(stack: effectiveStack),
    ...strategies.state.planCoreFiles(stack: effectiveStack),
    p.join('lib', 'core', 'widgets', 'input.dart'):
        CoreGenerator.generateAppInput(),
    p.join('lib', 'core', 'widgets', 'appbar.dart'):
        CoreGenerator.generateAppAppbar(),
    p.join('lib', 'core', 'theme', 'app_colors.dart'):
        CoreGenerator.generateAppColors(),
    p.join('lib', 'core', 'theme', 'app_theme.dart'):
        CoreGenerator.generateAppTheme(),
  };
}

/// Outcome returned by [initializeFlutterProject].
class InitProjectOutcome {
  /// Detected Dart/Flutter package name from `pubspec.yaml`.
  final String projectName;

  /// Selected HTTP networking library (`'get'` or `'dio'`).
  final String httpLibrary;

  /// Resolved architecture stack written to `fcg.yaml`.
  final StackConfig stack;

  /// Structured created, updated, skipped, and warning file lists.
  final GenerationResult result;

  /// Dependency package names added (or planned to be added) to `pubspec.yaml`.
  final List<String> addedDependencies;

  /// Creates an immutable [InitProjectOutcome].
  InitProjectOutcome({
    required this.projectName,
    required this.httpLibrary,
    StackConfig? stack,
    required this.result,
    List<String> addedDependencies = const [],
  })  : stack = stack ??
            StackConfig.defaultsFor(
              StateType.getx,
              http: HttpClientType.parse(httpLibrary),
            ),
        addedDependencies = List<String>.unmodifiable(addedDependencies);
}

/// Initializes a Flutter project at [workingDirectory] with Clean Architecture
/// directories, core files, `fcg.yaml`, `lib/main.dart`, and `pubspec.yaml`
/// dependencies for the chosen stack.
///
/// When [dryRun] is `true`, plans all changes without writing to disk.
/// Optional [validatePath] is invoked before accessing each relative target
/// path so callers (such as the MCP server) can enforce containment checks.
Future<InitProjectOutcome> initializeFlutterProject({
  required String workingDirectory,
  required String httpLibrary,
  StateType? state,
  RouterType? router,
  DiType? di,
  BlocStyle? blocStyle,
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

  final effectiveState = state ?? StateType.getx;
  final effectiveHttp = HttpClientType.parse(httpLibrary);
  final stack = StackConfig.defaultsFor(
    effectiveState,
    http: effectiveHttp,
    router: router,
    di: di,
    blocStyle: blocStyle,
    source: StackConfigSource.configFile,
  );
  final strategies = const StrategyRegistry().resolve(stack);

  final createdFiles = <String>[];
  final updatedFiles = <String>[];
  final skippedFiles = <String>[];
  final warnings = <String>[];
  final addedDeps = <String>[];

  // 1. Validate and create core directories
  final dirs = strategies.state.coreDirectories;
  emit(TerminalStyle.info('\n📂 Creating Directories...'));
  for (final dir in dirs) {
    checkPath(dir);
    if (!dryRun) {
      Directory(p.join(workingDirectory, dir)).createSync(recursive: true);
    }
    emit(dryRun ? '  [dry-run] Would create dir: $dir' : '  ✓ Created: $dir');
  }

  // 2. Create core files (skip existing)
  final files = coreProjectFiles(effectiveHttp.cliName, stack: stack);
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

  // Write or update fcg.yaml so future generates know the exact stack.
  checkPath(kFcgConfigFileName);
  final configFile = File(p.join(workingDirectory, kFcgConfigFileName));
  final configYaml = stack.toYaml();
  if (!configFile.existsSync()) {
    createdFiles.add(kFcgConfigFileName);
    if (!dryRun) {
      await writeFcgConfig(workingDirectory, stack);
    }
    emit(
      dryRun
          ? '  [dry-run] Would generate: $kFcgConfigFileName'
          : TerminalStyle.success('  ✓ Generated: $kFcgConfigFileName'),
    );
  } else {
    final existingYaml = await configFile.readAsString();
    if (existingYaml.trimRight() == configYaml.trimRight()) {
      skippedFiles.add(kFcgConfigFileName);
      emit(
        dryRun
            ? '  [dry-run] Would skip (unchanged): $kFcgConfigFileName'
            : '  • Skipped (unchanged): $kFcgConfigFileName',
      );
    } else {
      updatedFiles.add(kFcgConfigFileName);
      if (!dryRun) {
        await writeFcgConfig(workingDirectory, stack);
      }
      emit(
        dryRun
            ? '  [dry-run] Would update: $kFcgConfigFileName'
            : TerminalStyle.success('  ✓ Updated: $kFcgConfigFileName'),
      );
    }
  }

  // Special handling for main.dart (overwrite default Flutter counter app)
  final mainDartPath = p.join('lib', 'main.dart');
  checkPath(mainDartPath);
  final mainPosixPath = toPosixPath(mainDartPath);
  final mainFile = File(p.join(workingDirectory, mainDartPath));
  final mainContent = strategies.state.planMainDart(stack: stack);
  final mainLabel = stack.state == StateType.getx
      ? 'Set up GetMaterialApp'
      : 'Set up ${stack.state.wireName} + GoRouter';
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
            ? '  [dry-run] Would update: $mainDartPath ($mainLabel)'
            : TerminalStyle.success('  ✓ Updated: $mainDartPath ($mainLabel)'),
      );
    }
  } else {
    createdFiles.add(mainPosixPath);
    if (!dryRun) {
      await writeFile(mainFile.path, mainContent);
    }
    emit(
      dryRun
          ? '  [dry-run] Would create: $mainDartPath ($mainLabel)'
          : TerminalStyle.success('  ✓ Updated: $mainDartPath ($mainLabel)'),
    );
  }

  // 3. Update pubspec.yaml dependencies
  emit(TerminalStyle.info('\n📦 Updating pubspec.yaml dependencies...'));
  final pubspecFile = File(p.join(workingDirectory, 'pubspec.yaml'));
  final lines = await pubspecFile.readAsLines();
  final dependenciesToAdd = strategies.collectRequiredDependencies();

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
    httpLibrary: effectiveHttp.cliName,
    stack: stack,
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
      'Initializes a Flutter project with Clean Architecture structure, fcg.yaml, and core files.';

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
      'state',
      help: 'State management stack to scaffold.',
      allowed: ['getx', 'bloc', 'riverpod'],
      defaultsTo: 'getx',
    );
    argParser.addOption(
      'http',
      abbr: 'n',
      help:
          'Choose the networking library to use (defaults to get for getx, dio for bloc/riverpod).',
      allowed: ['get', 'get_connect', 'dio'],
    );
    argParser.addOption(
      'router',
      help:
          'Routing library to scaffold (defaults to getx for getx, go_router for bloc/riverpod).',
      allowed: ['getx', 'go_router'],
    );
    argParser.addOption(
      'bloc-style',
      help: 'Style when --state=bloc: bloc (sealed events) or cubit.',
      allowed: ['bloc', 'cubit'],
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

    final state = StateType.parse(argResults?['state'] as String? ?? 'getx');
    final rawHttp = argResults?['http'] as String?;
    final http = rawHttp != null
        ? HttpClientType.parse(rawHttp)
        : (state == StateType.getx
            ? HttpClientType.getConnect
            : HttpClientType.dio);
    final rawRouter = argResults?['router'] as String?;
    final router = rawRouter != null ? RouterType.parse(rawRouter) : null;
    final rawBlocStyle = argResults?['bloc-style'] as String?;
    final blocStyle =
        rawBlocStyle != null ? BlocStyle.parse(rawBlocStyle) : null;

    _io.writeln(
      TerminalStyle.info('State Management: ${state.wireName.toUpperCase()}'),
    );
    _io.writeln(
      TerminalStyle.info('Networking Library: ${http.cliName.toUpperCase()}'),
    );

    await initializeFlutterProject(
      workingDirectory: rootDir,
      httpLibrary: http.cliName,
      state: state,
      router: router,
      blocStyle: blocStyle,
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
