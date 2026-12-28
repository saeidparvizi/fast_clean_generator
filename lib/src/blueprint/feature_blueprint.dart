import 'package:path/path.dart' as p;

import '../models/generate_options.dart';
import 'stack_config.dart';

/// Immutable representation of a single JSON schema field.
class FieldBlueprint {
  /// Original key name from the input JSON object.
  final String jsonKey;

  /// Key escaped for safe embedding inside a single-quoted Dart literal.
  final String escapedJsonKey;

  /// Safe `camelCase` Dart field identifier (reserved keywords escaped).
  final String fieldName;

  /// Human-readable title-cased label escaped for single-quoted literals.
  final String label;

  /// Dart type name used in the domain entity (without trailing `?`).
  final String entityType;

  /// Representative sample value from the source JSON object.
  final dynamic sampleValue;

  /// Whether this field is the model's primary ID field.
  final bool isId;

  /// Whether this field represents a boolean value.
  final bool isBool;

  /// Whether this field represents an integer value.
  final bool isInt;

  /// Whether this field represents a floating-point value.
  final bool isDouble;

  /// Whether this field represents an ISO-like date string (`YYYY-MM-DD...`).
  final bool isDateString;

  /// Whether this field represents a nested JSON object.
  final bool isNestedObject;

  /// Whether this field represents a list of nested JSON objects.
  final bool isNestedObjectList;

  /// Whether this field represents a non-empty list of primitive values.
  final bool isPrimitiveList;

  /// Element type for list fields (`String`, `int`, `double`, `bool`, `dynamic`).
  final String? primitiveListElementType;

  /// PascalCase class name of the nested model, when applicable.
  final String? nestedClassName;

  /// Snake-case base filename of the nested model, when applicable.
  final String? nestedFileBase;

  /// Creates an immutable [FieldBlueprint].
  const FieldBlueprint({
    required this.jsonKey,
    required this.escapedJsonKey,
    required this.fieldName,
    required this.label,
    required this.entityType,
    required this.sampleValue,
    required this.isId,
    required this.isBool,
    required this.isInt,
    required this.isDouble,
    required this.isDateString,
    required this.isNestedObject,
    required this.isNestedObjectList,
    required this.isPrimitiveList,
    this.primitiveListElementType,
    this.nestedClassName,
    this.nestedFileBase,
  });

  /// Whether this field is a map or list (not directly edited via text input).
  bool get isComplex => sampleValue is Map || sampleValue is List;

  /// Whether this field is a plain text string (excluding ISO date strings).
  bool get isString =>
      !isBool && !isInt && !isDouble && !isDateString && !isComplex;

  /// Whether this field is numeric (`int` or `double`).
  bool get isNumber => isInt || isDouble;
}

/// Immutable representation of a root or nested model discovered from a JSON
/// schema.
class ModelBlueprint {
  /// Original class name (trimmed).
  final String className;

  /// `PascalCase` Dart class base name (e.g. `Category`).
  final String pascalName;

  /// Reserved-keyword-safe `camelCase` identifier (e.g. `defaultValue`).
  final String camelName;

  /// `snake_case` file base name (e.g. `user_profile`).
  final String snakeName;

  /// Pluralized `PascalCase` name (e.g. `Categories`).
  final String pluralPascalName;

  /// Pluralized `camelCase` name (e.g. `categories`).
  final String pluralCamelName;

  /// Pluralized `snake_case` name (e.g. `categories`).
  final String pluralSnakeName;

  /// Original JSON key identified as the primary ID field.
  final String idFieldKey;

  /// Reserved-keyword-safe `camelCase` Dart identifier for the ID field.
  final String idFieldName;

  /// Ordered immutable list of fields belonging to this model.
  final List<FieldBlueprint> fields;

  /// Unmodifiable copy of the raw JSON schema map for this model.
  final Map<String, dynamic> rawData;

  /// Whether this model is the root model of the feature generation request.
  final bool isRoot;

  /// Creates an immutable [ModelBlueprint].
  ModelBlueprint({
    required this.className,
    required this.pascalName,
    required this.camelName,
    required this.snakeName,
    required this.pluralPascalName,
    required this.pluralCamelName,
    required this.pluralSnakeName,
    required this.idFieldKey,
    required this.idFieldName,
    required List<FieldBlueprint> fields,
    required Map<String, dynamic> rawData,
    required this.isRoot,
  })  : fields = List<FieldBlueprint>.unmodifiable(fields),
        rawData = Map<String, dynamic>.unmodifiable(rawData);

