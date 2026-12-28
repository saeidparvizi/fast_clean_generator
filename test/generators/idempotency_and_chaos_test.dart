import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/blueprint/stack_config.dart';
import 'package:fast_clean_generator/src/commands/ai_init_command.dart';
import 'package:fast_clean_generator/src/commands/generate_code_command.dart';
import 'package:fast_clean_generator/src/commands/init_project_command.dart';
import 'package:fast_clean_generator/src/generators/ai_templates.dart';
import 'package:fast_clean_generator/src/generators/bindings_generator.dart';
import 'package:fast_clean_generator/src/helpers/cli_io.dart';
import 'package:fast_clean_generator/src/blueprint/schema_parser.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';
import 'package:fast_clean_generator/src/strategies/bloc/get_it_di_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

int _countMatches(String source, String pattern) =>
    RegExp(pattern, multiLine: true).allMatches(source).length;

Future<({String stdout, String stderr, int exitCode})> _runCli({
  required String workingDirectory,
  required List<String> args,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  var code = 0;
  final io = CliIO(
    writeln: out.writeln,
    write: out.write,
    writeError: err.writeln,
    readLine: () => null,
    setExitCode: (c) => code = c,
  );
  final runner = CommandRunner<void>('fcg', 'test')
    ..addCommand(InitProjectCommand(workingDirectory: workingDirectory, io: io))
    ..addCommand(
      GenerateCodeCommand(workingDirectory: workingDirectory, io: io),
    )
    ..addCommand(AiInitCommand(workingDirectory: workingDirectory, io: io));
  await runner.run(args);
  return (stdout: out.toString(), stderr: err.toString(), exitCode: code);
}

void _assertNoDuplicateDirectives(String content, String fileLabel) {
  final lines = content.split(RegExp(r'\r?\n'));
  final imports = <String>{};
  final parts = <String>{};
  for (final raw in lines) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('import ') && trimmed.endsWith(';')) {
      expect(
        imports.add(trimmed),
        isTrue,
        reason: 'Duplicate import in $fileLabel: $trimmed',
      );
    }
    if ((trimmed.startsWith('part ') || trimmed.startsWith('part of ')) &&
        trimmed.endsWith(';')) {
      expect(
        parts.add(trimmed),
        isTrue,
        reason: 'Duplicate part directive in $fileLabel: $trimmed',
      );
    }
  }
}

