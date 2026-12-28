import '../exceptions/generator_exception.dart';
import 'naming_helpers.dart';

/// Builds the standardized machine-readable JSON envelope for CLI commands.
Map<String, dynamic> buildJsonOutputEnvelope({
  required bool ok,
  required String command,
  required bool dryRun,
  String? feature,
  String? className,
  List<String> created = const [],
  List<String> updated = const [],
  List<String> skipped = const [],
  List<String> warnings = const [],
  String? errorCode,
  String? errorMessage,
}) {
  return <String, dynamic>{
    'ok': ok,
    'version': kGeneratorVersion,
    'command': command,
    'dryRun': dryRun,
    'feature': feature,
    'className': className,
    'created': created,
    'updated': updated,
    'skipped': skipped,
    'warnings': warnings,
    'error': ok
        ? null
        : <String, dynamic>{
            'code': errorCode ?? 'unexpected_error',
            'message': errorMessage ?? 'Unknown error',
          },
  };
}

/// Maps a thrown generator exception [error] to a stable machine-readable code.
String errorCodeForException(Object error) {
  if (error is ProjectException) return 'project_error';
  if (error is JsonSchemaException) return 'json_schema_error';
  if (error is GenerationException) return 'generation_error';
  return 'unexpected_error';
}
