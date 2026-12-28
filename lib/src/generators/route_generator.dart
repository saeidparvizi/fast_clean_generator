import 'dart:io';

import '../helpers/naming_helpers.dart';

/// Generates or incrementally updates the feature routes file for [feature].
String generateFeatureRoutes({
  required String className,
  required String feature,
  required String projectName,
  required List<String> crudMethods,
  required String routesFilePath,
}) {
  final pascalModel = toPascal(className);
  final snakeModel = toSnakeFromName(className);
  final pascalFeature = toPascal(feature);
  final camelFeature = toCamel(feature);

  final existingContent = _readExistingRoutes(routesFilePath);

  if (existingContent.trim().isEmpty) {
    return _createNewRoutesFile(
      className,
      feature,
      camelFeature,
      projectName,
      crudMethods,
      pascalModel,
      snakeModel,
      pascalFeature,
    );
  }

  return _addOnlyNewImportsAndRoutes(
    existingContent,
    className,
    feature,
    projectName,
    crudMethods,
    pascalModel,
    snakeModel,
    pascalFeature,
  );
}

String _createNewRoutesFile(
  String className,
  String feature,
  String camelFeature,
  String projectName,
  List<String> crudMethods,
  String pascalModel,
  String snakeModel,
  String pascalFeature,
) {
  final buffer = StringBuffer();

  _writeBaseImports(buffer, projectName, feature);
  _writeCrudImports(
      buffer, projectName, feature, pascalModel, snakeModel, crudMethods);
  buffer.writeln("import 'package:get/get.dart';");
  buffer.writeln();

  buffer.writeln('List<GetPage> ${camelFeature}Routes = [');

  _writeNewRoutes(buffer, className, pascalFeature, crudMethods);

  buffer.writeln('];');

  return buffer.toString();
}

String _addOnlyNewImportsAndRoutes(
  String existingContent,
  String className,
  String feature,
  String projectName,
  List<String> crudMethods,
  String pascalModel,
  String snakeModel,
  String pascalFeature,
) {
  final lines = existingContent.split('\n');
  final resultLines = <String>[];

  final existingImports = <String>{};
  int lastImportIndex = -1;

  for (int i = 0; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    if (trimmed.startsWith('import ')) {
      existingImports.add(trimmed);
      lastImportIndex = i;
    }
    resultLines.add(lines[i]);
  }

  final newImports = _getNewImports(
    existingImports,
    projectName,
    feature,
    pascalModel,
    snakeModel,
    crudMethods,
  );

  if (newImports.isNotEmpty) {
    if (lastImportIndex >= 0) {
      for (final newImport in newImports) {
        resultLines.insert(lastImportIndex + 1, newImport);
        lastImportIndex++;
      }
    } else {
      resultLines.insertAll(0, newImports);
    }
  }

  final newRoutes = _getNewRoutes(
    existingContent,
    className,
    pascalFeature,
    crudMethods,
  );

  if (newRoutes.isNotEmpty) {
    for (int i = resultLines.length - 1; i >= 0; i--) {
      if (resultLines[i].trim() == '];') {
        for (final newRoute in newRoutes.reversed) {
          resultLines.insert(i, newRoute);
        }
        break;
      }
    }
  }

  return resultLines.join('\n');
}

void _writeBaseImports(
  StringBuffer buffer,
  String projectName,
  String feature,
) {
  final snakeFeature = toSnakeFromName(feature);
  buffer.writeln("import 'package:$projectName/core/routes/app_pages.dart';");
  buffer.writeln(
    "import 'package:$projectName/features/$feature/presentation/bindings/${snakeFeature}_binding.dart';",
  );
}

void _writeCrudImports(
  StringBuffer buffer,
  String projectName,
  String feature,
  String pascalModel,
  String snakeModel,
  List<String> crudMethods,
) {
  final pluralSnake = toSnakeFromName(pluralize(pascalModel));

  if (crudMethods.contains('list')) {
    buffer.writeln(
      "import 'package:$projectName/features/$feature/presentation/pages/${pluralSnake}_screen.dart';",
    );
  }

  if (crudMethods.contains('get')) {
    buffer.writeln(
      "import 'package:$projectName/features/$feature/presentation/pages/${snakeModel}_screen.dart';",
    );
  }

  if (crudMethods.contains('add')) {
    buffer.writeln(
      "import 'package:$projectName/features/$feature/presentation/pages/add_${snakeModel}_screen.dart';",
    );
  }

  if (crudMethods.contains('update')) {
    buffer.writeln(
      "import 'package:$projectName/features/$feature/presentation/pages/edit_${snakeModel}_screen.dart';",
    );
  }
}

