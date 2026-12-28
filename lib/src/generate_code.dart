import 'dart:io';

import 'blueprint/feature_blueprint.dart';
import 'blueprint/schema_parser.dart';
import 'blueprint/stack_config.dart';
import 'helpers/cli_io.dart';
import 'models/generate_options.dart';
import 'models/generation_result.dart';
import 'strategies/generated_file_plan.dart';
import 'strategies/shared/data_generators.dart';
import 'strategies/shared/domain_generators.dart';
import 'strategies/shared/pure_ui_generators.dart';
import 'strategies/strategy_registry.dart';

/// The core engine responsible for generating code based on provided options.
///
/// Use this class to programmatically trigger the code generation process
/// across GetX, BLoC/Cubit, and Riverpod stacks.
///
/// ```dart
/// final engine = GeneratorEngine(workingDirectory: '/path/to/app');
/// final result = await engine.generate(
///   jsonOrPath: '{"id": 1, "title": "Sample"}',
///   rootClass: 'Task',
///   feature: 'todo',
///   crudMethods: ['list', 'get'],
///   options: GenerateOptions(crudMethods: ['list', 'get']),
/// );
/// ```
class GeneratorEngine {
  final String? _workingDirectory;
  final void Function(String line)? _logger;
  final SchemaParser _schemaParser;
  final StrategyRegistry _strategyRegistry;
  final FilePlanExecutor _filePlanExecutor;

  /// Creates a [GeneratorEngine] with optional [workingDirectory] and [logger].
  ///
  /// When [workingDirectory] is omitted, [Directory.current] is used when
  /// [generate] runs. When [logger] is omitted, progress lines are written to
  /// standard output via [CliIO].
  GeneratorEngine({
    String? workingDirectory,
    void Function(String line)? logger,
  })  : _workingDirectory = workingDirectory,
        _logger = logger,
        _schemaParser = const SchemaParser(),
        _strategyRegistry = const StrategyRegistry(),
        _filePlanExecutor = const FilePlanExecutor();

  /// The detected Flutter/Dart package name from `pubspec.yaml`.
  late String projectName;

  /// Main entry point for code generation logic.
  ///
  /// Parses inputs once into a [FeatureBlueprint], resolves the active
  /// [StackConfig] (CLI overrides -> `fcg.yaml` -> `pubspec.yaml` inference ->
  /// GetX default), plans all file operations via the strategy registry, and
  /// applies them with [FilePlanExecutor].
  ///
  /// Returns a [GenerationResult] summarizing created, updated, and skipped
  /// relative POSIX paths along with any warnings and the [GenerateOptions.dryRun]
  /// flag.
  Future<GenerationResult> generate({
    required String jsonOrPath,
    required String rootClass,
    required String feature,
    required List<String> crudMethods,
    required GenerateOptions options,
    String? jsonFilePath,
    String? workingDirectory,
    void Function(String line)? logger,
    StateType? state,
    HttpClientType? http,
    RouterType? router,
    DiType? di,
    BlocStyle? blocStyle,
  }) async {
    final workDir =
        workingDirectory ?? _workingDirectory ?? Directory.current.path;
    final void Function(String line) log =
        logger ?? _logger ?? (line) => CliIO().writeln(line);
    final dryRun = options.dryRun;
    final force = options.force;

    final stack = StackConfig.resolve(
      workingDirectory: workDir,
      stateOverride: state,
      httpOverride: http,
      routerOverride: router,
      diOverride: di,
      blocStyleOverride: blocStyle,
    );

    final blueprint = await _schemaParser.parse(
      workingDirectory: workDir,
      jsonOrPath: jsonOrPath,
      jsonFilePath: jsonFilePath,
      rootClass: rootClass,
      feature: feature,
      crudMethods: crudMethods,
      options: options,
      stack: stack,
      log: log,
    );
    projectName = blueprint.projectName;

    final strategies = _strategyRegistry.resolve(blueprint.stack);
    final plans = <GeneratedFilePlan>[
      ...await planDomainFiles(blueprint),
      ...await planDataFiles(blueprint, httpStrategy: strategies.http),
      ...strategies.state.planStateAndDiFiles(blueprint),
      ...strategies.state.planPageFiles(blueprint),
      if (blueprint.options.generateForm) planPureFormFile(blueprint),
      if (blueprint.options.generateRoute)
        ...strategies.router.planFeatureRouteFiles(blueprint),
    ];

    final result = await _filePlanExecutor.execute(
      plans,
      workingDirectory: workDir,
      dryRun: dryRun,
      force: force,
      log: log,
    );

    log(
      dryRun
          ? '\nDry run completed (no files written).'
          : '\nGeneration completed!',
    );
    log('Feature: ${blueprint.featureName}');
    log('Class: ${blueprint.rootModel.className}');
    log('CRUD methods: ${blueprint.crudMethods.join(', ')}');

    return result;
  }
}
