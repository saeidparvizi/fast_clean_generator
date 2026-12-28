import 'dart:io';

import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../generators/add_page_generator.dart';
import '../../generators/bindings_generator.dart';
import '../../generators/controller_generator.dart';
import '../../generators/core_generators.dart';
import '../../generators/delete_dialog_generator.dart';
import '../../generators/edit_page_generator.dart';
import '../../generators/page_generator.dart';
import '../generated_file_plan.dart';
import '../state_strategy.dart';

/// GetX state-management strategy preserving 100% v1.x output compatibility.
class GetxStateStrategy implements StateManagementStrategy {
  /// Creates a [GetxStateStrategy].
  const GetxStateStrategy();

  @override
  StateType get type => StateType.getx;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{
        'get': '^4.6.6',
      };

  @override
  List<String> get coreDirectories => <String>[
        p.join('lib', 'core', 'data', 'network'),
        p.join('lib', 'core', 'exceptions'),
        p.join('lib', 'core', 'helpers'),
        p.join('lib', 'core', 'routes'),
        p.join('lib', 'core', 'use_case'),
        p.join('lib', 'core', 'utils'),
        p.join('lib', 'core', 'widgets'),
        p.join('lib', 'core', 'theme'),
        p.join('lib', 'core', 'translations'),
        p.join('lib', 'features'),
      ];

  @override
  Map<String, String> planCoreFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'utils', 'utils.dart'):
            CoreGenerator.generateUtils(),
        p.join('lib', 'core', 'translations', 'app_translations.dart'):
            CoreGenerator.generateAppTranslations(),
        p.join('lib', 'core', 'translations', 'en_us.dart'):
            CoreGenerator.generateEnUs(),
      };

  @override
  String planMainDart({required StackConfig stack}) =>
      CoreGenerator.generateMainDart();

  @override
  List<GeneratedFilePlan> planStateAndDiFiles(FeatureBlueprint blueprint) {
    final plans = <GeneratedFilePlan>[];
    final model = blueprint.rootModel;

    if (blueprint.options.generateController) {
      final listControllerPath = p.join(
        blueprint.presentationDir,
        'controllers',
        '${model.pluralSnakeName}_controller.dart',
      );
      final fullListControllerPath =
          p.join(blueprint.workingDirectory, listControllerPath);

      if (blueprint.needsListState ||
          File(fullListControllerPath).existsSync()) {
        plans.add(
          GeneratedFilePlan.merge(
            relativePath: listControllerPath,
            builder: (_) => ControllerGenerator.generateList(
              className: model.className,
              feature: blueprint.featureName,
              projectName: blueprint.projectName,
              crudMethods: blueprint.crudMethods,
              jsonSchema: model.rawData,
              controllerPath: fullListControllerPath,
            ),
            policy: FileOverwritePolicy.mergeable,
          ),
        );
      }

      final singleControllerPath = p.join(
        blueprint.presentationDir,
        'controllers',
        '${model.snakeName}_controller.dart',
      );
      final fullSingleControllerPath =
          p.join(blueprint.workingDirectory, singleControllerPath);

      if (blueprint.needsSingleState ||
          File(fullSingleControllerPath).existsSync()) {
        plans.add(
          GeneratedFilePlan.merge(
            relativePath: singleControllerPath,
            builder: (_) => ControllerGenerator.generateSingle(
              className: model.className,
              feature: blueprint.featureName,
              projectName: blueprint.projectName,
              crudMethods: blueprint.crudMethods,
              jsonSchema: model.rawData,
              controllerPath: fullSingleControllerPath,
            ),
            policy: FileOverwritePolicy.mergeable,
          ),
        );
      }
    }

    if (blueprint.options.generateBindings) {
      final bindingPath = p.join(
        blueprint.presentationDir,
        'bindings',
        '${blueprint.snakeFeature}_binding.dart',
      );
      final fullBindingPath = p.join(blueprint.workingDirectory, bindingPath);
      plans.add(
        GeneratedFilePlan.merge(
          relativePath: bindingPath,
          builder: (_) => BindingGenerator.generate(
            projectName: blueprint.projectName,
            feature: blueprint.featureName,
            model: model.className,
            newCrudMethods: blueprint.crudMethods,
            bindingFilePath: fullBindingPath,
          ),
          policy: FileOverwritePolicy.mergeable,
        ),
      );
    }

    return plans;
  }

  @override
  List<GeneratedFilePlan> planPageFiles(FeatureBlueprint blueprint) {
    final plans = <GeneratedFilePlan>[];
    if (!blueprint.options.generatePage) {
      return plans;
    }

    final model = blueprint.rootModel;
    if (blueprint.hasList) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            '${model.pluralSnakeName}_screen.dart',
          ),
          content: generateListScreen(
            className: model.className,
            feature: blueprint.featureName,
            projectName: blueprint.projectName,
            crudMethods: blueprint.crudMethods,
            jsonSchema: model.rawData,
          ),
        ),
      );
    }

    if (blueprint.hasGet) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            '${model.snakeName}_screen.dart',
          ),
          content: generateSingleScreen(
            className: model.className,
            feature: blueprint.featureName,
            projectName: blueprint.projectName,
            crudMethods: blueprint.crudMethods,
            jsonSchema: model.rawData,
          ),
        ),
      );
    }

    if (blueprint.hasAdd) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            'add_${model.snakeName}_screen.dart',
          ),
          content: generateAddScreen(
            className: model.className,
            feature: blueprint.featureName,
            projectName: blueprint.projectName,
          ),
        ),
      );
    }

    if (blueprint.hasUpdate) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            'edit_${model.snakeName}_screen.dart',
          ),
          content: generateEditScreen(
            className: model.className,
            feature: blueprint.featureName,
            projectName: blueprint.projectName,
            jsonSchema: model.rawData,
          ),
        ),
      );
    }

    if (blueprint.hasDelete) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'widgets',
            'delete_${model.snakeName}_dialog.dart',
          ),
          content: generateDeleteDialog(
            className: model.className,
            feature: blueprint.featureName,
            projectName: blueprint.projectName,
          ),
        ),
      );
    }

    return plans;
  }

  @override
  String buildAiSkillGuidance() => '''
- **Presentation (GetX)** (`presentation/bindings`, `presentation/controllers`, `presentation/pages`, `presentation/widgets`): GetX `Bindings` with `Get.lazyPut`, plural list and singular detail `GetxController`s, `GetView` / `GetBuilder` screens, shared forms, and delete dialogs.
- **Routes (GetX)** (`routes/*_routes.dart`, `lib/core/routes/app_routes.dart`, `lib/core/routes/app_pages.dart`): Feature `List<GetPage>` lists spread into `AppPages.pages` with `AppRoutes` constants.''';
}
