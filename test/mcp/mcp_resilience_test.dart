import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fast_clean_generator/src/commands/mcp_command.dart';
import 'package:fast_clean_generator/src/mcp/mcp_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('MCP server protocol fuzzing & stdout purity', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_mcp_fuzz_');
      File(p.join(tempDir.path, 'pubspec.yaml'))
          .writeAsStringSync('name: mcp_fuzz_app\n');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('McpCommand redirects stray print() calls away from stdout', () async {
      final emittedFrames = <String>[];
      final diagnostics = <String>[];
      final input = Stream<List<int>>.fromIterable([
        utf8.encode('{"jsonrpc":"2.0","id":1,"method":"ping"}\n'),
      ]);

      final cmd = McpCommand(
        inputBytes: input,
        writeLine: (line) async {
          print('STRAY_PRINT_MUST_NOT_LEAK');
          emittedFrames.add(line);
        },
        writeDiagnostic: diagnostics.add,
      );
      await cmd.run();

      expect(emittedFrames.length, equals(1));
      expect(jsonDecode(emittedFrames.single), containsPair('id', 1));
      expect(diagnostics, contains('STRAY_PRINT_MUST_NOT_LEAK'));
    });

    test(
        'survives pipelined chunks, corrupt JSON, invalid UTF-8, bad args, traversal, and 60+ field schema',
        () async {
      final process = await Process.start(
        'dart',
        ['run', p.join('bin', 'fast_clean_generator.dart'), 'mcp'],
        workingDirectory: Directory.current.path,
      );

      final responses = <Map<String, dynamic>>[];
      final rawStdoutLines = <String>[];
      final stderrLines = <String>[];
      final stdoutDone = Completer<void>();
      final stderrDone = Completer<void>();

      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          rawStdoutLines.add(line);
          final decoded = jsonDecode(line) as Map<String, dynamic>;
          expect(decoded['jsonrpc'], equals('2.0'));
          responses.add(decoded);
        },
        onDone: stdoutDone.complete,
      );
      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stderrLines.add, onDone: stderrDone.complete);

      // Prepare symlink escape target outside project root
      final outsideDir =
          Directory.systemTemp.createTempSync('fcg_mcp_outside_');
      final symlinkPath = p.join(tempDir.path, 'lib', 'features', 'evil_link');
      try {
        Directory(p.dirname(symlinkPath)).createSync(recursive: true);
        Link(symlinkPath).createSync(outsideDir.path);
      } on FileSystemException {
        // Skip symlink creation if OS restricts it
      }

      // 1. Multiple frames piped in ONE chunk including malformed JSON + ping
      final burst = [
        jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}),
        '{malformed-json',
        jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'ping'}),
      ].join('\n');
      process.stdin.add(utf8.encode('$burst\n'));

      // 2. Invalid UTF-8 raw bytes followed immediately by valid ping
      process.stdin.add([0xFF, 0xFE, 0xFD, 0x0A]);
      process.stdin.add(
        utf8.encode(
          '${jsonEncode({'jsonrpc': '2.0', 'id': 3, 'method': 'ping'})}\n',
        ),
      );

      // 3. Wrong argument types & missing fields & non-existent projectPath
      final badCalls = <Map<String, dynamic>>[
        {
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': 'bad',
              'className': 'Bad',
              'jsonSchema': {'id': 1},
              'crud': 'read', // String instead of List
            },
          },
        },
        {
          'jsonrpc': '2.0',
          'id': 5,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': 'bad',
              'className': 'Bad',
              'jsonSchema': 'not-an-object',
            },
          },
        },
        {
          'jsonrpc': '2.0',
          'id': 6,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath':
                  tempDir.path, // missing featureName/className/jsonSchema
            },
          },
        },
        {
          'jsonrpc': '2.0',
          'id': 7,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_inspect_project',
            'arguments': {
              'projectPath': p.join(tempDir.path, 'does_not_exist_xyz'),
            },
          },
        },
        // 4. Path traversal attempts
        {
          'jsonrpc': '2.0',
          'id': 8,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': '../escape',
              'className': 'Evil',
              'jsonSchema': {'id': 1},
            },
          },
        },
        {
          'jsonrpc': '2.0',
          'id': 9,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': '../../etc',
              'className': 'Evil',
              'jsonSchema': {'id': 1},
            },
          },
        },
        {
          'jsonrpc': '2.0',
          'id': 10,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': 'evil_link',
              'className': 'Evil',
              'jsonSchema': {'id': 1},
            },
          },
        },
      ];
      for (final call in badCalls) {
        process.stdin.add(utf8.encode('${jsonEncode(call)}\n'));
      }

      // 5. Large schema (60 fields + 4-level deep nesting)
      final largeSchema = <String, dynamic>{
        for (var i = 0; i < 60; i++) 'field_$i': i.isEven ? 'val_$i' : i * 1.5,
        'nested_a': {
          'a_id': 1,
          'nested_b': {
            'b_id': 2,
            'nested_c': {
              'c_id': 3,
              'nested_d': {'d_name': 'leaf', 'd_val': 9.5},
            },
          },
        },
      };
      process.stdin.add(
        utf8.encode(
          '${jsonEncode({
                'jsonrpc': '2.0',
                'id': 11,
                'method': 'tools/call',
                'params': {
                  'name': 'fcg_generate_feature',
                  'arguments': {
                    'projectPath': tempDir.path,
                    'featureName': 'mega',
                    'className': 'MegaRecord',
                    'jsonSchema': largeSchema,
                    'dryRun': true,
                  },
                },
              })}\n',
        ),
      );

      // Trailing valid ping without trailing newline before EOF
      process.stdin.add(
        utf8.encode(jsonEncode({'jsonrpc': '2.0', 'id': 12, 'method': 'ping'})),
      );
      await process.stdin.flush();
      await process.stdin.close();

      final exitCode = await process.exitCode.timeout(
        const Duration(seconds: 30),
      );
      await stdoutDone.future;
      await stderrDone.future;
      await stdoutSub.cancel();
      await stderrSub.cancel();
      if (outsideDir.existsSync()) {
        outsideDir.deleteSync(recursive: true);
      }

      expect(
        exitCode,
        equals(0),
        reason:
            'Expected clean exit 0 on stdin EOF. stderr:\n${stderrLines.join('\n')}',
      );
      // 1(ping) + parseErr + 2(ping) + utf8ParseErr + 3(ping) + 7(badCalls) + 11(large) + 12(ping) = 14
      expect(rawStdoutLines.length, equals(14));

      // Verify both malformed JSON and invalid UTF-8 returned -32700
      final parseErrors = responses
          .where((r) =>
              r['error'] is Map &&
              (r['error'] as Map)['code'] == kJsonRpcParseError)
          .toList();
      expect(parseErrors.length, equals(2));

      // Verify all bad calls returned structured isError: true without crashing
      for (var id = 4; id <= 10; id++) {
        final resp = responses.firstWhere((r) => r['id'] == id);
        final res = resp['result'] as Map<String, dynamic>;
        expect(res['isError'], isTrue,
            reason: 'Call id=$id should fail safely');
      }

      // Verify large schema succeeded
      final largeResp = responses.firstWhere((r) => r['id'] == 11);
      final largeResult = largeResp['result'] as Map<String, dynamic>;
      expect(largeResult['isError'], isFalse);
      final largePayload = jsonDecode(
        ((largeResult['content'] as List).first as Map<String, dynamic>)['text']
            as String,
      ) as Map<String, dynamic>;
      expect(largePayload['ok'], isTrue);
      expect(largePayload['dryRun'], isTrue);

      // Verify server survived to answer final ping without newline
      final finalPing = responses.firstWhere((r) => r['id'] == 12);
      expect(finalPing['result'], isEmpty);
    });
  });
}
