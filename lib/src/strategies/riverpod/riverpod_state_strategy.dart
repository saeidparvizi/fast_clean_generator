import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../helpers/file_helpers.dart';
import '../generated_file_plan.dart';
import '../shared/pure_ui_generators.dart';
import '../state_strategy.dart';

/// Zero-codegen `flutter_riverpod` strategy using `AsyncNotifier` and pure
/// `Provider` dependency injection (zero `build_runner`, `get`, or `get_it`).
class RiverpodStateStrategy implements StateManagementStrategy {
  /// Creates a [RiverpodStateStrategy].
  const RiverpodStateStrategy();

  @override
  StateType get type => StateType.riverpod;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{
        'flutter_riverpod': '^2.5.1',
      };

  @override
  List<String> get coreDirectories => <String>[
        p.join('lib', 'core', 'data', 'network'),
        p.join('lib', 'core', 'exceptions'),
        p.join('lib', 'core', 'helpers'),
        p.join('lib', 'core', 'providers'),
        p.join('lib', 'core', 'routes'),
        p.join('lib', 'core', 'use_case'),
        p.join('lib', 'core', 'utils'),
        p.join('lib', 'core', 'widgets'),
        p.join('lib', 'core', 'theme'),
        p.join('lib', 'core', 'translations'),
        p.join('lib', 'features'),
      ];

  @override
  Map<String, String> planCoreFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'providers', 'core_providers.dart'):
            buildRiverpodCoreProviders(),
        p.join('lib', 'core', 'utils', 'utils.dart'): generatePureUtils(),
        p.join('lib', 'core', 'translations', 'en_us.dart'):
            generatePureStrings(),
      };

  @override
  String planMainDart({required StackConfig stack}) => '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/routes/app_router.dart';
import 'core/theme/app_theme.dart';

void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Flutter Clean Arch',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: AppRouter.router,
      debugShowCheckedModeBanner: false,
    );
  }
}
''';

  @override
  List<GeneratedFilePlan> planStateAndDiFiles(FeatureBlueprint blueprint) {
    final plans = <GeneratedFilePlan>[];
    final model = blueprint.rootModel;

    if (blueprint.options.generateController && blueprint.needsListState) {
      plans.add(
        GeneratedFilePlan.merge(
          relativePath: p.join(
            blueprint.presentationDir,
            'notifiers',
            '${model.snakeName}_notifier.dart',
          ),
          builder: (existing) => _mergeNotifierFile(
            existingContent: existing ?? '',
            blueprint: blueprint,
          ),
          policy: FileOverwritePolicy.mergeable,
        ),
      );
    }

    if (blueprint.options.generateBindings ||
        blueprint.options.generateController) {
      plans.add(
        GeneratedFilePlan.merge(
          relativePath: p.join(
            blueprint.presentationDir,
            'providers',
            '${blueprint.snakeFeature}_providers.dart',
          ),
          builder: (existing) => _mergeProvidersFile(
            existingContent: existing ?? '',
            blueprint: blueprint,
          ),
          policy: FileOverwritePolicy.mergeable,
        ),
      );
    }

    return plans;
  }

  @override
  List<GeneratedFilePlan> planPageFiles(FeatureBlueprint blueprint) {
    final plans = <GeneratedFilePlan>[];
    if (!blueprint.options.generatePage) {
      return plans;
    }

    final model = blueprint.rootModel;
    if (blueprint.hasList) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            '${model.pluralSnakeName}_screen.dart',
          ),
          content: _generateListScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasGet) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            '${model.snakeName}_screen.dart',
          ),
          content: _generateDetailScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasAdd) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            'add_${model.snakeName}_screen.dart',
          ),
          content: _generateAddScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasUpdate) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            'edit_${model.snakeName}_screen.dart',
          ),
          content: _generateEditScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasDelete) {
      plans.add(planPureDeleteDialogFile(blueprint));
    }

    return plans;
  }

  @override
  String buildAiSkillGuidance() => '''
