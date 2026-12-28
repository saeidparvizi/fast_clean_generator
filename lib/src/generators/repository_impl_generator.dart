import 'dart:developer';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/file_helpers.dart';
import '../helpers/naming_helpers.dart';

/// Whether debug logging is enabled for repository implementation generation.
const bool kDebugMode = true;

/// Builds the created or incrementally merged repository implementation content
/// for [feature] without modifying the filesystem.
Future<String> buildRepositoryImplContent({
  required String projectName,
  required String feature,
  required String className,
  List<String> crudMethods = const ['get', 'list', 'add', 'update', 'delete'],
  String? workingDirectory,
}) async {
  final pascalFeature = toPascal(feature);
  final pascalClass = toPascal(className);
  final pluralPascal = pluralize(pascalClass);
  final snakeFeature = toSnakeFromName(feature);
  final snakeClass = toSnakeFromName(className);

  final relPath = p.join(
    'lib',
    'features',
    feature,
    'data',
    'repositories',
    '${snakeFeature}_repository_impl.dart',
  );
  final repoPath =
      workingDirectory != null ? p.join(workingDirectory, relPath) : relPath;
  final entityImport =
      "import 'package:$projectName/features/$feature/domain/entities/${snakeClass}_entity.dart';";
  final repoInterfaceImport =
      "import 'package:$projectName/features/$feature/domain/repositories/${snakeFeature}_repository.dart';";
  final dataSourceImport =
      "import 'package:$projectName/features/$feature/data/data_sources/${snakeFeature}_remote_data.dart';";
  final needsEntityImport = crudMethods.any((m) => m.toLowerCase() != 'delete');

  final classHeader = '''
import 'package:dartz/dartz.dart';
import 'package:$projectName/core/exceptions/failure.dart';
import 'package:$projectName/core/utils/repository_executor.dart';
$dataSourceImport
$repoInterfaceImport

class ${pascalFeature}RepositoryImpl implements ${pascalFeature}Repository {
  ${pascalFeature}RepositoryImpl({
    required this.remoteData,
    required RepositoryExecutor executor,
  }) : _executor = executor;

  final ${pascalFeature}RemoteData remoteData;
  final RepositoryExecutor _executor;
''';

  final file = File(repoPath);
  var src = file.existsSync() ? await file.readAsString() : '$classHeader\n}\n';

  if (needsEntityImport) {
    src = ensureImportOnce(src, entityImport);
  }
  src = ensureImportOnce(src, repoInterfaceImport);
  src = ensureImportOnce(src, dataSourceImport);

  for (final method in crudMethods) {
    String methodName;
    String returnType;
    String body;

    switch (method.toLowerCase()) {
      case 'get':
        methodName = 'get$pascalClass';
        returnType = 'Future<Either<Failure, ${pascalClass}Entity>>';
        body =
            '    return _executor.execute(() => remoteData.get$pascalClass(params));';
        break;

      case 'list':
        methodName = 'get$pluralPascal';
        returnType = 'Future<Either<Failure, List<${pascalClass}Entity>>>';
        body =
            '    return _executor.execute(() => remoteData.get$pluralPascal(params));';
        break;

      case 'add':
        methodName = 'add$pascalClass';
        returnType = 'Future<Either<Failure, ${pascalClass}Entity>>';
        body =
            '    return _executor.execute(() => remoteData.add$pascalClass(params));';
        break;

      case 'update':
        methodName = 'update$pascalClass';
        returnType = 'Future<Either<Failure, ${pascalClass}Entity>>';
        body =
            '    return _executor.execute(() => remoteData.update$pascalClass(params));';
        break;

      case 'delete':
        methodName = 'delete$pascalClass';
        returnType = 'Future<Either<Failure, Map<String, dynamic>>>';
        body =
            '    return _executor.execute(() => remoteData.delete$pascalClass(params));';
        break;

      default:
        continue;
    }

    final methodExists =
        RegExp('\\b${RegExp.escape(methodName)}\\s*\\(').hasMatch(src);
    if (methodExists) {
      if (kDebugMode) {
        log('Method $methodName already exists');
      }
      continue;
    }

    final methodSignature = '''
  @override
  $returnType $methodName(Map<String, dynamic> params) async {
$body
  }
''';

    final classEnd = src.lastIndexOf('}');
    if (classEnd != -1) {
      src = '${src.substring(0, classEnd)}\n$methodSignature}\n';
    } else {
      src = '${src.trimRight()}\n\n$methodSignature';
      if (kDebugMode) {
        log('Repository class not found; method appended at EOF');
      }
    }
    if (kDebugMode) {
      log('Method $methodName appended to $repoPath');
    }
  }

  return src;
}

/// Creates or incrementally updates the repository implementation for [feature].
Future<void> generateRepositoryImpl({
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
    'repositories',
    '${snakeFeature}_repository_impl.dart',
  );
  final repoPath =
      workingDirectory != null ? p.join(workingDirectory, relPath) : relPath;
  final content = await buildRepositoryImplContent(
    projectName: projectName,
    feature: feature,
    className: className,
    crudMethods: crudMethods,
    workingDirectory: workingDirectory,
  );
  if (dryRun) {
    return;
  }
  final file = File(repoPath);
  await file.create(recursive: true);
  await file.writeAsString(content);
}
