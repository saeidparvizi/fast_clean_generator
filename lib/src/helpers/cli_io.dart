import 'dart:io';

/// Abstraction over CLI streams and exit code handling for testability.
///
/// Defaults to process-global [stdout], [stderr], [stdin], and [exitCode].
class CliIO {
  final void Function(String line) _writeln;
  final void Function(String text) _write;
  final void Function(String line) _writeError;
  final String? Function() _readLine;
  final void Function(int code) _setExitCode;

  /// Creates a [CliIO] instance using optional injected callbacks.
  CliIO({
    void Function(String line)? writeln,
    void Function(String text)? write,
    void Function(String line)? writeError,
    String? Function()? readLine,
    void Function(int code)? setExitCode,
  })  : _writeln = writeln ?? ((line) => stdout.writeln(line)),
        _write = write ?? stdout.write,
        _writeError = writeError ?? ((line) => stderr.writeln(line)),
        _readLine = readLine ?? stdin.readLineSync,
        _setExitCode = setExitCode ?? _defaultSetExitCode;

  static void _defaultSetExitCode(int code) {
    exitCode = code;
  }

  /// Writes [line] followed by a newline to standard output.
  void writeln([String line = '']) => _writeln(line);

  /// Writes [text] without a trailing newline to standard output.
  void write(String text) => _write(text);

  /// Writes [line] followed by a newline to standard error.
  void writeError(String line) => _writeError(line);

  /// Reads a single line from standard input, or returns `null` at EOF.
  String? readLine() => _readLine();

  /// Sets the process exit code (or records it in tests).
  void setExitCode(int code) => _setExitCode(code);
}
