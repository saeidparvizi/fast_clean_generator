import '../blueprint/feature_blueprint.dart';
import '../blueprint/stack_config.dart';
import 'generated_file_plan.dart';

/// Strategy contract for navigation/routing scaffolding (`getx` or `go_router`).
abstract interface class RouterStrategy {
  /// Identifier of the router stack implemented by this strategy.
  RouterType get type;

  /// Runtime package dependencies added to `pubspec.yaml` by `fcg init`.
  Map<String, String> get requiredDependencies;

  /// Plans initial core router files (relative path -> content).
  Map<String, String> planCoreRouterFiles({required StackConfig stack});

  /// Plans feature route files and core router incremental merges for
  /// [blueprint].
  List<GeneratedFilePlan> planFeatureRouteFiles(FeatureBlueprint blueprint);
}
