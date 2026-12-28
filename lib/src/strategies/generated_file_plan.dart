import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../helpers/file_helpers.dart';
import '../models/generation_result.dart';

/// Overwrite policy applied by [FilePlanExecutor] when a target file exists.
enum FileOverwritePolicy {
  /// Skip existing files with a warning unless `force` is `true`.
  skipIfExists,

  /// Update existing files cleanly via incremental merging even when `force`
  /// is `false`.
  mergeable,

  /// Always overwrite existing files when content differs.
  alwaysOverwrite,
}

/// Declarative file write or incremental merge plan emitted by a strategy.
class GeneratedFilePlan {
  /// Target path relative to the Flutter project root.
  final String relativePath;

  /// Static file contents to write when [builder] is `null`.
  final String? content;

  /// Optional incremental builder receiving the current file contents (or
  /// `null` if the file does not exist yet).
  final FutureOr<String> Function(String? existingContent)? builder;

  /// Policy controlling how existing files are handled.
  final FileOverwritePolicy policy;

  /// Log prefix used when the file is created.
  final String createdLabel;

  /// Log prefix used when the file is updated.
  final String updatedLabel;

  /// Creates an immutable [GeneratedFilePlan] with static [content].
  const GeneratedFilePlan({
    required this.relativePath,
    required String this.content,
    this.policy = FileOverwritePolicy.skipIfExists,
    this.createdLabel = 'Generated',
    this.updatedLabel = 'Updated',
  }) : builder = null;

  /// Creates a [GeneratedFilePlan] whose contents are computed lazily from the
  /// existing file text via [builder].
  const GeneratedFilePlan.merge({
    required this.relativePath,
    required FutureOr<String> Function(String? existingContent) this.builder,
    this.policy = FileOverwritePolicy.mergeable,
    this.createdLabel = 'Generated',
    this.updatedLabel = 'Updated',
  }) : content = null;

  /// Normalized POSIX representation of [relativePath].
  String get posixPath => toPosixPath(relativePath);

  /// Computes the desired file content given [existingContent].
  Future<String> resolveContent(String? existingContent) async {
    final mergeBuilder = builder;
    if (mergeBuilder != null) {
      return await mergeBuilder(existingContent);
    }
    return content ?? '';
  }
}

/// Executes a sequence of [GeneratedFilePlan] entries against disk (or
/// previews them in dry-run mode) and returns a [GenerationResult].
class FilePlanExecutor {
  /// Creates a [FilePlanExecutor].
  const FilePlanExecutor();

  /// Applies [plans] inside [workingDirectory] respecting [dryRun] and [force].
  ///
  /// Optional [validatePath] runs before each relative path is touched so
  /// callers such as the MCP server can enforce root containment.
  Future<GenerationResult> execute(
    List<GeneratedFilePlan> plans, {
    required String workingDirectory,
    required bool dryRun,
    required bool force,
    required void Function(String line) log,
    void Function(String path)? validatePath,
  }) async {
    final createdFiles = <String>[];
    final updatedFiles = <String>[];
    final skippedFiles = <String>[];
    final warnings = <String>[];

    for (final plan in plans) {
      validatePath?.call(plan.relativePath);
      final posixPath = plan.posixPath;
      final fullPath = p.join(workingDirectory, plan.relativePath);
      final file = File(fullPath);

      if (!file.existsSync()) {
        final nextContent = await plan.resolveContent(null);
        createdFiles.add(posixPath);
        if (!dryRun) {
          await writeFile(fullPath, nextContent);
        }
        log(
          dryRun
              ? '[dry-run] Would create: $posixPath'
              : '${plan.createdLabel}: $posixPath',
        );
        continue;
      }

      final existing = await file.readAsString();
      final nextContent = await plan.resolveContent(existing);
      if (existing.trimRight() == nextContent.trimRight()) {
        skippedFiles.add(posixPath);
        log(
          dryRun
              ? '[dry-run] Would skip (unchanged): $posixPath'
              : 'Skipped (unchanged): $posixPath',
        );
        continue;
      }

      final canOverwrite =
          plan.policy != FileOverwritePolicy.skipIfExists || force;
      if (!canOverwrite) {
        skippedFiles.add(posixPath);
        warnings.add(
          'Skipped existing file (pass --force to overwrite): $posixPath',
        );
        log(
          dryRun
              ? '[dry-run] Would skip (exists; pass --force to overwrite): $posixPath'
              : 'Skipped (exists; pass --force to overwrite): $posixPath',
        );
        continue;
      }

      updatedFiles.add(posixPath);
      if (!dryRun) {
        await writeFile(fullPath, nextContent);
      }
      log(
        dryRun
            ? '[dry-run] Would update: $posixPath'
            : '${plan.updatedLabel}: $posixPath',
      );
    }

    return GenerationResult(
      createdFiles: createdFiles,
      updatedFiles: updatedFiles,
      skippedFiles: skippedFiles,
      warnings: warnings,
      dryRun: dryRun,
    );
  }
}