- **Presentation (Riverpod, zero codegen)** (`presentation/providers`, `presentation/notifiers`, `presentation/pages`, `presentation/widgets`): Pure `Provider` DI graph (`*_providers.dart`, `apiClientProvider`) wiring DataSource -> Repository -> UseCases -> `AsyncNotifierProvider` / `FutureProvider.autoDispose.family`, `AsyncNotifier<List<Entity>>` with `AsyncValue` states and `ref.invalidateSelf()` on mutations (compatible with Riverpod 2.x & 3.x, zero `valueOrNull`), `ConsumerWidget` screens using `ref.watch` and `ref.read(...notifier)`, and pure callback-based forms/dialogs.
- **Routes (`go_router`)** (`routes/*_routes.dart`, `lib/core/routes/app_routes.dart`, `lib/core/routes/app_router.dart`): Feature `List<RouteBase>` lists spread into `AppRouter.router` with `AppRoutes` constants (`context.push` / `context.pop`).
- **Stack Rules**: Never introduce `package:get/`, `package:get_it/`, or `build_runner` / `@riverpod` annotations in Riverpod projects.''';

  String _mergeProvidersFile({
    required String existingContent,
    required FeatureBlueprint blueprint,
  }) {
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final pascalFeature = blueprint.pascalFeature;
    final camelFeature = blueprint.camelFeature;
    final snakeFeature = blueprint.snakeFeature;
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final pluralPascal = model.pluralPascalName;
    final pluralCamel = model.pluralCamelName;

    var src = existingContent.trim().isEmpty
        ? '''
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:$projectName/core/providers/core_providers.dart';
import 'package:$projectName/features/$feature/data/data_sources/${snakeFeature}_remote_data.dart';
import 'package:$projectName/features/$feature/data/repositories/${snakeFeature}_repository_impl.dart';
import 'package:$projectName/features/$feature/domain/repositories/${snakeFeature}_repository.dart';

final ${camelFeature}RemoteDataProvider = Provider<${pascalFeature}RemoteData>((ref) {
  return ${pascalFeature}RemoteDataImp(
    apiProvider: ref.watch(apiClientProvider),
    apiHelper: ref.watch(apiHelperProvider),
  );
});

