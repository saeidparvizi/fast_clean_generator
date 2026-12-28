import '../helpers/naming_helpers.dart';

/// Generates the list screen widget for [className] in [feature].
String generateListScreen({
  required String className,
  required String feature,
  required String projectName,
  required List<String> crudMethods,
  required Map<String, dynamic> jsonSchema,
}) {
  final pascalModel = toPascal(className);
  final camelModel = toCamel(className);
  final snakeModel = toSnakeFromName(className);
  final pluralPascalModel = pluralize(pascalModel);
  final pluralSnakeModel = toSnakeFromName(pluralPascalModel);

  final idField = identifyIdField(jsonSchema, className);
  final camelIdField = toCamel(idField);

  final buffer = StringBuffer();

  // Imports for list screen
  buffer.writeln("import 'package:flutter/material.dart';");
  buffer.writeln("import 'package:get/get.dart';");
  buffer.writeln("import 'package:$projectName/core/widgets/appbar.dart';");
  buffer.writeln(
    "import 'package:$projectName/features/$feature/presentation/controllers/${pluralSnakeModel}_controller.dart';",
  );
  if (crudMethods.contains('add') ||
      crudMethods.contains('get') ||
      crudMethods.contains('update')) {
    buffer.writeln("import 'package:$projectName/core/routes/app_pages.dart';");
  }
  if (crudMethods.contains('delete')) {
    buffer.writeln(
      "import 'package:$projectName/features/$feature/presentation/widgets/delete_${snakeModel}_dialog.dart';",
    );
  }

  buffer.writeln();

  // Class definition for list screen
  buffer.writeln(
    'class ${pluralPascalModel}Screen extends GetView<${pluralPascalModel}Controller> {',
  );
  buffer.writeln('  const ${pluralPascalModel}Screen({super.key});');
  buffer.writeln();

  buffer.writeln('  @override');
  buffer.writeln('  Widget build(BuildContext context) {');
  buffer.writeln('    return Scaffold(');
  buffer.writeln('      appBar: AppAppbar(');
  buffer.writeln("        title: '$pluralPascalModel',");

  if (crudMethods.contains('add')) {
    buffer.writeln('        actions: [');
    buffer.writeln('          IconButton(');
    buffer.writeln('            icon: const Icon(Icons.add),');
    buffer.writeln(
      '            onPressed: () => Get.toNamed(AppRoutes.${camelModel}Add),',
    );
    buffer.writeln('          ),');
    buffer.writeln('        ],');
  } else {
    buffer.writeln('        actions: const [],');
  }

  buffer.writeln('      ),');
  buffer.writeln('      body: GetBuilder<${pluralPascalModel}Controller>(');
  buffer.writeln('        builder: (controller) {');
  buffer.writeln(
    '          if (controller.isLoading.value && controller.$pluralSnakeModel.isEmpty) {',
  );
  buffer.writeln(
    '            return const Center(child: CircularProgressIndicator());',
  );
  buffer.writeln('          }');
  buffer.writeln();
  buffer.writeln('          if (controller.error.value.isNotEmpty) {');
  buffer.writeln('            return Center(');
  buffer.writeln('              child: Text(controller.error.value),');
  buffer.writeln('            );');
  buffer.writeln('          }');
  buffer.writeln();
  buffer.writeln('          return ListView.builder(');
  buffer.writeln('            padding: const EdgeInsets.all(8),');
  buffer.writeln('            itemCount: controller.$pluralSnakeModel.length,');
  buffer.writeln('            itemBuilder: (context, index) {');
  buffer.writeln(
    '              final $camelModel = controller.$pluralSnakeModel[index];',
  );
  buffer.writeln('              return Card(');
  buffer.writeln('                elevation: 2,');
  buffer.writeln(
    '                margin: const EdgeInsets.symmetric(vertical: 4),',
  );
  buffer.writeln('                child: ListTile(');
  buffer.writeln(
    "                  title: Text('#\${$camelModel.$camelIdField}'),",
  );
  buffer.writeln('                  subtitle: Text($camelModel.toString()),');
  buffer.writeln('                  trailing: Row(');
  buffer.writeln('                    mainAxisSize: MainAxisSize.min,');
  buffer.writeln('                    children: [');

  if (crudMethods.contains('get')) {
    buffer.writeln('                      IconButton(');
    buffer.writeln(
      '                        icon: const Icon(Icons.visibility),',
    );
    buffer.writeln(
      "                        onPressed: () => Get.toNamed(AppRoutes.$camelModel, parameters: {'id': $camelModel.$camelIdField.toString()}),",
    );
    buffer.writeln('                      ),');
  }

  if (crudMethods.contains('update')) {
    buffer.writeln('                      IconButton(');
    buffer.writeln('                        icon: const Icon(Icons.edit),');
    buffer.writeln(
      "                        onPressed: () => Get.toNamed(AppRoutes.${camelModel}Edit, parameters: {'id': $camelModel.$camelIdField.toString()}),",
    );
    buffer.writeln('                      ),');
  }

  if (crudMethods.contains('delete')) {
    buffer.writeln('                      IconButton(');
    buffer.writeln(
      '                        icon: const Icon(Icons.delete, color: Colors.red),',
    );
    buffer.writeln(
      '                        onPressed: () => showDelete${pascalModel}Dialog(context, $camelModel.$camelIdField, $camelModel.toString()),',
    );
    buffer.writeln('                      ),');
  }

  buffer.writeln('                    ],');
  buffer.writeln('                  ),');
  buffer.writeln('                ),');
  buffer.writeln('              );');
  buffer.writeln('            },');
  buffer.writeln('          );');
  buffer.writeln('        },');
  buffer.writeln('      ),');
  buffer.writeln('    );');
  buffer.writeln('  }');
  buffer.writeln('}');

  return buffer.toString();
}

