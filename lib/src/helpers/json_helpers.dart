import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../exceptions/generator_exception.dart';
import 'naming_helpers.dart';

/// Loads and parses a JSON object from an inline JSON string or file path.
///
/// Relative file paths are resolved against [workingDirectory] when provided.
/// Throws a [JsonSchemaException] if the file does not exist, the JSON is
/// malformed, or the root value is not a JSON object.
Future<Map<String, dynamic>> loadJson(
  String arg, {
  String? workingDirectory,
}) async {
  final t = arg.trim();
  if (t.isEmpty) {
    throw JsonSchemaException('JSON input or file path cannot be empty.');
  }

  try {
    if (t.startsWith('{') || t.startsWith('[')) {
      final decoded = json.decode(t);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      throw JsonSchemaException('Root JSON must be an object.');
    }

    return await loadJsonFile(t, workingDirectory: workingDirectory);
  } on FormatException catch (e) {
    throw JsonSchemaException('Invalid JSON format.', e.message);
  } catch (e) {
    if (e is JsonSchemaException) rethrow;
    throw JsonSchemaException('Failed to load JSON.', e.toString());
  }
}

/// Loads and parses a UTF-8 JSON object from [filePath].
///
/// Relative paths are resolved against [workingDirectory] (or the current
/// directory when omitted). Unlike [loadJson], [filePath] is always treated as
/// a filesystem path and never parsed as inline JSON.
///
/// Throws a [JsonSchemaException] if the path is empty, the file does not
/// exist, decoding fails, or the root JSON value is not an object.
Future<Map<String, dynamic>> loadJsonFile(
  String filePath, {
  String? workingDirectory,
}) async {
  final trimmed = filePath.trim();
  if (trimmed.isEmpty) {
    throw JsonSchemaException('JSON file path cannot be empty.');
  }

  final resolvedPath = p.isAbsolute(trimmed)
      ? p.normalize(trimmed)
      : p.normalize(
          p.join(workingDirectory ?? Directory.current.path, trimmed),
        );

  final file = File(resolvedPath);
  if (!file.existsSync()) {
    throw JsonSchemaException('JSON file not found: $trimmed');
  }

  try {
    final text = await file.readAsString(encoding: utf8);
    final decoded = json.decode(text);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw JsonSchemaException('Root JSON in file must be an object.');
  } on FormatException catch (e) {
    throw JsonSchemaException('Invalid JSON format.', e.message);
  } on FileSystemException catch (e) {
    throw JsonSchemaException('Failed to read JSON file.', e.message);
  } catch (e) {
    if (e is JsonSchemaException) rethrow;
    throw JsonSchemaException('Failed to load JSON.', e.toString());
  }
}

/// Recursively collects nested object schemas from [map] into [out].
///
/// Maps each discovered PascalCase class name to its snake_case base filename
/// in [fileBase]. Throws a [JsonSchemaException] if a nested map contains
/// non-string keys.
void collectClasses(
  String className,
  Map<String, dynamic> map,
  Map<String, Map<String, dynamic>> out,
  Map<String, String> fileBase, {
  required String jsonKeyForThisClass,
}) {
  if (!out.containsKey(className)) {
    out[className] = map;
    fileBase[className] = toSnakeFromName(className);
  }

  map.forEach((key, value) {
    if (value is Map) {
      final nestedClass = toPascal(key);
      if (nestedClass.isEmpty) {
        throw JsonSchemaException(
          'Nested object key "$key" does not produce a valid Dart class name.',
        );
      }
      collectClasses(
        nestedClass,
        _toStringKeyMap(value, key),
        out,
        fileBase,
        jsonKeyForThisClass: key,
      );
    } else if (value is List && value.isNotEmpty) {
      final first = value.first;
      if (first is Map) {
        final nestedClass = toPascal(key);
        if (nestedClass.isEmpty) {
          throw JsonSchemaException(
            'Nested object list key "$key" does not produce a valid Dart class name.',
          );
        }
        collectClasses(
          nestedClass,
          _toStringKeyMap(first, key),
          out,
          fileBase,
          jsonKeyForThisClass: key,
        );
      }
    }
  });
}

Map<String, dynamic> _toStringKeyMap(
  Map<dynamic, dynamic> raw,
  String parentKey,
) {
  final result = <String, dynamic>{};
  for (final entry in raw.entries) {
    if (entry.key is! String) {
      throw JsonSchemaException(
        'Nested object "$parentKey" contains a non-string key: ${entry.key}.',
      );
    }
    result[entry.key as String] = entry.value;
  }
  return result;
}
