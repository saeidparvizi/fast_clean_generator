import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/generate_code.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';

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

  @override
  String get name => 'generate';

  @override
  String get description =>
      'Generates Flutter code based on a JSON schema with interactive prompts.';

  /// Creates a [GenerateCodeCommand] and registers its CLI flags and options.
  GenerateCodeCommand() {
    argParser.addOption(
      'json',
      abbr: 'j',
      help: 'The JSON file path or JSON string.',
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
    argParser.addFlag(
      'headless',
      help: 'Run without interactive prompts.',
      negatable: false,
    );
  }

  @override
  Future<void> run() async {
    final isHeadless = argResults?['headless'] as bool? ?? false;

    if (!isHeadless) {
      print(
        TerminalStyle.bold(
          r'  _____           _     _____ _                       ',
        ),
      );
      print(
        TerminalStyle.bold(
          r' |  ___|         | |   /  __ \ |                      ',
        ),
      );
      print(
        TerminalStyle.bold(
          r' | |__  __ _ ___| |_  | /  \/ | ___  __ _ _ __       ',
        ),
      );
      print(
        TerminalStyle.bold(
          r' |  __|/ _` / __| __| | |   | |/ _ \/ _` | ' "'" r'_ \      ',
        ),
      );
      print(
        TerminalStyle.bold(
          r' | |  | (_| \__ \ |_  | \__/\ |  __/ (_| | | | |     ',
        ),
      );
      print(
        TerminalStyle.bold(
          r' |_|   \__,_|___/\__|  \____/_|\___|\__,_|_| |_|     ',
        ),
      );
      print('');
      print(
        TerminalStyle.bold(
          '   F A S T   C L E A N   G E N E R A T O R  [V$kGeneratorVersion]',
        ),
      );
      print('');
    }

    // 1. JSON Schema
    String? jsonOrPath = argResults?['json'] as String?;

    // In some shell environments, surrounding single quotes may be preserved
    if (jsonOrPath != null &&
        jsonOrPath.length >= 2 &&
        jsonOrPath.startsWith("'") &&
        jsonOrPath.endsWith("'")) {
      jsonOrPath = jsonOrPath.substring(1, jsonOrPath.length - 1);
    }

    if (jsonOrPath == null || jsonOrPath.trim().isEmpty) {
      if (isHeadless) {
        // Default to schema.json in headless mode instead of throwing error
        jsonOrPath = 'tool/schema.json';
      } else {
        jsonOrPath = await _promptInput(
          'Enter the JSON file path or JSON string',
          required: false,
          defaultValue: 'tool/schema.json',
        );
      }
    }

    // 2. Feature Name
    String? featureName = (argResults?['feature'] as String?)?.trim();
    if (featureName == null || featureName.isEmpty) {
      if (isHeadless) {
        throw GenerationException(
          'Missing required --feature argument in headless mode.',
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
    String? rootClass = (argResults?['class'] as String?)?.trim();
    if (rootClass == null || rootClass.isEmpty) {
      if (isHeadless) {
        throw GenerationException(
          'Missing required --class argument in headless mode.',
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
      if (isHeadless) {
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
      );
    } else {
      if (isHeadless) {
        options = GenerateOptions(crudMethods: crudMethods);
      } else {
        options = _promptGenerationOptions(crudMethods);
      }
    }

    print(TerminalStyle.info('⏳ Starting code generation...'));

    try {
      final engine = GeneratorEngine();
      await engine.generate(
        jsonOrPath: jsonOrPath,
        rootClass: rootClass,
        feature: featureName,
        crudMethods: crudMethods,
        options: options,
      );

      print(TerminalStyle.success('\n🎉 Code generated successfully!'));
    } on GeneratorException catch (e) {
      stderr.writeln(
        TerminalStyle.error('\n💥 Generation failed: ${e.message}'),
      );
      if (e.details != null) {
        stderr.writeln(TerminalStyle.warning('Details: ${e.details}'));
      }
      exitCode = 1;
    } catch (e) {
      stderr.writeln(TerminalStyle.error('\n💥 Unexpected error: $e'));
      exitCode = 1;
    }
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

      stdout.write('${TerminalStyle.bold('?')} $prompt$defaultText: ');
      String? input = stdin.readLineSync();

      if (input == null || input.trim().isEmpty) {
        if (defaultValue != null) {
          print(TerminalStyle.info('✓ Using default value: $defaultValue'));
          return defaultValue;
        }
        if (required) {
          print(TerminalStyle.error('✕ This field is required.'));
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
          final String? nextLine = stdin.readLineSync();
          if (nextLine == null) break;
          fullInput += '\n$nextLine';
          balance += countJsonBraces(nextLine);
        }
        input = fullInput;
      }

      if (validator != null && !validator(input)) {
        print(TerminalStyle.error('✕ $errorMessage'));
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

    print(TerminalStyle.bold('\n🛠️  Select CRUD Methods:'));
    print('Choose operations to implement (comma separated, e.g., 1,2,3)');

    for (final entry in crudOptions.entries) {
      if (entry.key != '0') {
        print(
          '  ${TerminalStyle.info('[${entry.key}]')} '
          '${entry.value[0].toUpperCase()}${entry.value.substring(1)}',
        );
      }
    }
    print('  ${TerminalStyle.info('[0]')} All (Default)');
    print('  ${TerminalStyle.info('[q]')} Quit');

    while (true) {
      stdout.write('  ${TerminalStyle.bold('?')} Selection: ');
      final input = stdin.readLineSync()?.trim() ?? '';

      if (input.toLowerCase() == 'q') {
        throw Exception('Operation cancelled by user');
      }

      if (input.isEmpty || input == '0') {
        print('${TerminalStyle.success('✓')} Selected all CRUD methods');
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
        print(
          TerminalStyle.error(
            'Invalid input: ${invalidInputs.join(', ')}\n'
            'Please enter numbers between 0-5 separated by commas.',
          ),
        );
        continue;
      }

      if (validNumbers.isEmpty) {
        print(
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
      print('${TerminalStyle.success('✓')} Selected: $methodNames');

      return selectedMethods;
    }
  }

  // ──────────────────────────────────────
  // Prompt for generation options
  // ──────────────────────────────────────
  GenerateOptions _promptGenerationOptions(List<String> crudMethods) {
    print(TerminalStyle.bold('\n⚙️  Generation Components:'));
    print('Select which components to generate (y: Yes, n: Skip, a: All)');
    print('─────────────────────────────────────');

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

    bool generateAll = false;

    for (final entry in optionsMap.entries) {
      final key = entry.key;
      stdout.write(
        '  ${TerminalStyle.bold('?')} Generate ${TerminalStyle.info(key)}? [Y/n/a] ',
      );

      final answer = stdin.readLineSync()?.toLowerCase().trim();

      if (answer == 'a' || answer == 'all') {
        generateAll = true;
        print(
          '    ${TerminalStyle.success('✓')} Generating all remaining components.',
        );
        break;
      } else if (answer == 'n' || answer == 'no') {
        optionsMap[key] = false;
        print('    ${TerminalStyle.warning('✕')} Skipped');
      } else {
        optionsMap[key] = true;
        print('    ${TerminalStyle.success('✓')} Included');
      }
    }

    if (generateAll) {
      optionsMap.updateAll((key, value) => true);
    }

    print('─────────────────────────────────────');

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
    );
  }
}
