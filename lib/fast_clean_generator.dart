/// A powerful multi-stack code generator for Clean Architecture in Flutter
/// projects.
///
/// This library provides the core logic for generating Domain, Data,
/// Presentation, and Routing layers across GetX, BLoC/Cubit, and Riverpod
/// based on JSON schemas.
library;

export 'src/blueprint/feature_blueprint.dart'
    show FeatureBlueprint, FieldBlueprint, ModelBlueprint;
export 'src/blueprint/stack_config.dart'
    show
        BlocStyle,
        DiType,
        HttpClientType,
        RouterType,
        StackConfig,
        StackConfigSource,
        StateType,
        kFcgConfigFileName,
        kFcgConfigSchemaVersion;
export 'src/exceptions/generator_exception.dart';
export 'src/generate_code.dart' show GeneratorEngine;
export 'src/models/generate_options.dart' show GenerateOptions;
export 'src/models/generation_result.dart' show GenerationResult;
