import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../generators/model_generator.dart';
import '../../generators/repository_impl_generator.dart';
import '../generated_file_plan.dart';
import '../http_strategy.dart';

/// Plans state-agnostic Data layer files (`Model`, `RepositoryImpl`, and
/// `RemoteData` delegated to [httpStrategy]) from [blueprint].
Future<List<GeneratedFilePlan>> planDataFiles(
  FeatureBlueprint blueprint, {
  required HttpStrategy httpStrategy,
}) async {
  final plans = <GeneratedFilePlan>[];

  if (blueprint.options.generateModel) {
    for (final model in blueprint.models) {
      final modelContent = generateModel(
        className: model.className,
        feature: blueprint.featureName,
        projectName: blueprint.projectName,
        data: model.rawData,
        fileBase: blueprint.fileBaseMap,
      );
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.dataDir,
            'models',
            '${model.snakeName}_model.dart',
          ),
          content: modelContent,
          policy: FileOverwritePolicy.skipIfExists,
          createdLabel: 'Generated Model',
        ),
      );
    }
  }

  if (blueprint.options.generateRepository) {
    final repoImplRelPath = p.join(
      blueprint.dataDir,
      'repositories',
      '${blueprint.snakeFeature}_repository_impl.dart',
    );
    final repoImplContent = await buildRepositoryImplContent(
      projectName: blueprint.projectName,
      feature: blueprint.featureName,
      className: blueprint.rootModel.className,
      crudMethods: blueprint.crudMethods,
      workingDirectory: blueprint.workingDirectory,
    );
    plans.add(
      GeneratedFilePlan(
        relativePath: repoImplRelPath,
        content: repoImplContent,
        policy: FileOverwritePolicy.mergeable,
        createdLabel: 'Created repository implementation',
        updatedLabel: 'Updated repository implementation',
      ),
    );
  }

  if (blueprint.options.generateRemoteData) {
    plans.add(httpStrategy.planRemoteDataFile(blueprint));
  }

  return plans;
}
