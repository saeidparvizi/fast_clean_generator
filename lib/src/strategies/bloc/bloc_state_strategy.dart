import 'package:path/path.dart' as p;

import '../../blueprint/feature_blueprint.dart';
import '../../blueprint/stack_config.dart';
import '../../helpers/file_helpers.dart';
import '../generated_file_plan.dart';
import '../shared/pure_ui_generators.dart';
import '../state_strategy.dart';
import 'get_it_di_generator.dart';

/// `flutter_bloc` state-management strategy supporting both Dart 3 `sealed`
/// `Bloc<Event, State>` and lightweight `Cubit<State>` variants with `get_it`.
class BlocStateStrategy implements StateManagementStrategy {
  /// Creates a [BlocStateStrategy].
  const BlocStateStrategy();

  @override
  StateType get type => StateType.bloc;

  @override
  Map<String, String> get requiredDependencies => const <String, String>{
        'flutter_bloc': '^8.1.6',
        'get_it': '^7.7.0',
      };

  @override
  List<String> get coreDirectories => <String>[
        p.join('lib', 'core', 'data', 'network'),
        p.join('lib', 'core', 'di'),
        p.join('lib', 'core', 'exceptions'),
        p.join('lib', 'core', 'helpers'),
        p.join('lib', 'core', 'routes'),
        p.join('lib', 'core', 'use_case'),
        p.join('lib', 'core', 'utils'),
        p.join('lib', 'core', 'widgets'),
        p.join('lib', 'core', 'theme'),
        p.join('lib', 'core', 'translations'),
        p.join('lib', 'features'),
      ];

  @override
  Map<String, String> planCoreFiles({required StackConfig stack}) =>
      <String, String>{
        p.join('lib', 'core', 'di', 'injection_container.dart'):
            buildCoreInjectionContainer(),
        p.join('lib', 'core', 'utils', 'utils.dart'): generatePureUtils(),
        p.join('lib', 'core', 'translations', 'en_us.dart'):
            generatePureStrings(),
      };

  @override
  String planMainDart({required StackConfig stack}) => '''
import 'package:flutter/material.dart';
import 'core/di/injection_container.dart';
import 'core/routes/app_router.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDependencies();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Flutter Clean Arch',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: AppRouter.router,
      debugShowCheckedModeBanner: false,
    );
  }
}
''';

