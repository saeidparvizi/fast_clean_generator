import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../commands/ai_init_command.dart';
import '../commands/init_project_command.dart';
import '../exceptions/generator_exception.dart';
import '../generate_code.dart';
import '../generators/ai_templates.dart';
import '../helpers/json_output.dart';
import '../helpers/naming_helpers.dart';
import '../helpers/project_helpers.dart';
import '../models/generate_options.dart';
import 'mcp_path_guard.dart';

/// Valid CRUD operation names supported by `fcg_generate_feature`.
const List<String> kMcpValidCrudMethods = <String>[
  'list',
  'get',
  'add',
  'update',
  'delete',
];

/// Valid component names and aliases supported by `fcg_generate_feature`.
const List<String> kMcpValidComponents = <String>[
  'all',
  'entity',
  'model',
  'usecase',
  'usecases',
  'repository',
  'binding',
  'bindings',
  'remotedata',
  'data',
  'controller',
  'page',
  'form',
  'route',
];

/// Strict MCP tool definitions returned by `tools/list`.
List<Map<String, dynamic>> mcpToolDefinitions() => <Map<String, dynamic>>[
      <String, dynamic>{
        'name': 'fcg_inspect_project',
        'description':
            'Inspects a Flutter project root: reads pubspec.yaml, detects package name and HTTP client (get vs dio), lists existing features in lib/features/, and checks whether AI skill files are installed.',
        'inputSchema': <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'projectPath': <String, dynamic>{
              'type': 'string',
              'description':
                  'Path to the Flutter project root directory containing pubspec.yaml.',
            },
          },
          'required': <String>['projectPath'],
          'additionalProperties': false,
        },
      },
      <String, dynamic>{
        'name': 'fcg_init_project',
        'description':
            'Initializes Clean Architecture core directories, networking layer (get or dio), GetMaterialApp main.dart, and pubspec.yaml dependencies in a Flutter project.',
        'inputSchema': <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'projectPath': <String, dynamic>{
              'type': 'string',
              'description':
                  'Path to the Flutter project root directory containing pubspec.yaml.',
            },
            'httpClient': <String, dynamic>{
              'type': 'string',
              'enum': <String>['get', 'dio'],
              'default': 'get',
              'description': 'HTTP client to scaffold: "get" or "dio".',
            },
            'dryRun': <String, dynamic>{
              'type': 'boolean',
              'default': false,
              'description':
                  'Preview planned directories, files, and pubspec changes without modifying disk.',
            },
          },
          'required': <String>['projectPath'],
          'additionalProperties': false,
        },
      },
      <String, dynamic>{
        'name': 'fcg_generate_feature',
        'description':
            'Deterministically generates or incrementally updates Clean Architecture layers for a Flutter feature from a JSON schema object, returning exact created, updated, and skipped POSIX file paths.',
        'inputSchema': <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'projectPath': <String, dynamic>{
              'type': 'string',
              'description':
                  'Path to the Flutter project root directory containing pubspec.yaml.',
            },
            'featureName': <String, dynamic>{
              'type': 'string',
              'description':
                  'Feature directory name (camelCase, e.g. "booking" or "userProfile").',
            },
            'className': <String, dynamic>{
              'type': 'string',
              'description':
                  'Root model class name (PascalCase, e.g. "Payment" or "Task").',
            },
            'jsonSchema': <String, dynamic>{
              'type': 'object',
              'description':
                  'Representative JSON object describing the model schema (supports nested objects and arrays).',
            },
            'crud': <String, dynamic>{
              'type': 'array',
              'items': <String, dynamic>{
                'type': 'string',
                'enum': kMcpValidCrudMethods,
              },
              'default': kMcpValidCrudMethods,
              'description': 'Subset of CRUD operations to generate.',
            },
            'components': <String, dynamic>{
              'type': 'array',
              'items': <String, dynamic>{
                'type': 'string',
                'enum': kMcpValidComponents,
              },
              'default': <String>['all'],
              'description': 'Components/layers to generate, or ["all"].',
            },
            'dryRun': <String, dynamic>{
              'type': 'boolean',
              'default': false,
              'description':
                  'Preview planned file changes without writing to disk.',
            },
            'force': <String, dynamic>{
              'type': 'boolean',
              'default': false,
              'description':
                  'Overwrite existing non-incremental files (entities, models, use cases, pages, dialogs, forms).',
            },
          },
          'required': <String>[
            'projectPath',
            'featureName',
            'className',
            'jsonSchema',
          ],
          'additionalProperties': false,
        },
      },
      <String, dynamic>{
        'name': 'fcg_setup_ai_skills',
        'description':
            'Installs or updates AI coding assistant skill and rule files (Agent Skill SKILL.md, Cursor .mdc rule, AGENTS.md, and GitHub Copilot instructions) inside a Flutter project.',
        'inputSchema': <String, dynamic>{
          'type': 'object',
          'properties': <String, dynamic>{
            'projectPath': <String, dynamic>{
              'type': 'string',
              'description': 'Path to the Flutter project root directory.',
            },
            'targets': <String, dynamic>{
              'type': 'array',
              'items': <String, dynamic>{
                'type': 'string',
                'enum': <String>['all', 'skill', 'cursor', 'copilot', 'agents'],
              },
              'default': <String>['all'],
              'description': 'Subset of AI instruction targets to install.',
            },
            'dryRun': <String, dynamic>{
              'type': 'boolean',
              'default': false,
              'description':
                  'Preview planned file changes without writing to disk.',
            },
            'force': <String, dynamic>{
              'type': 'boolean',
              'default': false,
              'description':
                  'Overwrite existing standalone skill/rule files (SKILL.md and .cursor/rules/*.mdc).',
            },
          },
          'required': <String>['projectPath'],
          'additionalProperties': false,
        },
      },
    ];

