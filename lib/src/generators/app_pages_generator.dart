import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/naming_helpers.dart';

/// Generates the updated content for the `app_pages.dart` file.
String generateFeatureAppPages({
  required String feature,
  required String projectName,
  required String routesFilePath,
  String? workingDirectory,
}) {
  final snakeFeature = toSnakeFromName(feature);
  final routesVariableName =
      _detectRoutesVariableName(routesFilePath) ?? '${toCamel(feature)}Routes';

  final relAppPagesPath = p.join('lib', 'core', 'routes', 'app_pages.dart');
  final appPagesPath = workingDirectory != null
      ? p.join(workingDirectory, relAppPagesPath)
      : relAppPagesPath;

  final file = File(appPagesPath);
  String existingContent = '';
  if (file.existsSync()) {
    existingContent = file.readAsStringSync();
  }

  if (existingContent.trim().isEmpty) {
    return _createNewAppPagesFile(
      projectName,
      feature,
      snakeFeature,
      routesVariableName,
    );
  }

  return _updateExistingAppPagesFile(
    existingContent,
    projectName,
    feature,
    snakeFeature,
    routesVariableName,
  );
}

String? _detectRoutesVariableName(String routesFilePath) {
  final file = File(routesFilePath);
  if (!file.existsSync()) {
    return null;
  }
  final content = file.readAsStringSync();
  final match = RegExp(
    r'List<GetPage(?:<[^>]+>)?>\s+(\w+)\s*=',
  ).firstMatch(content);
  return match?.group(1);
}

String _createNewAppPagesFile(
  String projectName,
  String feature,
  String snakeFeature,
  String routesVariableName,
) {
  final buffer = StringBuffer();

  buffer.writeln("import 'package:get/get.dart';");
  buffer.writeln(
    "import 'package:$projectName/features/$feature/routes/${snakeFeature}_routes.dart';",
  );
  buffer.writeln();
  buffer.writeln("part 'app_routes.dart';");
  buffer.writeln();
  buffer.writeln('class AppPages {');
  buffer.writeln('  AppPages._();');
  buffer.writeln();
  buffer.writeln('  static String get initialRoute {');
  buffer.writeln('    return AppRoutes.unknown;');
  buffer.writeln('  }');
  buffer.writeln();
  buffer.writeln('  static List<GetPage> get pages => [');
  buffer.writeln('    ...$routesVariableName,');
  buffer.writeln('  ];');
  buffer.writeln('}');

  return buffer.toString();
}

String _updateExistingAppPagesFile(
  String existingContent,
  String projectName,
  String feature,
  String snakeFeature,
  String routesVariableName,
) {
  final lines = existingContent.split('\n');
  final resultLines = <String>[];

  final existingImports = <String>{};
  int lastImportIndex = -1;

  for (int i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.startsWith('import ')) {
      existingImports.add(trimmed);
      lastImportIndex = i;
    }
    resultLines.add(line);
  }

  final newImport =
      "import 'package:$projectName/features/$feature/routes/${snakeFeature}_routes.dart';";

  final importExists = existingImports.any(
    (imp) =>
        imp == newImport || imp.endsWith('/${snakeFeature}_routes.dart\';'),
  );

  if (!importExists) {
    if (lastImportIndex >= 0) {
      resultLines.insert(lastImportIndex + 1, newImport);
    } else {
      resultLines.insert(0, newImport);
    }
  }

  int pagesStartIndex = -1;
  int pagesEndIndex = -1;

  for (int i = 0; i < resultLines.length; i++) {
    final line = resultLines[i];
    if (line.contains('static List<GetPage> get pages')) {
      pagesStartIndex = i;
      if (line.contains('];')) {
        pagesEndIndex = i;
        break;
      }
    } else if (pagesStartIndex != -1 && line.contains('];')) {
      pagesEndIndex = i;
      break;
    }
  }

  if (pagesStartIndex != -1 && pagesEndIndex != -1) {
    bool routeExists = false;
    final spreadPattern =
        RegExp('\\.\\.\\.${RegExp.escape(routesVariableName)}\\b');
    for (int i = pagesStartIndex; i <= pagesEndIndex; i++) {
      if (spreadPattern.hasMatch(resultLines[i])) {
        routeExists = true;
        break;
      }
    }

    if (!routeExists) {
      if (pagesStartIndex == pagesEndIndex) {
        final line = resultLines[pagesStartIndex];
        if (line.contains('[]')) {
          resultLines[pagesStartIndex] =
              line.replaceFirst('[]', '[\n    ...$routesVariableName,\n  ]');
        } else if (line.contains('[') && line.contains(']')) {
          resultLines[pagesStartIndex] =
              line.replaceFirst(']', '\n    ...$routesVariableName,\n  ]');
        }
      } else {
        resultLines.insert(pagesEndIndex, '    ...$routesVariableName,');
      }
    }
  }

  return resultLines.join('\n');
}
