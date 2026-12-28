import 'dart:developer';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/file_helpers.dart';
import '../helpers/naming_helpers.dart';

/// Whether debug logging is enabled for remote data source generation.
const bool kDebugMode = true;

/// Builds the created or incrementally merged remote data source content
/// for [feature] without modifying the filesystem.
Future<String> buildRemoteDataContent({
  required String projectName,
  required String feature,
  required String className,
  List<String> crudMethods = const ['get', 'list', 'add', 'update', 'delete'],
  String? workingDirectory,
  bool useGetFind = true,
}) async {
  final pascalClass = toPascal(className);
  final pluralPascal = pluralize(pascalClass);
  final pascalFeature = toPascal(feature);
  final snakeFeature = toSnakeFromName(feature);
  final snakeClass = toSnakeFromName(className);

  final relPath = p.join(
    'lib',
    'features',
    feature,
    'data',
    'data_sources',
    '${snakeFeature}_remote_data.dart',
  );
  final dataSourcePath =
      workingDirectory != null ? p.join(workingDirectory, relPath) : relPath;
  final modelImport =
      "import 'package:$projectName/features/$feature/data/models/${snakeClass}_model.dart';";
  final needsModelImport = crudMethods.any((m) => m.toLowerCase() != 'delete');

  final getImport = useGetFind ? "import 'package:get/get.dart';\n" : '';
  final abstractClass = '''
${getImport}import 'package:$projectName/core/data/network/api_provider.dart';
import 'package:$projectName/core/helpers/api_helper.dart';

abstract class ${pascalFeature}RemoteData {
''';

  final implClassHeader = useGetFind
      ? '''
class ${pascalFeature}RemoteDataImp implements ${pascalFeature}RemoteData {
  ${pascalFeature}RemoteDataImp();

  final ApiProvider apiProvider = Get.find<ApiProvider>();
  final ApiHelper apiHelper = Get.find<ApiHelper>();
'''
      : '''
class ${pascalFeature}RemoteDataImp implements ${pascalFeature}RemoteData {
  ${pascalFeature}RemoteDataImp({
    required this.apiProvider,
    required this.apiHelper,
  });

  final ApiProvider apiProvider;
  final ApiHelper apiHelper;
''';

  final file = File(dataSourcePath);
  var src = file.existsSync()
      ? await file.readAsString()
      : '$abstractClass}\n\n$implClassHeader}\n';

  if (needsModelImport) {
    src = ensureImportOnce(src, modelImport);
  }

  for (final method in crudMethods) {
    String methodName;
    String returnType;
    String body;

    switch (method.toLowerCase()) {
      case 'get':
        methodName = 'get$pascalClass';
        returnType = 'Future<${pascalClass}Model>';
        body = '''
    return apiHelper.handleRequest<${pascalClass}Model>(
      request: () => apiProvider.get('/$snakeFeature/$snakeClass/', data: params),
      onSuccess: (json) => ${pascalClass}Model.fromJson(json),
      debugLabel: '$methodName',
    );
''';
        break;

      case 'list':
        methodName = 'get$pluralPascal';
        returnType = 'Future<List<${pascalClass}Model>>';
        body = '''
    return apiHelper.handleRequest<List<${pascalClass}Model>>(
      request: () => apiProvider.get('/$snakeFeature/$snakeClass/', data: params),
      onSuccess: (json) => ${pascalClass}Model.fromJsonList(json as List),
      debugLabel: '$methodName',
    );
''';
        break;

      case 'add':
        methodName = 'add$pascalClass';
        returnType = 'Future<${pascalClass}Model>';
        body = '''
    return apiHelper.handleRequest<${pascalClass}Model>(
      request: () => apiProvider.post('/$snakeFeature/$snakeClass/', data: params),
      onSuccess: (json) => ${pascalClass}Model.fromJson(json),
      debugLabel: '$methodName',
    );
''';
        break;

      case 'update':
        methodName = 'update$pascalClass';
        returnType = 'Future<${pascalClass}Model>';
        body = '''
    return apiHelper.handleRequest<${pascalClass}Model>(
      request: () => apiProvider.put('/$snakeFeature/$snakeClass/', data: params),
      onSuccess: (json) => ${pascalClass}Model.fromJson(json),
      debugLabel: '$methodName',
    );
''';
        break;

      case 'delete':
        methodName = 'delete$pascalClass';
        returnType = 'Future<Map<String, dynamic>>';
        body = '''
    return apiHelper.handleRequest<Map<String, dynamic>>(
      request: () => apiProvider.delete('/$snakeFeature/$snakeClass/', data: params),
      onSuccess: (json) => json as Map<String, dynamic>,
      debugLabel: '$methodName',
    );
''';
        break;

      default:
        continue;
    }

    final methodExists =
        RegExp('\\b${RegExp.escape(methodName)}\\s*\\(').hasMatch(src);
    if (methodExists) {
      if (kDebugMode) {
        log('Method $methodName already exists in $dataSourcePath');
      }
      continue;
    }

    // Add method signature to abstract class
    final abstractMatch = RegExp(
      'abstract\\s+class\\s+${RegExp.escape(pascalFeature)}RemoteData\\s*\\{([\\s\\S]*?)\\}',
      multiLine: true,
    ).firstMatch(src);
    if (abstractMatch != null) {
      final insertPos = abstractMatch.end - 1;
      src =
          '${src.substring(0, insertPos)}  $returnType $methodName(Map<String, dynamic> params);\n${src.substring(insertPos)}';
    }

    // Add implementation method to impl class
    final implMatch = RegExp(
      'class\\s+${RegExp.escape(pascalFeature)}RemoteDataImp\\s+implements\\s+${RegExp.escape(pascalFeature)}RemoteData\\s*\\{([\\s\\S]*?)\\}',
      multiLine: true,
    ).firstMatch(src);
    if (implMatch != null) {
      final classEnd = src.lastIndexOf('}');
      final methodCode = '''
  @override
  $returnType $methodName(Map<String, dynamic> params) {
$body  }
''';
      src = '${src.substring(0, classEnd)}\n$methodCode}\n';
    }

    if (kDebugMode) {
      log('Method $methodName appended to $dataSourcePath');
    }
  }

  return src;
}

/// Creates or incrementally updates the remote data source for [feature].
Future<void> generateRemoteData({
  required String projectName,
  required String feature,
  required String className,
  List<String> crudMethods = const ['get', 'list', 'add', 'update', 'delete'],
  String? workingDirectory,
  bool dryRun = false,
}) async {
  final snakeFeature = toSnakeFromName(feature);
  final relPath = p.join(
    'lib',
    'features',
    feature,
    'data',
    'data_sources',
    '${snakeFeature}_remote_data.dart',
  );
  final dataSourcePath =
      workingDirectory != null ? p.join(workingDirectory, relPath) : relPath;
  final content = await buildRemoteDataContent(
    projectName: projectName,
    feature: feature,
    className: className,
    crudMethods: crudMethods,
    workingDirectory: workingDirectory,
  );
  if (dryRun) {
    return;
  }
  final file = File(dataSourcePath);
  await file.create(recursive: true);
  await file.writeAsString(content);
}
