import '../helpers/naming_helpers.dart';

/// Generates a data model class extending the entity for [className] with
/// `fromJson`, `fromEntity`, `toJson`, and `fromJsonList` helpers.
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
          "      $camel: json['$escapedKey'] != null ? ${nested}Model.fromJson(Map<String, dynamic>.from(json['$escapedKey'] as Map)) : null,",
        );
      } else if (value is List && value.isNotEmpty) {
        if (value.first is Map) {
          final nested = toPascal(key);
          b.writeln(
            "      $camel: (json['$escapedKey'] as List?)?.map((e) => ${nested}Model.fromJson(Map<String, dynamic>.from(e as Map))).toList(),",
          );
        } else {
          final type = inferListElementType(value);
          if (type == 'double') {
            b.writeln(
              "      $camel: (json['$escapedKey'] as List?)?.map((e) => (e as num).toDouble()).toList(),",
            );
          } else if (type == 'int') {
            b.writeln(
              "      $camel: (json['$escapedKey'] as List?)?.map((e) => (e as num).toInt()).toList(),",
            );
          } else if (type == 'dynamic') {
            b.writeln(
              "      $camel: json['$escapedKey'] != null ? List<dynamic>.from(json['$escapedKey'] as List) : null,",
            );
          } else {
            b.writeln(
              "      $camel: json['$escapedKey'] != null ? List<$type>.from(json['$escapedKey'] as List) : null,",
            );
          }
        }
      } else if (value is List) {
        b.writeln(
          "      $camel: json['$escapedKey'] != null ? List<dynamic>.from(json['$escapedKey'] as List) : null,",
        );
      } else if (value is double) {
        b.writeln(
          "      $camel: (json['$escapedKey'] as num?)?.toDouble(),",
        );
      } else if (value is int) {
        b.writeln(
          "      $camel: (json['$escapedKey'] as num?)?.toInt(),",
        );
      } else {
        b.writeln("      $camel: json['$escapedKey'],");
      }
    });
    b.writeln('    );');
  } else {
    b.writeln('    return const ${pascalClass}Model();');
  }
  b.writeln('  }\n');

  b.writeln(
    '  factory ${pascalClass}Model.fromEntity(${pascalClass}Entity entity) {',
  );
  if (data.isNotEmpty) {
    b.writeln('    return ${pascalClass}Model(');
    data.forEach((key, value) {
      final camel = toCamel(key);
      if (value is Map) {
        final nested = toPascal(key);
        b.writeln(
          '      $camel: entity.$camel != null ? ${nested}Model.fromEntity(entity.$camel!) : null,',
        );
      } else if (value is List && value.isNotEmpty && value.first is Map) {
        final nested = toPascal(key);
        b.writeln(
          '      $camel: entity.$camel?.map(${nested}Model.fromEntity).toList(),',
        );
      } else {
        b.writeln('      $camel: entity.$camel,');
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
      b.writeln("      '$escapedKey': switch ($camel) {");
      b.writeln('        final ${nested}Model m => m.toJson(),');
      b.writeln('        final m? => ${nested}Model.fromEntity(m).toJson(),');
      b.writeln('        null => null,');
      b.writeln('      },');
    } else if (value is List && value.isNotEmpty) {
      if (value.first is Map) {
        final nested = toPascal(key);
        b.writeln(
          "      '$escapedKey': $camel?.map((e) => e is ${nested}Model ? e.toJson() : ${nested}Model.fromEntity(e).toJson()).toList(),",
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
    '    return list.map((item) => ${pascalClass}Model.fromJson(Map<String, dynamic>.from(item as Map))).toList();',
  );
  b.writeln('  }');

  b.writeln('}');
  return b.toString();
}
