import 'dart:io';

import 'package:path/path.dart' as p;

/// Structured error thrown when an MCP tool call fails validation, security
/// checks, or execution.
class McpToolException implements Exception {
  /// Stable machine-readable error code (for example `'path_traversal'`).
  final String code;

  /// Human-readable description of the failure.
  final String message;

  /// Creates an [McpToolException] with [code] and [message].
  const McpToolException(this.code, this.message);

  @override
  String toString() => message;
}

/// Validates and resolves [projectPath] to its canonical existing directory.
///
/// Rejects empty paths, null bytes, and non-existent directories.
String resolveProjectRoot(String projectPath) {
  final trimmed = projectPath.trim();
  if (trimmed.isEmpty) {
    throw const McpToolException(
      'invalid_project_path',
      'projectPath must be a non-empty directory path.',
    );
  }
  if (trimmed.contains('\u0000')) {
    throw const McpToolException(
      'path_traversal',
      'projectPath contains an invalid null byte.',
    );
  }

  final absPath = p.normalize(p.absolute(trimmed));
  final dir = Directory(absPath);
  if (!dir.existsSync()) {
    throw McpToolException(
      'invalid_project_path',
      'Project directory does not exist: $trimmed',
    );
  }

  try {
    return p.normalize(dir.resolveSymbolicLinksSync());
  } on FileSystemException catch (e) {
    throw McpToolException(
      'invalid_project_path',
      'Unable to resolve project directory "$trimmed": ${e.message}',
    );
  }
}

/// Ensures [candidatePath] resolves strictly inside [projectRoot] (or equals
/// [projectRoot]), blocking both lexical `..` escapes and symlink escapes.
///
/// Returns the normalized resolved path on success, or throws an
/// [McpToolException] with code `'path_traversal'` on violation.
String assertPathInsideProject(String projectRoot, String candidatePath) {
  if (candidatePath.contains('\u0000')) {
    throw const McpToolException(
      'path_traversal',
      'Path contains an invalid null byte.',
    );
  }

  final rawRoot = p.normalize(p.absolute(projectRoot));
  final root = Directory(rawRoot).existsSync()
      ? p.normalize(Directory(rawRoot).resolveSymbolicLinksSync())
      : rawRoot;
  if (p.isAbsolute(candidatePath)) {
    final normalized = p.normalize(candidatePath);
    if (!_isSameOrWithin(root, normalized)) {
      throw McpToolException(
        'path_traversal',
        'Path "$candidatePath" escapes projectPath "$root".',
      );
    }
    return _checkSymlinkContainment(root, normalized, candidatePath);
  }

  final joined = p.normalize(p.join(root, candidatePath));
  if (!_isSameOrWithin(root, joined)) {
    throw McpToolException(
      'path_traversal',
      'Path "$candidatePath" escapes projectPath "$root".',
    );
  }
  return _checkSymlinkContainment(root, joined, candidatePath);
}

bool _isSameOrWithin(String root, String target) {
  return p.equals(root, target) || p.isWithin(root, target);
}

String _checkSymlinkContainment(
  String root,
  String normalized,
  String originalInput,
) {
  // Walk upward to the deepest existing ancestor so we detect symlinks even
  // when the leaf file has not been created yet.
  var current = normalized;
  final tailSegments = <String>[];

  while (!p.equals(current, root)) {
    final type = FileSystemEntity.typeSync(current, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      try {
        final resolvedAncestor = type == FileSystemEntityType.directory
            ? Directory(current).resolveSymbolicLinksSync()
            : type == FileSystemEntityType.link
                ? Link(current).resolveSymbolicLinksSync()
                : File(current).resolveSymbolicLinksSync();
        final realTarget = tailSegments.isEmpty
            ? p.normalize(resolvedAncestor)
            : p.normalize(
                p.joinAll([resolvedAncestor, ...tailSegments.reversed]),
              );
        if (!_isSameOrWithin(root, realTarget)) {
          throw McpToolException(
            'path_traversal',
            'Path "$originalInput" escapes projectPath "$root" via symlink.',
          );
        }
        return realTarget;
      } on FileSystemException {
        // Broken symlink: check link target directly if possible.
        if (type == FileSystemEntityType.link) {
          final linkTarget = Link(current).targetSync();
          final absLinkTarget = p.isAbsolute(linkTarget)
              ? p.normalize(linkTarget)
              : p.normalize(p.join(p.dirname(current), linkTarget));
          if (!_isSameOrWithin(root, absLinkTarget)) {
            throw McpToolException(
              'path_traversal',
              'Path "$originalInput" escapes projectPath "$root" via symlink.',
            );
          }
        }
        throw McpToolException(
          'path_traversal',
          'Path "$originalInput" resolves through an invalid link.',
        );
      }
    }

    final parent = p.dirname(current);
    if (parent == current) {
      break;
    }
    tailSegments.add(p.basename(current));
    current = parent;
  }

  return normalized;
}
