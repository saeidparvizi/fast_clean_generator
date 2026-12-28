import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../helpers/file_helpers.dart';
import '../generated_file_plan.dart';

/// Builds the initial `lib/core/di/injection_container.dart` using `get_it`.
String buildCoreInjectionContainer() => '''
import 'package:get_it/get_it.dart';
import '../data/network/api_provider.dart';
import '../helpers/api_helper.dart';
import '../utils/repository_executor.dart';

final GetIt sl = GetIt.instance;

Future<void> initDependencies() async {
  // Core
  if (!sl.isRegistered<ApiProvider>()) {
    sl.registerLazySingleton<ApiProvider>(() => ApiProvider());
  }
  if (!sl.isRegistered<ApiHelper>()) {
    sl.registerLazySingleton<ApiHelper>(() => ApiHelper());
  }
  if (!sl.isRegistered<RepositoryExecutor>()) {
    sl.registerLazySingleton<RepositoryExecutor>(() => RepositoryExecutor());
  }

  // Features
}
''';

/// Plans the feature `*_injection.dart` file and idempotent registration inside
/// `lib/core/di/injection_container.dart`.
List<GeneratedFilePlan> planGetItDiFiles(FeatureBlueprint blueprint) {
  final featureDiPath = p.join(
    blueprint.presentationDir,
    'di',
    '${blueprint.snakeFeature}_injection.dart',
  );
  final containerPath = p.join('lib', 'core', 'di', 'injection_container.dart');

  return <GeneratedFilePlan>[
    GeneratedFilePlan.merge(
      relativePath: featureDiPath,
      builder: (existing) => mergeFeatureGetItInjection(
        existingContent: existing ?? '',
        blueprint: blueprint,
      ),
      policy: FileOverwritePolicy.mergeable,
      createdLabel: 'Generated',
      updatedLabel: 'Updated',
    ),
    GeneratedFilePlan.merge(
      relativePath: containerPath,
      builder: (existing) => mergeCoreInjectionContainer(
        existingContent: existing ?? '',
        blueprint: blueprint,
      ),
      policy: FileOverwritePolicy.mergeable,
      createdLabel: 'Created',
      updatedLabel: 'Updated',
    ),
  ];
}

