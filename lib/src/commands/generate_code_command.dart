import 'dart:convert';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/blueprint/stack_config.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/generate_code.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';

import '../helpers/cli_io.dart';
import '../helpers/json_output.dart';
import '../helpers/naming_helpers.dart';
import '../helpers/terminal_style.dart';

/// Generates Clean Architecture layers for a feature from a JSON schema.
class GenerateCodeCommand extends Command<void> {
  static const List<String> _validCrudMethods = [
    'list',
    'get',
    'add',
    'update',
    'delete',
  ];

  final String? _workingDirectory;
  final CliIO _io;

  @override
  String get name => 'generate';

  @override
  String get description =>
      'Generates Flutter code based on a JSON schema with interactive prompts.';

  /// Creates a [GenerateCodeCommand] and registers its CLI flags and options.
  ///
  /// Optional [workingDirectory] and [io] adapters can be provided for
  /// isolated testing without mutating global process state.
  GenerateCodeCommand({
    String? workingDirectory,
    CliIO? io,
  })  : _workingDirectory = workingDirectory,
        _io = io ?? CliIO() {
    argParser.addOption(
      'json',
      abbr: 'j',
      help: 'The JSON file path or JSON string.',
    );
    argParser.addOption(
      'json-file',
      help:
          'Read the JSON schema strictly from a UTF-8 file path (mutually exclusive with --json).',
    );
    argParser.addOption(
      'feature',
      abbr: 'f',
      help: 'The feature name (camelCase, e.g., booking).',
    );
    argParser.addOption(
      'class',
      abbr: 'c',
      help: 'The root class name (PascalCase, e.g., Payment).',
    );
    argParser.addOption(
      'crud',
      abbr: 'm',
      help: 'Comma separated CRUD methods (e.g., list,get,add).',
    );
    argParser.addOption(
      'components',
      abbr: 'o',
      help: 'Comma separated components or "all".',
    );
    argParser.addOption(
      'state',
      help:
          'Override state management stack (defaults to fcg.yaml, pubspec.yaml inference, or getx).',
      allowed: ['getx', 'bloc', 'riverpod'],
    );
    argParser.addOption(
      'http',
      help: 'Override HTTP client (dio, get, or get_connect).',
      allowed: ['dio', 'get', 'get_connect'],
    );
    argParser.addOption(
      'router',
      help: 'Override routing library (getx or go_router).',
      allowed: ['getx', 'go_router'],
    );
    argParser.addOption(
      'bloc-style',
      help: 'Override BLoC style when targeting bloc (bloc or cubit).',
      allowed: ['bloc', 'cubit'],
    );
    argParser.addFlag(
      'headless',
      help: 'Run without interactive prompts.',
      negatable: false,
    );
    argParser.addFlag(
      'dry-run',
      help:
          'Validate inputs and report files that would be created, updated, or skipped without modifying disk.',
      negatable: false,
    );
    argParser.addFlag(
      'force',
      help:
          'Overwrite existing non-incremental generated files (entities, models, use cases, pages, dialogs, and forms).',
      negatable: false,
    );
    argParser.addFlag(
      'json-output',
      help:
          'Emit a single strictly valid JSON object to stdout without ANSI codes or banner text.',
      negatable: false,
    );
  }

