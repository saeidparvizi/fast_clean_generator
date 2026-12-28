import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/ai_init_command.dart';
import 'package:fast_clean_generator/src/commands/create_project_command.dart';
import 'package:fast_clean_generator/src/commands/generate_code_command.dart';
import 'package:fast_clean_generator/src/commands/init_project_command.dart';
import 'package:fast_clean_generator/src/commands/mcp_command.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/helpers/json_output.dart';
import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';

void main(List<String> args) async {
  final runner = CommandRunner<void>(
    'fast_clean_gen',
    'Flutter Clean Architecture Code Generator',
  );

  runner.argParser.addFlag(
    'version',
    abbr: 'v',
    negatable: false,
    help: 'Print the current version of fast_clean_generator.',
  );

  runner.addCommand(GenerateCodeCommand());
  runner.addCommand(InitProjectCommand());
  runner.addCommand(CreateProjectCommand());
  runner.addCommand(AiInitCommand());
  runner.addCommand(McpCommand());

  if (args.length == 1 && (args.first == '--version' || args.first == '-v')) {
    stdout.writeln('fast_clean_generator v$kGeneratorVersion');
    return;
  }

  final commandName =
      args.isNotEmpty && !args.first.startsWith('-') ? args.first : '';
  final wantsJson = commandName != 'mcp' && args.contains('--json-output');
  final dryRun = args.contains('--dry-run');

  try {
    await runner.run(args);
  } on UsageException catch (e) {
    if (wantsJson) {
      stdout.writeln(
        jsonEncode(
          buildJsonOutputEnvelope(
            ok: false,
            command: commandName,
            dryRun: dryRun,
            errorCode: 'usage_error',
            errorMessage: e.message,
          ),
        ),
      );
      exit(1);
    }
    stderr.writeln(e);
    exit(1);
  } on GeneratorException catch (e) {
    if (wantsJson) {
      stdout.writeln(
        jsonEncode(
          buildJsonOutputEnvelope(
            ok: false,
            command: commandName,
            dryRun: dryRun,
            errorCode: errorCodeForException(e),
            errorMessage: e.toString(),
          ),
        ),
      );
      exit(1);
    }
    stderr.writeln(e);
    exit(1);
  }
}