/// Known MCP tool names exposed by this server.
final Set<String> kMcpToolNames = Set<String>.unmodifiable(
  mcpToolDefinitions().map((t) => t['name'] as String),
);

/// Executes the named MCP tool with [arguments] and returns its JSON payload.
///
/// Throws [McpToolException] or [GeneratorException] on validation, security,
/// or execution failures. Never writes to `stdout`.
Future<Map<String, dynamic>> executeMcpTool(
  String toolName,
  Map<String, dynamic> arguments,
) async {
  switch (toolName) {
    case 'fcg_inspect_project':
      return _inspectProject(arguments);
    case 'fcg_init_project':
      return _initProject(arguments);
    case 'fcg_generate_feature':
      return _generateFeature(arguments);
    case 'fcg_setup_ai_skills':
      return _setupAiSkills(arguments);
    default:
      throw McpToolException('unknown_tool', 'Unknown tool: $toolName');
  }
}

/// Converts a tool error into a structured JSON map suitable for MCP `isError`.
Map<String, dynamic> formatMcpToolError(Object error) {
  if (error is McpToolException) {
    return <String, dynamic>{
      'ok': false,
      'error': <String, dynamic>{
        'code': error.code,
        'message': error.message,
      },
    };
  }
  if (error is GeneratorException) {
    return <String, dynamic>{
      'ok': false,
      'error': <String, dynamic>{
        'code': errorCodeForException(error),
        'message': error.toString(),
      },
    };
  }
  return <String, dynamic>{
    'ok': false,
    'error': <String, dynamic>{
      'code': 'internal_error',
      'message': error.toString(),
    },
  };
}

void _rejectUnexpectedKeys(
  Map<String, dynamic> args,
  Set<String> allowedKeys,
  String toolName,
) {
  final unexpected = args.keys.where((k) => !allowedKeys.contains(k)).toList();
  if (unexpected.isNotEmpty) {
    throw McpToolException(
      'invalid_argument',
      'Unexpected argument(s) for $toolName: ${unexpected.join(', ')}.',
    );
  }
}

String _requireString(Map<String, dynamic> args, String key) {
  final value = args[key];
  if (value is! String || value.trim().isEmpty) {
    throw McpToolException(
      'invalid_argument',
      'Argument "$key" must be a non-empty string.',
    );
  }
  return value.trim();
}

bool _optionalBool(
  Map<String, dynamic> args,
  String key, {
  bool defaultValue = false,
}) {
  if (!args.containsKey(key) || args[key] == null) {
    return defaultValue;
  }
  final value = args[key];
  if (value is! bool) {
    throw McpToolException(
      'invalid_argument',
      'Argument "$key" must be a boolean.',
    );
  }
  return value;
}

