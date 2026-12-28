import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../generators/entity_generator.dart';
import '../../generators/repository_generator.dart';
import '../../generators/usecase_generator.dart';
import '../generated_file_plan.dart';

/// Plans state-agnostic Domain layer files (`Entity`, `UseCase`, and
/// `Repository` interface) from [blueprint].
Future<List<GeneratedFilePlan>> planDomainFiles(
  FeatureBlueprint blueprint,
) async {
  final plans = <GeneratedFilePlan>[];

  if (blueprint.options.generateEntity) {
    for (final model in blueprint.models) {
      final entityContent = generateEntity(
        model.className,
        model.rawData,
        blueprint.fileBaseMap,
      );
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.domainDir,
            'entities',
            '${model.snakeName}_entity.dart',
          ),
          content: entityContent,
          policy: FileOverwritePolicy.skipIfExists,
          createdLabel: 'Generated Entity',
        ),
      );
    }
  }

  if (blueprint.options.generateUseCases) {
    final useCaseFiles = await generateUseCases(
      projectName: blueprint.projectName,
      className: blueprint.rootModel.className,
      feature: blueprint.featureName,
      crudMethods: blueprint.crudMethods,
    );
    for (final entry in useCaseFiles.entries) {
      plans.add(
        GeneratedFilePlan(
          relativePath: entry.key,
          content: entry.value,
          policy: FileOverwritePolicy.skipIfExists,
          createdLabel: 'Generated',
        ),
      );
    }
  }

  if (blueprint.options.generateRepository) {
    final repoRelPath = p.join(
      blueprint.domainDir,
      'repositories',
      '${blueprint.snakeFeature}_repository.dart',
    );
    final repoContent = await buildRepositoryContent(
      projectName: blueprint.projectName,
      feature: blueprint.featureName,
      className: blueprint.rootModel.className,
      crudMethods: blueprint.crudMethods,
      workingDirectory: blueprint.workingDirectory,
    );
    plans.add(
      GeneratedFilePlan(
        relativePath: repoRelPath,
        content: repoContent,
        policy: FileOverwritePolicy.mergeable,
        createdLabel: 'Created repository interface',
        updatedLabel: 'Updated repository interface',
      ),
    );
  }

  return plans;
}