  @override
  List<GeneratedFilePlan> planStateAndDiFiles(FeatureBlueprint blueprint) {
    final plans = <GeneratedFilePlan>[];
    final isCubit = blueprint.stack.effectiveBlocStyle == BlocStyle.cubit;
    final dirName = isCubit ? 'cubit' : 'bloc';
    final model = blueprint.rootModel;

    if (blueprint.options.generateController) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            dirName,
            '${model.snakeName}_state.dart',
          ),
          content: _generateStateFile(blueprint, isCubit: isCubit),
          policy: FileOverwritePolicy.skipIfExists,
        ),
      );

      if (!isCubit) {
        plans.add(
          GeneratedFilePlan.merge(
            relativePath: p.join(
              blueprint.presentationDir,
              dirName,
              '${model.snakeName}_event.dart',
            ),
            builder: (existing) => _mergeEventFile(
              existingContent: existing ?? '',
              blueprint: blueprint,
            ),
            policy: FileOverwritePolicy.mergeable,
          ),
        );
        plans.add(
          GeneratedFilePlan.merge(
            relativePath: p.join(
              blueprint.presentationDir,
              dirName,
              '${model.snakeName}_bloc.dart',
            ),
            builder: (existing) => _mergeBlocFile(
              existingContent: existing ?? '',
              blueprint: blueprint,
            ),
            policy: FileOverwritePolicy.mergeable,
          ),
        );
      } else {
        plans.add(
          GeneratedFilePlan.merge(
            relativePath: p.join(
              blueprint.presentationDir,
              dirName,
              '${model.snakeName}_cubit.dart',
            ),
            builder: (existing) => _mergeCubitFile(
              existingContent: existing ?? '',
              blueprint: blueprint,
            ),
            policy: FileOverwritePolicy.mergeable,
          ),
        );
      }
    }

    if (blueprint.options.generateBindings) {
      plans.addAll(planGetItDiFiles(blueprint));
    }

    return plans;
  }

  @override
  List<GeneratedFilePlan> planPageFiles(FeatureBlueprint blueprint) {
    final plans = <GeneratedFilePlan>[];
    if (!blueprint.options.generatePage) {
      return plans;
    }

    final model = blueprint.rootModel;
    if (blueprint.hasList) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            '${model.pluralSnakeName}_screen.dart',
          ),
          content: _generateListScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasGet) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            '${model.snakeName}_screen.dart',
          ),
          content: _generateDetailScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasAdd) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            'add_${model.snakeName}_screen.dart',
          ),
          content: _generateAddScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasUpdate) {
      plans.add(
        GeneratedFilePlan(
          relativePath: p.join(
            blueprint.presentationDir,
            'pages',
            'edit_${model.snakeName}_screen.dart',
          ),
          content: _generateEditScreen(blueprint),
        ),
      );
    }
    if (blueprint.hasDelete) {
      plans.add(planPureDeleteDialogFile(blueprint));
    }

    return plans;
  }

  @override
  String buildAiSkillGuidance() => '''
- **Presentation (BLoC / Cubit)** (`presentation/bloc` or `presentation/cubit`, `presentation/di`, `presentation/pages`, `presentation/widgets`): Canonical `part` / `part of` layout with Dart 3 `sealed class` Events and States extending `Equatable` inside `*_bloc.dart` / `*_cubit.dart`, `BlocProvider` + `BlocConsumer` screens with exhaustive `switch (state)` rendering, conditional `context.push<bool>` list reloads, pure callback-based forms/dialogs, and `get_it` registration in `*_injection.dart` wired into `lib/core/di/injection_container.dart`.
- **Routes (`go_router`)** (`routes/*_routes.dart`, `lib/core/routes/app_routes.dart`, `lib/core/routes/app_router.dart`): Feature `List<RouteBase>` lists spread into `AppRouter.router` with `AppRoutes` constants (`context.push` / `context.pop`).
- **Stack Rules**: Never introduce `package:get/` imports in BLoC/Cubit projects. Use `--bloc-style=cubit` when the project uses Cubit.''';

  String _generateStateFile(
    FeatureBlueprint blueprint, {
    required bool isCubit,
  }) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;
    final hostFile = '${model.snakeName}_${isCubit ? 'cubit' : 'bloc'}.dart';

    return '''
part of '$hostFile';

sealed class ${pascal}State extends Equatable {
  const ${pascal}State();

  @override
  List<Object?> get props => const [];
}

final class ${pascal}Initial extends ${pascal}State {
  const ${pascal}Initial();
}

final class ${pascal}Loading extends ${pascal}State {
  const ${pascal}Loading();
}

final class ${pluralPascal}Loaded extends ${pascal}State {
  const ${pluralPascal}Loaded(this.items);

  final List<${pascal}Entity> items;

  @override
  List<Object?> get props => [items];
}

final class ${pascal}Loaded extends ${pascal}State {
  const ${pascal}Loaded(this.item);

  final ${pascal}Entity item;

  @override
  List<Object?> get props => [item];
}

final class ${pascal}ActionSuccess extends ${pascal}State {
  const ${pascal}ActionSuccess(this.message, {this.item});

  final String message;
  final ${pascal}Entity? item;

  @override
  List<Object?> get props => [message, item];
}

final class ${pascal}Error extends ${pascal}State {
  const ${pascal}Error(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}
''';
  }

  String _mergeEventFile({
    required String existingContent,
    required FeatureBlueprint blueprint,
  }) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;

    var src = existingContent.trim().isEmpty
        ? '''
part of '${model.snakeName}_bloc.dart';

sealed class ${pascal}Event extends Equatable {
  const ${pascal}Event();

  @override
  List<Object?> get props => const [];
}
'''
        : existingContent;

    final events = <({String className, String code})>[
      if (blueprint.hasList)
        (
          className: 'Load${pluralPascal}Event',
          code: '''
final class Load${pluralPascal}Event extends ${pascal}Event {
  const Load${pluralPascal}Event();
}''',
        ),
      if (blueprint.hasGet)
        (
          className: 'Load${pascal}Event',
          code: '''
final class Load${pascal}Event extends ${pascal}Event {
  const Load${pascal}Event(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}''',
        ),
      if (blueprint.hasAdd)
        (
          className: 'Add${pascal}Event',
          code: '''
final class Add${pascal}Event extends ${pascal}Event {
  const Add${pascal}Event(this.item);

  final ${pascal}Entity item;

  @override
  List<Object?> get props => [item];
}''',
        ),
      if (blueprint.hasUpdate)
        (
          className: 'Update${pascal}Event',
          code: '''
final class Update${pascal}Event extends ${pascal}Event {
  const Update${pascal}Event(this.item);

  final ${pascal}Entity item;

  @override
  List<Object?> get props => [item];
}''',
        ),
      if (blueprint.hasDelete)
        (
          className: 'Delete${pascal}Event',
          code: '''
final class Delete${pascal}Event extends ${pascal}Event {
  const Delete${pascal}Event(this.id);

  final dynamic id;

  @override
  List<Object?> get props => [id];
}''',
        ),
    ];

    for (final event in events) {
      if (!RegExp('class\\s+${RegExp.escape(event.className)}\\b')
          .hasMatch(src)) {
        src = '${src.trimRight()}\n\n${event.code}\n';
      }
    }

    return src;
  }

  String _mergeBlocFile({
    required String existingContent,
    required FeatureBlueprint blueprint,
  }) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;

    final useCases = _collectUseCaseSpecs(blueprint);

    final header = StringBuffer()
      ..writeln("import 'package:equatable/equatable.dart';")
      ..writeln("import 'package:flutter_bloc/flutter_bloc.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
      );
    if (blueprint.hasAdd || blueprint.hasUpdate) {
      header.writeln(
        "import 'package:$projectName/features/$feature/data/models/${model.snakeName}_model.dart';",
      );
    }
    for (final uc in useCases) {
      header.writeln(
        "import 'package:$projectName/features/$feature/domain/usecases/${uc.fileName}';",
      );
    }
    header
      ..writeln()
      ..writeln("part '${model.snakeName}_event.dart';")
      ..writeln("part '${model.snakeName}_state.dart';")
      ..writeln()
      ..writeln(
          'class ${pascal}Bloc extends Bloc<${pascal}Event, ${pascal}State> {')
      ..writeln('  ${pascal}Bloc({');
    for (final uc in useCases) {
      header.writeln('    required this.${uc.fieldName},');
    }
    header.writeln('  }) : super(const ${pascal}Initial()) {');
    for (final uc in useCases) {
      header.writeln('    on<${uc.eventName}>(${uc.handlerName});');
    }
    header
      ..writeln('  }')
      ..writeln();
    for (final uc in useCases) {
      header.writeln('  final ${uc.className} ${uc.fieldName};');
    }
    header.writeln();
    for (final uc in useCases) {
      header.writeln(_buildBlocHandler(uc, blueprint));
    }
    header.writeln('}');

    if (existingContent.trim().isEmpty) {
      return header.toString();
    }

    // Incremental merge when adding CRUD ops to an existing Bloc.
    var src = existingContent;
    src = ensureImportOnce(src, "import 'package:equatable/equatable.dart';");
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
    );
    if (blueprint.hasAdd || blueprint.hasUpdate) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/data/models/${model.snakeName}_model.dart';",
      );
    }
    for (final uc in useCases) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/domain/usecases/${uc.fileName}';",
      );
    }
    src = _ensurePartDirective(src, "part '${model.snakeName}_event.dart';");
    src = _ensurePartDirective(src, "part '${model.snakeName}_state.dart';");

    final ctorPattern = RegExp(
      '${RegExp.escape(pascal)}Bloc\\s*\\(\\s*\\{([\\s\\S]*?)\\}\\s*\\)',
    );
    src = src.replaceFirstMapped(ctorPattern, (m) {
      final merged = m
          .group(1)!
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet();
      for (final uc in useCases) {
        merged.add('required this.${uc.fieldName}');
      }
      return '${pascal}Bloc({${merged.join(', ')}})';
    });

    for (final uc in useCases) {
      if (!src.contains('final ${uc.className} ${uc.fieldName};')) {
        final superMatch =
            RegExp(r':\s*super\((?:const\s+)?[A-Za-z0-9_]+\(\)\)\s*\{[^{}]*\}')
                .firstMatch(src);
        if (superMatch != null) {
          src =
              '${src.substring(0, superMatch.end)}\n\n  final ${uc.className} ${uc.fieldName};${src.substring(superMatch.end)}';
        }
      }
      if (!src.contains('on<${uc.eventName}>')) {
        final superBodyStart =
            RegExp(r':\s*super\((?:const\s+)?[A-Za-z0-9_]+\(\)\)\s*\{')
                .firstMatch(src);
        if (superBodyStart != null) {
          src =
              '${src.substring(0, superBodyStart.end)}\n    on<${uc.eventName}>(${uc.handlerName});${src.substring(superBodyStart.end)}';
        }
      }
      if (!RegExp('\\b${RegExp.escape(uc.handlerName)}\\s*\\(').hasMatch(src)) {
        final endBrace = src.lastIndexOf('}');
        if (endBrace != -1) {
          src =
              '${src.substring(0, endBrace)}\n${_buildBlocHandler(uc, blueprint)}}\n';
        }
      }
    }

    return src;
  }

  String _mergeCubitFile({
    required String existingContent,
    required FeatureBlueprint blueprint,
  }) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;

    final useCases = _collectUseCaseSpecs(blueprint);

    if (existingContent.trim().isEmpty) {
      final b = StringBuffer()
        ..writeln("import 'package:equatable/equatable.dart';")
        ..writeln("import 'package:flutter_bloc/flutter_bloc.dart';")
        ..writeln(
          "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
        );
      if (blueprint.hasAdd || blueprint.hasUpdate) {
        b.writeln(
          "import 'package:$projectName/features/$feature/data/models/${model.snakeName}_model.dart';",
        );
      }
      for (final uc in useCases) {
        b.writeln(
          "import 'package:$projectName/features/$feature/domain/usecases/${uc.fileName}';",
        );
      }
      b
        ..writeln()
        ..writeln("part '${model.snakeName}_state.dart';")
        ..writeln()
        ..writeln('class ${pascal}Cubit extends Cubit<${pascal}State> {')
        ..writeln('  ${pascal}Cubit({');
      for (final uc in useCases) {
        b.writeln('    required this.${uc.fieldName},');
      }
      b
        ..writeln('  }) : super(const ${pascal}Initial());')
        ..writeln();
      for (final uc in useCases) {
        b.writeln('  final ${uc.className} ${uc.fieldName};');
      }
      b.writeln();
      for (final uc in useCases) {
        b.writeln(_buildCubitMethod(uc, blueprint));
      }
      b.writeln('}');
      return b.toString();
    }

    var src = existingContent;
    src = ensureImportOnce(src, "import 'package:equatable/equatable.dart';");
    src = ensureImportOnce(
      src,
      "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
    );
    if (blueprint.hasAdd || blueprint.hasUpdate) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/data/models/${model.snakeName}_model.dart';",
      );
    }
    for (final uc in useCases) {
      src = ensureImportOnce(
        src,
        "import 'package:$projectName/features/$feature/domain/usecases/${uc.fileName}';",
      );
    }
    src = _ensurePartDirective(src, "part '${model.snakeName}_state.dart';");

    final ctorPattern = RegExp(
      '${RegExp.escape(pascal)}Cubit\\s*\\(\\s*\\{([\\s\\S]*?)\\}\\s*\\)',
    );
    src = src.replaceFirstMapped(ctorPattern, (m) {
      final merged = m
          .group(1)!
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet();
      for (final uc in useCases) {
        merged.add('required this.${uc.fieldName}');
      }
      return '${pascal}Cubit({${merged.join(', ')}})';
    });

    for (final uc in useCases) {
      if (!src.contains('final ${uc.className} ${uc.fieldName};')) {
        final superMatch =
            RegExp(r':\s*super\((?:const\s+)?[A-Za-z0-9_]+\(\)\)\s*;')
                .firstMatch(src);
        if (superMatch != null) {
          src =
              '${src.substring(0, superMatch.end)}\n\n  final ${uc.className} ${uc.fieldName};${src.substring(superMatch.end)}';
        }
      }
      if (!RegExp('\\b${RegExp.escape(uc.cubitMethodName)}\\s*\\(')
          .hasMatch(src)) {
        final endBrace = src.lastIndexOf('}');
        if (endBrace != -1) {
          src =
              '${src.substring(0, endBrace)}\n${_buildCubitMethod(uc, blueprint)}}\n';
        }
      }
    }

    return src;
  }

  List<_BlocUseCaseSpec> _collectUseCaseSpecs(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;
    final pluralCamel = model.pluralCamelName;

    return <_BlocUseCaseSpec>[
      if (blueprint.hasList)
        _BlocUseCaseSpec(
          crud: 'list',
          className: '${pluralPascal}UseCase',
          fieldName: '${pluralCamel}UseCase',
          fileName: '${model.pluralSnakeName}_usecase.dart',
          eventName: 'Load${pluralPascal}Event',
          handlerName: '_onLoad$pluralPascal',
          cubitMethodName: 'load$pluralPascal',
        ),
      if (blueprint.hasGet)
        _BlocUseCaseSpec(
          crud: 'get',
          className: 'Get${pascal}UseCase',
          fieldName: 'get${pascal}UseCase',
          fileName: 'get_${model.snakeName}_usecase.dart',
          eventName: 'Load${pascal}Event',
          handlerName: '_onLoad$pascal',
          cubitMethodName: 'get$pascal',
        ),
      if (blueprint.hasAdd)
        _BlocUseCaseSpec(
          crud: 'add',
          className: 'Add${pascal}UseCase',
          fieldName: 'add${pascal}UseCase',
          fileName: 'add_${model.snakeName}_usecase.dart',
          eventName: 'Add${pascal}Event',
          handlerName: '_onAdd$pascal',
          cubitMethodName: 'add$pascal',
        ),
      if (blueprint.hasUpdate)
        _BlocUseCaseSpec(
          crud: 'update',
          className: 'Update${pascal}UseCase',
          fieldName: 'update${pascal}UseCase',
          fileName: 'update_${model.snakeName}_usecase.dart',
          eventName: 'Update${pascal}Event',
          handlerName: '_onUpdate$pascal',
          cubitMethodName: 'update$pascal',
        ),
      if (blueprint.hasDelete)
        _BlocUseCaseSpec(
          crud: 'delete',
          className: 'Delete${pascal}UseCase',
          fieldName: 'delete${pascal}UseCase',
          fileName: 'delete_${model.snakeName}_usecase.dart',
          eventName: 'Delete${pascal}Event',
          handlerName: '_onDelete$pascal',
          cubitMethodName: 'delete$pascal',
        ),
    ];
  }

  String _buildBlocHandler(_BlocUseCaseSpec uc, FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;

    switch (uc.crud) {
      case 'list':
        return '''
  Future<void> ${uc.handlerName}(
    ${uc.eventName} event,
    Emitter<${pascal}State> emit,
  ) async {
    emit(const ${pascal}Loading());
    final result = await ${uc.fieldName}(const {});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (items) => emit(${pluralPascal}Loaded(items)),
    );
  }
''';
      case 'get':
        return '''
  Future<void> ${uc.handlerName}(
    ${uc.eventName} event,
    Emitter<${pascal}State> emit,
  ) async {
    emit(const ${pascal}Loading());
    final result = await ${uc.fieldName}({'id': event.id});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (item) => emit(${pascal}Loaded(item)),
    );
  }
''';
      case 'add':
        return '''
  Future<void> ${uc.handlerName}(
    ${uc.eventName} event,
    Emitter<${pascal}State> emit,
  ) async {
    emit(const ${pascal}Loading());
    final payload = ${pascal}Model.fromEntity(event.item).toJson();
    final result = await ${uc.fieldName}({'${model.camelName}': payload});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (item) => emit(${pascal}ActionSuccess('$pascal added successfully', item: item)),
    );
  }
''';
      case 'update':
        return '''
  Future<void> ${uc.handlerName}(
    ${uc.eventName} event,
    Emitter<${pascal}State> emit,
  ) async {
    emit(const ${pascal}Loading());
    final payload = ${pascal}Model.fromEntity(event.item).toJson();
    final result = await ${uc.fieldName}({'${model.camelName}': payload});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (item) => emit(${pascal}ActionSuccess('$pascal updated successfully', item: item)),
    );
  }
''';
      case 'delete':
        return '''
  Future<void> ${uc.handlerName}(
    ${uc.eventName} event,
    Emitter<${pascal}State> emit,
  ) async {
    emit(const ${pascal}Loading());
    final result = await ${uc.fieldName}({'id': event.id});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (_) => emit(const ${pascal}ActionSuccess('$pascal deleted successfully')),
    );
  }
''';
      default:
        return '';
    }
  }

  String _buildCubitMethod(_BlocUseCaseSpec uc, FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final pluralPascal = model.pluralPascalName;

    switch (uc.crud) {
      case 'list':
        return '''
  Future<void> ${uc.cubitMethodName}() async {
    emit(const ${pascal}Loading());
    final result = await ${uc.fieldName}(const {});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (items) => emit(${pluralPascal}Loaded(items)),
    );
  }
''';
      case 'get':
        return '''
  Future<void> ${uc.cubitMethodName}(String id) async {
    emit(const ${pascal}Loading());
    final result = await ${uc.fieldName}({'id': id});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (item) => emit(${pascal}Loaded(item)),
    );
  }
''';
      case 'add':
        return '''
  Future<void> ${uc.cubitMethodName}(${pascal}Entity item) async {
    emit(const ${pascal}Loading());
    final payload = ${pascal}Model.fromEntity(item).toJson();
    final result = await ${uc.fieldName}({'${model.camelName}': payload});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (created) => emit(${pascal}ActionSuccess('$pascal added successfully', item: created)),
    );
  }
''';
      case 'update':
        return '''
  Future<void> ${uc.cubitMethodName}(${pascal}Entity item) async {
    emit(const ${pascal}Loading());
    final payload = ${pascal}Model.fromEntity(item).toJson();
    final result = await ${uc.fieldName}({'${model.camelName}': payload});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (updated) => emit(${pascal}ActionSuccess('$pascal updated successfully', item: updated)),
    );
  }
''';
      case 'delete':
        return '''
  Future<void> ${uc.cubitMethodName}(dynamic id) async {
    emit(const ${pascal}Loading());
    final result = await ${uc.fieldName}({'id': id});
    result.fold(
      (failure) => emit(${pascal}Error(failure.message)),
      (_) => emit(const ${pascal}ActionSuccess('$pascal deleted successfully')),
    );
  }
''';
      default:
        return '';
    }
  }

  String _generateListScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final pluralPascal = model.pluralPascalName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final isCubit = blueprint.stack.effectiveBlocStyle == BlocStyle.cubit;
    final holderDir = isCubit ? 'cubit' : 'bloc';
    final holderFile = '${model.snakeName}_${isCubit ? 'cubit' : 'bloc'}.dart';
    final holderClass = '$pascal${isCubit ? 'Cubit' : 'Bloc'}';
    final loadExpr = isCubit
        ? '..load$pluralPascal()'
        : '..add(const Load${pluralPascal}Event())';
    final reloadStmt = isCubit
        ? 'context.read<$holderClass>().load$pluralPascal();'
        : 'context.read<$holderClass>().add(const Load${pluralPascal}Event());';
    final deleteCall = isCubit
        ? 'context.read<$holderClass>().delete$pascal($camel.${model.idFieldName})'
        : 'context.read<$holderClass>().add(Delete${pascal}Event($camel.${model.idFieldName}))';

    final b = StringBuffer()
      ..writeln("import 'package:flutter/material.dart';")
      ..writeln("import 'package:flutter_bloc/flutter_bloc.dart';");
    if (blueprint.hasAdd || blueprint.hasGet || blueprint.hasUpdate) {
      b.writeln("import 'package:go_router/go_router.dart';");
      b.writeln("import 'package:$projectName/core/routes/app_routes.dart';");
    }
    b
      ..writeln(
          "import 'package:$projectName/core/di/injection_container.dart';")
      ..writeln("import 'package:$projectName/core/utils/utils.dart';")
      ..writeln("import 'package:$projectName/core/widgets/appbar.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/$holderDir/$holderFile';",
      );
    if (blueprint.hasDelete) {
      b.writeln(
        "import 'package:$projectName/features/$feature/presentation/widgets/delete_${model.snakeName}_dialog.dart';",
      );
    }

    b
      ..writeln()
      ..writeln('class ${pluralPascal}Screen extends StatelessWidget {')
      ..writeln('  const ${pluralPascal}Screen({super.key});')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context) {')
      ..writeln('    return BlocProvider(')
      ..writeln('      create: (_) => sl<$holderClass>()$loadExpr,')
      ..writeln('      child: Builder(')
      ..writeln('        builder: (context) => Scaffold(')
      ..writeln('          appBar: AppAppbar(')
      ..writeln("            title: '$pluralPascal',");

    if (blueprint.hasAdd) {
      b
        ..writeln('            actions: [')
        ..writeln('              IconButton(')
        ..writeln('                icon: const Icon(Icons.add),')
        ..writeln('                onPressed: () async {')
        ..writeln(
          '                  final changed = await context.push<bool>(AppRoutes.${camel}Add);',
        )
        ..writeln('                  if (changed == true && context.mounted) {')
        ..writeln('                    $reloadStmt')
        ..writeln('                  }')
        ..writeln('                },')
        ..writeln('              ),')
        ..writeln('            ],');
    } else {
      b.writeln('            actions: const [],');
    }

    b
      ..writeln('          ),')
      ..writeln('          body: BlocConsumer<$holderClass, ${pascal}State>(')
      ..writeln('            listener: (context, state) {')
      ..writeln('              if (state is ${pascal}ActionSuccess) {')
      ..writeln(
        '                Utils.showMessage(context, message: state.message);',
      )
      ..writeln('                $reloadStmt')
      ..writeln('              }')
      ..writeln('            },')
      ..writeln('            builder: (context, state) => switch (state) {')
      ..writeln(
        '              ${pascal}Initial() || ${pascal}Loading() => const Center(',
      )
      ..writeln('                  child: CircularProgressIndicator(),')
      ..writeln('                ),')
      ..writeln('              ${pascal}Error(:final message) => Center(')
      ..writeln('                  child: Text(message),')
      ..writeln('                ),')
      ..writeln(
        '              ${pluralPascal}Loaded(:final items) => ListView.builder(',
      )
      ..writeln('                  padding: const EdgeInsets.all(8),')
      ..writeln('                  itemCount: items.length,')
      ..writeln('                  itemBuilder: (context, index) {')
      ..writeln('                    final $camel = items[index];')
      ..writeln('                    return Card(')
      ..writeln('                      elevation: 2,')
      ..writeln(
        '                      margin: const EdgeInsets.symmetric(vertical: 4),',
      )
      ..writeln('                      child: ListTile(')
      ..writeln(
        "                        title: Text('#\${$camel.${model.idFieldName}}'),",
      )
      ..writeln(
        '                        subtitle: Text($camel.toString()),',
      )
      ..writeln('                        trailing: Row(')
      ..writeln('                          mainAxisSize: MainAxisSize.min,')
      ..writeln('                          children: [');

    if (blueprint.hasGet) {
      b
        ..writeln('                            IconButton(')
        ..writeln(
          '                              icon: const Icon(Icons.visibility),',
        )
        ..writeln(
            '                              onPressed: () => context.push(')
        ..writeln(
          "                                '\${AppRoutes.$camel}?id=\${$camel.${model.idFieldName}}',",
        )
        ..writeln('                                extra: $camel,')
        ..writeln('                              ),')
        ..writeln('                            ),');
    }
    if (blueprint.hasUpdate) {
      b
        ..writeln('                            IconButton(')
        ..writeln(
          '                              icon: const Icon(Icons.edit),',
        )
        ..writeln('                              onPressed: () async {')
        ..writeln(
          '                                final changed = await context.push<bool>(',
        )
        ..writeln(
          "                                  '\${AppRoutes.${camel}Edit}?id=\${$camel.${model.idFieldName}}',",
        )
        ..writeln('                                  extra: $camel,')
        ..writeln('                                );')
        ..writeln(
          '                                if (changed == true && context.mounted) {',
        )
        ..writeln('                                  $reloadStmt')
        ..writeln('                                }')
        ..writeln('                              },')
        ..writeln('                            ),');
    }
    if (blueprint.hasDelete) {
      b
        ..writeln('                            IconButton(')
        ..writeln(
          '                              icon: const Icon(Icons.delete, color: Colors.red),',
        )
        ..writeln('                              onPressed: () =>')
        ..writeln(
            '                                  showDelete${pascal}Dialog(')
        ..writeln('                                context,')
        ..writeln('                                name: $camel.toString(),')
        ..writeln(
            '                                onConfirm: () => $deleteCall,')
        ..writeln('                              ),')
        ..writeln('                            ),');
    }

    b
      ..writeln('                          ],')
      ..writeln('                        ),')
      ..writeln('                      ),')
      ..writeln('                    );')
      ..writeln('                  },')
      ..writeln('                ),')
      ..writeln('              _ => const Center(')
      ..writeln('                  child: CircularProgressIndicator(),')
      ..writeln('                ),')
      ..writeln('            },')
      ..writeln('          ),')
      ..writeln('        ),')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln('}');
    return b.toString();
  }

  String _generateDetailScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final isCubit = blueprint.stack.effectiveBlocStyle == BlocStyle.cubit;
    final holderDir = isCubit ? 'cubit' : 'bloc';
    final holderFile = '${model.snakeName}_${isCubit ? 'cubit' : 'bloc'}.dart';
    final holderClass = '$pascal${isCubit ? 'Cubit' : 'Bloc'}';
    final fetchOnCreate =
        isCubit ? 'cubit.get$pascal(id)' : 'bloc.add(Load${pascal}Event(id))';

    final b = StringBuffer()
      ..writeln("import 'package:flutter/material.dart';")
      ..writeln("import 'package:flutter_bloc/flutter_bloc.dart';")
      ..writeln("import 'package:go_router/go_router.dart';")
      ..writeln(
          "import 'package:$projectName/core/di/injection_container.dart';");
    if (blueprint.hasUpdate) {
      b.writeln("import 'package:$projectName/core/routes/app_routes.dart';");
    }
    b
      ..writeln("import 'package:$projectName/core/widgets/appbar.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
      )
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/$holderDir/$holderFile';",
      )
      ..writeln()
      ..writeln('class ${pascal}Screen extends StatelessWidget {')
      ..writeln('  const ${pascal}Screen({')
      ..writeln('    required this.id,')
      ..writeln('    this.initialItem,')
      ..writeln('    super.key,')
      ..writeln('  });')
      ..writeln()
      ..writeln('  final String id;')
      ..writeln('  final ${pascal}Entity? initialItem;')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context) {')
      ..writeln('    return BlocProvider(')
      ..writeln('      create: (_) {')
      ..writeln(
        '        final ${isCubit ? 'cubit' : 'bloc'} = sl<$holderClass>();',
      )
      ..writeln('        if (initialItem == null && id.isNotEmpty) {')
      ..writeln('          $fetchOnCreate;')
      ..writeln('        }')
      ..writeln('        return ${isCubit ? 'cubit' : 'bloc'};')
      ..writeln('      },')
      ..writeln('      child: Scaffold(')
      ..writeln('        appBar: AppAppbar(')
      ..writeln("          title: '$pascal Details',")
      ..writeln('          leading: IconButton(')
      ..writeln('            icon: const Icon(Icons.arrow_back),')
      ..writeln('            onPressed: () => context.pop(),')
      ..writeln('          ),');

    if (blueprint.hasUpdate) {
      b
        ..writeln('          actions: [')
        ..writeln('            IconButton(')
        ..writeln('              icon: const Icon(Icons.edit),')
        ..writeln('              onPressed: () => context.push(')
        ..writeln("                '\${AppRoutes.${camel}Edit}?id=\$id',")
        ..writeln('                extra: initialItem,')
        ..writeln('              ),')
        ..writeln('            ),')
        ..writeln('          ],');
    }

    b
      ..writeln('        ),')
      ..writeln('        body: BlocBuilder<$holderClass, ${pascal}State>(')
      ..writeln('          builder: (context, state) {')
      ..writeln('            final resolved = switch (state) {')
      ..writeln('              ${pascal}Loaded(:final item) => item,')
      ..writeln('              _ => initialItem,')
      ..writeln('            };')
      ..writeln(
          '            if (state is ${pascal}Error && resolved == null) {')
      ..writeln('              return Center(child: Text(state.message));')
      ..writeln('            }')
      ..writeln('            if (resolved == null) {')
      ..writeln(
        '              return const Center(child: CircularProgressIndicator());',
      )
      ..writeln('            }')
      ..writeln('            return SingleChildScrollView(')
      ..writeln('              padding: const EdgeInsets.all(16.0),')
      ..writeln('              child: Column(')
      ..writeln(
        '                crossAxisAlignment: CrossAxisAlignment.start,',
      )
      ..writeln('                children: [');

    for (final field in model.fields) {
      b.writeln(
        "                  _buildDetailRow('${field.label}', resolved.${field.fieldName}?.toString() ?? 'N/A'),",
      );
    }

    b
      ..writeln('                ],')
      ..writeln('              ),')
      ..writeln('            );')
      ..writeln('          },')
      ..writeln('        ),')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln()
      ..writeln('  Widget _buildDetailRow(String label, String value) {')
      ..writeln('    return Padding(')
      ..writeln('      padding: const EdgeInsets.symmetric(vertical: 8.0),')
      ..writeln('      child: Row(')
      ..writeln('        crossAxisAlignment: CrossAxisAlignment.start,')
      ..writeln('        children: [')
      ..writeln(
        "          Text('\$label: ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),",
      )
      ..writeln(
        '          Expanded(child: Text(value, style: const TextStyle(fontSize: 16))),',
      )
      ..writeln('        ],')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln('}');
    return b.toString();
  }

  String _generateAddScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final camel = model.camelName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final isCubit = blueprint.stack.effectiveBlocStyle == BlocStyle.cubit;
    final holderDir = isCubit ? 'cubit' : 'bloc';
    final holderFile = '${model.snakeName}_${isCubit ? 'cubit' : 'bloc'}.dart';
    final holderClass = '$pascal${isCubit ? 'Cubit' : 'Bloc'}';
    final submitCall = isCubit
        ? 'context.read<$holderClass>().add$pascal($camel)'
        : 'context.read<$holderClass>().add(Add${pascal}Event($camel))';

    final b = StringBuffer()
      ..writeln("import 'package:flutter/material.dart';")
      ..writeln("import 'package:flutter_bloc/flutter_bloc.dart';")
      ..writeln("import 'package:go_router/go_router.dart';")
      ..writeln(
          "import 'package:$projectName/core/di/injection_container.dart';")
      ..writeln("import 'package:$projectName/core/utils/utils.dart';")
      ..writeln("import 'package:$projectName/core/widgets/appbar.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/$holderDir/$holderFile';",
      )
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/widgets/${model.snakeName}_form.dart';",
      )
      ..writeln()
      ..writeln('class Add${pascal}Screen extends StatelessWidget {')
      ..writeln('  const Add${pascal}Screen({super.key});')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context) {')
      ..writeln('    return BlocProvider(')
      ..writeln('      create: (_) => sl<$holderClass>(),')
      ..writeln('      child: Scaffold(')
      ..writeln('        appBar: AppAppbar(')
      ..writeln("          title: 'Add $pascal',")
      ..writeln('          leading: IconButton(')
      ..writeln('            icon: const Icon(Icons.arrow_back),')
      ..writeln('            onPressed: () => context.pop(),')
      ..writeln('          ),')
      ..writeln('        ),')
      ..writeln('        body: BlocConsumer<$holderClass, ${pascal}State>(')
      ..writeln('          listener: (context, state) {')
      ..writeln('            if (state is ${pascal}ActionSuccess) {')
      ..writeln(
        '              Utils.showMessage(context, message: state.message);',
      )
      ..writeln('              context.pop(true);')
      ..writeln('            } else if (state is ${pascal}Error) {')
      ..writeln(
        '              Utils.showMessage(context, message: state.message, isError: true);',
      )
      ..writeln('            }')
      ..writeln('          },')
      ..writeln('          builder: (context, state) => Padding(')
      ..writeln('            padding: const EdgeInsets.all(16.0),')
      ..writeln('            child: ${pascal}Form(')
      ..writeln('              onSubmit: ($camel) => $submitCall,')
      ..writeln('            ),')
      ..writeln('          ),')
      ..writeln('        ),')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln('}');
    return b.toString();
  }

  String _generateEditScreen(FeatureBlueprint blueprint) {
    final model = blueprint.rootModel;
    final pascal = model.pascalName;
    final projectName = blueprint.projectName;
    final feature = blueprint.featureName;
    final isCubit = blueprint.stack.effectiveBlocStyle == BlocStyle.cubit;
    final holderDir = isCubit ? 'cubit' : 'bloc';
    final holderFile = '${model.snakeName}_${isCubit ? 'cubit' : 'bloc'}.dart';
    final holderClass = '$pascal${isCubit ? 'Cubit' : 'Bloc'}';
    final submitCall = isCubit
        ? 'context.read<$holderClass>().update$pascal(updated$pascal)'
        : 'context.read<$holderClass>().add(Update${pascal}Event(updated$pascal))';
    final fetchOnCreate =
        isCubit ? 'cubit.get$pascal(id!)' : 'bloc.add(Load${pascal}Event(id!))';

    final b = StringBuffer()
      ..writeln("import 'package:flutter/material.dart';")
      ..writeln("import 'package:flutter_bloc/flutter_bloc.dart';")
      ..writeln("import 'package:go_router/go_router.dart';")
      ..writeln(
          "import 'package:$projectName/core/di/injection_container.dart';")
      ..writeln("import 'package:$projectName/core/utils/utils.dart';")
      ..writeln("import 'package:$projectName/core/widgets/appbar.dart';")
      ..writeln(
        "import 'package:$projectName/features/$feature/domain/entities/${model.snakeName}_entity.dart';",
      )
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/$holderDir/$holderFile';",
      )
      ..writeln(
        "import 'package:$projectName/features/$feature/presentation/widgets/${model.snakeName}_form.dart';",
      )
      ..writeln()
      ..writeln('class Edit${pascal}Screen extends StatelessWidget {')
      ..writeln('  const Edit${pascal}Screen({')
      ..writeln('    this.id,')
      ..writeln('    this.initialItem,')
      ..writeln('    super.key,')
      ..writeln('  });')
      ..writeln()
      ..writeln('  final String? id;')
      ..writeln('  final ${pascal}Entity? initialItem;')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context) {')
      ..writeln('    return BlocProvider(')
      ..writeln('      create: (_) {')
      ..writeln(
        '        final ${isCubit ? 'cubit' : 'bloc'} = sl<$holderClass>();',
      );
    if (blueprint.hasGet) {
      b
        ..writeln(
          '        if (initialItem == null && id != null && id!.isNotEmpty) {',
        )
        ..writeln('          $fetchOnCreate;')
        ..writeln('        }');
    }
    b
      ..writeln('        return ${isCubit ? 'cubit' : 'bloc'};')
      ..writeln('      },')
      ..writeln('      child: Scaffold(')
      ..writeln('        appBar: AppAppbar(')
      ..writeln("          title: 'Edit $pascal',")
      ..writeln('          leading: IconButton(')
      ..writeln('            icon: const Icon(Icons.arrow_back),')
      ..writeln('            onPressed: () => context.pop(),')
      ..writeln('          ),')
      ..writeln('        ),')
      ..writeln('        body: BlocConsumer<$holderClass, ${pascal}State>(')
      ..writeln('          listener: (context, state) {')
      ..writeln('            if (state is ${pascal}ActionSuccess) {')
      ..writeln(
        '              Utils.showMessage(context, message: state.message);',
      )
      ..writeln('              context.pop(true);')
      ..writeln('            } else if (state is ${pascal}Error) {')
      ..writeln(
        '              Utils.showMessage(context, message: state.message, isError: true);',
      )
      ..writeln('            }')
      ..writeln('          },')
      ..writeln('          builder: (context, state) {')
      ..writeln('            final resolved = switch (state) {')
      ..writeln('              ${pascal}Loaded(:final item) => item,')
      ..writeln('              _ => initialItem,')
      ..writeln('            };')
      ..writeln(
          '            if (state is ${pascal}Loading && resolved == null) {')
      ..writeln(
        '              return const Center(child: CircularProgressIndicator());',
      )
      ..writeln('            }')
      ..writeln('            if (resolved == null) {')
      ..writeln('              return Center(')
      ..writeln('                child: Padding(')
      ..writeln('                  padding: const EdgeInsets.all(16.0),')
      ..writeln('                  child: Column(')
      ..writeln('                    mainAxisSize: MainAxisSize.min,')
      ..writeln('                    children: [')
      ..writeln('                      Text(')
      ..writeln('                        state is ${pascal}Error')
      ..writeln('                            ? state.message')
      ..writeln(
        "                            : 'Unable to load $pascal data. Please go back and try again.',",
      )
      ..writeln('                        textAlign: TextAlign.center,')
      ..writeln('                      ),')
      ..writeln('                      const SizedBox(height: 16),')
      ..writeln('                      ElevatedButton(')
      ..writeln('                        onPressed: () => context.pop(),')
      ..writeln("                        child: const Text('Go Back'),")
      ..writeln('                      ),')
      ..writeln('                    ],')
      ..writeln('                  ),')
      ..writeln('                ),')
      ..writeln('              );')
      ..writeln('            }')
      ..writeln('            return Padding(')
      ..writeln('              padding: const EdgeInsets.all(16.0),')
      ..writeln('              child: ${pascal}Form(')
      ..writeln('                initialData: resolved,')
      ..writeln('                onSubmit: (updated$pascal) => $submitCall,')
      ..writeln('              ),')
      ..writeln('            );')
      ..writeln('          },')
      ..writeln('        ),')
      ..writeln('      ),')
      ..writeln('    );')
      ..writeln('  }')
      ..writeln('}');
    return b.toString();
  }
}

