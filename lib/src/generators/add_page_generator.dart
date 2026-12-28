import '../helpers/naming_helpers.dart';

/// Generates the add-item screen widget for [className] in [feature].
String generateAddScreen({
  required String className,
  required String feature,
  required String projectName,
}) {
  final pascalModel = toPascal(className);
  final camelModel = toCamel(className);
  final pluralPascalModel = pluralize(pascalModel);
  final snakeModel = toSnakeFromName(className);
  final pluralSnakeModel = toSnakeFromName(pluralPascalModel);

  final buffer = StringBuffer();

  // Imports
  buffer.writeln("import 'package:flutter/material.dart';");
  buffer.writeln("import 'package:get/get.dart';");
  buffer.writeln("import 'package:$projectName/core/widgets/appbar.dart';");
  buffer.writeln(
    "import 'package:$projectName/features/$feature/presentation/controllers/${pluralSnakeModel}_controller.dart';",
  );
  buffer.writeln(
    "import 'package:$projectName/features/$feature/presentation/widgets/${snakeModel}_form.dart';",
  );
  buffer.writeln();

  // Class definition
  buffer.writeln('class Add${pascalModel}Screen extends StatelessWidget {');
  buffer.writeln('  const Add${pascalModel}Screen({super.key});');
  buffer.writeln();

  buffer.writeln('  @override');
  buffer.writeln('  Widget build(BuildContext context) {');
  buffer.writeln('    return Scaffold(');
  buffer.writeln('      appBar: AppAppbar(');
  buffer.writeln("        title: 'Add $pascalModel',");
  buffer.writeln('        leading: IconButton(');
  buffer.writeln('          icon: const Icon(Icons.arrow_back),');
  buffer.writeln('          onPressed: () => Get.back(),');
  buffer.writeln('        ),');
  buffer.writeln('      ),');
  buffer.writeln('      body: Padding(');
  buffer.writeln('        padding: const EdgeInsets.all(16.0),');
  buffer.writeln('        child: ${pascalModel}Form(');
  buffer.writeln(
    '          onSubmit: ($camelModel) => Get.find<${pluralPascalModel}Controller>().add$pascalModel($camelModel),',
  );
  buffer.writeln('        ),');
  buffer.writeln('      ),');
  buffer.writeln('    );');
  buffer.writeln('  }');
  buffer.writeln('}');

  return buffer.toString();
}
