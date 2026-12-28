import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../mcp/mcp_server.dart';

/// Runs a built-in Model Context Protocol (MCP) JSON-RPC 2.0 server over stdio.
///
/// `stdout` is strictly reserved for newline-delimited JSON-RPC frames. All
/// diagnostic messages are emitted to `stderr`.
class McpCommand extends Command<void> {
  final Stream<List<int>>? _inputBytes;
  final Future<void> Function(String line)? _writeLine;
  final void Function(String line)? _writeDiagnostic;

  @override
  String get name => 'mcp';

  @override
  String get description =>
      'Starts a built-in Model Context Protocol (MCP) JSON-RPC 2.0 server over stdio.';

  /// Creates an [McpCommand] with optional injected streams for testing.
  McpCommand({
    Stream<List<int>>? inputBytes,
    Future<void> Function(String line)? writeLine,
    void Function(String line)? writeDiagnostic,
  })  : _inputBytes = inputBytes,
        _writeLine = writeLine,
        _writeDiagnostic = writeDiagnostic;

  @override
  Future<void> run() async {
    final diag = _writeDiagnostic ?? (line) => stderr.writeln(line);
    final server = McpServer(writeDiagnostic: diag);
    final writer = _writeLine ?? _writeStdoutFrame;

    await runZoned<Future<void>>(
      () => server.serveByteStream(
        inputBytes: _inputBytes ?? stdin,
        writeLine: writer,
      ),
      zoneSpecification: ZoneSpecification(
        print: (_, __, ___, line) => diag(line),
      ),
    );
  }

  static Future<void> _writeStdoutFrame(String line) async {
    try {
      stdout.writeln(line);
      await stdout.flush();
    } on IOException {
      // Client closed stdout pipe; stop gracefully without corrupting output.
    }
  }
}
