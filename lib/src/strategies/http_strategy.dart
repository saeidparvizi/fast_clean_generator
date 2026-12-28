import '../blueprint/feature_blueprint.dart';
import '../blueprint/stack_config.dart';
import 'generated_file_plan.dart';

/// Strategy contract for HTTP networking scaffolding (`dio` or `get_connect`).
abstract interface class HttpStrategy {
  /// Identifier of the HTTP client implemented by this strategy.
  HttpClientType get type;

  /// Runtime package dependencies added to `pubspec.yaml` by `fcg init`.
  Map<String, String> get requiredDependencies;

  /// Plans core HTTP provider and helper files (relative path -> content).
  Map<String, String> planCoreHttpFiles({required StackConfig stack});

  /// Plans the feature remote data source file for [blueprint].
  GeneratedFilePlan planRemoteDataFile(FeatureBlueprint blueprint);
}