  @override
  Future<void> run() async {
    final isHeadless = argResults?['headless'] as bool? ?? false;
    final dryRun = argResults?['dry-run'] as bool? ?? false;
    final force = argResults?['force'] as bool? ?? false;
    final isJsonOutput = argResults?['json-output'] as bool? ?? false;
    final nonInteractive = isHeadless || isJsonOutput;

    String? featureName = (argResults?['feature'] as String?)?.trim();
    String? rootClass = (argResults?['class'] as String?)?.trim();

    if (!isHeadless && !isJsonOutput) {
      _io.writeln(
        TerminalStyle.bold(
          r'  _____           _     _____ _                       ',
        ),
      );
      _io.writeln(
        TerminalStyle.bold(
          r' |  ___|         | |   /  __ \ |                      ',
        ),
      );
      _io.writeln(
        TerminalStyle.bold(
          r' | |__  __ _ ___| |_  | /  \/ | ___  __ _ _ __       ',
        ),
      );
      _io.writeln(
        TerminalStyle.bold(
          r' |  __|/ _` / __| __| | |   | |/ _ \/ _` | ' "'" r'_ \      ',
        ),
      );
      _io.writeln(
        TerminalStyle.bold(
          r' | |  | (_| \__ \ |_  | \__/\ |  __/ (_| | | | |     ',
        ),
      );
      _io.writeln(
        TerminalStyle.bold(
          r' |_|   \__,_|___/\__|  \____/_|\___|\__,_|_| |_|     ',
        ),
      );
      _io.writeln();
      _io.writeln(
        TerminalStyle.bold(
          '   F A S T   C L E A N   G E N E R A T O R  [V$kGeneratorVersion]',
        ),
      );
      _io.writeln();
    }

    try {
      // 1. JSON Schema source (--json vs --json-file)
      final jsonWasParsed = argResults?.wasParsed('json') ?? false;
      final jsonFileWasParsed = argResults?.wasParsed('json-file') ?? false;

      if (jsonWasParsed && jsonFileWasParsed) {
        throw GenerationException(
          'Options --json and --json-file are mutually exclusive.',
          'Pass either --json or --json-file, not both.',
        );
      }

      String? jsonFilePath;
      String jsonOrPath = '';

      if (jsonFileWasParsed) {
        final rawFile = (argResults?['json-file'] as String?)?.trim() ?? '';
        if (rawFile.isEmpty) {
          throw GenerationException(
            'The --json-file option requires a non-empty file path.',
          );
        }
        jsonFilePath = rawFile;
      } else {
        String? rawJson = argResults?['json'] as String?;

        // In some shell environments, surrounding single quotes may be preserved
        if (rawJson != null &&
            rawJson.length >= 2 &&
            rawJson.startsWith("'") &&
            rawJson.endsWith("'")) {
          rawJson = rawJson.substring(1, rawJson.length - 1);
        }

        if (rawJson == null || rawJson.trim().isEmpty) {
          if (nonInteractive) {
            // Default to schema.json in headless / json-output mode
            jsonOrPath = 'tool/schema.json';
          } else {
            jsonOrPath = await _promptInput(
              'Enter the JSON file path or JSON string',
              required: false,
              defaultValue: 'tool/schema.json',
            );
          }
        } else {
          jsonOrPath = rawJson;
        }
      }

      // 2. Feature Name
      if (featureName == null || featureName.isEmpty) {
        if (nonInteractive) {
          throw GenerationException(
            isHeadless
                ? 'Missing required --feature argument in headless mode.'
                : 'Missing required --feature argument in --json-output mode.',
          );
        }
        featureName = await _promptInput(
          'Enter the feature name (camelCase, e.g., booking)',
          validator: (v) => isValidIdentifierInput(v) && v == toCamel(v),
          errorMessage: 'Invalid camelCase format. Example: booking',
          required: true,
        );
      } else if (!isValidIdentifierInput(featureName)) {
        throw GenerationException(
          'Invalid --feature value "$featureName". Use letters, digits, '
          'underscores, or hyphens starting with a letter.',
        );
      }

      // 3. Root Class
      if (rootClass == null || rootClass.isEmpty) {
        if (nonInteractive) {
          throw GenerationException(
            isHeadless
                ? 'Missing required --class argument in headless mode.'
                : 'Missing required --class argument in --json-output mode.',
          );
        }
        rootClass = await _promptInput(
          'Enter the root class name (PascalCase, e.g., Payment)',
          validator: (v) => isValidIdentifierInput(v) && v == toPascal(v),
          errorMessage: 'Invalid PascalCase format. Example: Payment',
          required: true,
        );
      } else if (!isValidIdentifierInput(rootClass)) {
        throw GenerationException(
          'Invalid --class value "$rootClass". Use letters, digits, '
          'underscores, or hyphens starting with a letter.',
        );
      }

      // 4. CRUD Methods
      List<String> crudMethods;
      final crudArg = argResults?['crud'] as String?;
      if (crudArg != null && crudArg.trim().isNotEmpty) {
        final parsed = crudArg
            .split(',')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();
        if (parsed.isEmpty) {
          throw GenerationException(
            'The --crud option must specify at least one valid operation: '
            '${_validCrudMethods.join(', ')}.',
          );
        }
        final invalid =
            parsed.where((m) => !_validCrudMethods.contains(m)).toList();
        if (invalid.isNotEmpty) {
          throw GenerationException(
            'Invalid CRUD method(s): ${invalid.join(', ')}.',
            'Allowed values: ${_validCrudMethods.join(', ')}.',
          );
        }
        crudMethods = parsed;
      } else {
        if (nonInteractive) {
          crudMethods = List<String>.from(_validCrudMethods);
        } else {
          crudMethods = await _promptCrudMethods();
        }
      }

      // 5. Components Options
      GenerateOptions options;
      final componentsArg = argResults?['components'] as String?;
      if (componentsArg != null && componentsArg.trim().isNotEmpty) {
        final comps = componentsArg
            .split(',')
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final all = comps.contains('all');
        options = GenerateOptions(
          crudMethods: crudMethods,
          generateEntity: all || comps.contains('entity'),
          generateModel: all || comps.contains('model'),
          generateUseCases:
              all || comps.contains('usecase') || comps.contains('usecases'),
          generateRepository: all || comps.contains('repository'),
          generateBindings:
              all || comps.contains('binding') || comps.contains('bindings'),
          generateRemoteData:
              all || comps.contains('remotedata') || comps.contains('data'),
          generateController: all || comps.contains('controller'),
          generatePage: all || comps.contains('page'),
          generateForm: all || comps.contains('form'),
          generateRoute: all || comps.contains('route'),
          dryRun: dryRun,
          force: force,
        );
      } else {
        if (nonInteractive) {
          options = GenerateOptions(
            crudMethods: crudMethods,
            dryRun: dryRun,
            force: force,
          );
        } else {
          options = _promptGenerationOptions(
            crudMethods,
            dryRun: dryRun,
            force: force,
          );
        }
      }

      if (!isJsonOutput) {
        _io.writeln(
          TerminalStyle.info(
            dryRun
                ? '🔍 Running dry-run code generation...'
                : '⏳ Starting code generation...',
          ),
        );
      }

      final rawState = argResults?['state'] as String?;
      final rawHttp = argResults?['http'] as String?;
      final rawRouter = argResults?['router'] as String?;
      final rawBlocStyle = argResults?['bloc-style'] as String?;

      final engine = GeneratorEngine(
        workingDirectory: _workingDirectory,
        logger: isJsonOutput ? (_) {} : (line) => _io.writeln(line),
      );
      final result = await engine.generate(
        jsonOrPath: jsonOrPath,
        jsonFilePath: jsonFilePath,
        rootClass: rootClass,
        feature: featureName,
        crudMethods: crudMethods,
        options: options,
        state: rawState != null ? StateType.parse(rawState) : null,
        http: rawHttp != null ? HttpClientType.parse(rawHttp) : null,
        router: rawRouter != null ? RouterType.parse(rawRouter) : null,
        blocStyle: rawBlocStyle != null ? BlocStyle.parse(rawBlocStyle) : null,
      );

      if (isJsonOutput) {
        _io.writeln(
          jsonEncode(
            buildJsonOutputEnvelope(
              ok: true,
              command: name,
              dryRun: result.dryRun,
              feature: featureName,
              className: rootClass,
              created: result.createdFiles,
              updated: result.updatedFiles,
              skipped: result.skippedFiles,
              warnings: result.warnings,
            ),
          ),
        );
        return;
      }

      if (dryRun) {
        _io.writeln(
          TerminalStyle.info(
            '\nDry-run summary: '
            '${result.createdFiles.length} create, '
            '${result.updatedFiles.length} update, '
            '${result.skippedFiles.length} skip.',
          ),
        );
      } else {
        _io.writeln(TerminalStyle.success('\n🎉 Code generated successfully!'));
      }
      for (final warning in result.warnings) {
        _io.writeln(TerminalStyle.warning('⚠ $warning'));
      }
    } on GeneratorException catch (e) {
      if (isJsonOutput) {
        _io.writeln(
          jsonEncode(
            buildJsonOutputEnvelope(
              ok: false,
              command: name,
              dryRun: dryRun,
              feature: featureName,
              className: rootClass,
              errorCode: errorCodeForException(e),
              errorMessage: e.toString(),
            ),
          ),
        );
        _io.setExitCode(1);
        return;
      }
      // Preserve exception propagation for pre-engine flag validation in
      // human/headless callers while handling engine failures via exitCode.
      if (_isFlagValidationFailure(e)) {
        rethrow;
      }
      _io.writeError(
        TerminalStyle.error('\n💥 Generation failed: ${e.message}'),
      );
      if (e.details != null) {
        _io.writeError(TerminalStyle.warning('Details: ${e.details}'));
      }
      _io.setExitCode(1);
    } catch (e) {
      if (isJsonOutput) {
        _io.writeln(
          jsonEncode(
            buildJsonOutputEnvelope(
              ok: false,
              command: name,
              dryRun: dryRun,
              feature: featureName,
              className: rootClass,
              errorCode: errorCodeForException(e),
              errorMessage: e.toString(),
            ),
          ),
        );
        _io.setExitCode(1);
        return;
      }
      _io.writeError(TerminalStyle.error('\n💥 Unexpected error: $e'));
      _io.setExitCode(1);
    }
  }