/// Generates the single-item detail screen widget for [className] in [feature].
String generateSingleScreen({
  required String className,
  required String feature,
  required String projectName,
  required List<String> crudMethods,
  required Map<String, dynamic> jsonSchema,
}) {
  final pascalModel = toPascal(className);
  final camelModel = toCamel(className);
  final snakeModel = toSnakeFromName(className);

  final buffer = StringBuffer();

  // Imports for single screen
  buffer.writeln("import 'package:flutter/material.dart';");
  buffer.writeln("import 'package:get/get.dart';");
  buffer.writeln("import 'package:$projectName/core/widgets/appbar.dart';");
  buffer.writeln(
    "import 'package:$projectName/features/$feature/presentation/controllers/${snakeModel}_controller.dart';",
  );

  if (crudMethods.contains('update')) {
    buffer.writeln("import 'package:$projectName/core/routes/app_pages.dart';");
  }

  buffer.writeln();

  // Class definition for single screen
  buffer.writeln(
    'class ${pascalModel}Screen extends GetView<${pascalModel}Controller> {',
  );
  buffer.writeln('  const ${pascalModel}Screen({super.key});');
  buffer.writeln();

  buffer.writeln('  @override');
  buffer.writeln('  Widget build(BuildContext context) {');
  buffer.writeln('    return Scaffold(');
  buffer.writeln('      appBar: AppAppbar(');
  buffer.writeln("        title: '$pascalModel Details',");
  buffer.writeln('        leading: IconButton(');
  buffer.writeln('          icon: const Icon(Icons.arrow_back),');
  buffer.writeln('          onPressed: () => Get.back(),');
  buffer.writeln('        ),');

  if (crudMethods.contains('update')) {
    buffer.writeln('        actions: [');
    buffer.writeln('          IconButton(');
    buffer.writeln('            icon: const Icon(Icons.edit),');
    buffer.writeln('            onPressed: () => Get.toNamed(');
    buffer.writeln('              AppRoutes.${camelModel}Edit,');
    buffer.writeln(
      "              arguments: {'$snakeModel': Get.find<${pascalModel}Controller>().item},",
    );
    buffer.writeln('            ),');
    buffer.writeln('          ),');
    buffer.writeln('        ],');
  }

  buffer.writeln('      ),');
  buffer.writeln('      body: GetBuilder<${pascalModel}Controller>(');
  buffer.writeln('        builder: (controller) {');
  buffer.writeln(
    '          if (controller.isLoading.value && controller.item == null) {',
  );
  buffer.writeln(
    '            return const Center(child: CircularProgressIndicator());',
  );
  buffer.writeln('          }');
  buffer.writeln();
  buffer.writeln('          if (controller.error.value.isNotEmpty) {');
  buffer.writeln('            return Center(');
  buffer.writeln('              child: Text(controller.error.value),');
  buffer.writeln('            );');
  buffer.writeln('          }');
  buffer.writeln();
  buffer.writeln('          final ${camelModel}Data = controller.item;');
  buffer.writeln('          if (${camelModel}Data == null) {');
  buffer.writeln(
    "            return const Center(child: Text('$pascalModel not found'));",
  );
  buffer.writeln('          }');
  buffer.writeln();
  buffer.writeln('          return SingleChildScrollView(');
  buffer.writeln('            padding: const EdgeInsets.all(16.0),');
  buffer.writeln('            child: Column(');
  buffer.writeln('              crossAxisAlignment: CrossAxisAlignment.start,');
  buffer.writeln('              children: [');

  jsonSchema.forEach((key, value) {
    final camelKey = toCamel(key);
    final title = escapeDartSingleQuoted(toTitleCase(key));

    buffer.writeln(
      '                _buildDetailRow(\'$title\', ${camelModel}Data.$camelKey?.toString() ?? "N/A"),',
    );
  });

  buffer.writeln('              ],');
  buffer.writeln('            ),');
  buffer.writeln('          );');
  buffer.writeln('        },');
  buffer.writeln('      ),');
  buffer.writeln('    );');
  buffer.writeln('  }');
  buffer.writeln();
  buffer.writeln('  Widget _buildDetailRow(String label, String value) {');
  buffer.writeln('    return Padding(');
  buffer.writeln('      padding: const EdgeInsets.symmetric(vertical: 8.0),');
  buffer.writeln('      child: Row(');
  buffer.writeln('        crossAxisAlignment: CrossAxisAlignment.start,');
  buffer.writeln('        children: [');
  buffer.writeln(
    "          Text('\$label: ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),",
  );
  buffer.writeln(
    '          Expanded(child: Text(value, style: const TextStyle(fontSize: 16))),',
  );
  buffer.writeln('        ],');
  buffer.writeln('      ),');
  buffer.writeln('    );');
  buffer.writeln('  }');
  buffer.writeln('}');

  return buffer.toString();
}
