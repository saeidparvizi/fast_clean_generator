import 'dart:async';
import 'dart:convert';

import '../helpers/naming_helpers.dart';
import 'mcp_tools.dart';

/// Standard JSON-RPC 2.0 parse error code.
const int kJsonRpcParseError = -32700;

/// Standard JSON-RPC 2.0 invalid request error code.
const int kJsonRpcInvalidRequest = -32600;

/// Standard JSON-RPC 2.0 method not found error code.
const int kJsonRpcMethodNotFound = -32601;

/// Standard JSON-RPC 2.0 invalid params error code.
const int kJsonRpcInvalidParams = -32602;

/// Standard JSON-RPC 2.0 internal error code.
const int kJsonRpcInternalError = -32603;

/// Default MCP protocol revision negotiated when the client sends an unknown
/// protocol version.
const String kMcpDefaultProtocolVersion = '2024-11-05';

/// Supported MCP protocol revisions in preference order.
const List<String> kMcpSupportedProtocolVersions = <String>[
  '2025-11-25',
  '2025-06-18',
  '2025-03-26',
  '2024-11-05',
];

/// Callback signature for executing an MCP tool call.
typedef McpToolExecutor = Future<Map<String, dynamic>> Function(
  String name,
  Map<String, dynamic> arguments,
);

/// Built-in, zero-dependency Model Context Protocol (MCP) JSON-RPC 2.0 server
/// operating over newline-delimited stdio streams.
///
/// Protocol output is strictly isolated to JSON-RPC response frames written via
/// the injected output sink; diagnostics are routed exclusively to
/// [_writeDiagnostic].
class McpServer {
  final McpToolExecutor _executeTool;
  final List<Map<String, dynamic>> _tools;
  final void Function(String line) _writeDiagnostic;

  /// Creates an [McpServer].
  ///
  /// Optional [executeTool], [tools], and [writeDiagnostic] callbacks allow
  /// isolated unit testing without binding process stdio.
  McpServer({
    McpToolExecutor? executeTool,
    List<Map<String, dynamic>>? tools,
    void Function(String line)? writeDiagnostic,
  })  : _executeTool = executeTool ?? executeMcpTool,
        _tools = tools ?? mcpToolDefinitions(),
        _writeDiagnostic = writeDiagnostic ?? _noopDiagnostic;

  static void _noopDiagnostic(String _) {}

  /// Processes a single newline-delimited JSON-RPC frame [rawLine].
  ///
  /// Returns a JSON-RPC response object, or `null` for blank lines and
  /// notifications (messages that require no response frame).
  Future<Map<String, dynamic>?> handleRawLine(String rawLine) async {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (e) {
      return _errorResponse(
        id: null,
        code: kJsonRpcParseError,
        message: 'Parse error: ${e.message}',
      );
    }

    if (decoded is! Map) {
      return _errorResponse(
        id: null,
        code: kJsonRpcInvalidRequest,
        message: 'Invalid Request: expected a JSON object.',
      );
    }

    final message = Map<String, dynamic>.from(decoded);
    return handleMessage(message);
  }

  /// Processes a decoded JSON-RPC 2.0 [message] map.
  ///
  /// Returns a JSON-RPC response object, or `null` for notifications.
  Future<Map<String, dynamic>?> handleMessage(
    Map<String, dynamic> message,
  ) async {
    final hasId = message.containsKey('id');
    final rawId = message['id'];
    final id = _isValidId(rawId) ? rawId : null;

    if (hasId && !_isValidId(rawId)) {
      return _errorResponse(
        id: null,
        code: kJsonRpcInvalidRequest,
        message: 'Invalid Request: "id" must be a string, number, or null.',
      );
    }

    if (message['jsonrpc'] != '2.0') {
      return _errorResponse(
        id: id,
        code: kJsonRpcInvalidRequest,
        message: 'Invalid Request: "jsonrpc" must equal "2.0".',
      );
    }

    final method = message['method'];
    if (method is! String || method.isEmpty) {
      return _errorResponse(
        id: id,
        code: kJsonRpcInvalidRequest,
        message: 'Invalid Request: "method" must be a non-empty string.',
      );
    }

    // Notifications carry no `id` (and `notifications/initialized` is always silent).
    if (!hasId || method == 'notifications/initialized') {
      return null;
    }

    final rawParams = message['params'];
    final Map<String, dynamic> params;
    if (rawParams == null) {
      params = const <String, dynamic>{};
    } else if (rawParams is Map) {
      params = Map<String, dynamic>.from(rawParams);
    } else {
      return _errorResponse(
        id: id,
        code: kJsonRpcInvalidParams,
        message: 'Invalid params: expected a JSON object.',
      );
    }

    try {
      switch (method) {
        case 'initialize':
          return _resultResponse(id: id, result: _handleInitialize(params));
        case 'ping':
          return _resultResponse(id: id, result: const <String, dynamic>{});
        case 'tools/list':
          return _resultResponse(
            id: id,
            result: <String, dynamic>{'tools': _tools},
          );
        case 'tools/call':
          return await _handleToolCall(id: id, params: params);
        default:
          return _errorResponse(
            id: id,
            code: kJsonRpcMethodNotFound,
            message: 'Method not found: $method',
          );
      }
    } catch (e) {
      _writeDiagnostic('MCP internal error while handling "$method": $e');
      return _errorResponse(
        id: id,
        code: kJsonRpcInternalError,
        message: 'Internal error: $e',
      );
    }
  }