  static bool _isFlagValidationFailure(GeneratorException e) {
    if (e is! GenerationException) return false;
    final msg = e.message;
    return msg.startsWith('Missing required ') ||
        msg.startsWith('Invalid --feature ') ||
        msg.startsWith('Invalid --class ') ||
        msg.startsWith('The --crud option ') ||
        msg.startsWith('Invalid CRUD method') ||
        msg.startsWith('Options --json and --json-file ') ||
        msg.startsWith('The --json-file option ');
  }

  /// Counts unescaped net brace balance (`{` minus `}`) outside JSON strings.
  static int countJsonBraces(String input) {
    int count = 0;
    bool inString = false;
    bool escaped = false;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (inString) {
        if (ch == r'\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        continue;
      }
      if (ch == '"') {
        inString = true;
      } else if (ch == '{') {
        count++;
      } else if (ch == '}') {
        count--;
      }
    }

    return count;
  }

  // ──────────────────────────────────────
  // Prompt for general input
  // ──────────────────────────────────────
  Future<String> _promptInput(
    String prompt, {
    bool required = false,
    String? defaultValue,
    String? errorMessage,
    bool Function(String)? validator,
  }) async {
    while (true) {
      final defaultText = defaultValue != null
          ? TerminalStyle.info(' (default: $defaultValue)')
          : '';

      _io.write('${TerminalStyle.bold('?')} $prompt$defaultText: ');
      String? input = _io.readLine();

      if (input == null || input.trim().isEmpty) {
        if (defaultValue != null) {
          _io.writeln(
              TerminalStyle.info('✓ Using default value: $defaultValue'));
          return defaultValue;
        }
        if (required) {
          _io.writeln(TerminalStyle.error('✕ This field is required.'));
          continue;
        }
        return '';
      }

      input = input.trim();

      // Handle multiline JSON paste
      if (input.startsWith('{') && !input.endsWith('}')) {
        String fullInput = input;
        int balance = countJsonBraces(input);
        while (balance > 0) {
          final String? nextLine = _io.readLine();
          if (nextLine == null) break;
          fullInput += '\n$nextLine';
          balance += countJsonBraces(nextLine);
        }
        input = fullInput;
      }

      if (validator != null && !validator(input)) {
        _io.writeln(TerminalStyle.error('✕ $errorMessage'));
        continue;
      }

      return input;
    }
  }

