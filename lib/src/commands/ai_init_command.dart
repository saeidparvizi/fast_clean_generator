import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../exceptions/generator_exception.dart';
import '../generators/ai_templates.dart';
import '../helpers/cli_io.dart';
import '../helpers/file_helpers.dart';
import '../helpers/json_output.dart';
import '../helpers/terminal_style.dart';

/// Installs AI agent skill and instruction files teaching coding assistants
/// how to invoke `fcg` deterministically.
class AiInitCommand extends Command<void> {
  static const List<String> _allTargets = [
    'skill',
    'cursor',
    'agents',
    'copilot',
  ];

  static const Set<String> _validTargets = {
    'all',
    'skill',
    'cursor',
    'agents',
    'copilot',
  };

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

    final createdFiles = <String>[];
    final updatedFiles = <String>[];
    final skippedFiles = <String>[];
    final warnings = <String>[];

    try {
      final targets = _parseTargets(argResults?['target'] as String? ?? 'all');

      final guardedBlock = buildGuardedInstructionsBlock();
      for (final target in targets) {
        switch (target) {
          case 'skill':
            await _applyStandaloneFile(
              rootDir: rootDir,
              relPath: p.join(
                '.agents',
                'skills',
                'fast-clean-architecture',
                'SKILL.md',
              ),
              content: buildAgentSkillTemplate(),
              dryRun: dryRun,
              force: force,
              createdFiles: createdFiles,
              updatedFiles: updatedFiles,
              skippedFiles: skippedFiles,
              warnings: warnings,
              logOutput: !isJsonOutput,
            );
            break;
          case 'cursor':
            await _applyStandaloneFile(
              rootDir: rootDir,
              relPath: p.join(
                '.cursor',
                'rules',
                'fast-clean-architecture.mdc',
              ),
              content: buildCursorRuleTemplate(),
              dryRun: dryRun,
              force: force,
              createdFiles: createdFiles,
              updatedFiles: updatedFiles,
              skippedFiles: skippedFiles,
              warnings: warnings,
              logOutput: !isJsonOutput,
            );
            break;
          case 'agents':
            await _applyMarkerGuardedFile(
              rootDir: rootDir,
              relPath: 'AGENTS.md',
              guardedBlock: guardedBlock,
              dryRun: dryRun,
              createdFiles: createdFiles,
              updatedFiles: updatedFiles,
              skippedFiles: skippedFiles,
              warnings: warnings,
              logOutput: !isJsonOutput,
            );
            break;
          case 'copilot':
            await _applyMarkerGuardedFile(
              rootDir: rootDir,
              relPath: p.join('.github', 'copilot-instructions.md'),
              guardedBlock: guardedBlock,
              dryRun: dryRun,
              createdFiles: createdFiles,
              updatedFiles: updatedFiles,
              skippedFiles: skippedFiles,
              warnings: warnings,
              logOutput: !isJsonOutput,
            );
            break;
        }
      }

      if (isJsonOutput) {
        _io.writeln(
          jsonEncode(
            buildJsonOutputEnvelope(
              ok: true,
              command: name,
              dryRun: dryRun,
              created: createdFiles,
              updated: updatedFiles,
              skipped: skippedFiles,
              warnings: warnings,
            ),
          ),
        );
        return;
      }

      _io.writeln(
        dryRun
            ? TerminalStyle.info(
                '\nDry-run summary: '
                '${createdFiles.length} create, '
                '${updatedFiles.length} update, '
                '${skippedFiles.length} skip.',
              )
            : TerminalStyle.success(
                '\n✅ AI instructions installed successfully!',
              ),
      );
      for (final warning in warnings) {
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

  List<String> _parseTargets(String rawTarget) {
    final tokens = rawTarget
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();

    if (tokens.isEmpty) {
      throw GenerationException(
        'The --target option must specify at least one valid target: '
        '${_validTargets.join(', ')}.',
      );
    }

    final invalid = tokens.where((t) => !_validTargets.contains(t)).toList();
    if (invalid.isNotEmpty) {
      throw GenerationException(
        'Invalid --target value(s): ${invalid.join(', ')}.',
        'Allowed values: ${_validTargets.join(', ')}.',
      );
    }

    if (tokens.contains('all')) {
      return List<String>.from(_allTargets);
    }
    return _allTargets.where(tokens.contains).toList();
  }

  Future<void> _applyStandaloneFile({
    required String rootDir,
    required String relPath,
    required String content,
    required bool dryRun,
    required bool force,
    required List<String> createdFiles,
    required List<String> updatedFiles,
    required List<String> skippedFiles,
    required List<String> warnings,
    required bool logOutput,
  }) async {
    final posixPath = toPosixPath(relPath);
    final fullPath = p.join(rootDir, relPath);
    final file = File(fullPath);

    if (!file.existsSync()) {
      createdFiles.add(posixPath);
      if (!dryRun) {
        await writeFile(fullPath, content);
      }
      if (logOutput) {
        _io.writeln(
          dryRun
              ? '[dry-run] Would create: $posixPath'
              : TerminalStyle.success('  ✓ Created: $posixPath'),
        );
      }
      return;
    }

    final existing = await file.readAsString();
    if (existing.trimRight() == content.trimRight()) {
      skippedFiles.add(posixPath);
      if (logOutput) {
        _io.writeln(
          dryRun
              ? '[dry-run] Would skip (unchanged): $posixPath'
              : '  • Skipped (unchanged): $posixPath',
        );
      }
      return;
    }

    if (!force) {
      skippedFiles.add(posixPath);
      warnings.add(
        'Skipped existing file (pass --force to overwrite): $posixPath',
      );
      if (logOutput) {
        _io.writeln(
          TerminalStyle.warning(
            dryRun
                ? '[dry-run] Would skip (exists; pass --force to overwrite): $posixPath'
                : '  ⚠ Skipped (exists; pass --force to overwrite): $posixPath',
          ),
        );
      }
      return;
    }

    updatedFiles.add(posixPath);
    if (!dryRun) {
      await writeFile(fullPath, content);
    }
    if (logOutput) {
      _io.writeln(
        dryRun
            ? '[dry-run] Would update: $posixPath'
            : TerminalStyle.success('  ✓ Updated: $posixPath'),
      );
    }
  }

  Future<void> _applyMarkerGuardedFile({
    required String rootDir,
    required String relPath,
    required String guardedBlock,
    required bool dryRun,
    required List<String> createdFiles,
    required List<String> updatedFiles,
    required List<String> skippedFiles,
    required List<String> warnings,
    required bool logOutput,
  }) async {
    final posixPath = toPosixPath(relPath);
    final fullPath = p.join(rootDir, relPath);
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
      if (logOutput) {
        _io.writeln(
          dryRun
              ? '[dry-run] Would create: $posixPath'
              : TerminalStyle.success('  ✓ Created: $posixPath'),
        );
      }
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
      if (logOutput) {
        _io.writeln(
          TerminalStyle.warning('  ⚠ Skipped: $posixPath (${merged.warning})'),
        );
      }
      return;
    }

    if (merged.content.trimRight() == existing.trimRight()) {
      skippedFiles.add(posixPath);
      if (logOutput) {
        _io.writeln(
          dryRun
              ? '[dry-run] Would skip (unchanged): $posixPath'
              : '  • Skipped (unchanged): $posixPath',
        );
      }
      return;
    }

    updatedFiles.add(posixPath);
    if (!dryRun) {
      // Preserve exact user formatting outside markers while keeping a trailing newline.
      await File(fullPath).parent.create(recursive: true);
      final normalized = merged.content.endsWith('\n')
          ? merged.content
          : '${merged.content}\n';
      await File(fullPath).writeAsString(normalized);
    }
    if (logOutput) {
      _io.writeln(
        dryRun
            ? '[dry-run] Would update: $posixPath'
            : TerminalStyle.success('  ✓ Updated: $posixPath'),
      );
    }
  }
}