/// Creates or incrementally merges a feature `init<Feature>Dependencies()`
/// file registering DataSources, Repositories, UseCases, and Bloc/Cubit
/// factories in `get_it`.
String mergeFeatureGetItInjection({
  required String existingContent,
  required FeatureBlueprint blueprint,
}) {
  final projectName = blueprint.projectName;
  final feature = blueprint.featureName;
  final pascalFeature = blueprint.pascalFeature;
  final snakeFeature = blueprint.snakeFeature;
  final model = blueprint.rootModel;
  final pascalModel = model.pascalName;
  final pluralPascal = model.pluralPascalName;
  final pluralCamel = model.pluralCamelName;
  final isCubit = blueprint.stack.effectiveBlocStyle == BlocStyle.cubit;
  final holderSuffix = isCubit ? 'Cubit' : 'Bloc';
  final holderDir = isCubit ? 'cubit' : 'bloc';
  final holderClass = '$pascalModel$holderSuffix';
  final holderFile = '${model.snakeName}_${isCubit ? 'cubit' : 'bloc'}.dart';

  var src = existingContent.trim().isEmpty
      ? '''
import 'package:$projectName/core/data/network/api_provider.dart';
import 'package:$projectName/core/di/injection_container.dart';
import 'package:$projectName/core/helpers/api_helper.dart';
import 'package:$projectName/core/utils/repository_executor.dart';
import 'package:$projectName/features/$feature/data/data_sources/${snakeFeature}_remote_data.dart';
import 'package:$projectName/features/$feature/data/repositories/${snakeFeature}_repository_impl.dart';
import 'package:$projectName/features/$feature/domain/repositories/${snakeFeature}_repository.dart';

void init${pascalFeature}Dependencies() {
  // Data Sources
  if (!sl.isRegistered<${pascalFeature}RemoteData>()) {
    sl.registerLazySingleton<${pascalFeature}RemoteData>(
      () => ${pascalFeature}RemoteDataImp(
        apiProvider: sl<ApiProvider>(),
        apiHelper: sl<ApiHelper>(),
      ),
    );
  }

  // Repositories
  if (!sl.isRegistered<${pascalFeature}Repository>()) {
    sl.registerLazySingleton<${pascalFeature}Repository>(
      () => ${pascalFeature}RepositoryImpl(
        remoteData: sl<${pascalFeature}RemoteData>(),
        executor: sl<RepositoryExecutor>(),
      ),
    );
  }

  // Use Cases
  // Presentation
}
'''
      : existingContent;

  final useCaseEntries =
      <({String crud, String className, String fileName, String paramName})>[
    if (blueprint.hasList)
      (
        crud: 'list',
        className: '${pluralPascal}UseCase',
        fileName: '${model.pluralSnakeName}_usecase.dart',
        paramName: '${pluralCamel}UseCase',
      ),
    if (blueprint.hasGet)
      (
        crud: 'get',
        className: 'Get${pascalModel}UseCase',
        fileName: 'get_${model.snakeName}_usecase.dart',
        paramName: 'get${pascalModel}UseCase',
      ),
    if (blueprint.hasAdd)
      (
        crud: 'add',
        className: 'Add${pascalModel}UseCase',
        fileName: 'add_${model.snakeName}_usecase.dart',
        paramName: 'add${pascalModel}UseCase',
      ),
    if (blueprint.hasUpdate)
      (
        crud: 'update',
        className: 'Update${pascalModel}UseCase',
        fileName: 'update_${model.snakeName}_usecase.dart',
        paramName: 'update${pascalModel}UseCase',
      ),
    if (blueprint.hasDelete)
      (
        crud: 'delete',
        className: 'Delete${pascalModel}UseCase',
        fileName: 'delete_${model.snakeName}_usecase.dart',
        paramName: 'delete${pascalModel}UseCase',
      ),
  ];

  // Ensure imports
  for (final uc in useCaseEntries) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/domain/usecases/${uc.fileName}';",
    );
  }
  src = ensureImportOnce(
    src,
    "import 'package:$projectName/features/$feature/presentation/$holderDir/$holderFile';",
  );

  // Register Use Cases
  for (final uc in useCaseEntries) {
    if (!RegExp('isRegistered<${RegExp.escape(uc.className)}>\\s*\\(')
        .hasMatch(src)) {
      final block = '''
  if (!sl.isRegistered<${uc.className}>()) {
    sl.registerLazySingleton<${uc.className}>(
      () => ${uc.className}(repository: sl<${pascalFeature}Repository>()),
    );
  }''';
      src = _insertIntoSection(src, block, '// Use Cases');
    }
  }

  // Register or update Bloc/Cubit factory
  if (!RegExp('isRegistered<${RegExp.escape(holderClass)}>\\s*\\(')
      .hasMatch(src)) {
    final params = useCaseEntries
        .map((uc) => '        ${uc.paramName}: sl<${uc.className}>(),')
        .join('\n');
    final body = params.isEmpty
        ? '      () => $holderClass(),'
        : '      () => $holderClass(\n$params\n      ),';
    final block = '''
  if (!sl.isRegistered<$holderClass>()) {
    sl.registerFactory<$holderClass>(
$body
    );
  }''';
    src = _insertIntoSection(src, block, '// Presentation');
  } else {
    for (final uc in useCaseEntries) {
      final pattern = RegExp(
        '(registerFactory<${RegExp.escape(holderClass)}>\\s*\\([\\s\\S]*?${RegExp.escape(holderClass)}\\s*\\([\\s\\S]*?)(\\s*\\)\\s*,?\\s*\\)\\s*;)',
      );
      src = src.replaceFirstMapped(pattern, (m) {
        final head = m.group(1)!;
        final tail = m.group(2)!;
        if (RegExp('\\b${RegExp.escape(uc.paramName)}\\s*:').hasMatch(head)) {
          return m.group(0)!;
        }
        return '$head\n        ${uc.paramName}: sl<${uc.className}>(),$tail';
      });
    }
  }

  return src;
}

/// Idempotently imports and invokes `init<Feature>Dependencies()` inside
/// `lib/core/di/injection_container.dart`.
String mergeCoreInjectionContainer({
  required String existingContent,
  required FeatureBlueprint blueprint,
}) {
  var src = existingContent.trim().isEmpty
      ? buildCoreInjectionContainer()
      : existingContent;

  final featureImport =
      "import 'package:${blueprint.projectName}/features/${blueprint.featureName}/presentation/di/${blueprint.snakeFeature}_injection.dart';";
  src = ensureImportOnce(src, featureImport);

  final callName = 'init${blueprint.pascalFeature}Dependencies';
  if (RegExp('\\b${RegExp.escape(callName)}\\s*\\(').hasMatch(src)) {
    return src;
  }

  final fnEnd = src.lastIndexOf('}');
  if (fnEnd == -1) {
    return src;
  }
  return '${src.substring(0, fnEnd)}  $callName();\n}\n';
}

String _insertIntoSection(String src, String block, String sectionMarker) {
  if (src.contains(sectionMarker)) {
    return src.replaceFirst(sectionMarker, '$sectionMarker\n$block');
  }
  final lastBrace = src.lastIndexOf('}');
  if (lastBrace == -1) {
    return '$src\n$block\n';
  }
  return '${src.substring(0, lastBrace)}\n$block\n}\n';
}