  /// Serves newline-delimited JSON-RPC lines from [inputLines], passing each
  /// encoded response frame to [writeLine].
  Future<void> serveLines({
    required Stream<String> inputLines,
    required FutureOr<void> Function(String line) writeLine,
  }) async {
    await for (final line in inputLines) {
      final response = await handleRawLine(line);
      if (response != null) {
        await writeLine(jsonEncode(response));
      }
    }
  }

  /// Serves newline-delimited UTF-8 JSON-RPC frames from a raw byte stream
  /// [inputBytes], gracefully emitting `-32700` on invalid UTF-8 lines without
  /// terminating the server loop.
  Future<void> serveByteStream({
    required Stream<List<int>> inputBytes,
    required FutureOr<void> Function(String line) writeLine,
  }) async {
    final pendingBytes = <int>[];

    Future<void> flushLine() async {
      if (pendingBytes.isNotEmpty && pendingBytes.last == 0x0D) {
        pendingBytes.removeLast();
      }
      if (pendingBytes.isEmpty) {
        return;
      }

      final lineBytes = List<int>.from(pendingBytes);
      pendingBytes.clear();

      final String line;
      try {
        line = utf8.decode(lineBytes);
      } on FormatException catch (e) {
        _writeDiagnostic('MCP UTF-8 decode error: ${e.message}');
        await writeLine(
          jsonEncode(
            _errorResponse(
              id: null,
              code: kJsonRpcParseError,
              message: 'Parse error: invalid UTF-8 sequence.',
            ),
          ),
        );
        return;
      }

      final response = await handleRawLine(line);
      if (response != null) {
        await writeLine(jsonEncode(response));
      }
    }

    await for (final chunk in inputBytes) {
      for (final byte in chunk) {
        if (byte == 0x0A) {
          await flushLine();
        } else {
          pendingBytes.add(byte);
        }
      }
    }

    if (pendingBytes.isNotEmpty) {
      await flushLine();
    }
  }

  Map<String, dynamic> _handleInitialize(Map<String, dynamic> params) {
    final requested = params['protocolVersion'];
    final protocolVersion =
        requested is String && kMcpSupportedProtocolVersions.contains(requested)
            ? requested
            : kMcpDefaultProtocolVersion;

    return <String, dynamic>{
      'protocolVersion': protocolVersion,
      'capabilities': <String, dynamic>{
        'tools': <String, dynamic>{},
      },
      'serverInfo': <String, dynamic>{
        'name': 'fast_clean_generator',
        'version': kGeneratorVersion,
      },
    };
  }

  Future<Map<String, dynamic>> _handleToolCall({
    required Object? id,
    required Map<String, dynamic> params,
  }) async {
    final toolName = params['name'];
    if (toolName is! String || toolName.isEmpty) {
      return _errorResponse(
        id: id,
        code: kJsonRpcInvalidParams,
        message: 'Invalid params: "name" must be a non-empty string.',
      );
    }

    final knownNames = _tools.map((t) => t['name']).toSet();
    if (!knownNames.contains(toolName)) {
      return _errorResponse(
        id: id,
        code: kJsonRpcInvalidParams,
        message: 'Unknown tool: $toolName',
      );
    }

    final rawArgs = params['arguments'];
    final Map<String, dynamic> arguments;
    if (rawArgs == null) {
      arguments = const <String, dynamic>{};
    } else if (rawArgs is Map) {
      arguments = Map<String, dynamic>.from(rawArgs);
    } else {
      return _errorResponse(
        id: id,
        code: kJsonRpcInvalidParams,
        message: 'Invalid params: "arguments" must be a JSON object.',
      );
    }

    try {
      final payload = await _executeTool(toolName, arguments);
      return _resultResponse(
        id: id,
        result: <String, dynamic>{
          'content': <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 'text',
              'text': jsonEncode(payload),
            },
          ],
          'isError': false,
        },
      );
    } catch (e) {
      _writeDiagnostic('MCP tool "$toolName" failed: $e');
      return _resultResponse(
        id: id,
        result: <String, dynamic>{
          'content': <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 'text',
              'text': jsonEncode(formatMcpToolError(e)),
            },
          ],
          'isError': true,
        },
      );
    }
  }

  static bool _isValidId(Object? value) =>
      value == null || value is String || value is num;

  static Map<String, dynamic> _resultResponse({
    required Object? id,
    required Map<String, dynamic> result,
  }) =>
      <String, dynamic>{
        'jsonrpc': '2.0',
        'id': id,
        'result': result,
      };

  static Map<String, dynamic> _errorResponse({
    required Object? id,
    required int code,
    required String message,
  }) =>
      <String, dynamic>{
        'jsonrpc': '2.0',
        'id': id,
        'error': <String, dynamic>{
          'code': code,
          'message': message,
        },
      };
}