List<String> _optionalStringList(
  Map<String, dynamic> args,
  String key, {
  required List<String> defaultValue,
}) {
  if (!args.containsKey(key) || args[key] == null) {
    return defaultValue;
  }
  final value = args[key];
  if (value is! List) {
    throw McpToolException(
      'invalid_argument',
      'Argument "$key" must be an array of strings.',
    );
  }
  final result = <String>[];
  for (final item in value) {
    if (item is! String || item.trim().isEmpty) {
      throw McpToolException(
        'invalid_argument',
        'Argument "$key" must contain only non-empty strings.',
      );
    }
    result.add(item.trim().toLowerCase());
  }
  if (result.isEmpty) {
    throw McpToolException(
      'invalid_argument',
      'Argument "$key" must contain at least one value.',
    );
  }
  return result;
}

Future<Map<String, dynamic>> _inspectProject(Map<String, dynamic> args) async {
  _rejectUnexpectedKeys(args, const {'projectPath'}, 'fcg_inspect_project');
  final rootDir = resolveProjectRoot(_requireString(args, 'projectPath'));
  final pubspecPath = assertPathInsideProject(rootDir, 'pubspec.yaml');

  final packageName = detectProjectName(workingDirectory: rootDir);
  final pubspecContent = await File(pubspecPath).readAsString();
  final httpClient = _detectHttpClient(rootDir, pubspecContent);

  final corePath = assertPathInsideProject(rootDir, p.join('lib', 'core'));
  final coreInitialized = Directory(corePath).existsSync();

  final features = _listExistingFeatures(rootDir);
  final aiSkills = await _inspectAiSkills(rootDir);

  return <String, dynamic>{
    'ok': true,
    'version': kGeneratorVersion,
    'projectPath': rootDir,
    'packageName': packageName,
    'httpClient': httpClient,
    'coreInitialized': coreInitialized,
    'features': features,
    'aiSkills': aiSkills,
  };
}

String? _detectHttpClient(String rootDir, String pubspecContent) {
  final deps = _parseDependenciesSection(pubspecContent);
  if (deps.contains('dio')) {
    return 'dio';
  }
  if (deps.contains('get')) {
    return 'get';
  }

  try {
    final apiProviderPath = assertPathInsideProject(
      rootDir,
      p.join('lib', 'core', 'data', 'network', 'api_provider.dart'),
    );
    final file = File(apiProviderPath);
    if (file.existsSync()) {
      final source = file.readAsStringSync();
      if (source.contains('package:dio/dio.dart')) {
        return 'dio';
      }
      if (source.contains('GetConnect')) {
        return 'get';
      }
    }
  } on McpToolException {
    // Ignore symlinked api_provider.dart outside project during read-only scan.
  }

  return null;
}

Set<String> _parseDependenciesSection(String pubspecContent) {
  final deps = <String>{};
  bool inDependencies = false;
  final depKeyPattern = RegExp(r'^([a-zA-Z0-9_]+)\s*:');

  for (final raw in pubspecContent.split(RegExp(r'\r?\n'))) {
    final trimmed = raw.trim();
    final isTopLevel = raw.isNotEmpty &&
        !raw.startsWith(' ') &&
        !raw.startsWith('\t') &&
        !trimmed.startsWith('#');

    if (isTopLevel) {
      inDependencies = RegExp(r'^dependencies:\s*(?:#.*)?$').hasMatch(raw);
      continue;
    }

    if (inDependencies && trimmed.isNotEmpty && !trimmed.startsWith('#')) {
      final indentMatch = raw.startsWith('  ') || raw.startsWith('\t');
      if (!indentMatch) continue;
      // Only inspect direct children under `dependencies:` (2 spaces or 1 tab).
      final isNested = raw.startsWith('    ') || raw.startsWith('\t\t');
      if (isNested) continue;
      final match = depKeyPattern.firstMatch(trimmed);
      if (match != null) {
        deps.add(match.group(1)!);
      }
    }
  }

  return deps;
}

List<String> _listExistingFeatures(String rootDir) {
  final featuresDirPath =
      assertPathInsideProject(rootDir, p.join('lib', 'features'));
  final featuresDir = Directory(featuresDirPath);
  if (!featuresDir.existsSync()) {
    return const <String>[];
  }

  final features = <String>[];
  for (final entity in featuresDir.listSync(followLinks: false)) {
    if (entity is! Directory) continue;
    final name = p.basename(entity.path);
    try {
      assertPathInsideProject(rootDir, p.join('lib', 'features', name));
      features.add(name);
    } on McpToolException {
      // Skip symlinks pointing outside projectPath.
    }
  }
  features.sort();
  return features;
}

