import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../blueprint/stack_config.dart';
import '../exceptions/generator_exception.dart';
import '../generators/ai_templates.dart';
import '../helpers/cli_io.dart';
import '../helpers/file_helpers.dart';
import '../helpers/json_output.dart';
import '../helpers/terminal_style.dart';
import '../models/generation_result.dart';

/// All concrete AI instruction targets installed by `fcg ai-init`.
const List<String> kAllAiTargets = <String>[
  'skill',
  'cursor',
  'agents',
  'copilot',
];

const Set<String> _validAiTargets = <String>{
  'all',
  ...kAllAiTargets,
};

/// Relative filesystem path for an AI target identifier.
String aiTargetRelativePath(String target) {
  switch (target) {
    case 'skill':
      return p.join(
        '.agents',
        'skills',
        'fast-clean-architecture',
        'SKILL.md',
      );
    case 'cursor':
      return p.join(
        '.cursor',
        'rules',
        'fast-clean-architecture.mdc',
      );
    case 'agents':
      return 'AGENTS.md';
    case 'copilot':
      return p.join('.github', 'copilot-instructions.md');
    default:
      throw GenerationException(
        'Invalid --target value(s): $target.',
        'Allowed values: ${_validAiTargets.join(', ')}.',
      );
  }
}

/// Validates and expands a list of target tokens (supporting `'all'`).
List<String> normalizeAiTargets(Iterable<String> rawTargets) {
  final tokens = rawTargets
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();

  if (tokens.isEmpty) {
    throw GenerationException(
      'The --target option must specify at least one valid target: '
      '${_validAiTargets.join(', ')}.',
    );
  }

  final invalid = tokens.where((t) => !_validAiTargets.contains(t)).toList();
  if (invalid.isNotEmpty) {
    throw GenerationException(
      'Invalid --target value(s): ${invalid.join(', ')}.',
      'Allowed values: ${_validAiTargets.join(', ')}.',
    );
  }

  if (tokens.contains('all')) {
    return List<String>.from(kAllAiTargets);
  }
  return kAllAiTargets.where(tokens.contains).toList();
}

/// Installs or previews AI agent instruction files inside [workingDirectory].
///
/// Returns a [GenerationResult] containing created, updated, skipped POSIX
/// paths and warnings. Optional [validatePath] is invoked before accessing each
/// target path so callers (such as the MCP server) can enforce containment.
Future<GenerationResult> installAiSkills({
  required String workingDirectory,
  required List<String> targets,
  StateType? state,
  bool dryRun = false,
  bool force = false,
  void Function(String line)? log,
  void Function(String path)? validatePath,
}) async {
  final normalized = normalizeAiTargets(targets);
  final emit = log ?? (_) {};
  final createdFiles = <String>[];
  final updatedFiles = <String>[];
  final skippedFiles = <String>[];
  final warnings = <String>[];
  final stack = StackConfig.resolve(
    workingDirectory: workingDirectory,
    stateOverride: state,
  );
  final guardedBlock = buildGuardedInstructionsBlock(stack: stack);

  void checkPath(String relPath) {
    if (validatePath != null) {
      validatePath(relPath);
    }
  }

  Future<void> applyStandalone(String relPath, String content) async {
    checkPath(relPath);
    final posixPath = toPosixPath(relPath);
    final fullPath = p.join(workingDirectory, relPath);
    final file = File(fullPath);

    if (!file.existsSync()) {
      createdFiles.add(posixPath);
      if (!dryRun) {
        await writeFile(fullPath, content);
      }
      emit(
        dryRun
            ? '[dry-run] Would create: $posixPath'
            : TerminalStyle.success('  ✓ Created: $posixPath'),
      );
      return;
    }

    final existing = await file.readAsString();
    if (existing.trimRight() == content.trimRight()) {
      skippedFiles.add(posixPath);
      emit(
        dryRun
            ? '[dry-run] Would skip (unchanged): $posixPath'
            : '  • Skipped (unchanged): $posixPath',
      );
      return;
    }

    if (!force) {
      skippedFiles.add(posixPath);
      warnings.add(
        'Skipped existing file (pass --force to overwrite): $posixPath',
      );
      emit(
        TerminalStyle.warning(
          dryRun
              ? '[dry-run] Would skip (exists; pass --force to overwrite): $posixPath'
              : '  ⚠ Skipped (exists; pass --force to overwrite): $posixPath',
        ),
      );
      return;
    }

    updatedFiles.add(posixPath);
    if (!dryRun) {
      await writeFile(fullPath, content);
    }
    emit(
      dryRun
          ? '[dry-run] Would update: $posixPath'
          : TerminalStyle.success('  ✓ Updated: $posixPath'),
    );
  }

  Future<void> applyMarkerGuarded(String relPath) async {
    checkPath(relPath);
    final posixPath = toPosixPath(relPath);
    final fullPath = p.join(workingDirectory, relPath);
    final file = File(fullPath);

    if (!file.existsSync()) {
      final merged = mergeMarkerSection(
        existingContent: '',
        guardedBlock: guardedBlock,
      );
      createdFiles.add(posixPath);
      if (!dryRun) {
        await writeFile(fullPath, merged.content);
      }
      emit(
        dryRun
            ? '[dry-run] Would create: $posixPath'
            : TerminalStyle.success('  ✓ Created: $posixPath'),
      );
      return;
    }

    final existing = await file.readAsString();
    final merged = mergeMarkerSection(
      existingContent: existing,
      guardedBlock: guardedBlock,
    );

    if (merged.warning != null) {
      skippedFiles.add(posixPath);
      warnings.add('$posixPath: ${merged.warning}');
      emit(
        TerminalStyle.warning('  ⚠ Skipped: $posixPath (${merged.warning})'),
      );
      return;
    }

    if (merged.content.trimRight() == existing.trimRight()) {
      skippedFiles.add(posixPath);
      emit(
        dryRun
            ? '[dry-run] Would skip (unchanged): $posixPath'
            : '  • Skipped (unchanged): $posixPath',
      );
      return;
    }

    updatedFiles.add(posixPath);
    if (!dryRun) {
      await File(fullPath).parent.create(recursive: true);
      final content = merged.content.endsWith('\n')
          ? merged.content
          : '${merged.content}\n';
      await File(fullPath).writeAsString(content);
    }
    emit(
      dryRun
          ? '[dry-run] Would update: $posixPath'
          : TerminalStyle.success('  ✓ Updated: $posixPath'),
    );
  }

  for (final target in normalized) {
    final relPath = aiTargetRelativePath(target);
    switch (target) {
      case 'skill':
        await applyStandalone(relPath, buildAgentSkillTemplate(stack: stack));
        break;
      case 'cursor':
        await applyStandalone(relPath, buildCursorRuleTemplate(stack: stack));
        break;
      case 'agents':
      case 'copilot':
        await applyMarkerGuarded(relPath);
        break;
    }
  }

  return GenerationResult(
    createdFiles: createdFiles,
    updatedFiles: updatedFiles,
    skippedFiles: skippedFiles,
    warnings: warnings,
    dryRun: dryRun,
  );
}

