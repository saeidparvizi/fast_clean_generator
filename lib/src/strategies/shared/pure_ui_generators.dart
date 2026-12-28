import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../generators/form_generator.dart';
import '../generated_file_plan.dart';

/// Plans the shared pure-Flutter form widget for [blueprint].
///
/// The emitted widget uses callbacks only and has zero imports from `get`,
/// `flutter_bloc`, or `flutter_riverpod`.
GeneratedFilePlan planPureFormFile(FeatureBlueprint blueprint) {
  final model = blueprint.rootModel;
  final formContent = generateForm(
    className: model.className,
    feature: blueprint.featureName,
    projectName: blueprint.projectName,
    jsonSchema: model.rawData,
  );
  return GeneratedFilePlan(
    relativePath: p.join(
      blueprint.presentationDir,
      'widgets',
      '${model.snakeName}_form.dart',
    ),
    content: formContent,
    policy: FileOverwritePolicy.skipIfExists,
    createdLabel: 'Generated',
  );
}

/// Generates a pure-Flutter delete confirmation dialog using callbacks only
/// (zero `get`, `flutter_bloc`, or `flutter_riverpod` imports).
String generatePureDeleteDialog({
  required FeatureBlueprint blueprint,
}) {
  final model = blueprint.rootModel;
  final pascalModel = model.pascalName;

  return '''
import 'package:flutter/material.dart';

class Delete${pascalModel}Dialog extends StatelessWidget {
  const Delete${pascalModel}Dialog({
    required this.name,
    required this.onConfirm,
    super.key,
  });

  final String name;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(
        Icons.warning_amber_rounded,
        color: Colors.red,
        size: 40,
      ),
      title: const Text('Delete $pascalModel'),
      content: Text(
        'Are you sure you want to delete "\$name"?\\nThis action cannot be undone.',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.spaceEvenly,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            onConfirm();
            Navigator.of(context).pop();
          },
          child: const Text('Delete'),
        ),
      ],
    );
  }
}

Future<void> showDelete${pascalModel}Dialog(
  BuildContext context, {
  required String name,
  required VoidCallback onConfirm,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Delete${pascalModel}Dialog(
      name: name,
      onConfirm: onConfirm,
    ),
  );
}
''';
}

/// Plans the pure-Flutter delete confirmation dialog file for [blueprint].
GeneratedFilePlan planPureDeleteDialogFile(FeatureBlueprint blueprint) {
  final model = blueprint.rootModel;
  return GeneratedFilePlan(
    relativePath: p.join(
      blueprint.presentationDir,
      'widgets',
      'delete_${model.snakeName}_dialog.dart',
    ),
    content: generatePureDeleteDialog(blueprint: blueprint),
    policy: FileOverwritePolicy.skipIfExists,
    createdLabel: 'Generated',
  );
}

/// Generates state-agnostic `core/utils/utils.dart` using `ScaffoldMessenger`.
String generatePureUtils() => '''
import 'package:flutter/material.dart';

class Utils {
  Utils._();

  static void showMessage(
    BuildContext context, {
    required String message,
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }
}
''';

/// Generates state-agnostic `core/translations/en_us.dart` string constants.
String generatePureStrings() => '''
const Map<String, String> enUs = {
  'app_title': 'Flutter Clean Arch',
  'success': 'Success',
  'error': 'Error',
  'cancel': 'Cancel',
  'delete': 'Delete',
  'submit': 'Submit',
};
''';
