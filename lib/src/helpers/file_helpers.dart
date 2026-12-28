import 'dart:io';

import 'package:path/path.dart' as p;

/// Writes [content] to [path], creating parent directories as needed.
///
/// When [appendIfExists] is `true` and the file already exists, [content] is
/// appended only if its trimmed text is not already present.
Future<void> writeFile(
  String path,
  String content, {
  bool appendIfExists = false,
}) async {
  final f = File(p.normalize(path));
  await f.create(recursive: true);

  if (appendIfExists && f.existsSync()) {
    final oldContent = await f.readAsString();
    final trimmedNew = content.trim();
    // Append only if the exact block isn't already present
    if (!oldContent.contains(trimmedNew)) {
      final joined = [
        oldContent.trimRight(),
        '',
        trimmedNew,
      ].join('\n');
      await f.writeAsString('$joined\n');
    }
  } else {
    // Write fresh with trailing newline (clean for diffs)
    await f.writeAsString('${content.trimRight()}\n');
  }
}

/// Inserts [importLine] into [src] if an identical import is not present.
///
/// Preserves existing leading comments and inserts after the last top-level
/// `import` directive.
String ensureImportOnce(String src, String importLine) {
  final trimmedImport = importLine.trim();
  if (RegExp(
    '^${RegExp.escape(trimmedImport)}\\s*\$',
    multiLine: true,
  ).hasMatch(src)) {
    return src;
  }

  final lines = src.split('\n');
  int lastImportIndex = -1;
  final importPattern = RegExp(r'''^\s*import\s+['"][^'"]+['"].*;\s*$''');

  for (int i = 0; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    if (importPattern.hasMatch(trimmed)) {
      lastImportIndex = i;
      continue;
    }
    // Stop scanning once declarations begin after comments/blank lines/imports
    if (trimmed.isEmpty ||
        trimmed.startsWith('//') ||
        trimmed.startsWith('library') ||
        trimmed.startsWith('part ')) {
      continue;
    }
    break;
  }

  if (lastImportIndex >= 0) {
    lines.insert(lastImportIndex + 1, trimmedImport);
    return lines.join('\n');
  }

  if (src.isEmpty) {
    return '$trimmedImport\n';
  }
  return '$trimmedImport\n$src';
}

/// Converts a normalized filesystem path [path] to POSIX `/` separators.
String toPosixPath(String path) {
  final normalized = p.normalize(path);
  return p.posix.joinAll(p.split(normalized));
}