/// Installs AI agent skill and instruction files teaching coding assistants
/// how to invoke `fcg` deterministically.
class AiInitCommand extends Command<void> {
  final String? _workingDirectory;
  final CliIO _io;

  @override
  String get name => 'ai-init';

  @override
  String get description =>
      'Installs Agent Skill, Cursor rule, AGENTS.md, and Copilot instructions for fcg.';

  /// Creates an [AiInitCommand] and registers its CLI flags and options.
  ///
  /// Optional [workingDirectory] and [io] adapters can be supplied for
  /// isolated testing without mutating global process state.
  AiInitCommand({
    String? workingDirectory,
    CliIO? io,
  })  : _workingDirectory = workingDirectory,
        _io = io ?? CliIO() {
    argParser.addOption(
      'target',
      help:
          'Comma-separated targets to install: all, skill, cursor, copilot, agents.',
      defaultsTo: 'all',
    );
    argParser.addOption(
      'state',
      help:
          'Override stack guidance (defaults to fcg.yaml, pubspec.yaml inference, or getx).',
      allowed: ['getx', 'bloc', 'riverpod'],
    );
    argParser.addFlag(
      'dry-run',
      help: 'Preview files that would be created or updated without writing.',
      negatable: false,
    );
    argParser.addFlag(
      'force',
      help:
          'Overwrite existing standalone AI skill/rule files (SKILL.md and .cursor/rules).',
      negatable: false,
    );
    argParser.addFlag(
      'json-output',
      help:
          'Emit a single strictly valid JSON object to stdout without ANSI codes.',
      negatable: false,
    );
  }

  @override
  Future<void> run() async {
    final dryRun = argResults?['dry-run'] as bool? ?? false;
    final force = argResults?['force'] as bool? ?? false;
    final isJsonOutput = argResults?['json-output'] as bool? ?? false;
    final rootDir = _workingDirectory ?? Directory.current.path;

    try {
      final rawTarget = argResults?['target'] as String? ?? 'all';
      final rawState = argResults?['state'] as String?;
      final result = await installAiSkills(
        workingDirectory: rootDir,
        targets: rawTarget.split(','),
        state: rawState != null ? StateType.parse(rawState) : null,
        dryRun: dryRun,
        force: force,
        log: isJsonOutput ? null : _io.writeln,
      );

      if (isJsonOutput) {
        _io.writeln(
          jsonEncode(
            buildJsonOutputEnvelope(
              ok: true,
              command: name,
              dryRun: dryRun,
              created: result.createdFiles,
              updated: result.updatedFiles,
              skipped: result.skippedFiles,
              warnings: result.warnings,
            ),
          ),
        );
        return;
      }

      _io.writeln(
        dryRun
            ? TerminalStyle.info(
                '\nDry-run summary: '
                '${result.createdFiles.length} create, '
                '${result.updatedFiles.length} update, '
                '${result.skippedFiles.length} skip.',
              )
            : TerminalStyle.success(
                '\n✅ AI instructions installed successfully!',
              ),
      );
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
              errorCode: errorCodeForException(e),
              errorMessage: e.toString(),
            ),
          ),
        );
        _io.setExitCode(1);
        return;
      }
      rethrow;
    } catch (e) {
      if (isJsonOutput) {
        _io.writeln(
          jsonEncode(
            buildJsonOutputEnvelope(
              ok: false,
              command: name,
              dryRun: dryRun,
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
}