void main() {
  group('Incremental merge, idempotency & path-chaos stress tests', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('fcg_chaos_');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('handles spaces and Unicode in project path across init/gen/ai-init',
        () async {
      final projectDir = Directory(
        p.join(tempRoot.path, 'My Flutter App (Test) تست'),
      )..createSync(recursive: true);
      File(p.join(projectDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: unicode_path_app\n'
        'dependencies:\n'
        '  flutter:\n'
        '    sdk: flutter\n',
      );

      final initRes = await _runCli(
        workingDirectory: projectDir.path,
        args: ['init', '--state=bloc', '--http=dio'],
      );
      expect(initRes.exitCode, equals(0), reason: initRes.stderr);

      final genRes = await _runCli(
        workingDirectory: projectDir.path,
        args: [
          'generate',
          '--headless',
          '--feature=orders',
          '--class=Order',
          '--crud=list,get,add,update,delete',
          '--json={"id":1,"title":"کتاب","price":12.5}',
          '--json-output',
        ],
      );
      expect(genRes.exitCode, equals(0), reason: genRes.stdout + genRes.stderr);
      final envelope = jsonDecode(genRes.stdout) as Map<String, dynamic>;
      expect(envelope['ok'], isTrue);
      for (final rel in (envelope['created'] as List).cast<String>()) {
        expect(
          File(p.joinAll([projectDir.path, ...rel.split('/')])).existsSync(),
          isTrue,
          reason: 'Missing generated file in Unicode path: $rel',
        );
      }

      final aiRes = await _runCli(
        workingDirectory: projectDir.path,
        args: ['ai-init', '--json-output'],
      );
      expect(aiRes.exitCode, equals(0), reason: aiRes.stdout + aiRes.stderr);
      final aiEnvelope = jsonDecode(aiRes.stdout) as Map<String, dynamic>;
      expect(aiEnvelope['ok'], isTrue);
      expect((aiEnvelope['created'] as List).length, equals(4));
    });

    test('merges cleanly into CRLF (Windows) files across all stacks',
        () async {
      // GetX CRLF project
      final getxDir = Directory(p.join(tempRoot.path, 'crlf_getx'))
        ..createSync(recursive: true);
      File(p.join(getxDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: crlf_getx_app\r\n'
        'dependencies:\r\n'
        '  flutter:\r\n'
        '    sdk: flutter\r\n',
      );
      File(p.join(getxDir.path, 'lib', 'core', 'routes', 'app_routes.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "part of 'app_pages.dart';\r\n\r\n"
          'abstract class AppRoutes {\r\n'
          "  static const unknown = '/unknown';\r\n"
          '}\r\n',
        );
      File(p.join(getxDir.path, 'lib', 'core', 'routes', 'app_pages.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "import 'package:get/get.dart';\r\n\r\n"
          "part 'app_routes.dart';\r\n\r\n"
          'class AppPages {\r\n'
          '  AppPages._();\r\n'
          '  static String get initialRoute => AppRoutes.unknown;\r\n'
          '  static List<GetPage> get pages => [\r\n'
          '  ];\r\n'
          '}\r\n',
        );
      File(p.join(getxDir.path, 'AGENTS.md'))
          .writeAsStringSync('# Custom Notes\r\n\r\nKeep this line.\r\n');
      File(p.join(getxDir.path, '.github', 'copilot-instructions.md'))
        ..createSync(recursive: true)
        ..writeAsStringSync('# Copilot\r\n\r\nPreserve me.\r\n');

      await _runCli(workingDirectory: getxDir.path, args: ['init']);
      final getxGen = await _runCli(
        workingDirectory: getxDir.path,
        args: [
          'generate',
          '--headless',
          '--feature=notes',
          '--class=Note',
          '--crud=list,get,add,update,delete',
          '--json={"id":1,"text":"hi"}',
        ],
      );
      expect(getxGen.exitCode, equals(0), reason: getxGen.stderr);
      final getxAi = await _runCli(
        workingDirectory: getxDir.path,
        args: ['ai-init', '--target=agents,copilot'],
      );
      expect(getxAi.exitCode, equals(0), reason: getxAi.stderr);

      final appPages = File(
        p.join(getxDir.path, 'lib', 'core', 'routes', 'app_pages.dart'),
      ).readAsStringSync();
      final appRoutes = File(
        p.join(getxDir.path, 'lib', 'core', 'routes', 'app_routes.dart'),
      ).readAsStringSync();
      _assertNoDuplicateDirectives(appPages, 'GetX app_pages.dart');
      expect(appPages, contains('...notesRoutes,'));
      expect(appRoutes, contains("static const notes = '/notes';"));
      final agents = File(p.join(getxDir.path, 'AGENTS.md')).readAsStringSync();
      expect(agents, contains('Keep this line.'));
      expect(agents, contains(kAiSectionBeginMarker));
      expect(agents, contains(kAiSectionEndMarker));

      // BLoC CRLF project
      final blocDir = Directory(p.join(tempRoot.path, 'crlf_bloc'))
        ..createSync(recursive: true);
      File(p.join(blocDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: crlf_bloc_app\r\n'
        'dependencies:\r\n'
        '  flutter:\r\n'
        '    sdk: flutter\r\n',
      );
      File(p.join(blocDir.path, 'lib', 'core', 'routes', 'app_router.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "import 'package:flutter/material.dart';\r\n"
          "import 'package:go_router/go_router.dart';\r\n"
          "import 'app_routes.dart';\r\n\r\n"
          'class AppRouter {\r\n'
          '  AppRouter._();\r\n'
          '  static final GoRouter router = GoRouter(\r\n'
          '    initialLocation: AppRoutes.unknown,\r\n'
          '    routes: <RouteBase>[\r\n'
          '    ],\r\n'
          '  );\r\n'
          '}\r\n',
        );
      File(
          p.join(blocDir.path, 'lib', 'core', 'di', 'injection_container.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "import 'package:get_it/get_it.dart';\r\n"
          'final GetIt sl = GetIt.instance;\r\n'
          'Future<void> initDependencies() async {\r\n'
          '  // Features\r\n'
          '}\r\n',
        );

      await _runCli(
        workingDirectory: blocDir.path,
        args: ['init', '--state=bloc', '--http=dio'],
      );
      final blocGen = await _runCli(
        workingDirectory: blocDir.path,
        args: [
          'generate',
          '--headless',
          '--feature=notes',
          '--class=Note',
          '--crud=list,get,add,update,delete',
          '--json={"id":1,"text":"hi"}',
        ],
      );
      expect(blocGen.exitCode, equals(0), reason: blocGen.stderr);
      final appRouter = File(
        p.join(blocDir.path, 'lib', 'core', 'routes', 'app_router.dart'),
      ).readAsStringSync();
      final container = File(
        p.join(blocDir.path, 'lib', 'core', 'di', 'injection_container.dart'),
      ).readAsStringSync();
      _assertNoDuplicateDirectives(appRouter, 'BLoC app_router.dart');
      _assertNoDuplicateDirectives(container, 'BLoC injection_container.dart');
      expect(appRouter, contains('...notesRoutes,'));
      expect(container, contains('initNotesDependencies();'));
    });

    for (final stackSpec in [
      ('getx', ['--state=getx', '--http=dio']),
      ('bloc', ['--state=bloc', '--bloc-style=bloc', '--http=dio']),
      ('cubit', ['--state=bloc', '--bloc-style=cubit', '--http=dio']),
      ('riverpod', ['--state=riverpod', '--http=dio']),
    ]) {
      test(
          '${stackSpec.$1}: repeated generate (default + --force) is idempotent',
          () async {
        final dir = Directory(p.join(tempRoot.path, 'idem_${stackSpec.$1}'))
          ..createSync(recursive: true);
        File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(
          'name: idem_${stackSpec.$1}_app\n',
        );
        await _runCli(
          workingDirectory: dir.path,
          args: ['init', ...stackSpec.$2],
        );

        final baseArgs = [
          'generate',
          '--headless',
          '--feature=products',
          '--class=Product',
          '--crud=list,get,add,update,delete',
          '--json={"id":1,"name":"Phone","price":599.5}',
        ];
        expect(
          (await _runCli(workingDirectory: dir.path, args: baseArgs)).exitCode,
          equals(0),
        );
        expect(
          (await _runCli(workingDirectory: dir.path, args: baseArgs)).exitCode,
          equals(0),
        );
        expect(
          (await _runCli(
            workingDirectory: dir.path,
            args: [...baseArgs, '--force'],
          ))
              .exitCode,
          equals(0),
        );

        // Verify zero duplicate imports/parts across every generated Dart file
        for (final ent in dir.listSync(recursive: true)) {
          if (ent is File && ent.path.endsWith('.dart')) {
            final content = ent.readAsStringSync();
            _assertNoDuplicateDirectives(
              content,
              p.relative(ent.path, from: dir.path),
            );
          }
        }

        final appRoutes = File(
          p.join(dir.path, 'lib', 'core', 'routes', 'app_routes.dart'),
        ).readAsStringSync();
        expect(
          _countMatches(appRoutes, r'static const products ='),
          equals(1),
        );
        expect(_countMatches(appRoutes, r'static const product ='), equals(1));
        expect(
          _countMatches(appRoutes, r'static const productAdd ='),
          equals(1),
        );
        expect(
          _countMatches(appRoutes, r'static const productEdit ='),
          equals(1),
        );

        if (stackSpec.$1 == 'getx') {
          final appPages = File(
            p.join(dir.path, 'lib', 'core', 'routes', 'app_pages.dart'),
          ).readAsStringSync();
          expect(_countMatches(appPages, r'\.\.\.productsRoutes,'), equals(1));
        } else {
          final appRouter = File(
            p.join(dir.path, 'lib', 'core', 'routes', 'app_router.dart'),
          ).readAsStringSync();
          expect(_countMatches(appRouter, r'\.\.\.productsRoutes,'), equals(1));
        }

        if (stackSpec.$1 == 'bloc' || stackSpec.$1 == 'cubit') {
          final container = File(
            p.join(dir.path, 'lib', 'core', 'di', 'injection_container.dart'),
          ).readAsStringSync();
          expect(
            _countMatches(container, r'initProductsDependencies\(\);'),
            equals(1),
          );
          final featureDi = File(
            p.join(
              dir.path,
              'lib',
              'features',
              'products',
              'presentation',
              'di',
              'products_injection.dart',
            ),
          ).readAsStringSync();
          final holder = stackSpec.$1 == 'cubit' ? 'Cubit' : 'Bloc';
          expect(
            _countMatches(featureDi, 'registerFactory<Product$holder>'),
            equals(1),
          );
          expect(
            _countMatches(
              featureDi,
              r'registerLazySingleton<ProductsUseCase>',
            ),
            equals(1),
          );
        }
      });

      test(
          '${stackSpec.$1}: multi-model in SAME feature merges cleanly without clobbering',
          () async {
        final dir = Directory(p.join(tempRoot.path, 'multi_${stackSpec.$1}'))
          ..createSync(recursive: true);
        File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(
          'name: multi_${stackSpec.$1}_app\n',
        );
        await _runCli(
          workingDirectory: dir.path,
          args: ['init', ...stackSpec.$2],
        );

        await _runCli(
          workingDirectory: dir.path,
          args: [
            'generate',
            '--headless',
            '--feature=products',
            '--class=Product',
            '--crud=list,get,add,update,delete',
            '--json={"id":1,"name":"Laptop","price":1299.0}',
          ],
        );
        await _runCli(
          workingDirectory: dir.path,
          args: [
            'generate',
            '--headless',
            '--feature=products',
            '--class=ProductReview',
            '--crud=list,get,add,update,delete',
            '--json={"id":10,"rating":5,"comment":"Great"}',
          ],
        );

        // Both models coexist cleanly
        expect(
          File(
            p.join(
              dir.path,
              'lib',
              'features',
              'products',
              'domain',
              'entities',
              'product_entity.dart',
            ),
          ).existsSync(),
          isTrue,
        );
        expect(
          File(
            p.join(
              dir.path,
              'lib',
              'features',
              'products',
              'domain',
              'entities',
              'product_review_entity.dart',
            ),
          ).existsSync(),
          isTrue,
        );

        final repo = File(
          p.join(
            dir.path,
            'lib',
            'features',
            'products',
            'domain',
            'repositories',
            'products_repository.dart',
          ),
        ).readAsStringSync();
        expect(repo, contains('getProducts('));
        expect(repo, contains('getProductReviews('));

        final routes = File(
          p.join(
            dir.path,
            'lib',
            'features',
            'products',
            'routes',
            'products_routes.dart',
          ),
        ).readAsStringSync();
        expect(routes, contains('AppRoutes.products'));
        expect(routes, contains('AppRoutes.productReviews'));
        _assertNoDuplicateDirectives(routes, 'products_routes.dart');

        final routerFile = stackSpec.$1 == 'getx'
            ? File(p.join(dir.path, 'lib', 'core', 'routes', 'app_pages.dart'))
            : File(
                p.join(dir.path, 'lib', 'core', 'routes', 'app_router.dart'),
              );
        expect(
          _countMatches(
              routerFile.readAsStringSync(), r'\.\.\.productsRoutes,'),
          equals(1),
        );

        if (stackSpec.$1 == 'bloc' || stackSpec.$1 == 'cubit') {
          final di = File(
            p.join(
              dir.path,
              'lib',
              'features',
              'products',
              'presentation',
              'di',
              'products_injection.dart',
            ),
          ).readAsStringSync();
          final holder = stackSpec.$1 == 'cubit' ? 'Cubit' : 'Bloc';
          expect(di, contains('registerFactory<Product$holder>'));
          expect(di, contains('registerFactory<ProductReview$holder>'));
          _assertNoDuplicateDirectives(di, 'products_injection.dart');
        }
        if (stackSpec.$1 == 'riverpod') {
          final prov = File(
            p.join(
              dir.path,
              'lib',
              'features',
              'products',
              'presentation',
              'providers',
              'products_providers.dart',
            ),
          ).readAsStringSync();
          expect(prov, contains('productsNotifierProvider'));
          expect(prov, contains('productReviewsNotifierProvider'));
          _assertNoDuplicateDirectives(prov, 'products_providers.dart');
        }
      });

      test('${stackSpec.$1}: partial CRUD subsets leave zero dangling refs',
          () async {
        final subsets = [
          'list',
          'get',
          'add',
          'update',
          'delete',
          'add,delete',
        ];
        for (final crud in subsets) {
          final safeName = crud.replaceAll(',', '_');
          final dir = Directory(
            p.join(tempRoot.path, 'crud_${stackSpec.$1}_$safeName'),
          )..createSync(recursive: true);
          File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(
            'name: crud_${stackSpec.$1}_${safeName}_app\n',
          );
          await _runCli(
            workingDirectory: dir.path,
            args: ['init', ...stackSpec.$2],
          );
          final res = await _runCli(
            workingDirectory: dir.path,
            args: [
              'generate',
              '--headless',
              '--feature=tasks',
              '--class=Task',
              '--crud=$crud',
              '--json={"id":1,"title":"T"}',
            ],
          );
          expect(res.exitCode, equals(0), reason: '${stackSpec.$1}/$crud');

          final selected = crud.split(',').toSet();
          final allOps = {
            'list': 'tasks_usecase.dart',
            'get': 'get_task_usecase.dart',
            'add': 'add_task_usecase.dart',
            'update': 'update_task_usecase.dart',
            'delete': 'delete_task_usecase.dart',
          };
          for (final ent in dir.listSync(recursive: true)) {
            if (ent is File && ent.path.endsWith('.dart')) {
              final text = ent.readAsStringSync();
              for (final entry in allOps.entries) {
                if (!selected.contains(entry.key)) {
                  expect(
                    text,
                    isNot(contains(entry.value)),
                    reason:
                        '${stackSpec.$1}/$crud: dangling ref to ${entry.value} in ${p.basename(ent.path)}',
                  );
                }
              }
            }
          }
        }
      });
    }

    test('DI generators avoid substring collisions on UseCase param names',
        () async {
      // GetX BindingGenerator: subOrderUseCase must NOT block orderUseCase
      final bindingPath = p.join(tempRoot.path, 'orders_binding.dart');
      File(bindingPath).writeAsStringSync('''
import 'package:get/get.dart';
class OrdersBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => OrdersController(
      subOrdersUseCase: Get.find<SubOrdersUseCase>(),
    ),);
  }
}
''');
      final updatedBinding = await BindingGenerator.generate(
        projectName: 'demo',
        feature: 'orders',
        model: 'Order',
        newCrudMethods: const ['list'],
        bindingFilePath: bindingPath,
      );
      expect(updatedBinding,
          contains('ordersUseCase: Get.find<OrdersUseCase>(),'));

      // get_it DI generator: subOrdersUseCase must NOT block ordersUseCase
      final blueprint = const SchemaParser().buildBlueprintFromSchema(
        projectName: 'demo',
        workingDirectory: tempRoot.path,
        feature: 'orders',
        rootClass: 'Order',
        jsonSchema: {'id': 1},
        crudMethods: const ['list'],
        options: GenerateOptions(crudMethods: const ['list']),
        stack: StackConfig.defaultsFor(StateType.bloc),
      );
      const existingGetIt = '''
void initOrdersDependencies() {
  if (!sl.isRegistered<OrderBloc>()) {
    sl.registerFactory<OrderBloc>(
      () => OrderBloc(
        subOrdersUseCase: sl<SubOrdersUseCase>(),
      ),
    );
  }
}
''';
      final updatedGetIt = mergeFeatureGetItInjection(
        existingContent: existingGetIt,
        blueprint: blueprint,
      );
      expect(updatedGetIt, contains('ordersUseCase: sl<OrdersUseCase>(),'));
    });
  });
}