  /// Fields excluding the primary ID field.
  List<FieldBlueprint> get editableFields =>
      fields.where((f) => !f.isId).toList(growable: false);

  /// Whether any editable field is an ISO-like date string.
  bool get hasDateTimeField => editableFields.any((f) => f.isDateString);

  /// Whether any editable field is numeric (`int` or `double`).
  bool get hasNumberField => editableFields.any((f) => f.isNumber);

  /// Whether this model declares the identified ID key in its raw schema.
  bool get hasExplicitIdField => rawData.containsKey(idFieldKey);
}

/// Unified Intermediate Representation (IR) consumed by every state, router,
/// and HTTP generation strategy.
class FeatureBlueprint {
  /// Target Flutter/Dart package name read from `pubspec.yaml`.
  final String projectName;

  /// Original feature name supplied by the caller (e.g. `userProfile`).
  final String featureName;

  /// `PascalCase` feature class prefix (e.g. `UserProfile`).
  final String pascalFeature;

  /// Reserved-keyword-safe `camelCase` feature identifier.
  final String camelFeature;

  /// `snake_case` feature file prefix (e.g. `user_profile`).
  final String snakeFeature;

  /// Primary root model being generated for this feature.
  final ModelBlueprint rootModel;

  /// All models collected recursively (root model plus nested objects).
  final List<ModelBlueprint> models;

  /// Map from PascalCase class name to snake_case base filename.
  final Map<String, String> fileBaseMap;

  /// Normalized lowercase deduplicated CRUD operation names.
  final List<String> crudMethods;

  /// Component toggles and overwrite/dry-run flags.
  final GenerateOptions options;

  /// Resolved technology stack (`getx`, `bloc`, or `riverpod`).
  final StackConfig stack;

  /// Absolute or resolved root path of the target Flutter project.
  final String workingDirectory;

  /// Creates an immutable [FeatureBlueprint].
  FeatureBlueprint({
    required this.projectName,
    required this.featureName,
    required this.pascalFeature,
    required this.camelFeature,
    required this.snakeFeature,
    required this.rootModel,
    required List<ModelBlueprint> models,
    required Map<String, String> fileBaseMap,
    required List<String> crudMethods,
    required this.options,
    required this.stack,
    required this.workingDirectory,
  })  : models = List<ModelBlueprint>.unmodifiable(models),
        fileBaseMap = Map<String, String>.unmodifiable(fileBaseMap),
        crudMethods = List<String>.unmodifiable(crudMethods);

  /// Whether [operation] is included in [crudMethods].
  bool hasCrud(String operation) =>
      crudMethods.contains(operation.toLowerCase());

  /// Whether the `list` CRUD operation is requested.
  bool get hasList => hasCrud('list');

  /// Whether the `get` CRUD operation is requested.
  bool get hasGet => hasCrud('get');

  /// Whether the `add` CRUD operation is requested.
  bool get hasAdd => hasCrud('add');

  /// Whether the `update` CRUD operation is requested.
  bool get hasUpdate => hasCrud('update');

  /// Whether the `delete` CRUD operation is requested.
  bool get hasDelete => hasCrud('delete');

  /// Whether any list-oriented operation is requested.
  bool get needsListState => hasList || hasAdd || hasUpdate || hasDelete;

  /// Whether any single-item operation is requested.
  bool get needsSingleState => hasGet || hasUpdate;

  /// Whether generated repository/data layers need to import the root model
  /// or entity (true when any non-delete CRUD operation is enabled).
  bool get needsModelImport => crudMethods.any((m) => m != 'delete');

  /// Relative directory path for this feature (`lib/features/<featureName>`).
  String get featureDir => p.join('lib', 'features', featureName);

  /// Relative domain layer directory (`lib/features/<featureName>/domain`).
  String get domainDir => p.join(featureDir, 'domain');

  /// Relative data layer directory (`lib/features/<featureName>/data`).
  String get dataDir => p.join(featureDir, 'data');

  /// Relative presentation layer directory.
  String get presentationDir => p.join(featureDir, 'presentation');

  /// Relative routes directory (`lib/features/<featureName>/routes`).
  String get routesDir => p.join(featureDir, 'routes');
}
