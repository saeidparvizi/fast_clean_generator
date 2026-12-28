/// Base class for all generator exceptions.
abstract class GeneratorException implements Exception {
  /// The human-readable error message.
  final String message;

  /// Optional extra diagnostic details about the failure.
  final String? details;

  /// Creates a [GeneratorException] with [message] and optional [details].
  GeneratorException(this.message, [this.details]);

  @override
  String toString() {
    if (details != null) return '$message\nDetails: $details';
    return message;
  }
}

/// Thrown when `pubspec.yaml` is missing or invalid.
class ProjectException extends GeneratorException {
  /// Creates a [ProjectException] with [message] and optional [details].
  ProjectException(super.message, [super.details]);
}

/// Thrown when a JSON schema is missing or invalid.
class JsonSchemaException extends GeneratorException {
  /// Creates a [JsonSchemaException] with [message] and optional [details].
  JsonSchemaException(super.message, [super.details]);
}

/// Thrown when code generation fails due to invalid inputs or state.
class GenerationException extends GeneratorException {
  /// Creates a [GenerationException] with [message] and optional [details].
  GenerationException(super.message, [super.details]);
}