final ${camelFeature}RepositoryProvider = Provider<${pascalFeature}Repository>((ref) {
  return ${pascalFeature}RepositoryImpl(
    remoteData: ref.watch(${camelFeature}RemoteDataProvider),
    executor: ref.watch(repositoryExecutorProvider),
  );
});
'''
        : existingContent;

    src = ensureImportOnce(
      src,
      "import 'package:flutter_riverpod/flutter_riverpod.dart';",
    );
    if (blueprint.needsModelImport) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
      );
    }

    final useCases = _collectUseCaseSpecs(blueprint);
    for (final uc in useCases) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/domain/usecases/${uc.fileName}';",
      );
      if (!RegExp('final\\s+${RegExp.escape(uc.providerName)}\\s*=')
          .hasMatch(src)) {
        src = '${src.trimRight()}\n\n'
            'final ${uc.providerName} = Provider<${uc.className}>((ref) {\n'
            '  return ${uc.className}(repository: ref.watch(${camelFeature}RepositoryProvider));\n'
            '});\n';
      }
    }

    if (blueprint.needsListState) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/presentation/notifiers/${model.snakeName}_notifier.dart';",
      );
      final notifierProvider = '${pluralCamel}NotifierProvider';
      if (!RegExp('final\\s+${RegExp.escape(notifierProvider)}\\s*=')
          .hasMatch(src)) {
        src = '${src.trimRight()}\n\n'
            'final $notifierProvider =\n'
            '    AsyncNotifierProvider<${pluralPascal}Notifier, List<${pascal}Entity>>(\n'
            '  ${pluralPascal}Notifier.new,\n'
            ');\n';
      }
    }

    if (blueprint.hasGet) {
      final detailProvider = '${camel}DetailProvider';
      if (!RegExp('final\\s+${RegExp.escape(detailProvider)}\\s*=')
          .hasMatch(src)) {
        src = '${src.trimRight()}\n\n'
            'final $detailProvider =\n'
            '    FutureProvider.autoDispose.family<${pascal}Entity, String>((ref, id) async {\n'
            "  final result = await ref.read(get${pascal}UseCaseProvider)({'id': id});\n"
            '  return result.fold(\n'
            '    (failure) => throw Exception(failure.message),\n'
            '    (item) => item,\n'
            '  );\n'
            '});\n';
      }
    }

    return src;
  }

  String _mergeNotifierFile({
    required String existingContent,
    required FeatureBlueprint blueprint,
  }) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final snakeFeature = blueprint.snakeFeature;

    if (existingContent.trim().isEmpty) {
      final b = StringBuffer()
        ..writeln("import 'package:flutter_riverpod/flutter_riverpod.dart';")
        ..writeln(
          "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
        );
      if (blueprint.hasAdd || blueprint.hasUpdate) {
        b.writeln(
          "import 'package:$projectName/features/$feature/data/models/${model.snakeName}_model.dart';",
        );
      }
      b
        ..writeln(
          "import 'package:$projectName/features/$feature/presentation/providers/${snakeFeature}_providers.dart';",
        )
        ..writeln()
        ..writeln(
          'class ${pluralPascal}Notifier extends AsyncNotifier<List<${pascal}Entity>> {',
        )
        ..writeln('  @override')
        ..writeln('  Future<List<${pascal}Entity>> build() async {')
        ..writeln(
          blueprint.hasList
              ? '    return _fetchItems();'
              : '    return const [];',
        )
        ..writeln('  }')
        ..writeln();

      if (blueprint.hasList) {
        b.writeln(_buildFetchAndRefreshMethods(blueprint));
      }
      if (blueprint.hasAdd) {
        b.writeln(_buildAddMethod(blueprint));
      }
      if (blueprint.hasUpdate) {
        b.writeln(_buildUpdateMethod(blueprint));
      }
      if (blueprint.hasDelete) {
        b.writeln(_buildDeleteMethod(blueprint));
      }
      b.writeln('}');
      return b.toString();
    }

    var src = existingContent;
    if (blueprint.hasAdd || blueprint.hasUpdate) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/data/models/${model.snakeName}_model.dart';",
      );
    }
    if (blueprint.hasList && !src.contains('_fetchItems(')) {
      src = src.replaceFirst(
        'return const [];',
        'return _fetchItems();',
      );
      final end = src.lastIndexOf('}');
      if (end != -1) {
        src =
            '${src.substring(0, end)}\n${_buildFetchAndRefreshMethods(blueprint)}}\n';
      }
    }
    if (blueprint.hasAdd && !src.contains('add$pascal(')) {
      final end = src.lastIndexOf('}');
      if (end != -1) {
        src = '${src.substring(0, end)}\n${_buildAddMethod(blueprint)}}\n';
      }
    }
    if (blueprint.hasUpdate && !src.contains('update$pascal(')) {
      final end = src.lastIndexOf('}');
      if (end != -1) {
        src = '${src.substring(0, end)}\n${_buildUpdateMethod(blueprint)}}\n';
      }
    }
    if (blueprint.hasDelete && !src.contains('delete$pascal(')) {
      final end = src.lastIndexOf('}');
      if (end != -1) {
        src = '${src.substring(0, end)}\n${_buildDeleteMethod(blueprint)}}\n';
      }
    }
    return src;
  }

  String _buildFetchAndRefreshMethods(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralCamel = model.pluralCamelName;
    return '''
  Future<List<${pascal}Entity>> _fetchItems() async {
    final result = await ref.read(${pluralCamel}UseCaseProvider)(const {});
    return result.fold(
      (failure) => throw Exception(failure.message),
      (items) => items,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetchItems);
  }
''';
  }

  String _buildAddMethod(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    return '''
  Future<String?> add$pascal(${pascal}Entity item) async {
    final payload = ${pascal}Model.fromEntity(item).toJson();
    final result = await ref.read(add${pascal}UseCaseProvider)(
      {'${model.camelName}': payload},
    );
    return result.fold(
      (failure) => failure.message,
      (_) {
        ref.invalidateSelf();
        return null;
      },
    );
  }
''';
  }

  String _buildUpdateMethod(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    return '''
  Future<String?> update$pascal(${pascal}Entity item) async {
    final payload = ${pascal}Model.fromEntity(item).toJson();
    final result = await ref.read(update${pascal}UseCaseProvider)(
      {'${model.camelName}': payload},
    );
    return result.fold(
      (failure) => failure.message,
      (_) {
        ref.invalidateSelf();
        return null;
      },
    );
  }
''';
  }

  String _buildDeleteMethod(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    return '''
  Future<String?> delete$pascal(dynamic id) async {
    final result = await ref.read(delete${pascal}UseCaseProvider)({'id': id});
    return result.fold(
      (failure) => failure.message,
      (_) {
        ref.invalidateSelf();
        return null;
      },
    );
  }
