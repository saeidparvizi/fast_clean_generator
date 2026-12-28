import 'dart:io';

import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../helpers/file_helpers.dart';
import '../generated_file_plan.dart';
import '../router_strategy.dart';

/// Declarative `go_router` routing strategy shared by BLoC/Cubit and Riverpod.
class GoRouterStrategy implements RouterStrategy {
  /// Creates a [GoRouterStrategy].
  const GoRouterStrategy();

  @override
  RouterType get type => RouterType.goRouter;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{
        'go_router': '^14.2.0',
      };

  @override
  Map<String, String> planCoreRouterFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'routes', 'app_routes.dart'):
            buildInitialGoAppRoutes(),
        p.join('lib', 'core', 'routes', 'app_router.dart'):
            buildInitialGoAppRouter(),
      };

  @override
  List<GeneratedFilePlan> planFeatureRouteFiles(FeatureBlueprint blueprint) {
    final featureRoutesPath = p.join(
      blueprint.routesDir,
      '${blueprint.snakeFeature}_routes.dart',
    );
    final routesVarName = '${blueprint.camelFeature}Routes';

    return <GeneratedFilePlan>[
      GeneratedFilePlan.merge(
        relativePath: p.join('lib', 'core', 'routes', 'app_routes.dart'),
        builder: (existing) => mergeGoAppRoutes(
          existingContent: existing ?? '',
          blueprint: blueprint,
        ),
        policy: FileOverwritePolicy.mergeable,
        createdLabel: 'Created',
        updatedLabel: 'Updated',
      ),
      GeneratedFilePlan.merge(
        relativePath: featureRoutesPath,
        builder: (existing) => mergeGoFeatureRoutes(
          existingContent: existing ?? '',
          blueprint: blueprint,
        ),
        policy: FileOverwritePolicy.mergeable,
      ),
      GeneratedFilePlan.merge(
        relativePath: p.join('lib', 'core', 'routes', 'app_router.dart'),
        builder: (existing) {
          final resolvedVar = _detectGoRoutesVarName(
                p.join(blueprint.workingDirectory, featureRoutesPath),
              ) ??
              routesVarName;
          return mergeGoAppRouter(
            existingContent: existing ?? '',
            blueprint: blueprint,
            routesVariableName: resolvedVar,
          );
        },
        policy: FileOverwritePolicy.mergeable,
        createdLabel: 'Created',
        updatedLabel: 'Updated',
      ),
    ];
  }
}

/// Returns the initial standalone `lib/core/routes/app_routes.dart` file.
String buildInitialGoAppRoutes() => '''
abstract class AppRoutes {
  static const unknown = '/unknown';
}
''';

/// Returns the initial `lib/core/routes/app_router.dart` using `GoRouter`.
String buildInitialGoAppRouter() => '''
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'app_routes.dart';

class AppRouter {
  AppRouter._();

  static final GoRouter router = GoRouter(
    initialLocation: AppRoutes.unknown,
    routes: <RouteBase>[
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Route not found: \${state.uri}'),
      ),
    ),
  );
}
''';

/// Creates or incrementally merges route path constants into `app_routes.dart`
/// without substring collisions.
String mergeGoAppRoutes({
  required String existingContent,
  required FeatureBlueprint blueprint,
}) {
  final model = blueprint.rootModel;
  var src = existingContent.trim().isEmpty
      ? buildInitialGoAppRoutes()
      : existingContent;

  final lines = src.split('\n');
  int classEndIndex = -1;
  for (int i = lines.length - 1; i >= 0; i--) {
    if (lines[i].trim() == '}' && !lines[i].contains('//')) {
      classEndIndex = i;
      break;
    }
  }
  if (classEndIndex == -1) {
    return src;
  }

  bool hasConst(String name) => RegExp(
        'static\\s+const\\s+${RegExp.escape(name)}\\s*=',
      ).hasMatch(src);

  final additions = <String>[];
  if (blueprint.hasList && !hasConst(model.pluralCamelName)) {
    additions.add(
      "  static const ${model.pluralCamelName} = '/${model.pluralSnakeName}';",
    );
  }
  if (blueprint.hasGet && !hasConst(model.camelName)) {
    additions.add(
      "  static const ${model.camelName} = '/${model.snakeName}';",
    );
  }
  if (blueprint.hasAdd && !hasConst('${model.camelName}Add')) {
    additions.add(
      "  static const ${model.camelName}Add = '/${model.snakeName}/add';",
    );
  }
  if (blueprint.hasUpdate && !hasConst('${model.camelName}Edit')) {
    additions.add(
      "  static const ${model.camelName}Edit = '/${model.snakeName}/edit';",
    );
  }

  if (additions.isEmpty) {
    return src;
  }

  final out = <String>[...lines.sublist(0, classEndIndex)];
  if (out.isNotEmpty && out.last.trim().isNotEmpty) {
    out.add('');
  }
  out.add('  // ${model.pascalName}');
  out.addAll(additions);
  out.add(lines[classEndIndex]);
  src = out.join('\n');
  return src;
}

