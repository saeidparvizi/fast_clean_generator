import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/naming_helpers.dart';

/// Generates or incrementally updates the `app_routes.dart` file.
String generateAppRoutes({
  required String className,
  required String feature,
  required String projectName,
  required List<String> crudMethods,
  String? workingDirectory,
}) {
  final pascalModel = toPascal(className);
  final camelModel = toCamel(className);
  final pluralCamel = toCamel(pluralize(pascalModel));
  final snakeModel = toSnakeFromName(className);

  final pluralSnake = toSnakeFromName(pluralize(pascalModel));

  final relAppRoutesPath = p.join('lib', 'core', 'routes', 'app_routes.dart');
  final appRoutesPath = workingDirectory != null
      ? p.join(workingDirectory, relAppRoutesPath)
      : relAppRoutesPath;

  final file = File(appRoutesPath);
  String existingContent = '';
  if (file.existsSync()) {
    existingContent = file.readAsStringSync();
  }

  if (existingContent.trim().isEmpty) {
    return _createNewAppRoutesFile(
      pascalModel,
      camelModel,
      pluralCamel,
      pluralSnake,
      snakeModel,
      crudMethods,
    );
  }

  return _updateExistingAppRoutesFile(
    existingContent,
    pascalModel,
    camelModel,
    pluralCamel,
    pluralSnake,
    snakeModel,
    crudMethods,
  );
}

String _createNewAppRoutesFile(
  String pascalModel,
  String camelModel,
  String pluralCamel,
  String pluralSnake,
  String snakeModel,
  List<String> crudMethods,
) {
  final buffer = StringBuffer();

  buffer.writeln("part of 'app_pages.dart';");
  buffer.writeln();
  buffer.writeln('abstract class AppRoutes {');
  buffer.writeln("  static const unknown = '/unknown';");
  buffer.writeln();

  _writeRouteConstants(
    buffer,
    pascalModel,
    camelModel,
    pluralCamel,
    pluralSnake,
    snakeModel,
    crudMethods,
  );

  buffer.writeln('}');

  return buffer.toString();
}

String _updateExistingAppRoutesFile(
  String existingContent,
  String pascalModel,
  String camelModel,
  String pluralCamel,
  String pluralSnake,
  String snakeModel,
  List<String> crudMethods,
) {
  final lines = existingContent.split('\n');
  final resultLines = <String>[];

  int classEndIndex = -1;

  for (int i = lines.length - 1; i >= 0; i--) {
    if (lines[i].trim() == '}' && !lines[i].contains('//')) {
      classEndIndex = i;
      break;
    }
  }

  if (classEndIndex == -1) {
    return existingContent;
  }

  for (int i = 0; i < classEndIndex; i++) {
    resultLines.add(lines[i]);
  }

  final newConstants = _getNewRouteConstants(
    existingContent,
    camelModel,
    pluralCamel,
    pluralSnake,
    snakeModel,
    crudMethods,
  );

  if (newConstants.isNotEmpty) {
    if (resultLines.isNotEmpty && resultLines.last.trim().isNotEmpty) {
      resultLines.add('');
    }
    resultLines.add('  //// $pascalModel');
    resultLines.addAll(newConstants);
  }

  resultLines.add(lines[classEndIndex]);

  return resultLines.join('\n');
}

List<String> _getNewRouteConstants(
  String existingContent,
  String camelModel,
  String pluralCamel,
  String pluralSnake,
  String snakeModel,
  List<String> crudMethods,
) {
  final newConstants = <String>[];

  bool hasConst(String name) => RegExp(
        'static\\s+const\\s+${RegExp.escape(name)}\\s*=',
      ).hasMatch(existingContent);

  // 1. List Route (e.g., categories -> /categories)
  if (!hasConst(pluralCamel)) {
    newConstants.add("  static const $pluralCamel = '/$pluralSnake';");
  }

  // 2. Get Route (e.g., productItem -> /product_item)
  if (!hasConst(camelModel)) {
    newConstants.add("  static const $camelModel = '/$snakeModel';");
  }

  // 3. Add Route
  if (crudMethods.contains('add') && !hasConst('${camelModel}Add')) {
    newConstants.add("  static const ${camelModel}Add = '/$snakeModel/add';");
  }

  // 4. Edit Route
  if (crudMethods.contains('update') && !hasConst('${camelModel}Edit')) {
    newConstants.add("  static const ${camelModel}Edit = '/$snakeModel/edit';");
  }

  return newConstants;
}

void _writeRouteConstants(
  StringBuffer buffer,
  String pascalModel,
  String camelModel,
  String pluralCamel,
  String pluralSnake,
  String snakeModel,
  List<String> crudMethods,
) {
  buffer.writeln('  //// $pascalModel');
  buffer.writeln("  static const $pluralCamel = '/$pluralSnake';");
  buffer.writeln("  static const $camelModel = '/$snakeModel';");

  if (crudMethods.contains('add')) {
    buffer.writeln("  static const ${camelModel}Add = '/$snakeModel/add';");
  }

  if (crudMethods.contains('update')) {
    buffer.writeln("  static const ${camelModel}Edit = '/$snakeModel/edit';");
  }
}