''';
  }

  List<_RiverpodUseCaseSpec> _collectUseCaseSpecs(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;
    final pluralCamel = model.pluralCamelName;

    return <_RiverpodUseCaseSpec>[
      if (blueprint.hasList)
        _RiverpodUseCaseSpec(
          className: '${pluralPascal}UseCase',
          providerName: '${pluralCamel}UseCaseProvider',
          fileName: '${model.pluralSnakeName}_usecase.dart',
        ),
      if (blueprint.hasGet)
        _RiverpodUseCaseSpec(
          className: 'Get${pascal}UseCase',
          providerName: 'get${pascal}UseCaseProvider',
          fileName: 'get_${model.snakeName}_usecase.dart',
        ),
      if (blueprint.hasAdd)
        _RiverpodUseCaseSpec(
          className: 'Add${pascal}UseCase',
          providerName: 'add${pascal}UseCaseProvider',
          fileName: 'add_${model.snakeName}_usecase.dart',
        ),
      if (blueprint.hasUpdate)
        _RiverpodUseCaseSpec(
          className: 'Update${pascal}UseCase',
          providerName: 'update${pascal}UseCaseProvider',
          fileName: 'update_${model.snakeName}_usecase.dart',
        ),
      if (blueprint.hasDelete)
        _RiverpodUseCaseSpec(
          className: 'Delete${pascal}UseCase',
          providerName: 'delete${pascal}UseCaseProvider',
          fileName: 'delete_${model.snakeName}_usecase.dart',
        ),
    ];
  }

  String _generateListScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final pluralPascal = model.pluralPascalName;
    final pluralCamel = model.pluralCamelName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final snakeFeature = blueprint.snakeFeature;

    final b = StringBuffer()
      ..writeln("import 'package:flutter/material.dart';")
      ..writeln("import 'package:flutter_riverpod/flutter_riverpod.dart';");
    if (blueprint.hasAdd || blueprint.hasGet || blueprint.hasUpdate) {
      b.writeln("import 'package:go_router/go_router.dart';");
      b.writeln("import 'package:$projectName/core/routes/app_routes.dart';");
    }
    b
      ..writeln("import 'package:$projectName/core/widgets/appbar.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/providers/${snakeFeature}_providers.dart';",
      );
    if (blueprint.hasDelete) {
      b.writeln(
        "import 'package:$projectName/features/$feature/presentation/widgets/delete_${model.snakeName}_dialog.dart';",
      );
    }

    b
      ..writeln()
      ..writeln('class ${pluralPascal}Screen extends ConsumerWidget {')
      ..writeln('  const ${pluralPascal}Screen({super.key});')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context, WidgetRef ref) {')
      ..writeln(
        '    final itemsAsync = ref.watch(${pluralCamel}NotifierProvider);',
      )
      ..writeln('    return Scaffold(')
      ..writeln('      appBar: AppAppbar(')
      ..writeln("        title: '$pluralPascal',");

    if (blueprint.hasAdd) {
      b
        ..writeln('        actions: [')
        ..writeln('          IconButton(')
        ..writeln('            icon: const Icon(Icons.add),')
        ..writeln(
          '            onPressed: () => context.push(AppRoutes.${camel}Add),',
        )
        ..writeln('          ),')
        ..writeln('        ],');
    } else {
      b.writeln('        actions: const [],');
    }

    b
      ..writeln('      ),')
      ..writeln('      body: itemsAsync.when(')
      ..writeln(
        '        loading: () => const Center(child: CircularProgressIndicator()),',
      )
      ..writeln(
        '        error: (error, _) => Center(child: Text(error.toString())),',
      )
      ..writeln('        data: (items) => ListView.builder(')
      ..writeln('          padding: const EdgeInsets.all(8),')
      ..writeln('          itemCount: items.length,')
      ..writeln('          itemBuilder: (context, index) {')
      ..writeln('            final $camel = items[index];')
      ..writeln('            return Card(')
      ..writeln('              elevation: 2,')
      ..writeln(
        '              margin: const EdgeInsets.symmetric(vertical: 4),',
      )
      ..writeln('              child: ListTile(')
      ..writeln(
        "                title: Text('#\${$camel.${model.idFieldName}}'),",
      )
      ..writeln('                subtitle: Text($camel.toString()),')
      ..writeln('                trailing: Row(')
      ..writeln('                  mainAxisSize: MainAxisSize.min,')
      ..writeln('                  children: [');

    if (blueprint.hasGet) {
      b
        ..writeln('                    IconButton(')
        ..writeln(
          '                      icon: const Icon(Icons.visibility),',
        )
        ..writeln('                      onPressed: () => context.push(')
        ..writeln(
          "                        '\${AppRoutes.$camel}?id=\${$camel.${model.idFieldName}}',",
        )
        ..writeln('                        extra: $camel,')
        ..writeln('                      ),')
        ..writeln('                    ),');
    }
    if (blueprint.hasUpdate) {
      b
        ..writeln('                    IconButton(')
        ..writeln('                      icon: const Icon(Icons.edit),')
        ..writeln('                      onPressed: () => context.push(')
        ..writeln(
          "                        '\${AppRoutes.${camel}Edit}?id=\${$camel.${model.idFieldName}}',",
        )
        ..writeln('                        extra: $camel,')
        ..writeln('                      ),')
        ..writeln('                    ),');
    }
    if (blueprint.hasDelete) {
      b
        ..writeln('                    IconButton(')
        ..writeln(
          '                      icon: const Icon(Icons.delete, color: Colors.red),',
        )
        ..writeln(
            '                      onPressed: () => showDelete${pascal}Dialog(')
        ..writeln('                        context,')
        ..writeln('                        name: $camel.toString(),')
        ..writeln(
          '                        onConfirm: () => ref.read(${pluralCamel}NotifierProvider.notifier).delete$pascal($camel.${model.idFieldName}),',
        )
        ..writeln('                      ),')
        ..writeln('                    ),');
    }

    b
      ..writeln('                  ],')
      ..writeln('                ),')
      ..writeln('              ),')
      ..writeln('            );')
      ..writeln('          },')
      ..writeln('        ),')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln('}');
    return b.toString();
  }

  String _generateDetailScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final snakeFeature = blueprint.snakeFeature;

    final b = StringBuffer()
      ..writeln("import 'package:flutter/material.dart';")
      ..writeln("import 'package:flutter_riverpod/flutter_riverpod.dart';")
      ..writeln("import 'package:go_router/go_router.dart';");
    if (blueprint.hasUpdate) {
      b.writeln("import 'package:$projectName/core/routes/app_routes.dart';");
    }
    b
      ..writeln("import 'package:$projectName/core/widgets/appbar.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
      )
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/providers/${snakeFeature}_providers.dart';",
      )
      ..writeln()
      ..writeln('class ${pascal}Screen extends ConsumerWidget {')
      ..writeln('  const ${pascal}Screen({')
      ..writeln('    required this.id,')
      ..writeln('    this.initialItem,')
      ..writeln('    super.key,')
      ..writeln('  });')
      ..writeln()
      ..writeln('  final String id;')
      ..writeln('  final ${pascal}Entity? initialItem;')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context, WidgetRef ref) {')
      ..writeln('    final cached = initialItem;')
      ..writeln('    return Scaffold(')
      ..writeln('      appBar: AppAppbar(')
      ..writeln("        title: '$pascal Details',")
      ..writeln('        leading: IconButton(')
      ..writeln('          icon: const Icon(Icons.arrow_back),')
      ..writeln('          onPressed: () => context.pop(),')
      ..writeln('        ),');

    if (blueprint.hasUpdate) {
      b
        ..writeln('        actions: [')
        ..writeln('          IconButton(')
        ..writeln('            icon: const Icon(Icons.edit),')
        ..writeln('            onPressed: () => context.push(')
        ..writeln("              '\${AppRoutes.${camel}Edit}?id=\$id',")
        ..writeln('              extra: cached,')
        ..writeln('            ),')
        ..writeln('          ),')
        ..writeln('        ],');
    }

    b
      ..writeln('      ),')
      ..writeln('      body: cached != null')
      ..writeln('          ? _buildDetails(cached)')
      ..writeln('          : ref.watch(${camel}DetailProvider(id)).when(')
      ..writeln(
        '              loading: () => const Center(child: CircularProgressIndicator()),',
      )
      ..writeln(
        '              error: (error, _) => Center(child: Text(error.toString())),',
      )
      ..writeln('              data: _buildDetails,')
      ..writeln('            ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln()
      ..writeln('  Widget _buildDetails(${pascal}Entity item) {')
      ..writeln('    return SingleChildScrollView(')
      ..writeln('      padding: const EdgeInsets.all(16.0),')
      ..writeln('      child: Column(')
      ..writeln('        crossAxisAlignment: CrossAxisAlignment.start,')
      ..writeln('        children: [');

    for (final field in model.fields) {
      b.writeln(
        "          _buildDetailRow('${field.label}', item.${field.fieldName}?.toString() ?? 'N/A'),",
      );
    }

    b
      ..writeln('        ],')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln()
      ..writeln('  Widget _buildDetailRow(String label, String value) {')
      ..writeln('    return Padding(')
      ..writeln('      padding: const EdgeInsets.symmetric(vertical: 8.0),')
      ..writeln('      child: Row(')
      ..writeln('        crossAxisAlignment: CrossAxisAlignment.start,')
      ..writeln('        children: [')
      ..writeln(
        "          Text('\$label: ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),",
      )
      ..writeln(
        '          Expanded(child: Text(value, style: const TextStyle(fontSize: 16))),',
      )
      ..writeln('        ],')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln('}');
    return b.toString();
  }

  String _generateAddScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralCamel = model.pluralCamelName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final snakeFeature = blueprint.snakeFeature;

    return '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:$projectName/core/utils/utils.dart';
import 'package:$projectName/core/widgets/appbar.dart';
import 'package:$projectName/features/$feature/presentation/providers/${snakeFeature}_providers.dart';
import 'package:$projectName/features/$feature/presentation/widgets/${model.snakeName}_form.dart';

class Add${pascal}Screen extends ConsumerWidget {
  const Add${pascal}Screen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppAppbar(
        title: 'Add $pascal',
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ${pascal}Form(
          onSubmit: (item) async {
            final error = await ref
                .read(${pluralCamel}NotifierProvider.notifier)
                .add$pascal(item);
            if (!context.mounted) return;
            if (error != null) {
              Utils.showMessage(context, message: error, isError: true);
              return;
            }
            Utils.showMessage(context, message: '$pascal added successfully');
            context.pop();
          },
        ),
      ),
    );
  }
}
''';
  }

  String _generateEditScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final pluralCamel = model.pluralCamelName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final snakeFeature = blueprint.snakeFeature;

    final bodyExpr = blueprint.hasGet
        ? '''
      body: cached != null
          ? _buildForm(context, ref, cached)
          : (id == null || id!.isEmpty)
              ? _buildMissingDataFallback(context)
              : ref.watch(${camel}DetailProvider(id!)).when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => _buildMissingDataFallback(
                    context,
                    message: error.toString(),
                  ),
                  data: (item) => _buildForm(context, ref, item),
                ),'''
        : '''
      body: cached != null
          ? _buildForm(context, ref, cached)
          : _buildMissingDataFallback(context),''';

    return '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:$projectName/core/utils/utils.dart';
