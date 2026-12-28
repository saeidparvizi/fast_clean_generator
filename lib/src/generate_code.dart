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
import 'helpers/file_helpers.dart';
import 'helpers/json_helpers.dart';
import 'helpers/naming_helpers.dart';
import 'helpers/project_helpers.dart';
import 'models/generate_options.dart';

/// The core engine responsible for generating code based on provided options.
///
/// Use this class to programmatically trigger the code generation process.
///
/// ```dart
/// final engine = GeneratorEngine();
/// await engine.generate(
///   jsonOrPath: '{"id": 1, "title": "Sample"}',
///   rootClass: 'Task',
///   feature: 'todo',
///   crudMethods: ['list', 'get'],
///   options: GenerateOptions(crudMethods: ['list', 'get']),
/// );
/// ```
class GeneratorEngine {
  /// The detected Flutter/Dart package name from `pubspec.yaml`.
  late String projectName;

  /// Main entry point for code generation logic.
  ///
  /// Takes a [jsonOrPath], [rootClass] name, [feature] name,
  /// and [crudMethods] to generate the full layer structure.
  ///
  /// Throws a [GenerationException] if [feature] or [rootClass] is invalid,
  /// a [ProjectException] if `pubspec.yaml` is missing or invalid, or a
  /// [JsonSchemaException] if the JSON schema cannot be loaded or parsed.
  Future<void> generate({
    required String jsonOrPath,
    required String rootClass,
    required String feature,
    required List<String> crudMethods,
    required GenerateOptions options,
  }) async {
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

    final normalizedCrud = crudMethods
        .map((m) => m.trim().toLowerCase())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();

    // Detect project name from pubspec.yaml (once)
    projectName = detectProjectName();
    print('Project name detected: $projectName');

    // Load and parse JSON schema
    final jsonSchema = await loadJson(jsonOrPath);
    print('JSON schema loaded successfully.');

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
        await writeFile(entityPath, entityContent);
        print('Generated Entity: $entityPath');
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
        await writeFile(modelPath, modelContent);
        print('Generated Model: $modelPath');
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
        await writeFile(entry.key, entry.value);
        print('Generated: ${entry.key}');
      }
    }

    // ──────────────────────────────────────────────
    // 4. Repository interface
    // ──────────────────────────────────────────────
    if (options.generateRepository) {
      await upsertRepository(
        projectName: projectName,
        feature: trimmedFeature,
        className: className,
        crudMethods: normalizedCrud,
      );
      print('Updated/Created repository interface');
    }

    // ──────────────────────────────────────────────
    // 5. Repository Impl
    // ──────────────────────────────────────────────
    if (options.generateRepository) {
      await generateRepositoryImpl(
        projectName: projectName,
        feature: trimmedFeature,
        className: className,
        crudMethods: normalizedCrud,
      );
      print('Updated/Created repository implementation');
    }

    // ──────────────────────────────────────────────
    // 6. Remote Data Source
    // ──────────────────────────────────────────────
    if (options.generateRemoteData) {
      await generateRemoteData(
        projectName: projectName,
        feature: trimmedFeature,
        className: className,
        crudMethods: normalizedCrud,
      );
      print('Updated/Created remote data source');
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

      if (normalizedCrud.contains('list') ||
          normalizedCrud.contains('add') ||
          normalizedCrud.contains('update') ||
          normalizedCrud.contains('delete') ||
          File(listControllerPath).existsSync()) {
        final listController = await ControllerGenerator.generateList(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          crudMethods: normalizedCrud,
          jsonSchema: jsonSchema,
          controllerPath: listControllerPath,
        );

        await writeFile(listControllerPath, listController);
        print('Generated/Updated: $listControllerPath');
      }

      // For single item controller (get/update)
      final singleControllerPath = p.join(
        presentationDir,
        'controllers',
        '${snakeClass}_controller.dart',
      );

      if (normalizedCrud.contains('get') ||
          normalizedCrud.contains('update') ||
          File(singleControllerPath).existsSync()) {
        final singleController = await ControllerGenerator.generateSingle(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
          crudMethods: normalizedCrud,
          jsonSchema: jsonSchema,
          controllerPath: singleControllerPath,
        );

        await writeFile(singleControllerPath, singleController);
        print('Generated/Updated: $singleControllerPath');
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
        await writeFile(listPagePath, listPage);
        print('Generated: $listPagePath');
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
        await writeFile(singlePagePath, singlePage);
        print('Generated: $singlePagePath');
      }

      if (normalizedCrud.contains('add')) {
        final addPage = generateAddScreen(
          className: className,
          feature: trimmedFeature,
          projectName: projectName,
        );
        final addPagePath =
            p.join(presentationDir, 'pages', 'add_${snakeClass}_screen.dart');
        await writeFile(addPagePath, addPage);
        print('Generated: $addPagePath');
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
        await writeFile(editPagePath, editPage);
        print('Generated: $editPagePath');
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
        await writeFile(dialogPath, dialog);
        print('Generated: $dialogPath');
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
      await writeFile(formPath, formContent);
      print('Generated: $formPath');
    }

    // ──────────────────────────────────────────────
    // 9. Routes & AppPages
    // ──────────────────────────────────────────────
    if (options.generateRoute) {
      // Feature routes file
      final routesPath =
          p.join(baseDir, 'routes', '${snakeFeature}_routes.dart');
      final routesContent = generateFeatureRoutes(
        className: className,
        feature: trimmedFeature,
        projectName: projectName,
        crudMethods: normalizedCrud,
        routesFilePath: routesPath,
      );
      await writeFile(routesPath, routesContent);
      print('Generated/Updated: $routesPath');

      // Update core app_routes.dart
      final appRoutesPath = p.join('lib', 'core', 'routes', 'app_routes.dart');
      final appRoutesContent = generateAppRoutes(
        className: className,
        feature: trimmedFeature,
        projectName: projectName,
        crudMethods: normalizedCrud,
      );
      await writeFile(appRoutesPath, appRoutesContent);
      print('Updated: $appRoutesPath');

      // Update app_pages.dart
      final appPagesPath = p.join('lib', 'core', 'routes', 'app_pages.dart');
      final appPagesContent = generateFeatureAppPages(
        feature: trimmedFeature,
        projectName: projectName,
        routesFilePath: routesPath,
      );
      await writeFile(appPagesPath, appPagesContent);
      print('Updated: $appPagesPath');
    }

    // ──────────────────────────────────────────────
    // 10. Bindings
    // ──────────────────────────────────────────────
    if (options.generateBindings) {
      final bindingPath =
          p.join(presentationDir, 'bindings', '${snakeFeature}_binding.dart');
      final bindingContent = await BindingGenerator.generate(
        projectName: projectName,
        feature: trimmedFeature,
        model: className,
        newCrudMethods: normalizedCrud,
        bindingFilePath: bindingPath,
      );
      await writeFile(bindingPath, bindingContent);
      print('Generated/Updated: $bindingPath');
    }

    print('\nGeneration completed!');
    print('Feature: $trimmedFeature');
    print('Class: $className');
    print('CRUD methods: ${normalizedCrud.join(', ')}');
  }
}
