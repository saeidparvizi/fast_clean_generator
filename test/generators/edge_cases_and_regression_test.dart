import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/init_project_command.dart';
import 'package:fast_clean_generator/src/generate_code.dart';
import 'package:fast_clean_generator/src/generators/app_pages_generator.dart';
import 'package:fast_clean_generator/src/generators/bindings_generator.dart';
import 'package:fast_clean_generator/src/generators/controller_generator.dart';
import 'package:fast_clean_generator/src/generators/core_generators.dart';
import 'package:fast_clean_generator/src/generators/form_generator.dart';
import 'package:fast_clean_generator/src/generators/generate_app_routes.dart';
import 'package:fast_clean_generator/src/generators/model_generator.dart';
import 'package:fast_clean_generator/src/generators/page_generator.dart';
import 'package:fast_clean_generator/src/generators/remote_data_generator.dart';
import 'package:fast_clean_generator/src/generators/repository_generator.dart';
import 'package:fast_clean_generator/src/generators/repository_impl_generator.dart';
import 'package:fast_clean_generator/src/generators/route_generator.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('Regression & edge-case tests', () {
    late Directory tempDir;

    String pathInTemp(String relPath) => p.join(tempDir.path, relPath);

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_regression_');
      File(pathInTemp('pubspec.yaml'))
          .writeAsStringSync('name: test_project\n');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('route_generator avoids substring collisions on imports and AppRoutes',
        () {
      final routesPath = p.join(tempDir.path, 'todo_routes.dart');
      final initial = generateFeatureRoutes(
        className: 'Task',
        feature: 'todo',
        projectName: 'test_project',
        crudMethods: ['add'],
        routesFilePath: routesPath,
      );
      File(routesPath).writeAsStringSync(initial);

      final updated = generateFeatureRoutes(
        className: 'Task',
        feature: 'todo',
        projectName: 'test_project',
        crudMethods: ['get', 'list', 'update'],
        routesFilePath: routesPath,
      );

      expect(updated, contains('/pages/task_screen.dart'));
      expect(updated, contains('/pages/tasks_screen.dart'));
      expect(updated, contains('/pages/add_task_screen.dart'));
      expect(updated, contains('/pages/edit_task_screen.dart'));
      expect(updated, contains('name: AppRoutes.task,'));
      expect(updated, contains('name: AppRoutes.taskAdd,'));
      expect(updated, contains('name: AppRoutes.tasks,'));
      expect(updated, contains('name: AppRoutes.taskEdit,'));
    });

    test(
        'routes, app_routes, app_pages, and pages agree on irregular & multi-word names',
        () {
      final routesPath = p.join(tempDir.path, 'user_profile_routes.dart');
      final featureRoutes = generateFeatureRoutes(
        className: 'Category',
        feature: 'userProfile',
        projectName: 'test_project',
        crudMethods: ['list', 'get', 'add', 'update'],
        routesFilePath: routesPath,
      );
      File(routesPath).writeAsStringSync(featureRoutes);

      final appRoutes = generateAppRoutes(
        className: 'Category',
        feature: 'userProfile',
        projectName: 'test_project',
        crudMethods: ['list', 'get', 'add', 'update'],
        workingDirectory: tempDir.path,
      );
      final appPages = generateFeatureAppPages(
        feature: 'userProfile',
        projectName: 'test_project',
        routesFilePath: routesPath,
        workingDirectory: tempDir.path,
      );
      final listPage = generateListScreen(
        className: 'Category',
        feature: 'userProfile',
        projectName: 'test_project',
        crudMethods: ['list', 'get', 'add', 'update'],
        jsonSchema: {'id': 1},
      );

      expect(featureRoutes, contains('List<GetPage> userProfileRoutes = ['));
      expect(appPages, contains('...userProfileRoutes,'));
      expect(appRoutes, contains("static const categories = '/categories';"));
      expect(appRoutes, contains("static const category = '/category';"));
      expect(
          appRoutes, contains("static const categoryAdd = '/category/add';"));
      expect(
        appRoutes,
        contains("static const categoryEdit = '/category/edit';"),
      );
      expect(featureRoutes, contains('AppRoutes.categories'));
      expect(listPage, contains('AppRoutes.categoryAdd'));
      expect(listPage, contains('AppRoutes.categoryEdit'));
    });

    test('app_pages preserves legacy variable names from existing routes file',
        () {
      final routesPath = p.join(tempDir.path, 'user_profile_routes.dart');
      File(routesPath).writeAsStringSync(
        'List<GetPage> user_profileRoutes = [];\n',
      );
      final appPages = generateFeatureAppPages(
        feature: 'userProfile',
        projectName: 'test_project',
        routesFilePath: routesPath,
        workingDirectory: tempDir.path,
      );
      expect(appPages, contains('...user_profileRoutes,'));
    });

    test('app_pages updates single-line pages => [] and empty import files',
        () {
      final appPagesPath = pathInTemp(
        p.join('lib', 'core', 'routes', 'app_pages.dart'),
      );
      File(appPagesPath)
        ..createSync(recursive: true)
        ..writeAsStringSync(
          'class AppPages { static List<GetPage> get pages => []; }\n',
        );
      final updated = generateFeatureAppPages(
        feature: 'auth',
        projectName: 'test_project',
        routesFilePath: pathInTemp('missing.dart'),
        workingDirectory: tempDir.path,
      );
      expect(
        updated,
        contains(
          "import 'package:test_project/features/auth/routes/auth_routes.dart';",
        ),
      );
      expect(updated, contains('...authRoutes,'));
    });

    test('model_generator handles empty schema and escapes special JSON keys',
        () {
      final emptyModel = generateModel(
        className: 'Empty',
        feature: 'demo',
        projectName: 'test_project',
        data: const {},
        fileBase: const {},
      );
      expect(emptyModel, contains('return const EmptyModel();'));

      final escapedModel = generateModel(
        className: 'Item',
        feature: 'demo',
        projectName: 'test_project',
        data: {"it's": 'ok', r'price$usd': 12.5},
        fileBase: const {},
      );
      expect(escapedModel, contains(r"json['it\'s']"));
      expect(escapedModel, contains(r"json['price\$usd']"));
    });

    test('generators omit unused imports in bindings, repo, remote, and pages',
        () async {
      final binding = await BindingGenerator.generate(
        projectName: 'test_project',
        feature: 'todo',
        model: 'Task',
        newCrudMethods: ['list'],
        bindingFilePath: p.join(tempDir.path, 'todo_binding.dart'),
      );
      expect(binding, isNot(contains('todo_repository.dart')));
      expect(binding, isNot(contains('task_controller.dart')));

      await upsertRepository(
        projectName: 'test_project',
        feature: 'todo',
        className: 'Task',
        crudMethods: ['delete'],
        workingDirectory: tempDir.path,
      );
      final repo = File(
        pathInTemp(
          p.join('lib', 'features', 'todo', 'domain', 'repositories',
              'todo_repository.dart'),
        ),
      ).readAsStringSync();
      expect(repo, isNot(contains('task_entity.dart')));

      await generateRepositoryImpl(
        projectName: 'test_project',
        feature: 'todo',
        className: 'Task',
        crudMethods: ['list'],
        workingDirectory: tempDir.path,
      );
      final repoImpl = File(
        pathInTemp(
          p.join('lib', 'features', 'todo', 'data', 'repositories',
              'todo_repository_impl.dart'),
        ),
      ).readAsStringSync();
      expect(repoImpl, isNot(contains("import 'dart:io';")));
      expect(repoImpl, isNot(contains('server_exception.dart')));

      await generateRemoteData(
        projectName: 'test_project',
        feature: 'todo',
        className: 'Task',
        crudMethods: ['delete'],
        workingDirectory: tempDir.path,
      );
      final remote = File(
        pathInTemp(
          p.join('lib', 'features', 'todo', 'data', 'data_sources',
              'todo_remote_data.dart'),
        ),
      ).readAsStringSync();
      expect(remote, isNot(contains('server_exception.dart')));
      expect(remote, isNot(contains('task_model.dart')));

      final listScreen = generateListScreen(
        className: 'Task',
        feature: 'todo',
        projectName: 'test_project',
        crudMethods: ['list'],
        jsonSchema: {'id': 1},
      );
      expect(listScreen, isNot(contains('task_entity.dart')));
      expect(listScreen, isNot(contains('app_pages.dart')));

      final singleScreen = generateSingleScreen(
        className: 'Task',
        feature: 'todo',
        projectName: 'test_project',
        crudMethods: ['get', 'update'],
        jsonSchema: {'id': 1},
      );
      expect(singleScreen, isNot(contains('task_entity.dart')));
      expect(singleScreen, isNot(contains('task_form.dart')));
    });

    test('form_generator omits _validateNumberField when no numbers exist', () {
      final form = generateForm(
        className: 'Note',
        feature: 'notes',
        projectName: 'test_project',
        jsonSchema: {'id': 1, 'body': 'hello'},
      );
      expect(form, isNot(contains('_validateNumberField')));
      expect(form, contains('final void Function(NoteEntity) onSubmit;'));
    });

    test('controller_generator emits update() calls for GetBuilder reactivity',
        () async {
      final ctrl = await ControllerGenerator.generateList(
        className: 'Task',
        feature: 'todo',
        projectName: 'test_project',
        crudMethods: ['list', 'add', 'delete'],
        jsonSchema: {'id': 1, 'title': 'Hi'},
        controllerPath: p.join(tempDir.path, 'tasks_controller.dart'),
      );
      expect(ctrl, contains('update();'));
    });

    test('core_generators separates imports in repository_executor.dart', () {
      final src = CoreGenerator.generateRepositoryExecutor();
      expect(
        src,
        contains(
          "import '../exceptions/failure.dart';\n"
          "import '../exceptions/server_exception.dart';",
        ),
      );
    });

    test(
        'GeneratorEngine gates delete dialog on generatePage and handles update',
        () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      await engine.generate(
        jsonOrPath: '{"id": 1, "name": "Test"}',
        rootClass: 'Item',
        feature: 'catalog',
        crudMethods: ['delete'],
        options: GenerateOptions(
          crudMethods: ['delete'],
          generateModel: false,
          generateUseCases: false,
          generateRepository: false,
          generateBindings: false,
          generateRemoteData: false,
          generateController: false,
          generatePage: false,
          generateForm: false,
          generateRoute: false,
        ),
      );
      expect(
        File(
          pathInTemp(
            p.join('lib', 'features', 'catalog', 'presentation', 'widgets',
                'delete_item_dialog.dart'),
          ),
        ).existsSync(),
        isFalse,
      );

      await engine.generate(
        jsonOrPath: '{"id": 1, "name": "Test"}',
        rootClass: 'Item',
        feature: 'updateOnly',
        crudMethods: ['update'],
        options: GenerateOptions(crudMethods: ['update']),
      );
      expect(
        File(
          pathInTemp(
            p.join('lib', 'features', 'updateOnly', 'presentation',
                'controllers', 'items_controller.dart'),
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          pathInTemp(
            p.join('lib', 'features', 'updateOnly', 'presentation',
                'controllers', 'item_controller.dart'),
          ),
        ).existsSync(),
        isTrue,
      );
    });

    test(
        'InitProjectCommand does not confuse dev_dependencies with dependencies',
        () async {
      final pubspecFile = File(pathInTemp('pubspec.yaml'));
      pubspecFile.writeAsStringSync(
        'name: yaml_test\n'
        'dependencies:\n'
        '  path: ^1.9.0\n'
        'dev_dependencies:\n'
        '  equatable: ^2.0.5\n'
        '  get: ^4.6.6\n',
      );
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));
      await runner.run(['init']);

      final pubspec = pubspecFile.readAsStringSync();
      final depsSection = pubspec.split('dev_dependencies:').first;
      expect(depsSection, contains('  get:'));
      expect(depsSection, contains('  dartz:'));
      expect(depsSection, contains('  equatable:'));

      // Re-running init should be idempotent (no duplicate deps).
      await runner.run(['init']);
      final updatedDeps =
          pubspecFile.readAsStringSync().split('dev_dependencies:').first;
      expect(RegExp(r'\bget:').allMatches(updatedDeps).length, equals(1));
    });
  });
}