Future<Map<String, dynamic>> _inspectAiSkills(String rootDir) async {
  Future<bool> hasStandalone(String target) async {
    try {
      final resolved =
          assertPathInsideProject(rootDir, aiTargetRelativePath(target));
      return File(resolved).existsSync();
    } on McpToolException {
      return false;
    }
  }

  Future<bool> hasGuardedSection(String target) async {
    try {
      final resolved =
          assertPathInsideProject(rootDir, aiTargetRelativePath(target));
      final file = File(resolved);
      if (!file.existsSync()) return false;
      final content = await file.readAsString();
      return content.contains(kAiSectionBeginMarker) &&
          content.contains(kAiSectionEndMarker);
    } on McpToolException {
      return false;
    }
  }

  final skill = await hasStandalone('skill');
  final cursor = await hasStandalone('cursor');
  final agents = await hasGuardedSection('agents');
  final copilot = await hasGuardedSection('copilot');

  return <String, dynamic>{
    'skill': skill,
    'cursor': cursor,
    'agents': agents,
    'copilot': copilot,
    'installed': skill || cursor || agents || copilot,
    'allInstalled': skill && cursor && agents && copilot,
  };
}

Future<Map<String, dynamic>> _initProject(Map<String, dynamic> args) async {
  _rejectUnexpectedKeys(
    args,
    const {'projectPath', 'httpClient', 'dryRun'},
    'fcg_init_project',
  );
  final rootDir = resolveProjectRoot(_requireString(args, 'projectPath'));
  final rawHttp = args['httpClient'];
  final String httpClient;
  if (rawHttp == null) {
    httpClient = 'get';
  } else if (rawHttp is String &&
      (rawHttp.trim().toLowerCase() == 'get' ||
          rawHttp.trim().toLowerCase() == 'dio')) {
    httpClient = rawHttp.trim().toLowerCase();
  } else {
    throw const McpToolException(
      'invalid_argument',
      'Argument "httpClient" must be "get" or "dio".',
    );
  }
  final dryRun = _optionalBool(args, 'dryRun');

  final outcome = await initializeFlutterProject(
    workingDirectory: rootDir,
    httpLibrary: httpClient,
    dryRun: dryRun,
    validatePath: (relPath) => assertPathInsideProject(rootDir, relPath),
  );

  return <String, dynamic>{
    'ok': true,
    'version': kGeneratorVersion,
    'projectPath': rootDir,
    'packageName': outcome.projectName,
    'httpClient': outcome.httpLibrary,
    'addedDependencies': outcome.addedDependencies,
    ...outcome.result.toJson(),
  };
}