/// Creates or incrementally merges feature `List<RouteBase>` definitions.
String mergeGoFeatureRoutes({
  required String existingContent,
  required FeatureBlueprint blueprint,
}) {
  final model = blueprint.rootModel;
  final projectName = blueprint.projectName;
  final feature = blueprint.featureName;
  final camelFeature = blueprint.camelFeature;

  var src = existingContent.trim().isEmpty
      ? '''
import 'package:go_router/go_router.dart';
import 'package:$projectName/core/routes/app_routes.dart';

final List<RouteBase> ${camelFeature}Routes = <RouteBase>[
];
'''
      : existingContent;

  src = ensureImportOnce(src, "import 'package:go_router/go_router.dart';");
  if (blueprint.hasList ||
      blueprint.hasGet ||
      blueprint.hasAdd ||
      blueprint.hasUpdate) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/core/routes/app_routes.dart';",
    );
  }
  if (blueprint.hasGet || blueprint.hasUpdate) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
    );
  }
  if (blueprint.hasList) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/presentation/pages/${model.pluralSnakeName}_screen.dart';",
    );
  }
  if (blueprint.hasGet) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/presentation/pages/${model.snakeName}_screen.dart';",
    );
  }
  if (blueprint.hasAdd) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/presentation/pages/add_${model.snakeName}_screen.dart';",
    );
  }
  if (blueprint.hasUpdate) {
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/presentation/pages/edit_${model.snakeName}_screen.dart';",
    );
  }

  final routeEntries = <({String routeConst, String code})>[
    if (blueprint.hasList)
      (
        routeConst: 'AppRoutes.${model.pluralCamelName}',
        code: '''
  GoRoute(
    path: AppRoutes.${model.pluralCamelName},
    builder: (context, state) => const ${model.pluralPascalName}Screen(),
  ),''',
      ),
    if (blueprint.hasGet)
      (
        routeConst: 'AppRoutes.${model.camelName}',
        code: '''
  GoRoute(
    path: AppRoutes.${model.camelName},
    builder: (context, state) => ${model.pascalName}Screen(
      id: state.uri.queryParameters['id'] ?? '',
      initialItem: state.extra is ${model.pascalName}Entity
          ? state.extra as ${model.pascalName}Entity
          : null,
    ),
  ),''',
      ),
    if (blueprint.hasAdd)
      (
        routeConst: 'AppRoutes.${model.camelName}Add',
        code: '''
  GoRoute(
    path: AppRoutes.${model.camelName}Add,
    builder: (context, state) => const Add${model.pascalName}Screen(),
  ),''',
      ),
    if (blueprint.hasUpdate)
      (
        routeConst: 'AppRoutes.${model.camelName}Edit',
        code: '''
  GoRoute(
    path: AppRoutes.${model.camelName}Edit,
    builder: (context, state) => Edit${model.pascalName}Screen(
      id: state.uri.queryParameters['id'],
      initialItem: state.extra is ${model.pascalName}Entity
          ? state.extra as ${model.pascalName}Entity
          : null,
    ),
  ),''',
      ),
  ];

  final lines = src.split('\n');
  int listEndIndex = -1;
  for (int i = lines.length - 1; i >= 0; i--) {
    if (lines[i].trim() == '];') {
      listEndIndex = i;
      break;
    }
  }
  if (listEndIndex == -1) {
    return src;
  }

  final additions = <String>[];
  for (final entry in routeEntries) {
    final exists = RegExp(
      'path:\\s*${RegExp.escape(entry.routeConst)}\\b',
    ).hasMatch(src);
    if (!exists) {
      additions.add(entry.code);
    }
  }

  if (additions.isNotEmpty) {
    lines.insertAll(listEndIndex, additions);
    src = lines.join('\n');
  }
  return src;
}

/// Creates or incrementally spreads `...${routesVariableName}` into
/// `lib/core/routes/app_router.dart` without duplicates or substring collisions.
String mergeGoAppRouter({
  required String existingContent,
  required FeatureBlueprint blueprint,
  required String routesVariableName,
}) {
  var src = existingContent.trim().isEmpty
      ? buildInitialGoAppRouter()
      : existingContent;

  final routeImport =
      "import 'package:${blueprint.projectName}/features/${blueprint.featureName}/routes/${blueprint.snakeFeature}_routes.dart';";
  src = ensureImportOnce(src, routeImport);

  final spreadPattern =
      RegExp('\\.\\.\\.${RegExp.escape(routesVariableName)}\\b');
  if (spreadPattern.hasMatch(src)) {
    return src;
  }

  final lines = src.split('\n');
  int routesStartIndex = -1;
  int routesEndIndex = -1;
  for (int i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (RegExp(r'routes:\s*(?:<RouteBase>)?\s*\[').hasMatch(line)) {
      routesStartIndex = i;
      if (line.contains('],') || line.contains('[]')) {
        routesEndIndex = i;
        break;
      }
    } else if (routesStartIndex != -1 &&
        (line.trim() == '],' || line.trim() == ']')) {
      routesEndIndex = i;
      break;
    }
  }

  if (routesStartIndex != -1 && routesEndIndex != -1) {
    if (routesStartIndex == routesEndIndex) {
      final line = lines[routesStartIndex];
      if (line.contains('[]')) {
        lines[routesStartIndex] = line.replaceFirst(
          '[]',
          '[\n      ...$routesVariableName,\n    ]',
        );
      } else {
        lines[routesStartIndex] = line.replaceFirst(
          ']',
          '\n      ...$routesVariableName,\n    ]',
        );
      }
    } else {
      lines.insert(routesEndIndex, '      ...$routesVariableName,');
    }
    src = lines.join('\n');
  }

  return src;
}

String? _detectGoRoutesVarName(String routesFilePath) {
  final file = File(routesFilePath);
  if (!file.existsSync()) {
    return null;
  }
  final content = file.readAsStringSync();
  final match = RegExp(
    r'List<RouteBase>\s+(\w+)\s*=',
  ).firstMatch(content);
  return match?.group(1);
}
