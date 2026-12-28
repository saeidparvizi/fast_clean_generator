import '../blueprint/feature_blueprint.dart';
import '../blueprint/stack_config.dart';
import 'generated_file_plan.dart';

/// Strategy contract for state-management and DI scaffolding across GetX,
/// BLoC/Cubit, and Riverpod stacks.
abstract interface class StateManagementStrategy {
  /// Identifier of the state-management stack implemented by this strategy.
  StateType get type;

  /// Runtime package dependencies added to `pubspec.yaml` by `fcg init`.
  Map<String, String> get requiredDependencies;

  /// Core directory paths (relative to project root) required by this stack.
  List<String> get coreDirectories;

  /// Plans stack-specific core Dart files (relative path -> content).
  Map<String, String> planCoreFiles({required StackConfig stack});

  /// Generates the initial `lib/main.dart` wired for this stack.
  String planMainDart({required StackConfig stack});

  /// Plans state-management and dependency-injection files for [blueprint].
  List<GeneratedFilePlan> planStateAndDiFiles(FeatureBlueprint blueprint);

  /// Plans presentation page/screen (and stack-coupled dialog) files for
  /// [blueprint].
  List<GeneratedFilePlan> planPageFiles(FeatureBlueprint blueprint);

  /// Returns stack-specific architectural guidance embedded by `fcg ai-init`.
  String buildAiSkillGuidance();
}
