/// Current package version string kept in sync with `pubspec.yaml`.
const String kGeneratorVersion = '2.0.2';

const Set<String> _dartReservedKeywords = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'native',
  'new',
  'null',
  'on',
  'operator',
  'part',
  'patch',
  'required',
  'rethrow',
  'return',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'while',
  'with',
  'yield',
};

/// Infers the Dart element type for a non-empty primitive JSON [list].
///
/// Promotes mixed `int` and `double` lists to `'double'` and heterogeneous
/// lists to `'dynamic'` to prevent runtime cast exceptions.
String inferListElementType(List<dynamic> list) {
  if (list.isEmpty) {
    return 'dynamic';
  }
  if (list.every((e) => e is num)) {
    return list.any((e) => e is double) ? 'double' : 'int';
  }
  if (list.every((e) => e is bool)) {
    return 'bool';
  }
  if (list.every((e) => e is String)) {
    return 'String';
  }
  return 'dynamic';
}

/// Infers the Dart type name for an entity field from its sample JSON [value].
///
/// Uses [key] to derive nested entity type names for maps and lists of maps.
String dartTypeForEntity(dynamic value, String key) {
  if (value is int) {
    return 'int';
  }
  if (value is double) {
    return 'double';
  }
  if (value is bool) {
    return 'bool';
  }
  if (value is Map) {
    return '${toPascal(key)}Entity';
  }
  if (value is List) {
    if (value.isNotEmpty) {
      if (value.first is Map) {
        return 'List<${toPascal(key)}Entity>';
      }
      final elemType = inferListElementType(value);
      return 'List<$elemType>';
    }
    return 'List<dynamic>';
  }
  return 'String';
}

/// Converts [s] to `camelCase` and escapes Dart reserved keywords.
///
/// For example, `'user_profile'` becomes `'userProfile'` and `'class'`
/// becomes `'classValue'`.
String toCamel(String s) {
  final pascal = toPascal(s);
  if (pascal.isEmpty) {
    return pascal;
  }
  final camel = pascal[0].toLowerCase() + pascal.substring(1);
  return _escapeReservedKeyword(camel);
}

String _escapeReservedKeyword(String name) {
  if (_dartReservedKeywords.contains(name)) {
    return '${name}Value';
  }
  return name;
}

/// Converts snake_case, kebab-case, or separated text [s] to `PascalCase`.
///
/// Non-alphanumeric separators (such as spaces, hyphens, underscores, or
/// punctuation) are removed and used as word boundaries. Names starting with a
/// digit are prefixed with `'Item'` to produce a valid public Dart identifier.
String toPascal(String s) {
  final trimmed = s.trim();
  if (trimmed.isEmpty) {
    return '';
  }

  final parts = trimmed
      .split(RegExp(r'[^a-zA-Z0-9]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join();

  if (parts.isEmpty) {
    return '';
  }

  if (RegExp(r'^[0-9]').hasMatch(parts)) {
    return 'Item$parts';
  }

  return parts;
}

/// Converts a JSON [key] with spaces, hyphens, or punctuation to a safe
/// lowercase `snake_case` base name (preserving a single leading underscore
/// such as `'_id'`).
String toSnakeFromKey(String key) {
  final trimmed = key.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  final leadingUnderscore = trimmed.startsWith('_') ? '_' : '';
  final sanitized = trimmed
      .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '')
      .toLowerCase();
  return '$leadingUnderscore$sanitized';
}

/// Converts a `PascalCase`, `camelCase`, or separated [name] to `snake_case`.
///
/// For example, `'XMLHttpClient'` becomes `'xml_http_client'`.
String toSnakeFromName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return '';
  }

  // 1) Insert underscore between lower/digit -> Upper (e.g. "carAvailability" -> "car_Availability").
  var s = trimmed.replaceAllMapped(
    RegExp(r'([a-z0-9])([A-Z])'),
    (m) => '${m[1]}_${m[2]}',
  );

  // 2) Insert underscore between contiguous uppercase groups followed by lowercase
  //    (e.g. "XMLHttp" -> "XML_Http").
  s = s.replaceAllMapped(
    RegExp(r'([A-Z]+)([A-Z][a-z])'),
    (m) => '${m[1]}_${m[2]}',
  );

  // 3) Replace non-alphanumeric separators, collapse underscores, trim edges.
  s = s.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
  s = s.replaceAll(RegExp(r'_+'), '_');
  s = s.replaceAll(RegExp(r'^_+|_+$'), '');

  return s.toLowerCase();
}

/// Returns a basic English plural form for [word].
///
/// Handles consonant + `y` (`ies`), sibilant endings (`es`), and default `s`.
String pluralize(String word) {
  if (word.isEmpty) {
    return word;
  }

  final lower = word.toLowerCase();

  // If it ends with 'y' preceded by a consonant -> ies
  if (lower.endsWith('y') &&
      lower.length > 1 &&
      !'aeiou'.contains(lower[lower.length - 2])) {
    return '${word.substring(0, word.length - 1)}ies';
  }

  // If it ends with s, x, z, ch, or sh -> es
  if (lower.endsWith('s') ||
      lower.endsWith('x') ||
      lower.endsWith('z') ||
      lower.endsWith('ch') ||
      lower.endsWith('sh')) {
    return '${word}es';
  }

  // Default -> s
  return '${word}s';
}

/// Converts snake_case, kebab-case, or camelCase [text] to `Title Case`.
String toTitleCase(String text) {
  if (text.isEmpty) {
    return text;
  }

  final words = text
      .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), ' ')
      .replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match.group(1)}')
      .toLowerCase()
      .split(' ')
      .where((word) => word.isNotEmpty);

  return words.map((word) {
    if (word.length > 1) {
      return word[0].toUpperCase() + word.substring(1);
    }
    return word.toUpperCase();
  }).join(' ');
}

/// Identifies the primary ID field name in [jsonSchema].
///
/// Checks common names (`id`, `uuid`, `_id`, `identifier`, `uid`), then
/// `<className>_id` when [className] is provided, then any key ending with
/// `_id`, falling back to `'id'`.
String identifyIdField(Map<String, dynamic> jsonSchema, [String? className]) {
  const commonIdFields = ['id', 'uuid', '_id', 'identifier', 'uid'];

  // 1. Check for direct common ID names
  for (final field in commonIdFields) {
    if (jsonSchema.containsKey(field)) return field;
  }

  // 2. Check for className_id (snake_case)
  if (className != null) {
    final snakeClass = toSnakeFromName(className);
    final classId = '${snakeClass}_id';
    if (jsonSchema.containsKey(classId)) return classId;
  }

  // 3. Check for any field ending with _id
  for (final key in jsonSchema.keys) {
    if (key.toLowerCase().endsWith('_id')) return key;
  }

  // 4. Default fallback
  return 'id';
}

/// Escapes [value] for safe embedding inside a single-quoted Dart literal.
String escapeDartSingleQuoted(String value) {
  return value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
}

/// Whether [name] is a safe, non-empty feature or root class name.
///
/// Accepts ASCII letters, digits, underscores, and hyphens starting with a
/// letter, preventing path traversal and invalid Dart identifiers.
bool isValidIdentifierInput(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  return RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]*$').hasMatch(trimmed);
}

/// Whether [name] is a valid Dart package name (lowercase snake_case) and not
/// a Dart reserved keyword.
bool isValidDartPackageName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || _dartReservedKeywords.contains(trimmed)) {
    return false;
  }
  return RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(trimmed);
}
