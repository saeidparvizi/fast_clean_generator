import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/generate_code_command.dart';
import 'package:fast_clean_generator/src/commands/init_project_command.dart';
import 'package:fast_clean_generator/src/generate_code.dart';
import 'package:fast_clean_generator/src/generators/app_pages_generator.dart';
import 'package:fast_clean_generator/src/generators/remote_data_generator.dart';
import 'package:fast_clean_generator/src/generators/repository_generator.dart';
import 'package:fast_clean_generator/src/generators/repository_impl_generator.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('Integration Generator Tests (File system dependent)', () {
    const projectName = 'test_project';
    const feature = 'booking';
    const className = 'Task';
    late Directory tempDir;

    String pathInTemp(String relPath) => p.join(tempDir.path, relPath);

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('integration_test_');

      // Create a dummy pubspec.yaml
      File(pathInTemp('pubspec.yaml')).writeAsStringSync('name: test_project');
      // Create required structure for some generators
      Directory(pathInTemp('lib/core/routes')).createSync(recursive: true);
      Directory(pathInTemp('lib/core/utils')).createSync(recursive: true);
      Directory(pathInTemp('lib/core/data/network'))
          .createSync(recursive: true);
      Directory(pathInTemp('lib/core/helpers')).createSync(recursive: true);
      Directory(pathInTemp('lib/core/use_case')).createSync(recursive: true);
      Directory(pathInTemp('lib/core/exceptions')).createSync(recursive: true);
      Directory(pathInTemp('lib/core/widgets')).createSync(recursive: true);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('generateRemoteData creates file and adds methods', () async {
      await generateRemoteData(
        projectName: projectName,
        feature: feature,
        className: className,
        crudMethods: ['get', 'list'],
        workingDirectory: tempDir.path,
      );

      final file = File(
        pathInTemp(
          'lib/features/booking/data/data_sources/booking_remote_data.dart',
        ),
      );
      expect(file.existsSync(), isTrue);

      final content = file.readAsStringSync();
      expect(content, contains('abstract class BookingRemoteData'));
      expect(
        content,
        contains('Future<TaskModel> getTask(Map<String, dynamic> params);'),
      );
    });

    test('upsertRepository creates interface and adds methods', () async {
      await upsertRepository(
        projectName: projectName,
        feature: feature,
        className: className,
        crudMethods: ['add', 'delete'],
        workingDirectory: tempDir.path,
      );

      final file = File(
        pathInTemp(
          'lib/features/booking/domain/repositories/booking_repository.dart',
        ),
      );
      expect(file.existsSync(), isTrue);

      final content = file.readAsStringSync();
      expect(content, contains('abstract class BookingRepository'));
    });

    test('generateRepositoryImpl creates implementation and adds methods',
        () async {
      await generateRepositoryImpl(
        projectName: projectName,
        feature: feature,
        className: className,
        crudMethods: ['update'],
        workingDirectory: tempDir.path,
      );

      final file = File(
        pathInTemp(
          'lib/features/booking/data/repositories/booking_repository_impl.dart',
        ),
      );
      expect(file.existsSync(), isTrue);
    });

    test('generateFeatureAppPages creates and updates app_pages.dart', () {
      const appPagesPath = 'lib/core/routes/app_pages.dart';

      // 1. Create new
      final result1 = generateFeatureAppPages(
        feature: feature,
        projectName: projectName,
        routesFilePath: pathInTemp('dummy.dart'),
        workingDirectory: tempDir.path,
      );
      expect(result1, contains('class AppPages {'));
      expect(result1, contains('...bookingRoutes,'));

      File(pathInTemp(appPagesPath)).writeAsStringSync(result1);

      // 2. Update existing
      final result2 = generateFeatureAppPages(
        feature: 'auth',
        projectName: projectName,
        routesFilePath: pathInTemp('dummy.dart'),
        workingDirectory: tempDir.path,
      );
      expect(result2, contains('...bookingRoutes,'));
      expect(result2, contains('...authRoutes,'));
    });

    test('Incremental Generation: Add multiple classes to same feature',
        () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();

      // 1. Generate Cart in order feature
      final res1 = await engine.generate(
        jsonOrPath: '{"id": 1, "total": 10.0}',
        rootClass: 'Cart',
        feature: 'order',
        crudMethods: ['list', 'get'],
        options: options,
      );
      expect(res1.createdFiles, isNotEmpty);

      // 2. Generate Payment in SAME order feature
      final res2 = await engine.generate(
        jsonOrPath: '{"id": 1, "amount": 20.0}',
        rootClass: 'Payment',
        feature: 'order',
        crudMethods: ['list', 'add'],
        options: options,
      );
      expect(
        res2.updatedFiles,
        contains('lib/features/order/routes/order_routes.dart'),
      );

      // Verify Entity files
      expect(
        File(pathInTemp('lib/features/order/domain/entities/cart_entity.dart'))
            .existsSync(),
        isTrue,
      );
      expect(
        File(
          pathInTemp('lib/features/order/domain/entities/payment_entity.dart'),
        ).existsSync(),
        isTrue,
      );

      // Verify Binding merge
      final bindingContent = File(
        pathInTemp(
          'lib/features/order/presentation/bindings/order_binding.dart',
        ),
      ).readAsStringSync();
      expect(bindingContent, contains('CartsUseCase'));
      expect(bindingContent, contains('PaymentsUseCase'));

      // Verify Routes merge
      final routesContent =
          File(pathInTemp('lib/features/order/routes/order_routes.dart'))
              .readAsStringSync();
      expect(routesContent, contains('AppRoutes.carts'));
      expect(routesContent, contains('AppRoutes.payments'));

      // Verify Core AppPages merge
      final appPagesContent =
          File(pathInTemp('lib/core/routes/app_pages.dart')).readAsStringSync();
      expect(appPagesContent, contains('...orderRoutes'));

      // 3. Add a different feature
      await engine.generate(
        jsonOrPath: '{"id": 1}',
        rootClass: 'User',
        feature: 'auth',
        crudMethods: ['get'],
        options: options,
      );

      final finalAppPagesContent =
          File(pathInTemp('lib/core/routes/app_pages.dart')).readAsStringSync();
      expect(finalAppPagesContent, contains('...orderRoutes'));
      expect(finalAppPagesContent, contains('...authRoutes'));
    });

    test('Gold Standard: Generated code must be syntactically valid', () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();

      // Generate a complex feature
      const schema =
          '{"id": 1, "title": "Test", "metadata": {"author": "Saeid"}}';
      await engine.generate(
        jsonOrPath: schema,
        rootClass: 'Task',
        feature: 'todo',
        crudMethods: ['list', 'get', 'add', 'update', 'delete'],
        options: options,
      );

      // Check all generated files for syntax errors at once using dart format
      // If any file has syntax errors, dart format returns exit code 65
      final result = await Process.run(
        'dart',
        ['format', '--output=none', 'lib/features/todo'],
        workingDirectory: tempDir.path,
      );

      expect(
        result.exitCode,
        isNot(65),
        reason: 'Generated code has syntax errors!\n${result.stderr}',
      );
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('Reserved Keywords: Should handle reserved keywords as class names',
        () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();

      // "Default" is a dangerous word if not handled
      await engine.generate(
        jsonOrPath: '{"id": 1}',
        rootClass: 'Default',
        feature: 'settings',
        crudMethods: ['get'],
        options: options,
      );

      // Verify Entity exists
      expect(
        File(
          pathInTemp(
            'lib/features/settings/domain/entities/default_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );

      // Verify Binding contains escaped variable name
      final bindingContent = File(
        pathInTemp(
          'lib/features/settings/presentation/bindings/settings_binding.dart',
        ),
      ).readAsStringSync();
      expect(bindingContent, contains('DefaultController'));
      expect(bindingContent, contains('GetDefaultUseCase'));
    });

    test('Multi-level Nesting: Should generate all nested classes', () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();

      const deepSchema = '''
      {
        "id": 1,
        "customer": {
          "name": "Saeid",
          "address": {
            "city": "Tehran"
          }
        }
      }
      ''';

      await engine.generate(
        jsonOrPath: deepSchema,
        rootClass: 'Order',
        feature: 'sales',
        crudMethods: ['get'],
        options: options,
      );

      // Verify root
      expect(
        File(pathInTemp('lib/features/sales/domain/entities/order_entity.dart'))
            .existsSync(),
        isTrue,
      );

      // Verify level 1 nesting
      expect(
        File(
          pathInTemp(
            'lib/features/sales/domain/entities/customer_entity.dart',
          ),
        ).existsSync(),
        isTrue,
        reason: 'CustomerEntity should be generated for nested object',
      );

      // Verify level 2 nesting
      expect(
        File(
          pathInTemp('lib/features/sales/domain/entities/address_entity.dart'),
        ).existsSync(),
        isTrue,
        reason: 'AddressEntity should be generated for deeply nested object',
      );

      // Verify Model recursion
      final orderModel =
          File(pathInTemp('lib/features/sales/data/models/order_model.dart'))
              .readAsStringSync();
      expect(
        orderModel,
        contains('CustomerModel.fromJson'),
        reason: 'OrderModel should call CustomerModel.fromJson',
      );
    });

    test('Incremental CRUD: Verify all layers keep old methods', () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();
      const feature = 'order';
      const className = 'Cart';

      // 1. First run: Only 'list'
      await engine.generate(
        jsonOrPath: '{"id": 1, "total": 10.0}',
        rootClass: className,
        feature: feature,
        crudMethods: ['list'],
        options: options,
      );

      final repoPath = pathInTemp(
        'lib/features/order/domain/repositories/order_repository.dart',
      );
      final repoImplPath = pathInTemp(
        'lib/features/order/data/repositories/order_repository_impl.dart',
      );
      final remoteDataPath = pathInTemp(
        'lib/features/order/data/data_sources/order_remote_data.dart',
      );

      expect(File(repoPath).readAsStringSync(), contains('getCarts'));
      expect(File(repoImplPath).readAsStringSync(), contains('getCarts'));
      expect(File(remoteDataPath).readAsStringSync(), contains('getCarts'));

      // 2. Second run: Add 'get' method
      await engine.generate(
        jsonOrPath: '{"id": 1, "total": 10.0}',
        rootClass: className,
        feature: feature,
        crudMethods: ['get'],
        options: options,
      );

      final updatedRepo = File(repoPath).readAsStringSync();
      final updatedRepoImpl = File(repoImplPath).readAsStringSync();
      final updatedRemoteData = File(remoteDataPath).readAsStringSync();

      // Verify BOTH methods exist in all layers
      expect(
        updatedRepo,
        contains('getCarts'),
        reason: 'Repository should keep getCarts',
      );
      expect(
        updatedRepo,
        contains('getCart'),
        reason: 'Repository should add getCart',
      );

      expect(
        updatedRepoImpl,
        contains('getCarts'),
        reason: 'RepositoryImpl should keep getCarts',
      );
      expect(
        updatedRepoImpl,
        contains('getCart'),
        reason: 'RepositoryImpl should add getCart',
      );

      expect(
        updatedRemoteData,
        contains('getCarts'),
        reason: 'RemoteData should keep getCarts',
      );
      expect(
        updatedRemoteData,
        contains('getCart'),
        reason: 'RemoteData should add getCart',
      );
    });

    test('Incremental CRUD: Adding "add" method to an existing "list" feature',
        () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();

      // 1. First run: Only 'list'
      await engine.generate(
        jsonOrPath: '{"id": 1, "name": "Task"}',
        rootClass: 'Task',
        feature: 'todo',
        crudMethods: ['list'],
        options: options,
      );

      final controllerPath = pathInTemp(
        'lib/features/todo/presentation/controllers/tasks_controller.dart',
      );
      final initialContent = File(controllerPath).readAsStringSync();
      expect(initialContent, contains('Future<void> getTasks()'));
      expect(initialContent, isNot(contains('Future<void> addTask')));

      // 2. Second run: Add 'add' method
      await engine.generate(
        jsonOrPath: '{"id": 1, "name": "Task"}',
        rootClass: 'Task',
        feature: 'todo',
        crudMethods: ['add'],
        options: options,
      );

      final updatedContent = File(controllerPath).readAsStringSync();

      expect(
        updatedContent,
        contains('Future<void> getTasks()'),
        reason: 'Should NOT delete existing list method',
      );
      expect(
        updatedContent,
        contains('Future<void> addTask'),
        reason: 'Should ADD the new add method',
      );
    });

    test(
        'InitProjectCommand: should initialize project structure and core files',
        () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));

      await runner.run(['init']);

      // Check directories
      expect(
          Directory(pathInTemp('lib/core/data/network')).existsSync(), isTrue);
      expect(Directory(pathInTemp('lib/core/exceptions')).existsSync(), isTrue);
      expect(Directory(pathInTemp('lib/core/routes')).existsSync(), isTrue);
      expect(Directory(pathInTemp('lib/features')).existsSync(), isTrue);

      // Check core files
      expect(
        File(pathInTemp('lib/core/exceptions/failure.dart')).existsSync(),
        isTrue,
      );
      expect(
        File(pathInTemp('lib/core/use_case/base_use_case.dart')).existsSync(),
        isTrue,
      );
      expect(
        File(pathInTemp('lib/core/routes/app_pages.dart')).existsSync(),
        isTrue,
      );
      expect(
        File(pathInTemp('lib/core/data/network/api_provider.dart'))
            .existsSync(),
        isTrue,
      );
      expect(
        File(pathInTemp('lib/core/widgets/input.dart')).existsSync(),
        isTrue,
      );
      expect(
        File(pathInTemp('lib/core/widgets/appbar.dart')).existsSync(),
        isTrue,
      );
      expect(File(pathInTemp('lib/main.dart')).existsSync(), isTrue);

      // Verify main.dart content
      final mainContent = File(pathInTemp('lib/main.dart')).readAsStringSync();
      expect(mainContent, contains('GetMaterialApp'));
      expect(mainContent, contains('AppPages.initialRoute'));

      // Verify specific content
      final failureContent =
          File(pathInTemp('lib/core/exceptions/failure.dart'))
              .readAsStringSync();
      expect(failureContent, contains('class CacheFailure extends Failure {'));
      expect(failureContent, contains('const CacheFailure(super.message);'));
      expect(
        failureContent,
        isNot(
          contains(
              'class CacheFailure extends Failure {\n  const ServerFailure'),
        ),
        reason: 'CacheFailure constructor must match its class name',
      );

      // Check pubspec.yaml
      final pubspecContent =
          File(pathInTemp('pubspec.yaml')).readAsStringSync();
      expect(pubspecContent, contains('get:'));
      expect(pubspecContent, contains('dartz:'));
      expect(pubspecContent, contains('equatable:'));
    });

    test('InitProjectCommand: should NOT overwrite existing core files',
        () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));

      final failurePath = pathInTemp('lib/core/exceptions/failure.dart');
      const customContent = '// My Custom Failure Logic';
      File(failurePath).writeAsStringSync(customContent);

      await runner.run(['init']);

      final currentContent = File(failurePath).readAsStringSync();
      expect(
        currentContent,
        equals(customContent),
        reason: 'Init command should not overwrite existing core files',
      );
    });

    test('InitProjectCommand: should support Dio option', () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));

      await runner.run(['init', '--http=dio']);

      final providerContent =
          File(pathInTemp('lib/core/data/network/api_provider.dart'))
              .readAsStringSync();
      expect(providerContent, contains("import 'package:dio/dio.dart';"));
      expect(providerContent, contains('final Dio dio;'));

      final helperContent = File(pathInTemp('lib/core/helpers/api_helper.dart'))
          .readAsStringSync();
      expect(helperContent, contains("import 'package:dio/dio.dart';"));
      expect(helperContent, contains('on DioException catch (e)'));

      final pubspecContent =
          File(pathInTemp('pubspec.yaml')).readAsStringSync();
      expect(pubspecContent, contains('dio:'));
    });

    test('Stress Test: Complex JSON with multiple edge cases', () async {
      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final options = GenerateOptions();

      const schema = '''
      {
        "id": 1,
        "class": "Professional",
        "tags": ["dart", "flutter"],
        "owner": {
          "name": "Saeid",
          "details": {
            "age": 30
          }
        }
      }
      ''';

      await engine.generate(
        jsonOrPath: schema,
        rootClass: 'Asset',
        feature: 'inventory',
        crudMethods: ['list', 'add'],
        options: options,
      );

      final entityContent = File(
        pathInTemp('lib/features/inventory/domain/entities/asset_entity.dart'),
      ).readAsStringSync();
      expect(
        entityContent,
        contains('final String? classValue;'),
        reason: 'Keyword "class" should be escaped to classValue',
      );

      expect(entityContent, contains('final List<String>? tags;'));

      expect(
        File(
          pathInTemp(
            'lib/features/inventory/domain/entities/owner_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          pathInTemp(
            'lib/features/inventory/domain/entities/details_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );

      final formatResult = await Process.run(
        'dart',
        ['format', '--output=none', 'lib/features/inventory'],
        workingDirectory: tempDir.path,
      );
      expect(
        formatResult.exitCode,
        isNot(65),
        reason: 'Stress test generated code has syntax errors',
      );
    });

    test('GenerateCodeCommand: should support headless mode with flags',
        () async {
      final runner = CommandRunner<void>('fcg', 'test')
        ..addCommand(GenerateCodeCommand(workingDirectory: tempDir.path));

      const schema = '{"id": 1, "name": "Headless Test"}';

      await runner.run([
        'generate',
        '--headless',
        '--json=$schema',
        '--feature=headless',
        '--class=Headless',
        '--crud=get,list',
        '--components=entity,model,usecase',
      ]);

      expect(
        File(
          pathInTemp(
            'lib/features/headless/domain/entities/headless_entity.dart',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          pathInTemp(
            'lib/features/headless/data/models/headless_model.dart',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          pathInTemp(
            'lib/features/headless/domain/usecases/get_headless_usecase.dart',
          ),
        ).existsSync(),
        isTrue,
      );

      final entityContent = File(
        pathInTemp(
          'lib/features/headless/domain/entities/headless_entity.dart',
        ),
      ).readAsStringSync();
      expect(entityContent, contains('class HeadlessEntity extends Equatable'));
    });
  });
}