Future<Map<String, dynamic>> _generateFeature(Map<String, dynamic> args) async {
  _rejectUnexpectedKeys(
    args,
    const {
      'projectPath',
      'featureName',
      'className',
      'jsonSchema',
      'crud',
      'components',
      'dryRun',
      'force',
    },
    'fcg_generate_feature',
  );
  final rootDir = resolveProjectRoot(_requireString(args, 'projectPath'));
  final featureName = _requireString(args, 'featureName');
  final className = _requireString(args, 'className');

  if (!isValidIdentifierInput(featureName)) {
    throw McpToolException(
      featureName.contains('..') ||
              featureName.contains('/') ||
              featureName.contains(r'\')
          ? 'path_traversal'
          : 'invalid_argument',
      'Invalid featureName "$featureName". Use letters, digits, underscores, '
      'or hyphens starting with a letter.',
    );
  }
  if (!isValidIdentifierInput(className)) {
    throw McpToolException(
      className.contains('..') ||
              className.contains('/') ||
              className.contains(r'\')
          ? 'path_traversal'
          : 'invalid_argument',
      'Invalid className "$className". Use letters, digits, underscores, '
      'or hyphens starting with a letter.',
    );
  }

  final rawSchema = args['jsonSchema'];
  if (rawSchema is! Map) {
    throw const McpToolException(
      'invalid_argument',
      'Argument "jsonSchema" must be a JSON object.',
    );
  }
  final jsonSchema = Map<String, dynamic>.from(rawSchema);

  final crud = _optionalStringList(
    args,
    'crud',
    defaultValue: List<String>.from(kMcpValidCrudMethods),
  ).toSet().toList();
  final invalidCrud =
      crud.where((m) => !kMcpValidCrudMethods.contains(m)).toList();
  if (invalidCrud.isNotEmpty) {
    throw McpToolException(
      'invalid_argument',
      'Invalid crud value(s): ${invalidCrud.join(', ')}. '
          'Allowed values: ${kMcpValidCrudMethods.join(', ')}.',
    );
  }

  final components = _optionalStringList(
    args,
    'components',
    defaultValue: const <String>['all'],
  ).toSet();
  final invalidComponents =
      components.where((c) => !kMcpValidComponents.contains(c)).toList();
  if (invalidComponents.isNotEmpty) {
    throw McpToolException(
      'invalid_argument',
      'Invalid component(s): ${invalidComponents.join(', ')}. '
          'Allowed values: ${kMcpValidComponents.join(', ')}.',
    );
  }

  final dryRun = _optionalBool(args, 'dryRun');
  final force = _optionalBool(args, 'force');

  // Verify containment of pubspec.yaml, feature subtree, and route targets.
  assertPathInsideProject(rootDir, 'pubspec.yaml');
  final featureDirRel = p.join('lib', 'features', featureName);
  assertPathInsideProject(rootDir, featureDirRel);
  _assertSubtreeInsideProject(rootDir, featureDirRel);
  assertPathInsideProject(
    rootDir,
    p.join('lib', 'core', 'routes', 'app_routes.dart'),
  );
  assertPathInsideProject(
    rootDir,
    p.join('lib', 'core', 'routes', 'app_pages.dart'),
  );

  final all = components.contains('all');
  final options = GenerateOptions(
    crudMethods: crud,
    generateEntity: all || components.contains('entity'),
    generateModel: all || components.contains('model'),
    generateUseCases: all ||
        components.contains('usecase') ||
        components.contains('usecases'),
    generateRepository: all || components.contains('repository'),
    generateBindings: all ||
        components.contains('binding') ||
        components.contains('bindings'),
    generateRemoteData:
        all || components.contains('remotedata') || components.contains('data'),
    generateController: all || components.contains('controller'),
    generatePage: all || components.contains('page'),
    generateForm: all || components.contains('form'),
    generateRoute: all || components.contains('route'),
    dryRun: dryRun,
    force: force,
  );

  final engine = GeneratorEngine(
    workingDirectory: rootDir,
    logger: (_) {},
  );
  final result = await engine.generate(
    jsonOrPath: _encodeJsonObject(jsonSchema),
    rootClass: className,
    feature: featureName,
    crudMethods: crud,
    options: options,
  );

  return <String, dynamic>{
    'ok': true,
    'version': kGeneratorVersion,
    'projectPath': rootDir,
    'feature': featureName,
    'className': className,
    ...result.toJson(),
  };
}

String _encodeJsonObject(Map<String, dynamic> schema) {
  try {
    return jsonEncode(schema);
  } catch (e) {
    throw McpToolException(
      'invalid_argument',
      'Argument "jsonSchema" could not be encoded as JSON: $e',
    );
  }
}

void _assertSubtreeInsideProject(String rootDir, String relDir) {
  final dir = Directory(p.join(rootDir, relDir));
  if (!dir.existsSync()) return;

  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    final relative = p.relative(entity.path, from: rootDir);
    assertPathInsideProject(rootDir, relative);
  }
}

Future<Map<String, dynamic>> _setupAiSkills(Map<String, dynamic> args) async {
  _rejectUnexpectedKeys(
    args,
    const {'projectPath', 'targets', 'dryRun', 'force'},
    'fcg_setup_ai_skills',
  );
  final rootDir = resolveProjectRoot(_requireString(args, 'projectPath'));
  final targets = _optionalStringList(
    args,
    'targets',
    defaultValue: const <String>['all'],
  );
  final dryRun = _optionalBool(args, 'dryRun');
  final force = _optionalBool(args, 'force');

  final result = await installAiSkills(
    workingDirectory: rootDir,
    targets: targets,
    dryRun: dryRun,
    force: force,
    validatePath: (relPath) => assertPathInsideProject(rootDir, relPath),
  );

  return <String, dynamic>{
    'ok': true,
    'version': kGeneratorVersion,
    'projectPath': rootDir,
    'targets': normalizeAiTargets(targets),
    ...result.toJson(),
  };
}
