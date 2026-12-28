import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../generators/app_pages_generator.dart';
import '../../generators/core_generators.dart';
import '../../generators/generate_app_routes.dart';
import '../../generators/route_generator.dart';
import '../generated_file_plan.dart';
import '../router_strategy.dart';

/// GetX routing strategy (`GetPage` + `AppPages` + `AppRoutes` part file).
class GetxRouterStrategy implements RouterStrategy {
  /// Creates a [GetxRouterStrategy].
  const GetxRouterStrategy();

  @override
  RouterType get type => RouterType.getx;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{
        'get': '^4.6.6',
      };

  @override
  Map<String, String> planCoreRouterFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'routes', 'app_routes.dart'):
            CoreGenerator.generateInitialAppRoutes(),
        p.join('lib', 'core', 'routes', 'app_pages.dart'):
            CoreGenerator.generateInitialAppPages(),
      };

  @override
  List<GeneratedFilePlan> planFeatureRouteFiles(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final routesPath = p.join(
      blueprint.routesDir,
      '${blueprint.snakeFeature}_routes.dart',
    );
    final fullRoutesPath = p.join(blueprint.workingDirectory, routesPath);

    return <GeneratedFilePlan>[
      GeneratedFilePlan.merge(
        relativePath: routesPath,
        builder: (_) => generateFeatureRoutes(
          className: model.className,
          feature: blueprint.featureName,
          projectName: blueprint.projectName,
          crudMethods: blueprint.crudMethods,
          routesFilePath: fullRoutesPath,
        ),
        policy: FileOverwritePolicy.mergeable,
      ),
      GeneratedFilePlan.merge(
        relativePath: p.join('lib', 'core', 'routes', 'app_routes.dart'),
        builder: (_) => generateAppRoutes(
          className: model.className,
          feature: blueprint.featureName,
          projectName: blueprint.projectName,
          crudMethods: blueprint.crudMethods,
          workingDirectory: blueprint.workingDirectory,
        ),
        policy: FileOverwritePolicy.mergeable,
        createdLabel: 'Created',
        updatedLabel: 'Updated',
      ),
      GeneratedFilePlan.merge(
        relativePath: p.join('lib', 'core', 'routes', 'app_pages.dart'),
        builder: (_) => generateFeatureAppPages(
          feature: blueprint.featureName,
          projectName: blueprint.projectName,
          routesFilePath: fullRoutesPath,
          workingDirectory: blueprint.workingDirectory,
        ),
        policy: FileOverwritePolicy.mergeable,
        createdLabel: 'Created',
        updatedLabel: 'Updated',
      ),
    ];
  }
}