String _ensurePartDirective(String src, String partLine) {
  final trimmedPart = partLine.trim();
  if (RegExp(
    '^${RegExp.escape(trimmedPart)}\\s*\$',
    multiLine: true,
  ).hasMatch(src)) {
    return src;
  }

  final lines = src.split('\n');
  int insertAfter = -1;
  final directivePattern =
      RegExp(r'''^\s*(?:import|part)\s+['"][^'"]+['"].*;\s*$''');
  for (int i = 0; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    if (directivePattern.hasMatch(trimmed)) {
      insertAfter = i;
      continue;
    }
    if (trimmed.isEmpty ||
        trimmed.startsWith('//') ||
        trimmed.startsWith('library')) {
      continue;
    }
    break;
  }

  if (insertAfter >= 0) {
    lines.insert(insertAfter + 1, trimmedPart);
    return lines.join('\n');
  }
  return '$trimmedPart\n$src';
}

class _BlocUseCaseSpec {
  final String crud;
  final String className;
  final String fieldName;
  final String fileName;
  final String eventName;
  final String handlerName;
  final String cubitMethodName;

  const _BlocUseCaseSpec({
    required this.crud,
    required this.className,
    required this.fieldName,
    required this.fileName,
    required this.eventName,
    required this.handlerName,
    required this.cubitMethodName,
  });
}
