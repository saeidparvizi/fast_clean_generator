import '../exceptions/generator_exception.dart';
import '../helpers/json_helpers.dart';
import '../helpers/naming_helpers.dart';
import '../helpers/project_helpers.dart';
import '../models/generate_options.dart';
import 'feature_blueprint.dart';
import 'stack_config.dart';

/// Parses raw CLI/API inputs and JSON schemas once into an immutable
/// [FeatureBlueprint] consumed by all code-generation strategies.
class SchemaParser {
  static final RegExp _datePrefixPattern = RegExp(r'^\d{4}-\d{2}-\d{2}');

  /// Creates a [SchemaParser].
  const SchemaParser();

  /// Loads, validates, and converts schema inputs into a [FeatureBlueprint].
  ///
  /// Throws [GenerationException] on invalid identifiers or conflicting schema
  /// source flags, [ProjectException] if `pubspec.yaml` is missing or invalid,
  /// and [JsonSchemaException] if the JSON schema cannot be loaded or parsed.
  Future<FeatureBlueprint> parse({
    required String workingDirectory,
    required String jsonOrPath,
    String? jsonFilePath,
    required String rootClass,
    required String feature,
    required List<String> crudMethods,
    required GenerateOptions options,
    required StackConfig stack,
    void Function(String line)? log,
  }) async {
    final trimmedFeature = feature.trim();
    final trimmedClass = rootClass.trim();

    if (!isValidIdentifierInput(trimmedFeature)) {
      throw GenerationException(
        'Invalid feature name "$feature".',
        'Use letters, digits, underscores, or hyphens starting with a letter.',
      );
    }
    if (!isValidIdentifierInput(trimmedClass)) {
      throw GenerationException(
        'Invalid root class name "$rootClass".',
        'Use letters, digits, underscores, or hyphens starting with a letter.',
      );
    }

    final hasJsonFile = jsonFilePath != null && jsonFilePath.trim().isNotEmpty;
    if (hasJsonFile && jsonOrPath.trim().isNotEmpty) {
      throw GenerationException(
        'Options --json and --json-file are mutually exclusive.',
        'Provide either jsonOrPath or jsonFilePath, not both.',
      );
    }

    final normalizedCrud = crudMethods
        .map((m) => m.trim().toLowerCase())
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();

    final projectName = detectProjectName(workingDirectory: workingDirectory);
    log?.call('Project name detected: $projectName');

    final jsonSchema = hasJsonFile
        ? await loadJsonFile(jsonFilePath, workingDirectory: workingDirectory)
        : await loadJson(jsonOrPath, workingDirectory: workingDirectory);
    log?.call('JSON schema loaded successfully.');

    return buildBlueprintFromSchema(
      projectName: projectName,
      workingDirectory: workingDirectory,
      feature: trimmedFeature,
      rootClass: trimmedClass,
      jsonSchema: jsonSchema,
      crudMethods: normalizedCrud,
      options: options,
      stack: stack,
    );
  }

  /// Builds a [FeatureBlueprint] directly from an already-loaded [jsonSchema]
  /// map without touching the filesystem.
  FeatureBlueprint buildBlueprintFromSchema({
    required String projectName,
    required String workingDirectory,
    required String feature,
    required String rootClass,
    required Map<String, dynamic> jsonSchema,
    required List<String> crudMethods,
    required GenerateOptions options,
    required StackConfig stack,
  }) {
    final allModelData = <String, Map<String, dynamic>>{};
    final fileBaseMap = <String, String>{};
    collectClasses(
      rootClass,
      jsonSchema,
      allModelData,
      fileBaseMap,
      jsonKeyForThisClass: toSnakeFromName(rootClass),
    );

    final models = <ModelBlueprint>[];
    for (final entry in allModelData.entries) {
      final currentClassName = entry.key;
      final currentData = entry.value;
      final snakeName =
          fileBaseMap[currentClassName] ?? toSnakeFromName(currentClassName);
      models.add(
        _buildModelBlueprint(
          className: currentClassName,
          snakeName: snakeName,
          data: currentData,
          fileBaseMap: fileBaseMap,
          isRoot: currentClassName == rootClass,
        ),
      );
    }

    final rootModel = models.firstWhere((m) => m.isRoot);

    return FeatureBlueprint(
      projectName: projectName,
      featureName: feature,
      pascalFeature: toPascal(feature),
      camelFeature: toCamel(feature),
      snakeFeature: toSnakeFromName(feature),
      rootModel: rootModel,
      models: models,
      fileBaseMap: fileBaseMap,
      crudMethods: crudMethods,
      options: options,
      stack: stack.validated(),
      workingDirectory: workingDirectory,
    );
  }

  ModelBlueprint _buildModelBlueprint({
    required String className,
    required String snakeName,
    required Map<String, dynamic> data,
    required Map<String, String> fileBaseMap,
    required bool isRoot,
  }) {
    final pascalName = toPascal(className);
    final pluralPascal = pluralize(pascalName);
    final idFieldKey = identifyIdField(data, className);

    final fields = <FieldBlueprint>[];
    data.forEach((key, value) {
      final isNestedObj = value is Map;
      final isNestedList =
          value is List && value.isNotEmpty && value.first is Map;
      final isPrimList =
          value is List && value.isNotEmpty && value.first is! Map;
      final isDate = value is String && _datePrefixPattern.hasMatch(value);

      String? listElementType;
      if (value is List && value.isNotEmpty && value.first is! Map) {
        final first = value.first;
        if (first is String) {
          listElementType = 'String';
        } else if (first is int) {
          listElementType = 'int';
        } else if (first is double) {
          listElementType = 'double';
        } else if (first is bool) {
          listElementType = 'bool';
        } else {
          listElementType = 'dynamic';
        }
      }

      String? nestedClass;
      String? nestedFileBase;
      if (isNestedObj || isNestedList) {
        nestedClass = toPascal(key);
        nestedFileBase = fileBaseMap[nestedClass] ?? toSnakeFromKey(key);
      }

      fields.add(
        FieldBlueprint(
          jsonKey: key,
          escapedJsonKey: escapeDartSingleQuoted(key),
          fieldName: toCamel(key),
          label: escapeDartSingleQuoted(toTitleCase(key)),
          entityType: dartTypeForEntity(value, key),
          sampleValue: value,
          isId: key == idFieldKey,
          isBool: value is bool,
          isInt: value is int,
          isDouble: value is double,
          isDateString: isDate,
          isNestedObject: isNestedObj,
          isNestedObjectList: isNestedList,
          isPrimitiveList: isPrimList,
          primitiveListElementType: listElementType,
          nestedClassName: nestedClass,
          nestedFileBase: nestedFileBase,
        ),
      );
    });

    return ModelBlueprint(
      className: className,
      pascalName: pascalName,
      camelName: toCamel(className),
      snakeName: snakeName,
      pluralPascalName: pluralPascal,
      pluralCamelName: toCamel(pluralPascal),
      pluralSnakeName: toSnakeFromName(pluralPascal),
      idFieldKey: idFieldKey,
      idFieldName: toCamel(idFieldKey),
      fields: fields,
      rawData: data,
      isRoot: isRoot,
    );
  }
}
