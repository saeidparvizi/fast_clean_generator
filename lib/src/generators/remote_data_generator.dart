import 'dart:developer';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/file_helpers.dart';
import '../helpers/naming_helpers.dart';

/// Whether debug logging is enabled for remote data source generation.
const bool kDebugMode = true;

/// Creates or incrementally updates the remote data source for [feature].
Future<void> generateRemoteData({
  required String projectName,
  required String feature,
  required String className,
  List<String> crudMethods = const ['get', 'list', 'add', 'update', 'delete'],
}) async {
  final pascalClass = toPascal(className);
  final pluralPascal = pluralize(pascalClass);
  final pascalFeature = toPascal(feature);
  final snakeFeature = toSnakeFromName(feature);
  final snakeClass = toSnakeFromName(className);

  final dataSourcePath = p.join(
    'lib',
    'features',
    feature,
    'data',
    'data_sources',
    '${snakeFeature}_remote_data.dart',
  );
  final modelImport =
      "import 'package:$projectName/features/$feature/data/models/${snakeClass}_model.dart';";
  final needsModelImport = crudMethods.any((m) => m.toLowerCase() != 'delete');

  final abstractClass = '''
import 'package:get/get.dart';
import 'package:$projectName/core/data/network/api_provider.dart';
import 'package:$projectName/core/helpers/api_helper.dart';

abstract class ${pascalFeature}RemoteData {
''';

  final implClassHeader = '''
class ${pascalFeature}RemoteDataImp implements ${pascalFeature}RemoteData {
  ${pascalFeature}RemoteDataImp();

  final ApiProvider apiProvider = Get.find<ApiProvider>();
  final ApiHelper apiHelper = Get.find<ApiHelper>();
''';

  final file = File(dataSourcePath);
  if (!file.existsSync()) {
    await file.create(recursive: true);
    await file.writeAsString('$abstractClass}\n\n$implClassHeader}\n');
    if (kDebugMode) {
      log('RemoteData created: $dataSourcePath');
    }
  }

  var src = await file.readAsString();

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

  await file.writeAsString(src);
}
