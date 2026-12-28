import 'dart:developer';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/file_helpers.dart';
import '../helpers/naming_helpers.dart';

/// Whether debug logging is enabled for repository interface generation.
const bool kDebugMode = true;

/// Returns an empty abstract repository declaration for [feature].
String generateRepositoryShell(String projectName, String feature) {
  final pascalFeature = toPascal(feature);
  return '''
import 'package:dartz/dartz.dart';
import 'package:$projectName/core/exceptions/failure.dart';

abstract class ${pascalFeature}Repository {
}
''';
}

/// Builds the created or incrementally merged repository interface content
/// for [feature] without modifying the filesystem.
Future<String> buildRepositoryContent({
  required String projectName,
  required String feature,
  required String className,
  List<String> crudMethods = const ['get', 'list', 'add', 'update', 'delete'],
  String? workingDirectory,
}) async {
  final snakeFeature = toSnakeFromName(feature);
  final relPath = p.join(
    'lib',
    'features',
    feature,
    'domain',
    'repositories',
    '${snakeFeature}_repository.dart',
  );
  final repoPath =
      workingDirectory != null ? p.join(workingDirectory, relPath) : relPath;
  final file = File(repoPath);

  var src = file.existsSync()
      ? await file.readAsString()
      : generateRepositoryShell(projectName, feature);

  src = ensureImportOnce(src, "import 'package:dartz/dartz.dart';");
  src = ensureImportOnce(
    src,
    "import 'package:$projectName/core/exceptions/failure.dart';",
  );

  final entityImport =
      "import 'package:$projectName/features/$feature/domain/entities/${toSnakeFromName(className)}_entity.dart';";
  final needsEntityImport = crudMethods.any((m) => m.toLowerCase() != 'delete');
  if (needsEntityImport) {
    src = ensureImportOnce(src, entityImport);
  }

  final pascalClass = toPascal(className);
  final pluralPascal = pluralize(pascalClass);
  final pascalFeatureClass = toPascal(feature);

  for (final method in crudMethods) {
    String methodName;
    String returnType;
    switch (method.toLowerCase()) {
      case 'get':
        methodName = 'get$pascalClass';
        returnType = 'Future<Either<Failure, ${pascalClass}Entity>>';
        break;
      case 'list':
        methodName = 'get$pluralPascal';
        returnType = 'Future<Either<Failure, List<${pascalClass}Entity>>>';
        break;
      case 'add':
        methodName = 'add$pascalClass';
        returnType = 'Future<Either<Failure, ${pascalClass}Entity>>';
        break;
      case 'update':
        methodName = 'update$pascalClass';
        returnType = 'Future<Either<Failure, ${pascalClass}Entity>>';
        break;
      case 'delete':
        methodName = 'delete$pascalClass';
        returnType = 'Future<Either<Failure, Map<String, dynamic>>>';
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

    final methodSig = '''
  $returnType $methodName(Map<String, dynamic> data);
''';

    final classBlock = RegExp(
      'abstract\\s+class\\s+${RegExp.escape(pascalFeatureClass)}Repository\\s*\\{([\\s\\S]*?)\\}',
      multiLine: true,
    );
    final match = classBlock.firstMatch(src);
    if (match != null) {
      final insertPos = match.end - 1;
      src = src.substring(0, insertPos) + methodSig + src.substring(insertPos);
    } else {
      src = '${src.trimRight()}\n\n$methodSig';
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

/// Creates or incrementally updates the repository interface for [feature].
Future<void> upsertRepository({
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
    'domain',
    'repositories',
    '${snakeFeature}_repository.dart',
  );
  final repoPath =
      workingDirectory != null ? p.join(workingDirectory, relPath) : relPath;
  final content = await buildRepositoryContent(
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
