import '../helpers/naming_helpers.dart';

/// Generates a stateful form widget for creating and editing [className]
/// entities based on [jsonSchema].
String generateForm({
  required String className,
  required String feature,
  required String projectName,
  required Map<String, dynamic> jsonSchema,
}) {
  final pascalModel = toPascal(className);
  final camelModel = toCamel(className);
  final snakeModel = toSnakeFromName(className);

  // Identify ID fields that should remain read-only
  final idFields = {identifyIdField(jsonSchema, className)};
  final editableFields = _getEditableFields(jsonSchema, idFields);

  final buffer = StringBuffer();

  // Imports
  buffer.writeln("import 'package:flutter/material.dart';");
  buffer.writeln("import 'package:$projectName/core/widgets/input.dart';");
  buffer.writeln(
    "import 'package:$projectName/features/$feature/domain/entities/${snakeModel}_entity.dart';",
  );
  buffer.writeln();

  // Class definition
  buffer.writeln('class ${pascalModel}Form extends StatefulWidget {');

  buffer.writeln('  const ${pascalModel}Form({');
  buffer.writeln('    required this.onSubmit,');
  buffer.writeln('    this.initialData,');
  buffer.writeln('    super.key,');
  buffer.writeln('  });');
  buffer.writeln();

  buffer.writeln('  final ${pascalModel}Entity? initialData;');
  buffer.writeln('  final void Function(${pascalModel}Entity) onSubmit;');
  buffer.writeln();

  buffer.writeln('  @override');
  buffer.writeln(
    '  State<${pascalModel}Form> createState() => _${pascalModel}FormState();',
  );
  buffer.writeln('}');
  buffer.writeln();

  // State class
  buffer.writeln(
    'class _${pascalModel}FormState extends State<${pascalModel}Form> {',
  );
  buffer.writeln('  final _formKey = GlobalKey<FormState>();');

  editableFields.forEach((key, value) {
    final camelKey = toCamel(key);
    final type = _getFieldType(value);

    if (_isComplexField(value)) return;

    if (type == 'bool') {
      buffer.writeln('  bool _${camelKey}Value = false;');
    } else if (type == 'DateTime') {
      buffer.writeln('  String? _${camelKey}Value;');
      buffer.writeln(
        '  final TextEditingController _${camelKey}Controller = TextEditingController();',
      );
    } else {
      buffer.writeln(
        '  final TextEditingController _${camelKey}Controller = TextEditingController();',
      );
    }
  });

  buffer.writeln();
  buffer.writeln('  @override');
  buffer.writeln('  void initState() {');
  buffer.writeln('    super.initState();');
  buffer.writeln('    _initializeForm();');
  buffer.writeln('  }');
  buffer.writeln();
  buffer.writeln('  void _initializeForm() {');
  buffer.writeln('    if (widget.initialData != null) {');

  editableFields.forEach((key, value) {
    final camelKey = toCamel(key);
    final type = _getFieldType(value);

    if (_isComplexField(value)) return;

    if (type == 'bool') {
      buffer.writeln(
        '      _${camelKey}Value = widget.initialData!.$camelKey ?? false;',
      );
    } else if (type == 'DateTime') {
      buffer.writeln(
        '      _${camelKey}Value = widget.initialData!.$camelKey;',
      );
      buffer.writeln('      if (_${camelKey}Value != null) {');
      buffer.writeln(
        '        _${camelKey}Controller.text = _${camelKey}Value!;',
      );
      buffer.writeln('      }');
    } else {
      buffer.writeln('      if (widget.initialData!.$camelKey != null) {');
      buffer.writeln(
        '        _${camelKey}Controller.text = widget.initialData!.$camelKey.toString();',
      );
      buffer.writeln('      }');
    }
  });

  buffer.writeln('    }');
  buffer.writeln('  }');
  buffer.writeln();
  buffer.writeln('  @override');
  buffer.writeln('  void dispose() {');

  editableFields.forEach((key, value) {
    final camelKey = toCamel(key);
    final type = _getFieldType(value);

    if (type != 'bool' && !_isComplexField(value)) {
      buffer.writeln('    _${camelKey}Controller.dispose();');
    }
  });

  buffer.writeln('    super.dispose();');
  buffer.writeln('  }');
  buffer.writeln();
  buffer.writeln('  @override');
  buffer.writeln('  Widget build(BuildContext context) {');
  buffer.writeln('    return Form(');
  buffer.writeln('      key: _formKey,');
  buffer.writeln('      child: SingleChildScrollView(');
  buffer.writeln('        child: Column(');
  buffer.writeln('          mainAxisSize: MainAxisSize.min,');
  buffer.writeln('          children: [');

  editableFields.forEach((key, value) {
    final camelKey = toCamel(key);
    final label = escapeDartSingleQuoted(toTitleCase(key));
    final type = _getFieldType(value);

    if (_isComplexField(value)) return;

    if (type == 'bool') {
      buffer.writeln('            SwitchListTile(');
      buffer.writeln("              title: Text('$label'),");
      buffer.writeln('              value: _${camelKey}Value,');
      buffer.writeln('              onChanged: (value) {');
      buffer.writeln('                setState(() {');
      buffer.writeln('                  _${camelKey}Value = value;');
      buffer.writeln('                });');
      buffer.writeln('              },');
      buffer.writeln('            ),');
    } else if (type == 'DateTime') {
      buffer.writeln('            InkWell(');
      buffer.writeln(
        "              onTap: () => _selectDate(context, '$camelKey'),",
      );
      buffer.writeln('              child: InputDecorator(');
      buffer.writeln('                decoration: InputDecoration(');
      buffer.writeln("                  labelText: '$label',");
      buffer.writeln('                  border: const OutlineInputBorder(),');
      buffer.writeln(
        '                  suffixIcon: const Icon(Icons.calendar_today),',
      );
      buffer.writeln('                ),');
      buffer.writeln('                child: Text(');
      buffer.writeln('                  _${camelKey}Controller.text.isEmpty');
      buffer.writeln("                      ? 'Select Date'");
      buffer.writeln('                      : _${camelKey}Controller.text,');
      buffer.writeln('                ),');
      buffer.writeln('              ),');
      buffer.writeln('            ),');
    } else if (type == 'int' || type == 'double') {
      buffer.writeln('            AppInput(');
      buffer.writeln('              controller: _${camelKey}Controller,');
      buffer.writeln("              labelText: '$label',");
      buffer.writeln('              keyboardType: TextInputType.number,');
      buffer.writeln(
        "              validator: (value) => _validateNumberField(value, '$label', '$type'),",
      );
      buffer.writeln('            ),');
    } else {
      buffer.writeln('            AppInput(');
      buffer.writeln('              controller: _${camelKey}Controller,');
      buffer.writeln("              labelText: '$label',");
      buffer.writeln('              keyboardType: TextInputType.text,');
      buffer.writeln('              validator: (value) {');
      buffer.writeln('                if (value == null || value.isEmpty) {');
      buffer.writeln("                  return 'Please enter $label';");
      buffer.writeln('                }');
      buffer.writeln('                return null;');
      buffer.writeln('              },');
      buffer.writeln('            ),');
    }

    buffer.writeln('            const SizedBox(height: 16),');
  });

  buffer.writeln('            ElevatedButton(');
  buffer.writeln('              onPressed: _submitForm,');
  buffer.writeln("              child: const Text('Submit'),");
  buffer.writeln('            ),');
  buffer.writeln('            const SizedBox(height: 16),');
  buffer.writeln('          ],');
  buffer.writeln('        ),');
  buffer.writeln('      ),');
  buffer.writeln('    );');
  buffer.writeln('  }');
  buffer.writeln();

  // Submit method
  buffer.writeln('  void _submitForm() {');
  buffer.writeln('    if (_formKey.currentState!.validate()) {');
  buffer.writeln('      final $camelModel = ${pascalModel}Entity(');

  for (final idField in idFields) {
    final camelIdField = toCamel(idField);
    if (jsonSchema.containsKey(idField)) {
      buffer
          .writeln('        $camelIdField: widget.initialData?.$camelIdField,');
    }
  }

  editableFields.forEach((key, value) {
    final camelKey = toCamel(key);
    final type = _getFieldType(value);

    if (_isComplexField(value)) {
      if (value is List && value.isNotEmpty && value.first is! Map) {
        buffer.writeln(
          '        // Primitive list fields are preserved from initialData',
        );
      }
      buffer.writeln('        $camelKey: widget.initialData?.$camelKey,');
      return;
    }

    if (type == 'bool') {
      buffer.writeln('        $camelKey: _${camelKey}Value,');
    } else if (type == 'DateTime') {
      buffer.writeln('        $camelKey: _${camelKey}Value,');
    } else if (type == 'int') {
      buffer.writeln(
        '        $camelKey: int.tryParse(_${camelKey}Controller.text),',
      );
    } else if (type == 'double') {
      buffer.writeln(
        '        $camelKey: double.tryParse(_${camelKey}Controller.text),',
      );
    } else {
      buffer.writeln('        $camelKey: _${camelKey}Controller.text,');
    }
  });

  buffer.writeln('      );');
  buffer.writeln();
  buffer.writeln('      widget.onSubmit($camelModel);');
  buffer.writeln('    }');
  buffer.writeln('  }');
  buffer.writeln();

  // Date picker methods
  if (_hasDateTimeField(editableFields)) {
    buffer.writeln(
      '  Future<void> _selectDate(BuildContext context, String fieldName) async {',
    );
    buffer.writeln('    final DateTime? picked = await showDatePicker(');
    buffer.writeln('      context: context,');
    buffer.writeln('      initialDate: _getInitialDate(fieldName),');
    buffer.writeln('      firstDate: DateTime(2000),');
    buffer.writeln('      lastDate: DateTime(2100),');
    buffer.writeln('    );');
    buffer.writeln();
    buffer.writeln('    if (picked != null) {');
    buffer.writeln('      setState(() {');
    buffer.writeln('        switch (fieldName) {');

    editableFields.forEach((key, value) {
      final camelKey = toCamel(key);
      final type = _getFieldType(value);

      if (type == 'DateTime') {
        buffer.writeln("          case '$camelKey':");
        buffer.writeln(
          "            _${camelKey}Value = picked.toIso8601String().split('T')[0];",
        );
        buffer.writeln(
          '            _${camelKey}Controller.text = _${camelKey}Value!;',
        );
        buffer.writeln('            break;');
      }
    });

    buffer.writeln('        }');
    buffer.writeln('      });');
    buffer.writeln('    }');
    buffer.writeln('  }');
    buffer.writeln();

    buffer.writeln('  DateTime _getInitialDate(String fieldName) {');
    buffer.writeln('    switch (fieldName) {');

    editableFields.forEach((key, value) {
      final camelKey = toCamel(key);
      final type = _getFieldType(value);

      if (type == 'DateTime') {
        buffer.writeln("      case '$camelKey':");
        buffer.writeln(
          '        return _${camelKey}Value != null ? DateTime.tryParse(_${camelKey}Value!) ?? DateTime.now() : DateTime.now();',
        );
      }
    });

    buffer.writeln('      default:');
    buffer.writeln('        return DateTime.now();');
    buffer.writeln('    }');
    buffer.writeln('  }');
    buffer.writeln();
  }

  // Validation methods (emitted only when numeric fields exist)
  if (_hasNumberField(editableFields)) {
    buffer.writeln(
      '  String? _validateNumberField(String? value, String fieldName, String type) {',
    );
    buffer.writeln('    if (value == null || value.isEmpty) {');
    buffer.writeln("      return 'Please enter \$fieldName';");
    buffer.writeln('    }');
    buffer.writeln();
    buffer.writeln("    if (type == 'int' && int.tryParse(value) == null) {");
    buffer.writeln(
      "      return 'Please enter a valid integer for \$fieldName';",
    );
    buffer.writeln('    }');
    buffer.writeln();
    buffer.writeln(
      "    if (type == 'double' && double.tryParse(value) == null) {",
    );
    buffer.writeln(
      "      return '\$fieldName must be a valid number';",
    );
    buffer.writeln('    }');
    buffer.writeln();
    buffer.writeln('    return null;');
    buffer.writeln('  }');
  }

  buffer.writeln('}');

  return buffer.toString();
}

Map<String, dynamic> _getEditableFields(
  Map<String, dynamic> jsonSchema,
  Set<String> idFields,
) {
  final editableFields = <String, dynamic>{};

  jsonSchema.forEach((key, value) {
    if (!idFields.contains(key)) {
      editableFields[key] = value;
    }
  });

  return editableFields;
}

String _getFieldType(dynamic value) {
  if (value is int) {
    return 'int';
  }
  if (value is double) {
    return 'double';
  }
  if (value is bool) {
    return 'bool';
  }
  if (value is String) {
    final dateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}');
    if (dateRegex.hasMatch(value)) {
      return 'DateTime';
    }
    return 'String';
  }
  if (value is Map) {
    return 'Map';
  }
  if (value is List) {
    return 'List';
  }
  return 'String';
}

bool _isComplexField(dynamic value) {
  return value is Map || value is List;
}

bool _hasDateTimeField(Map<String, dynamic> fields) {
  return fields.values.any((value) => _getFieldType(value) == 'DateTime');
}

bool _hasNumberField(Map<String, dynamic> fields) {
  return fields.values.any((value) {
    final type = _getFieldType(value);
    return type == 'int' || type == 'double';
  });
}
