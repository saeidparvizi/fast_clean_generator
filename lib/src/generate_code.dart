import 'dart:io';

import 'package:path/path.dart' as p;

import 'exceptions/generator_exception.dart';
import 'generators/add_page_generator.dart';
import 'generators/app_pages_generator.dart';
import 'generators/bindings_generator.dart';
import 'generators/controller_generator.dart';
import 'generators/delete_dialog_generator.dart';
import 'generators/edit_page_generator.dart';
import 'generators/entity_generator.dart';
import 'generators/form_generator.dart';
import 'generators/generate_app_routes.dart';
import 'generators/model_generator.dart';
import 'generators/page_generator.dart';
import 'generators/remote_data_generator.dart';
import 'generators/repository_generator.dart';
import 'generators/repository_impl_generator.dart';
import 'generators/route_generator.dart';
import 'generators/usecase_generator.dart';
import 'helpers/cli_io.dart';
import 'helpers/file_helpers.dart';
import 'helpers/json_helpers.dart';
import 'helpers/naming_helpers.dart';
import 'helpers/project_helpers.dart';
import 'models/generate_options.dart';
import 'models/generation_result.dart';

/// The core engine responsible for generating code based on provided options.
///
/// Use this class to programmatically trigger the code generation process.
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

  /// Creates a [GeneratorEngine] with optional [workingDirectory] and [logger].
  ///
  /// When [workingDirectory] is omitted, [Directory.current] is used when
  /// [generate] runs. When [logger] is omitted, progress lines are written to
  /// standard output via [CliIO].
  GeneratorEngine({
    String? workingDirectory,
    void Function(String line)? logger,
  })  : _workingDirectory = workingDirectory,
        _logger = logger;

  /// The detected Flutter/Dart package name from `pubspec.yaml`.
  late String projectName;

  /// Main entry point for code generation logic.
  ///
  /// Takes a [jsonOrPath] (or [jsonFilePath] to read strictly from a UTF-8
  /// file), [rootClass] name, [feature] name, [crudMethods], and [options] to
  /// generate or preview the Clean Architecture layer structure.
  ///
  /// Returns a [GenerationResult] summarizing created, updated, and skipped
  /// relative POSIX paths along with any warnings and the [GenerateOptions.dryRun]
  /// flag.
  ///
  /// Throws a [GenerationException] if [feature], [rootClass], or schema source
  /// flags are invalid, a [ProjectException] if `pubspec.yaml` is missing or
  /// invalid, or a [JsonSchemaException] if the JSON schema cannot be loaded or
  /// parsed.
  Future<GenerationResult> generate({
    required String jsonOrPath,
    required String rootClass,
    required String feature,
    required List<String> crudMethods,
    required GenerateOptions options,
    String? jsonFilePath,
    String? workingDirectory,
    void Function(String line)? logger,
  }) async {
    final workDir =
        workingDirectory ?? _workingDirectory ?? Directory.current.path;
    final log = logger ?? _logger ?? CliIO().writeln;
    final dryRun = options.dryRun;
    final force = options.force;

    final createdFiles = <String>[];
    final updatedFiles = <String>[];
    final skippedFiles = <String>[];
    final warnings = <String>[];

    Future<void> applyFile(
      String relPath,
      String content, {
      required bool mergeable,
      required String createdLabel,
      String? updatedLabel,
    }) async {
      final posixPath = toPosixPath(relPath);
      final fullPath = p.join(workDir, relPath);
      final file = File(fullPath);

      if (!file.existsSync()) {
        createdFiles.add(posixPath);
        if (!dryRun) {
          await writeFile(fullPath, content);
        }
        log(dryRun
            ? '[dry-run] Would create: $posixPath'
            : '$createdLabel: $posixPath');
        return;
      }

      final existing = await file.readAsString();
      if (existing.trimRight() == content.trimRight()) {
        skippedFiles.add(posixPath);
        log(dryRun
            ? '[dry-run] Would skip (unchanged): $posixPath'
            : 'Skipped (unchanged): $posixPath');
        return;
      }

      if (!mergeable && !force) {
        skippedFiles.add(posixPath);
        warnings.add(
          'Skipped existing file (pass --force to overwrite): $posixPath',
        );
        log(dryRun
            ? '[dry-run] Would skip (exists; pass --force to overwrite): $posixPath'
            : 'Skipped (exists; pass --force to overwrite): $posixPath');
        return;
      }

      updatedFiles.add(posixPath);
      if (!dryRun) {
        await writeFile(fullPath, content);
      }
      final label = updatedLabel ?? 'Updated';
      log(dryRun ? '[dry-run] Would update: $posixPath' : '$label: $posixPath');
    }

    final trimmedFeature = feature.trim();
    final trimmedClass = rootClass.trim();

    if (!isValidIdentifierInput(trimmedFeature)) {
      throw GenerationException(
        'Invalid feature name "$feature".',
        'Use letters, digits, underscores, or hyphens starting with a letter.',
      );
    }
    if (!isValidIdentifierInput(trimmedClass)) {
      throw GenerationException(
        'Invalid root class name "$rootClass".',
        'Use letters, digits, underscores, or hyphens starting with a letter.',
      );
    }

    final hasJsonFile = jsonFilePath != null && jsonFilePath.trim().isNotEmpty;
    if (hasJsonFile && jsonOrPath.trim().isNotEmpty) {
      throw GenerationException(
        'Options --json and --json-file are mutually exclusive.',
        'Provide either jsonOrPath or jsonFilePath, not both.',
      );
    }

    final normalizedCrud = crudMethods
        .map((m) => m.trim().toLowerCase())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();

    // Detect project name from pubspec.yaml (once)
    projectName = detectProjectName(workingDirectory: workDir);
    log('Project name detected: $projectName');

    // Load and parse JSON schema
    final jsonSchema = hasJsonFile
        ? await loadJsonFile(jsonFilePath, workingDirectory: workDir)
        : await loadJson(jsonOrPath, workingDirectory: workDir);
    log('JSON schema loaded successfully.');

    // ──────────────────────────────────────────────
    // 0. Collect all nested classes
    // ──────────────────────────────────────────────
    final allModelData = <String, Map<String, dynamic>>{};
    final fileBaseMap = <String, String>{};
    collectClasses(
      trimmedClass,
      jsonSchema,
      allModelData,
      fileBaseMap,
      jsonKeyForThisClass: toSnakeFromName(trimmedClass),
    );

    final className = trimmedClass; // e.g. "Support", "Ticket", etc.
    final snakeClass = toSnakeFromName(className);
    final pascalClass = toPascal(className);
    final pluralPascal = pluralize(pascalClass);
    final pluralSnake = toSnakeFromName(pluralPascal);
    final snakeFeature = toSnakeFromName(trimmedFeature);

    // Directories (standard clean arch + getx)
    final baseDir = p.join('lib', 'features', trimmedFeature);
    final domainDir = p.join(baseDir, 'domain');
    final dataDir = p.join(baseDir, 'data');
    final presentationDir = p.join(baseDir, 'presentation');

    // ──────────────────────────────────────────────
    // 1. Entities (Loop through all collected classes)
    // ──────────────────────────────────────────────
    if (options.generateEntity) {
      for (final entry in allModelData.entries) {
        final currentClassName = entry.key;
        final currentData = entry.value;
        final currentSnakeName =
            fileBaseMap[currentClassName] ?? toSnakeFromName(currentClassName);

        final entityContent = generateEntity(
          currentClassName,
          currentData,
          fileBaseMap,
        );

        final entityPath =
            p.join(domainDir, 'entities', '${currentSnakeName}_entity.dart');
        await applyFile(
          entityPath,
          entityContent,
          mergeable: false,
          createdLabel: 'Generated Entity',
        );
      }
    }

    // ──────────────────────────────────────────────
    // 2. Models (Loop through all collected classes)
    // ──────────────────────────────────────────────
    if (options.generateModel) {
      for (final entry in allModelData.entries) {
        final currentClassName = entry.key;
        final currentData = entry.value;
        final currentSnakeName =
            fileBaseMap[currentClassName] ?? toSnakeFromName(currentClassName);

        final modelContent = generateModel(
          className: currentClassName,
          feature: trimmedFeature,
          projectName: projectName,
          data: currentData,
          fileBase: fileBaseMap,
        );

        final modelPath =
            p.join(dataDir, 'models', '${currentSnakeName}_model.dart');
        await applyFile(
          modelPath,
          modelContent,
          mergeable: false,
          createdLabel: 'Generated Model',
        );
      }
    }

    // ──────────────────────────────────────────────
    // 3. UseCases
    // ──────────────────────────────────────────────
    if (options.generateUseCases) {
      final useCaseFiles = await generateUseCases(
        projectName: projectName,
        className: className,
        feature: trimmedFeature,
        crudMethods: normalizedCrud,
      );

      for (final entry in useCaseFiles.entries) {
        await applyFile(
          entry.key,
          entry.value,
          mergeable: false,
          createdLabel: 'Generated',
        );
      }
    }

    // ──────────────────────────────────────────────
    // 4. Repository interface
    // ──────────────────────────────────────────────
    if (options.generateRepository) {
      final repoRelPath = p.join(
        domainDir,
        'repositories',
        '${snakeFeature}_repository.dart',
      );
      final repoContent = await buildRepositoryContent(
        projectName: projectName,
        feature: trimmedFeature,
        className: className,
        crudMethods: normalizedCrud,
        workingDirectory: workDir,
      );
      await applyFile(
        repoRelPath,
        repoContent,
        mergeable: true,
        createdLabel: 'Created repository interface',
        updatedLabel: 'Updated repository interface',
      );
    }

    // ──────────────────────────────────────────────
    // 5. Repository Impl
    // ──────────────────────────────────────────────
    if (options.generateRepository) {
      final repoImplRelPath = p.join(
        dataDir,
        'repositories',
        '${snakeFeature}_repository_impl.dart',
      );
      final repoImplContent = await buildRepositoryImplContent(
        projectName: projectName,
        feature: trimmedFeature,
        className: className,
        crudMethods: normalizedCrud,
        workingDirectory: workDir,
      );
      await applyFile(
        repoImplRelPath,
        repoImplContent,
        mergeable: true,
        createdLabel: 'Created repository implementation',
        updatedLabel: 'Updated repository implementation',
      );
    }

    // ──────────────────────────────────────────────
    // 6. Remote Data Source
    // ──────────────────────────────────────────────
    if (options.generateRemoteData) {
      final remoteDataRelPath = p.join(
        dataDir,
        'data_sources',
        '${snakeFeature}_remote_data.dart',
      );
      final remoteDataContent = await buildRemoteDataContent(
        projectName: projectName,
        feature: trimmedFeature,
        className: className,
        crudMethods: normalizedCrud,
        workingDirectory: workDir,
      );
      await applyFile(
        remoteDataRelPath,
        remoteDataContent,
        mergeable: true,
        createdLabel: 'Created remote data source',
        updatedLabel: 'Updated remote data source',
      );
    }

    // ──────────────────────────────────────────────
    // 7. Controller (GetX)
    // ──────────────────────────────────────────────
    if (options.generateController) {
      // For list screen controller (handles list, add, update, delete)
      final listControllerPath = p.join(
        presentationDir,
        'controllers',
        '${pluralSnake}_controller.dart',
      );
      final fullListControllerPath = p.join(workDir, listControllerPath);

      if (normalizedCrud.contains('list') ||
          normalizedCrud.contains('add') ||
          normalizedCrud.contains('update') ||
          normalizedCrud.contains('delete') ||
          File(fullListControllerPath).existsSync()) {
        final listController = await ControllerGenerator.generateList(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          crudMethods: normalizedCrud,
          jsonSchema: jsonSchema,
          controllerPath: fullListControllerPath,
        );

        await applyFile(
          listControllerPath,
          listController,
          mergeable: true,
          createdLabel: 'Generated',
          updatedLabel: 'Updated',
        );
      }

      // For single item controller (get/update)
      final singleControllerPath = p.join(
        presentationDir,
        'controllers',
        '${snakeClass}_controller.dart',
      );
      final fullSingleControllerPath = p.join(workDir, singleControllerPath);

      if (normalizedCrud.contains('get') ||
          normalizedCrud.contains('update') ||
          File(fullSingleControllerPath).existsSync()) {
        final singleController = await ControllerGenerator.generateSingle(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          crudMethods: normalizedCrud,
          jsonSchema: jsonSchema,
          controllerPath: fullSingleControllerPath,
        );

        await applyFile(
          singleControllerPath,
          singleController,
          mergeable: true,
          createdLabel: 'Generated',
          updatedLabel: 'Updated',
        );
      }
    }

    // ──────────────────────────────────────────────
    // 8. Pages & Widgets
    // ──────────────────────────────────────────────
    if (options.generatePage) {
      if (normalizedCrud.contains('list')) {
        final listPage = generateListScreen(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          crudMethods: normalizedCrud,
          jsonSchema: jsonSchema,
        );
        final listPagePath =
            p.join(presentationDir, 'pages', '${pluralSnake}_screen.dart');
        await applyFile(
          listPagePath,
          listPage,
          mergeable: false,
          createdLabel: 'Generated',
        );
      }

      if (normalizedCrud.contains('get')) {
        final singlePage = generateSingleScreen(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          crudMethods: normalizedCrud,
          jsonSchema: jsonSchema,
        );
        final singlePagePath =
            p.join(presentationDir, 'pages', '${snakeClass}_screen.dart');
        await applyFile(
          singlePagePath,
          singlePage,
          mergeable: false,
          createdLabel: 'Generated',
        );
      }

      if (normalizedCrud.contains('add')) {
        final addPage = generateAddScreen(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
        );
        final addPagePath =
            p.join(presentationDir, 'pages', 'add_${snakeClass}_screen.dart');
        await applyFile(
          addPagePath,
          addPage,
          mergeable: false,
          createdLabel: 'Generated',
        );
      }

      if (normalizedCrud.contains('update')) {
        final editPage = generateEditScreen(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          jsonSchema: jsonSchema,
        );
        final editPagePath =
            p.join(presentationDir, 'pages', 'edit_${snakeClass}_screen.dart');
        await applyFile(
          editPagePath,
          editPage,
          mergeable: false,
          createdLabel: 'Generated',
        );
      }

      // Delete Dialog (used by list screen)
      if (normalizedCrud.contains('delete')) {
        final dialog = generateDeleteDialog(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
        );
        final dialogPath = p.join(
          presentationDir,
          'widgets',
          'delete_${snakeClass}_dialog.dart',
        );
        await applyFile(
          dialogPath,
          dialog,
          mergeable: false,
          createdLabel: 'Generated',
        );
      }
    }

    if (options.generateForm) {
      final formContent = generateForm(
        className: className,
        feature: trimmedFeature,
        projectName: projectName,
        jsonSchema: jsonSchema,
      );
      final formPath =
          p.join(presentationDir, 'widgets', '${snakeClass}_form.dart');
      await applyFile(
        formPath,
        formContent,
        mergeable: false,
        createdLabel: 'Generated',
      );
    }

    // ──────────────────────────────────────────────
    // 9. Routes & AppPages
    // ──────────────────────────────────────────────
    if (options.generateRoute) {
      // Feature routes file
      final routesPath =
          p.join(baseDir, 'routes', '${snakeFeature}_routes.dart');
      final fullRoutesPath = p.join(workDir, routesPath);
      final routesContent = generateFeatureRoutes(
        className: className,
        feature: trimmedFeature,
        projectName: projectName,
        crudMethods: normalizedCrud,
        routesFilePath: fullRoutesPath,
      );
      await applyFile(
        routesPath,
        routesContent,
        mergeable: true,
        createdLabel: 'Generated',
        updatedLabel: 'Updated',
      );

      // Update core app_routes.dart
      final appRoutesPath = p.join('lib', 'core', 'routes', 'app_routes.dart');
      final appRoutesContent = generateAppRoutes(
        className: className,
        feature: trimmedFeature,
        projectName: projectName,
        crudMethods: normalizedCrud,
        workingDirectory: workDir,
      );
      await applyFile(
        appRoutesPath,
        appRoutesContent,
        mergeable: true,
        createdLabel: 'Created',
        updatedLabel: 'Updated',
      );

      // Update app_pages.dart
      final appPagesPath = p.join('lib', 'core', 'routes', 'app_pages.dart');
      final appPagesContent = generateFeatureAppPages(
        feature: trimmedFeature,
        projectName: projectName,
        routesFilePath: fullRoutesPath,
        workingDirectory: workDir,
      );
      await applyFile(
        appPagesPath,
        appPagesContent,
        mergeable: true,
        createdLabel: 'Created',
        updatedLabel: 'Updated',
      );
    }

    // ──────────────────────────────────────────────
    // 10. Bindings
    // ──────────────────────────────────────────────
    if (options.generateBindings) {
      final bindingPath =
          p.join(presentationDir, 'bindings', '${snakeFeature}_binding.dart');
      final fullBindingPath = p.join(workDir, bindingPath);
      final bindingContent = await BindingGenerator.generate(
        projectName: projectName,
        feature: trimmedFeature,
        model: className,
        newCrudMethods: normalizedCrud,
        bindingFilePath: fullBindingPath,
      );
      await applyFile(
        bindingPath,
        bindingContent,
        mergeable: true,
        createdLabel: 'Generated',
        updatedLabel: 'Updated',
      );
    }

    log(dryRun
        ? '\nDry run completed (no files written).'
        : '\nGeneration completed!');
    log('Feature: $trimmedFeature');
    log('Class: $className');
    log('CRUD methods: ${normalizedCrud.join(', ')}');

    return GenerationResult(
      createdFiles: createdFiles,
      updatedFiles: updatedFiles,
      skippedFiles: skippedFiles,
      warnings: warnings,
      dryRun: dryRun,
    );
  }
}
