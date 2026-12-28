/// Structured outcome returned by `GeneratorEngine.generate` and AI init flows.
///
/// All file paths are relative POSIX paths (using `/` separators) rooted at
/// the target project directory.
class GenerationResult {
  /// Relative POSIX paths of files created (or planned to be created).
  final List<String> createdFiles;

  /// Relative POSIX paths of files updated (or planned to be updated).
  final List<String> updatedFiles;

  /// Relative POSIX paths of files skipped without modification.
  final List<String> skippedFiles;

  /// Non-fatal warnings emitted during planning or generation.
  final List<String> warnings;

  /// Whether execution ran in preview-only dry-run mode without disk writes.
  final bool dryRun;

  /// Creates an immutable [GenerationResult] from the supplied path lists.
  GenerationResult({
    List<String> createdFiles = const [],
    List<String> updatedFiles = const [],
    List<String> skippedFiles = const [],
    List<String> warnings = const [],
    this.dryRun = false,
  })  : createdFiles = List<String>.unmodifiable(createdFiles),
        updatedFiles = List<String>.unmodifiable(updatedFiles),
        skippedFiles = List<String>.unmodifiable(skippedFiles),
        warnings = List<String>.unmodifiable(warnings);

  /// Converts this result to a JSON-encodable map.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'dryRun': dryRun,
        'created': createdFiles,
        'updated': updatedFiles,
        'skipped': skippedFiles,
        'warnings': warnings,
      };
}