  // ──────────────────────────────────────
  // Prompt for CRUD methods
  // ──────────────────────────────────────
  Future<List<String>> _promptCrudMethods() async {
    const crudOptions = {
      '1': 'list',
      '2': 'get',
      '3': 'add',
      '4': 'update',
      '5': 'delete',
      '0': 'all',
    };

    _io.writeln(TerminalStyle.bold('\n🛠️  Select CRUD Methods:'));
    _io.writeln(
        'Choose operations to implement (comma separated, e.g., 1,2,3)');

    for (final entry in crudOptions.entries) {
      if (entry.key != '0') {
        _io.writeln(
          '  ${TerminalStyle.info('[${entry.key}]')} '
          '${entry.value[0].toUpperCase()}${entry.value.substring(1)}',
        );
      }
    }
    _io.writeln('  ${TerminalStyle.info('[0]')} All (Default)');
    _io.writeln('  ${TerminalStyle.info('[q]')} Quit');

    while (true) {
      _io.write('  ${TerminalStyle.bold('?')} Selection: ');
      final input = _io.readLine()?.trim() ?? '';

      if (input.toLowerCase() == 'q') {
        throw Exception('Operation cancelled by user');
      }

      if (input.isEmpty || input == '0') {
        _io.writeln('${TerminalStyle.success('✓')} Selected all CRUD methods');
        return List<String>.from(_validCrudMethods);
      }

      final selectedNumbers = input.split(',');
      final invalidInputs = <String>[];
      final validNumbers = <String>[];

      for (final number in selectedNumbers) {
        final trimmed = number.trim();
        if (trimmed.isNotEmpty) {
          if (crudOptions.containsKey(trimmed)) {
            if (trimmed != '0') validNumbers.add(trimmed);
          } else {
            invalidInputs.add(trimmed);
          }
        }
      }

      if (invalidInputs.isNotEmpty) {
        _io.writeln(
          TerminalStyle.error(
            'Invalid input: ${invalidInputs.join(', ')}\n'
            'Please enter numbers between 0-5 separated by commas.',
          ),
        );
        continue;
      }

      if (validNumbers.isEmpty) {
        _io.writeln(
          TerminalStyle.warning(
            'No valid methods selected. Using default (All).',
          ),
        );
        return List<String>.from(_validCrudMethods);
      }

      final uniqueNumbers = validNumbers.toSet().toList()..sort();
      final selectedMethods =
          uniqueNumbers.map((n) => crudOptions[n]!).toList();

      final methodNames = selectedMethods
          .map((m) => m[0].toUpperCase() + m.substring(1))
          .join(', ');
      _io.writeln('${TerminalStyle.success('✓')} Selected: $methodNames');

      return selectedMethods;
    }
  }