import 'package:$projectName/core/widgets/appbar.dart';
import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';
import 'package:$projectName/features/$feature/presentation/providers/${snakeFeature}_providers.dart';
import 'package:$projectName/features/$feature/presentation/widgets/${model.snakeName}_form.dart';

class Edit${pascal}Screen extends ConsumerWidget {
  const Edit${pascal}Screen({
    this.id,
    this.initialItem,
    super.key,
  });

  final String? id;
  final ${pascal}Entity? initialItem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cached = initialItem;
    return Scaffold(
      appBar: AppAppbar(
        title: 'Edit $pascal',
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
$bodyExpr
    );
  }

  Widget _buildMissingDataFallback(
    BuildContext context, {
    String? message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message ??
                  'Unable to load $pascal data. Please go back and try again.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.pop(),
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    WidgetRef ref,
    ${pascal}Entity data,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: ${pascal}Form(
        initialData: data,
        onSubmit: (updated) async {
          final error = await ref
              .read(${pluralCamel}NotifierProvider.notifier)
              .update$pascal(updated);
          if (!context.mounted) return;
          if (error != null) {
            Utils.showMessage(context, message: error, isError: true);
            return;
          }
          Utils.showMessage(context, message: '$pascal updated successfully');
          context.pop();
        },
      ),
    );
  }
}
''';
  }
}

/// Builds the initial `lib/core/providers/core_providers.dart` file.
String buildRiverpodCoreProviders() => '''
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/network/api_provider.dart';
import '../helpers/api_helper.dart';
import '../utils/repository_executor.dart';

final apiClientProvider = Provider<ApiProvider>((ref) {
  return ApiProvider();
});

final apiHelperProvider = Provider<ApiHelper>((ref) {
  return ApiHelper();
});

final repositoryExecutorProvider = Provider<RepositoryExecutor>((ref) {
  return RepositoryExecutor();
});
''';

class _RiverpodUseCaseSpec {
  final String className;
  final String providerName;
  final String fileName;

  const _RiverpodUseCaseSpec({
    required this.className,
    required this.providerName,
    required this.fileName,
  });
}
