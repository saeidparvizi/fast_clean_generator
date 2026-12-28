import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../generators/core_generators.dart';
import '../../generators/remote_data_generator.dart';
import '../generated_file_plan.dart';
import '../http_strategy.dart';

/// Shared helper producing a remote data source [GeneratedFilePlan].
GeneratedFilePlan _buildRemoteDataPlan(FeatureBlueprint blueprint) {
  final relPath = p.join(
    blueprint.dataDir,
    'data_sources',
    '${blueprint.snakeFeature}_remote_data.dart',
  );
  final useGetFind = blueprint.stack.state == StateType.getx;
  return GeneratedFilePlan.merge(
    relativePath: relPath,
    builder: (_) => buildRemoteDataContent(
      projectName: blueprint.projectName,
      feature: blueprint.featureName,
      className: blueprint.rootModel.className,
      crudMethods: blueprint.crudMethods,
      workingDirectory: blueprint.workingDirectory,
      useGetFind: useGetFind,
    ),
    policy: FileOverwritePolicy.mergeable,
    createdLabel: 'Created remote data source',
    updatedLabel: 'Updated remote data source',
  );
}

/// HTTP strategy using GetX `GetConnect`.
class GetConnectHttpStrategy implements HttpStrategy {
  /// Creates a [GetConnectHttpStrategy].
  const GetConnectHttpStrategy();

  @override
  HttpClientType get type => HttpClientType.getConnect;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{};

  @override
  Map<String, String> planCoreHttpFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'data', 'network', 'api_provider.dart'):
            CoreGenerator.generateApiProvider(),
        p.join('lib', 'core', 'helpers', 'api_helper.dart'):
            CoreGenerator.generateApiHelper(),
      };

  @override
  GeneratedFilePlan planRemoteDataFile(FeatureBlueprint blueprint) =>
      _buildRemoteDataPlan(blueprint);
}

/// HTTP strategy using `dio`.
class DioHttpStrategy implements HttpStrategy {
  /// Creates a [DioHttpStrategy].
  const DioHttpStrategy();

  @override
  HttpClientType get type => HttpClientType.dio;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{
        'dio': '^5.4.1',
      };

  @override
  Map<String, String> planCoreHttpFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'data', 'network', 'api_provider.dart'):
            CoreGenerator.generateDioProvider(),
        p.join('lib', 'core', 'helpers', 'api_helper.dart'):
            CoreGenerator.generateDioHelper(),
      };

  @override
  GeneratedFilePlan planRemoteDataFile(FeatureBlueprint blueprint) =>
      _buildRemoteDataPlan(blueprint);
}