  // ──────────────────────────────────────
  // Prompt for generation options
  // ──────────────────────────────────────
  GenerateOptions _promptGenerationOptions(
    List<String> crudMethods, {
    bool dryRun = false,
    bool force = false,
  }) {
    _io.writeln(TerminalStyle.bold('\n⚙️  Generation Components:'));
    _io.writeln(
        'Select which components to generate (y: Yes, n: Skip, a: All)');
    _io.writeln('─────────────────────────────────────');

    final optionsMap = <String, bool>{
      'Entity': true,
      'Model': true,
      'Use Cases': true,
      'Repository': true,
      'Bindings': true,
      'Remote Data': true,
      'Controller': true,
      'Page': true,
      'Form': true,
      'Route': true,
    };

    for (final entry in optionsMap.entries) {
      final key = entry.key;
      _io.write(
        '  ${TerminalStyle.bold('?')} Generate ${TerminalStyle.info(key)}? [Y/n/a] ',
      );

      final answer = _io.readLine()?.toLowerCase().trim();

      if (answer == 'a' || answer == 'all') {
        _io.writeln(
          '    ${TerminalStyle.success('✓')} Generating all remaining components.',
        );
        break;
      } else if (answer == 'n' || answer == 'no') {
        optionsMap[key] = false;
        _io.writeln('    ${TerminalStyle.warning('✕')} Skipped');
      } else {
        optionsMap[key] = true;
        _io.writeln('    ${TerminalStyle.success('✓')} Included');
      }
    }

    _io.writeln('─────────────────────────────────────');

    return GenerateOptions(
      crudMethods: crudMethods,
      generateEntity: optionsMap['Entity']!,
      generateModel: optionsMap['Model']!,
      generateUseCases: optionsMap['Use Cases']!,
      generateRepository: optionsMap['Repository']!,
      generateBindings: optionsMap['Bindings']!,
      generateRemoteData: optionsMap['Remote Data']!,
      generateController: optionsMap['Controller']!,
      generatePage: optionsMap['Page']!,
      generateForm: optionsMap['Form']!,
      generateRoute: optionsMap['Route']!,
      dryRun: dryRun,
      force: force,
    );
  }
}