List<String> _getNewImports(
  Set<String> existingImports,
  String projectName,
  String feature,
  String pascalModel,
  String snakeModel,
  List<String> crudMethods,
) {
  final newImports = <String>[];
  final pluralSnake = toSnakeFromName(pluralize(pascalModel));

  final importsToCheck = [
    if (crudMethods.contains('list'))
      "import 'package:$projectName/features/$feature/presentation/pages/${pluralSnake}_screen.dart';",
    if (crudMethods.contains('get'))
      "import 'package:$projectName/features/$feature/presentation/pages/${snakeModel}_screen.dart';",
    if (crudMethods.contains('add'))
      "import 'package:$projectName/features/$feature/presentation/pages/add_${snakeModel}_screen.dart';",
    if (crudMethods.contains('update'))
      "import 'package:$projectName/features/$feature/presentation/pages/edit_${snakeModel}_screen.dart';",
  ];

  for (final imp in importsToCheck) {
    final fileName = imp.split('/').last;
    // Match exact segment ending so `task_screen.dart` never collides with
    // `add_task_screen.dart` or `edit_task_screen.dart`.
    final alreadyImported = existingImports.any(
      (existing) => existing == imp || existing.endsWith('/$fileName'),
    );
    if (!alreadyImported) {
      newImports.add(imp);
    }
  }

  return newImports;
}

List<String> _getNewRoutes(
  String existingContent,
  String className,
  String pascalFeature,
  List<String> crudMethods,
) {
  final newRoutes = <String>[];
  final pascalModel = toPascal(className);
  final pluralPascal = pluralize(pascalModel);
  final pluralCamel = toCamel(pluralPascal);
  final camelModel = toCamel(className);
  final snakeModel = toSnakeFromName(className);

  final potentialRoutes = <String, String>{
    if (crudMethods.contains('list'))
      pluralCamel: '''
  GetPage(
    name: AppRoutes.$pluralCamel,
    page: () => const ${pluralPascal}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''',
    if (crudMethods.contains('get'))
      camelModel: '''
  GetPage(
    name: AppRoutes.$camelModel,
    page: () => const ${pascalModel}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''',
    if (crudMethods.contains('add'))
      '${snakeModel}Add': '''
  GetPage(
    name: AppRoutes.${camelModel}Add,
    page: () => const Add${pascalModel}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''',
    if (crudMethods.contains('update'))
      '${snakeModel}Edit': '''
  GetPage(
    name: AppRoutes.${camelModel}Edit,
    page: () => const Edit${pascalModel}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''',
  };

  for (final routeName in potentialRoutes.keys) {
    final routeContent = potentialRoutes[routeName]!;
    final nameMatch = RegExp(
      r'name:\s*(AppRoutes\.\w+)',
    ).firstMatch(routeContent);
    if (nameMatch != null) {
      final routeNamePattern = nameMatch.group(1)!;
      // Use word boundary so `AppRoutes.taskAdd` does not suppress `AppRoutes.task`.
      final exists = RegExp(
        '${RegExp.escape(routeNamePattern)}\\b',
      ).hasMatch(existingContent);
      if (!exists) {
        newRoutes.add(routeContent);
      }
    }
  }

  return newRoutes;
}

void _writeNewRoutes(
  StringBuffer buffer,
  String className,
  String pascalFeature,
  List<String> crudMethods,
) {
  final pascalModel = toPascal(className);
  final pluralPascal = pluralize(pascalModel);
  final pluralCamel = toCamel(pluralPascal);
  final camelModel = toCamel(className);

  if (crudMethods.contains('list')) {
    buffer.writeln('''
  GetPage(
    name: AppRoutes.$pluralCamel,
    page: () => const ${pluralPascal}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''');
  }

  if (crudMethods.contains('get')) {
    buffer.writeln('''
  GetPage(
    name: AppRoutes.$camelModel,
    page: () => const ${pascalModel}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''');
  }

  if (crudMethods.contains('add')) {
    buffer.writeln('''
  GetPage(
    name: AppRoutes.${camelModel}Add,
    page: () => const Add${pascalModel}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''');
  }

  if (crudMethods.contains('update')) {
    buffer.writeln('''
  GetPage(
    name: AppRoutes.${camelModel}Edit,
    page: () => const Edit${pascalModel}Screen(),
    binding: ${pascalFeature}Binding(),
  ),''');
  }
}

String _readExistingRoutes(String filePath) {
  final file = File(filePath);
  if (file.existsSync()) {
    return file.readAsStringSync();
  }
  return '';
}
