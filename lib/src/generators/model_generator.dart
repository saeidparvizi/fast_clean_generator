import '../helpers/naming_helpers.dart';

/// Generates a data model class extending the entity for [className] with
/// `fromJson`, `toJson`, and `fromJsonList` helpers.
String generateModel({
  required String className,
  required String feature,
  required String projectName,
  required Map<String, dynamic> data,
  required Map<String, String> fileBase,
}) {
  final pascalClass = toPascal(className);
  final baseThis = fileBase[className] ?? toSnakeFromName(className);
  final entityImport =
      'package:$projectName/features/$feature/domain/entities/${baseThis}_entity.dart';

  final b = StringBuffer()..writeln("import '$entityImport';");

  final imports = <String>{};
  data.forEach((key, value) {
    if (value is Map ||
        (value is List && value.isNotEmpty && value.first is Map)) {
      final nested = toPascal(key);
      final base = fileBase[nested] ?? toSnakeFromKey(key);

      final nestedModelImport =
          'package:$projectName/features/$feature/data/models/${base}_model.dart';
      imports.add("import '$nestedModelImport';");
    }
  });
  for (final i in imports) {
    b.writeln(i);
  }

  b.writeln('\nclass ${pascalClass}Model extends ${pascalClass}Entity {');

  if (data.isNotEmpty) {
    b.writeln('  const ${pascalClass}Model({');
    for (final k in data.keys) {
      b.writeln('    super.${toCamel(k)},');
    }
    b.writeln('  });\n');
  } else {
    b.writeln('  const ${pascalClass}Model();\n');
  }

  b.writeln(
    '  factory ${pascalClass}Model.fromJson(Map<String, dynamic> json) {',
  );
  if (data.isNotEmpty) {
    b.writeln('    return ${pascalClass}Model(');
    data.forEach((key, value) {
      final camel = toCamel(key);
      final escapedKey = escapeDartSingleQuoted(key);
      if (value is Map) {
        final nested = toPascal(key);
        b.writeln(
          "      $camel: json['$escapedKey'] != null ? ${nested}Model.fromJson(json['$escapedKey']) : null,",
        );
      } else if (value is List && value.isNotEmpty) {
        if (value.first is Map) {
          final nested = toPascal(key);
          b.writeln(
            "      $camel: (json['$escapedKey'] as List?)?.map((e) => ${nested}Model.fromJson(e)).toList(),",
          );
        } else {
          final first = value.first;
          String type = 'dynamic';
          if (first is String) type = 'String';
          if (first is int) type = 'int';
          if (first is double) type = 'double';
          if (first is bool) type = 'bool';

          b.writeln(
            "      $camel: json['$escapedKey'] != null ? List<$type>.from(json['$escapedKey']) : null,",
          );
        }
      } else {
        b.writeln("      $camel: json['$escapedKey'],");
      }
    });
    b.writeln('    );');
  } else {
    b.writeln('    return const ${pascalClass}Model();');
  }
  b.writeln('  }\n');

  b.writeln('  Map<String, dynamic> toJson() {');
  b.writeln('    return {');
  data.forEach((key, value) {
    final camel = toCamel(key);
    final escapedKey = escapeDartSingleQuoted(key);
    if (value is Map) {
      final nested = toPascal(key);
      b.writeln("      '$escapedKey': ($camel as ${nested}Model?)?.toJson(),");
    } else if (value is List && value.isNotEmpty) {
      if (value.first is Map) {
        final nested = toPascal(key);
        b.writeln(
          "      '$escapedKey': $camel?.map((e) => (e as ${nested}Model).toJson()).toList(),",
        );
      } else {
        b.writeln("      '$escapedKey': $camel,");
      }
    } else {
      b.writeln("      '$escapedKey': $camel,");
    }
  });
  b.writeln('    };');
  b.writeln('  }\n');

  b.writeln('  static List<${pascalClass}Model> fromJsonList(List list) {');
  b.writeln(
    '    return list.map((item) => ${pascalClass}Model.fromJson(item as Map<String, dynamic>)).toList();',
  );
  b.writeln('  }');

  b.writeln('}');
  return b.toString();
}
