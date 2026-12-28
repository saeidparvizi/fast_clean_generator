import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/mcp_command.dart';
import 'package:fast_clean_generator/src/generators/ai_templates.dart';
import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:fast_clean_generator/src/mcp/mcp_path_guard.dart';
import 'package:fast_clean_generator/src/mcp/mcp_server.dart';
import 'package:fast_clean_generator/src/mcp/mcp_tools.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Map<String, dynamic> _decodeToolText(Map<String, dynamic> response) {
  final result = response['result'] as Map<String, dynamic>;
  final content = result['content'] as List<dynamic>;
  final first = content.first as Map<String, dynamic>;
  expect(first['type'], equals('text'));
  return jsonDecode(first['text'] as String) as Map<String, dynamic>;
}

void main() {
  group('McpServer protocol handling', () {
    test(
        'completes initialize -> initialized -> ping -> tools/list -> tools/call',
        () async {
      final server = McpServer();

      final init = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {
            'protocolVersion': '2025-03-26',
            'capabilities': <String, dynamic>{},
            'clientInfo': {'name': 'test-client', 'version': '0.1.0'},
          },
        }),
      );
      expect(init, isNotNull);
      expect(init!['jsonrpc'], equals('2.0'));
      expect(init['id'], equals(1));
      final initResult = init['result'] as Map<String, dynamic>;
      expect(initResult['protocolVersion'], equals('2025-03-26'));
      expect(
          initResult['capabilities'], equals({'tools': <String, dynamic>{}}));
      expect(
        initResult['serverInfo'],
        equals({
          'name': 'fast_clean_generator',
          'version': kGeneratorVersion,
        }),
      );

      // Unknown protocol version falls back to server default.
      final initFallback = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 'init-fallback',
          'method': 'initialize',
          'params': {'protocolVersion': '1999-01-01'},
        }),
      );
      expect(
        (initFallback!['result'] as Map<String, dynamic>)['protocolVersion'],
        equals(kMcpDefaultProtocolVersion),
      );
      expect(initFallback['id'], equals('init-fallback'));

      // notifications/initialized must return no frame.
      final initialized = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'method': 'notifications/initialized',
        }),
      );
      expect(initialized, isNull);

      // Unknown notification without id is silently ignored.
      final unknownNotif = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'method': 'notifications/cancelled',
          'params': {'requestId': 1},
        }),
      );
      expect(unknownNotif, isNull);

      // ping returns empty object.
      final ping = await server.handleRawLine(
        jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'ping'}),
      );
      expect(
        ping,
        equals(<String, dynamic>{
          'jsonrpc': '2.0',
          'id': 2,
          'result': <String, dynamic>{},
        }),
      );

      // Blank line ignored.
      expect(await server.handleRawLine('   \t  '), isNull);

      // tools/list returns strict JSON Schemas for all 4 tools.
      final listResp = await server.handleRawLine(
        jsonEncode({'jsonrpc': '2.0', 'id': 3, 'method': 'tools/list'}),
      );
      final tools = ((listResp!['result'] as Map<String, dynamic>)['tools']
              as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        tools.map((t) => t['name']).toList(),
        equals([
          'fcg_inspect_project',
          'fcg_init_project',
          'fcg_generate_feature',
          'fcg_setup_ai_skills',
        ]),
      );
      for (final tool in tools) {
        final schema = tool['inputSchema'] as Map<String, dynamic>;
        expect(schema['type'], equals('object'));
        expect(schema['additionalProperties'], isFalse);
        expect(schema['required'], isA<List<dynamic>>());
        expect(schema['properties'], isA<Map<String, dynamic>>());
      }
      expect(kMcpToolNames.length, equals(4));

      // tools/call end-to-end against temp Flutter project.
      final tempDir = Directory.systemTemp.createTempSync('fcg_mcp_call_');
      try {
        File(p.join(tempDir.path, 'pubspec.yaml'))
            .writeAsStringSync('name: mcp_demo\n');

        final callResp = await server.handleRawLine(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 4,
            'method': 'tools/call',
            'params': {
              'name': 'fcg_inspect_project',
              'arguments': {'projectPath': tempDir.path},
            },
          }),
        );
        final callResult = callResp!['result'] as Map<String, dynamic>;
        expect(callResult['isError'], isFalse);
        final payload = _decodeToolText(callResp);
        expect(payload['ok'], isTrue);
        expect(payload['packageName'], equals('mcp_demo'));
        expect(payload['httpClient'], isNull);
        expect(payload['coreInitialized'], isFalse);
        expect(payload['features'], isEmpty);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('recovers from malformed JSON, invalid UTF-8, and invalid envelopes',
        () async {
      final diagnostics = <String>[];
      final server = McpServer(writeDiagnostic: diagnostics.add);

      // Parse error (-32700)
      final parseErr = await server.handleRawLine('{not valid json');
      expect((parseErr!['error'] as Map)['code'], equals(kJsonRpcParseError));
      expect(parseErr['id'], isNull);

      // Non-object JSON (-32600)
      final arrayErr = await server.handleRawLine('[1, 2, 3]');
      expect(
        (arrayErr!['error'] as Map)['code'],
        equals(kJsonRpcInvalidRequest),
      );

      // Invalid id type (-32600)
      final badIdErr = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': {'nested': true},
          'method': 'ping',
        }),
      );
      expect(
        (badIdErr!['error'] as Map)['code'],
        equals(kJsonRpcInvalidRequest),
      );

      // Wrong jsonrpc version (-32600)
      final badVersionErr = await server.handleRawLine(
        jsonEncode({'jsonrpc': '1.0', 'id': 1, 'method': 'ping'}),
      );
      expect(
        (badVersionErr!['error'] as Map)['code'],
        equals(kJsonRpcInvalidRequest),
      );

      // Missing method (-32600)
      final badMethodErr = await server.handleRawLine(
        jsonEncode({'jsonrpc': '2.0', 'id': 1}),
      );
      expect(
        (badMethodErr!['error'] as Map)['code'],
        equals(kJsonRpcInvalidRequest),
      );

      // Invalid params type (-32602)
      final badParamsErr = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'ping',
          'params': 'not-an-object',
        }),
      );
      expect(
        (badParamsErr!['error'] as Map)['code'],
        equals(kJsonRpcInvalidParams),
      );

      // Unknown method (-32601)
      final methodNotFound = await server.handleRawLine(
        jsonEncode({'jsonrpc': '2.0', 'id': 3, 'method': 'resources/list'}),
      );
      expect(
        (methodNotFound!['error'] as Map)['code'],
        equals(kJsonRpcMethodNotFound),
      );

      // tools/call missing name (-32602)
      final missingToolName = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': <String, dynamic>{},
        }),
      );
      expect(
        (missingToolName!['error'] as Map)['code'],
        equals(kJsonRpcInvalidParams),
      );

      // tools/call unknown tool (-32602)
      final unknownTool = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 5,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_nonexistent',
            'arguments': <String, dynamic>{},
          },
        }),
      );
      expect(
        (unknownTool!['error'] as Map)['code'],
        equals(kJsonRpcInvalidParams),
      );
      expect(
          (unknownTool['error'] as Map)['message'], contains('Unknown tool'));

      // tools/call non-map arguments (-32602)
      final badArgs = await server.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 6,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_inspect_project',
            'arguments': [1, 2]
          },
        }),
      );
      expect(
        (badArgs!['error'] as Map)['code'],
        equals(kJsonRpcInvalidParams),
      );

      // serveByteStream handles invalid UTF-8, CRLF, blank lines, and recovery.
      final output = <String>[];
      final bytes = <int>[
        0xFF, 0xFE, 0x0D, 0x0A, // invalid UTF-8 line
        0x0D, 0x0A, // blank line
        ...utf8.encode('{"jsonrpc":"2.0","id":7,"method":"ping"}\r\n'),
        ...utf8.encode('{"jsonrpc":"2.0","id":8,"method":"ping"}'),
      ];
      await server.serveByteStream(
        inputBytes: Stream<List<int>>.fromIterable([
          bytes.sublist(0, 5),
          bytes.sublist(5),
        ]),
        writeLine: output.add,
      );
      expect(output.length, equals(3));
      expect(
        ((jsonDecode(output[0]) as Map)['error'] as Map)['code'],
        equals(kJsonRpcParseError),
      );
      expect((jsonDecode(output[1]) as Map)['id'], equals(7));
      expect((jsonDecode(output[2]) as Map)['id'], equals(8));
      expect(diagnostics, isNotEmpty);

      // serveLines smoke test
      final lineOut = <String>[];
      await server.serveLines(
        inputLines: Stream<String>.fromIterable([
          '',
          jsonEncode({'jsonrpc': '2.0', 'id': 9, 'method': 'ping'}),
        ]),
        writeLine: lineOut.add,
      );
      expect(lineOut.length, equals(1));
      expect((jsonDecode(lineOut.single) as Map)['id'], equals(9));
    });

    test('wraps tool exceptions as MCP isError responses', () async {
      final diagnostics = <String>[];
      final throwingServer = McpServer(
        executeTool: (_, __) async => throw StateError('boom'),
        writeDiagnostic: diagnostics.add,
      );

      final resp = await throwingServer.handleRawLine(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/call',
          'params': {'name': 'fcg_inspect_project'},
        }),
      );
      final result = resp!['result'] as Map<String, dynamic>;
      expect(result['isError'], isTrue);
      final payload = _decodeToolText(resp);
      expect(payload['ok'], isFalse);
      expect((payload['error'] as Map)['code'], equals('internal_error'));
      expect((payload['error'] as Map)['message'], contains('boom'));
      expect(diagnostics.single, contains('boom'));
    });

    test('McpCommand runs over injected streams with zero stdout noise',
        () async {
      final output = <String>[];
      final diagnostics = <String>[];
      final cmd = McpCommand(
        inputBytes: Stream<List<int>>.value(
          utf8.encode(
              '${jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'})}\n'),
        ),
        writeLine: (line) async => output.add(line),
        writeDiagnostic: diagnostics.add,
      );
      final runner = CommandRunner<void>('fcg', 'test')..addCommand(cmd);
      await runner.run(['mcp']);
      expect(output.length, equals(1));
      expect(
        jsonDecode(output.single),
        equals(<String, dynamic>{
          'jsonrpc': '2.0',
          'id': 1,
          'result': <String, dynamic>{},
        }),
      );
      expect(diagnostics, isEmpty);
    });
  });

  group('MCP tools and path security', () {
    late Directory tempDir;
    late Directory outsideDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_mcp_proj_');
      outsideDir = Directory.systemTemp.createTempSync('fcg_mcp_out_');
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: demo_app\ndependencies:\n  flutter:\n    sdk: flutter\ndev_dependencies:\n  dio: ^5.0.0\n',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      if (outsideDir.existsSync()) outsideDir.deleteSync(recursive: true);
    });

    test(
        'fcg_inspect_project avoids dev_dependencies false positive & inspects state',
        () async {
      final featuresDir = Directory(p.join(tempDir.path, 'lib', 'features'))
        ..createSync(recursive: true);
      Directory(p.join(featuresDir.path, 'zeta')).createSync();
      Directory(p.join(featuresDir.path, 'alpha')).createSync();
      File(p.join(featuresDir.path, 'README.md')).writeAsStringSync('ignore');
      // Add unrelated AGENTS.md without markers -> should report agents: false
      File(p.join(tempDir.path, 'AGENTS.md'))
          .writeAsStringSync('# Unrelated instructions\n');
      // Add symlink escaping projectPath under lib/features -> ignored safely
      Link(p.join(featuresDir.path, 'escaped')).createSync(outsideDir.path);

      final inspected = await executeMcpTool(
        'fcg_inspect_project',
        {'projectPath': tempDir.path},
      );
      expect(inspected['packageName'], equals('demo_app'));
      // dio is in dev_dependencies, NOT dependencies!
      expect(inspected['httpClient'], isNull);
      expect(inspected['features'], equals(['alpha', 'zeta']));
      expect(
        inspected['aiSkills'],
        equals({
          'skill': false,
          'cursor': false,
          'agents': false,
          'copilot': false,
          'installed': false,
          'allInstalled': false,
        }),
      );

      // Initialize with dio and install AI skills; inspect again.
      await executeMcpTool(
        'fcg_init_project',
        {'projectPath': tempDir.path, 'httpClient': 'dio'},
      );
      await executeMcpTool(
        'fcg_setup_ai_skills',
        {
          'projectPath': tempDir.path,
          'targets': ['skill', 'agents']
        },
      );

      final after = await executeMcpTool(
        'fcg_inspect_project',
        {'projectPath': tempDir.path},
      );
      expect(after['httpClient'], equals('dio'));
      expect(after['coreInitialized'], isTrue);
      final aiSkills = after['aiSkills'] as Map<String, dynamic>;
      expect(aiSkills['skill'], isTrue);
      expect(aiSkills['cursor'], isFalse);
      expect(aiSkills['agents'], isTrue);
      expect(aiSkills['copilot'], isFalse);
      expect(aiSkills['installed'], isTrue);
      expect(aiSkills['allInstalled'], isFalse);

      // Also verify api_provider.dart fallback detects GetConnect when fcg.yaml
      // and pubspec dependencies omit it.
      final fcgYaml = File(p.join(tempDir.path, 'fcg.yaml'));
      if (fcgYaml.existsSync()) fcgYaml.deleteSync();
      File(p.join(tempDir.path, 'pubspec.yaml'))
          .writeAsStringSync('name: demo_app\n');
      File(
        p.join(
          tempDir.path,
          'lib',
          'core',
          'data',
          'network',
          'api_provider.dart',
        ),
      ).writeAsStringSync('class ApiProvider extends GetConnect {}');
      final fallbackGet = await executeMcpTool(
        'fcg_inspect_project',
        {'projectPath': tempDir.path},
      );
      expect(fallbackGet['httpClient'], equals('get'));
    });

    test('fcg_init_project supports dryRun, real init, and idempotent re-run',
        () async {
      final preview = await executeMcpTool(
        'fcg_init_project',
        {'projectPath': tempDir.path, 'httpClient': 'get', 'dryRun': true},
      );
      expect(preview['dryRun'], isTrue);
      expect(preview['httpClient'], equals('get'));
      expect(preview['addedDependencies'],
          containsAll(['get', 'dartz', 'equatable']));
      expect(
          Directory(p.join(tempDir.path, 'lib', 'core')).existsSync(), isFalse);

      final applied = await executeMcpTool(
        'fcg_init_project',
        {'projectPath': tempDir.path, 'httpClient': 'dio'},
      );
      expect(applied['dryRun'], isFalse);
      expect(applied['httpClient'], equals('dio'));
      expect(applied['addedDependencies'], contains('dio'));
      expect(
        Directory(p.join(tempDir.path, 'lib', 'core')).existsSync(),
        isTrue,
      );

      final rerun = await executeMcpTool(
        'fcg_init_project',
        {'projectPath': tempDir.path, 'httpClient': 'dio'},
      );
      expect(rerun['addedDependencies'], isEmpty);
      expect(rerun['created'], isEmpty);
      expect(rerun['skipped'], contains('pubspec.yaml'));

      await expectLater(
        () => executeMcpTool(
          'fcg_init_project',
          {'projectPath': tempDir.path, 'httpClient': 'http'},
        ),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'invalid_argument'),
        ),
      );
    });

    test(
        'fcg_generate_feature enforces dryRun, force, subsets, and exact paths',
        () async {
      final schema = <String, dynamic>{
        'id': 1,
        'title': 'Ship v1.5.0',
        'done': false,
        'author': {'name': 'Saeid'},
      };

      final dry = await executeMcpTool('fcg_generate_feature', {
        'projectPath': tempDir.path,
        'featureName': 'todo',
        'className': 'Task',
        'jsonSchema': schema,
        'crud': ['list', 'get'],
        'components': ['entity', 'model'],
        'dryRun': true,
      });
      expect(dry['dryRun'], isTrue);
      expect(
        dry['created'],
        unorderedEquals([
          'lib/features/todo/domain/entities/task_entity.dart',
          'lib/features/todo/domain/entities/author_entity.dart',
          'lib/features/todo/data/models/task_model.dart',
          'lib/features/todo/data/models/author_model.dart',
        ]),
      );
      expect(Directory(p.join(tempDir.path, 'lib')).existsSync(), isFalse);

      final generated = await executeMcpTool('fcg_generate_feature', {
        'projectPath': tempDir.path,
        'featureName': 'todo',
        'className': 'Task',
        'jsonSchema': schema,
        'crud': ['list', 'get'],
        'components': ['entity', 'model'],
      });
      expect((generated['created'] as List).length, equals(4));

      // Edit entity and verify force=false skips while force=true overwrites.
      final entityFile = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'todo',
          'domain',
          'entities',
          'task_entity.dart',
        ),
      )..writeAsStringSync('// user customization\n');

      final skipped = await executeMcpTool('fcg_generate_feature', {
        'projectPath': tempDir.path,
        'featureName': 'todo',
        'className': 'Task',
        'jsonSchema': schema,
        'components': ['entity'],
      });
      expect(
        skipped['skipped'],
        equals([
          'lib/features/todo/domain/entities/task_entity.dart',
          'lib/features/todo/domain/entities/author_entity.dart',
        ]),
      );
      expect((skipped['warnings'] as List), isNotEmpty);
      expect(entityFile.readAsStringSync(), equals('// user customization\n'));

      final forced = await executeMcpTool('fcg_generate_feature', {
        'projectPath': tempDir.path,
        'featureName': 'todo',
        'className': 'Task',
        'jsonSchema': schema,
        'components': ['entity'],
        'force': true,
      });
      expect(
        forced['updated'],
        equals(['lib/features/todo/domain/entities/task_entity.dart']),
      );
      expect(entityFile.readAsStringSync(), contains('class TaskEntity'));
    });

    test('fcg_setup_ai_skills supports dryRun, targets, force, and markers',
        () async {
      final dry = await executeMcpTool('fcg_setup_ai_skills', {
        'projectPath': tempDir.path,
        'dryRun': true,
      });
      expect(dry['dryRun'], isTrue);
      expect((dry['created'] as List).length, equals(4));
      expect(
        File(p.join(tempDir.path, 'AGENTS.md')).existsSync(),
        isFalse,
      );

      final created = await executeMcpTool('fcg_setup_ai_skills', {
        'projectPath': tempDir.path,
        'targets': ['skill', 'agents'],
      });
      expect(
        created['created'],
        equals([
          '.agents/skills/fast-clean-architecture/SKILL.md',
          'AGENTS.md',
        ]),
      );
      expect(
        File(p.join(tempDir.path, 'AGENTS.md')).readAsStringSync(),
        contains(kAiSectionBeginMarker),
      );
    });

    test('rejects path traversal, symlinks, and invalid arguments', () async {
      // Direct path guard tests
      expect(
        () => resolveProjectRoot(''),
        throwsA(isA<McpToolException>()),
      );
      expect(
        () => resolveProjectRoot('/tmp/bad\u0000path'),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );
      expect(
        () => resolveProjectRoot(p.join(tempDir.path, 'does_not_exist')),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'invalid_project_path'),
        ),
      );
      expect(
        () => assertPathInsideProject(tempDir.path, '../outside.txt'),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );
      expect(
        () => assertPathInsideProject(tempDir.path, outsideDir.path),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );
      expect(
        () => assertPathInsideProject(tempDir.path, 'a\u0000b'),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );

      // Symlink escaping root (valid dir symlink + broken symlink)
      Link(p.join(tempDir.path, 'escape_link')).createSync(outsideDir.path);
      expect(
        () =>
            assertPathInsideProject(tempDir.path, 'escape_link/new/file.dart'),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );

      Link(p.join(tempDir.path, 'broken_escape'))
          .createSync(p.join(outsideDir.path, 'nonexistent.dart'));
      expect(
        () => assertPathInsideProject(tempDir.path, 'broken_escape'),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );

      // Feature symlink escape blocked by fcg_generate_feature
      final featuresDir = Directory(p.join(tempDir.path, 'lib', 'features'))
        ..createSync(recursive: true);
      Link(p.join(featuresDir.path, 'evil')).createSync(outsideDir.path);
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'evil',
          'className': 'Evil',
          'jsonSchema': {'id': 1},
        }),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );

      // Traversal in featureName and className
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': '../../evil',
          'className': 'Evil',
          'jsonSchema': {'id': 1},
        }),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'todo',
          'className': '../Hack',
          'jsonSchema': {'id': 1},
        }),
        throwsA(
          isA<McpToolException>()
              .having((e) => e.code, 'code', 'path_traversal'),
        ),
      );

      // Unexpected arg, invalid types, empty arrays, invalid enums
      await expectLater(
        () => executeMcpTool('fcg_inspect_project', {
          'projectPath': tempDir.path,
          'extra': true,
        }),
        throwsA(isA<McpToolException>()),
      );
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'todo',
          'className': 'Task',
          'jsonSchema': 'not-a-map',
        }),
        throwsA(isA<McpToolException>()),
      );
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'todo',
          'className': 'Task',
          'jsonSchema': {'id': 1},
          'crud': <String>[],
        }),
        throwsA(isA<McpToolException>()),
      );
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'todo',
          'className': 'Task',
          'jsonSchema': {'id': 1},
          'crud': ['drop'],
        }),
        throwsA(isA<McpToolException>()),
      );
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'todo',
          'className': 'Task',
          'jsonSchema': {'id': 1},
          'components': ['bogus'],
        }),
        throwsA(isA<McpToolException>()),
      );
      await expectLater(
        () => executeMcpTool('fcg_generate_feature', {
          'projectPath': tempDir.path,
          'featureName': 'todo',
          'className': 'Task',
          'jsonSchema': {'id': 1},
          'dryRun': 'yes',
        }),
        throwsA(isA<McpToolException>()),
      );
      await expectLater(
        () => executeMcpTool('fcg_unknown', <String, dynamic>{}),
        throwsA(
          isA<McpToolException>().having((e) => e.code, 'code', 'unknown_tool'),
        ),
      );

      // Verify formatMcpToolError handles missing pubspec.yaml (ProjectException)
      final emptyDir = Directory.systemTemp.createTempSync('fcg_mcp_empty_');
      try {
        final server = McpServer();
        final resp = await server.handleRawLine(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': 99,
            'method': 'tools/call',
            'params': {
              'name': 'fcg_inspect_project',
              'arguments': {'projectPath': emptyDir.path},
            },
          }),
        );
        expect((resp!['result'] as Map)['isError'], isTrue);
        final err = _decodeToolText(resp);
        expect((err['error'] as Map)['code'], equals('project_error'));
      } finally {
        emptyDir.deleteSync(recursive: true);
      }
    });

    test('supports multi-stack inspection, init, generate, and AI skills',
        () async {
      // 1. Auto-detect flutter_bloc from pubspec.yaml without fcg.yaml
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: multi_app\ndependencies:\n  flutter_bloc: ^8.1.6\n  dio: ^5.4.1\n',
      );
      final inferredBloc = await executeMcpTool(
        'fcg_inspect_project',
        {'projectPath': tempDir.path},
      );
      expect(inferredBloc['stateManagement'], equals('bloc'));
      expect(inferredBloc['router'], equals('go_router'));
      expect(inferredBloc['di'], equals('get_it'));
      expect(inferredBloc['blocStyle'], equals('bloc'));
      expect(inferredBloc['configSource'], equals('inferred'));
      expect(inferredBloc['hasFcgConfig'], isFalse);

      // 2. Init Cubit project -> writes fcg.yaml & updates inspect metadata
      final initCubit = await executeMcpTool('fcg_init_project', {
        'projectPath': tempDir.path,
        'state': 'bloc',
        'blocStyle': 'cubit',
      });
      expect(initCubit['stateManagement'], equals('bloc'));
      expect(initCubit['blocStyle'], equals('cubit'));
      expect(initCubit['httpClient'], equals('dio'));
      expect(initCubit['router'], equals('go_router'));
      expect(initCubit['di'], equals('get_it'));

      final inspectCubit = await executeMcpTool(
        'fcg_inspect_project',
        {'projectPath': tempDir.path},
      );
      expect(inspectCubit['hasFcgConfig'], isTrue);
      expect(inspectCubit['configSource'], equals('fcg.yaml'));
      expect(inspectCubit['blocStyle'], equals('cubit'));

      // 3. Generate Cubit feature
      final genCubit = await executeMcpTool('fcg_generate_feature', {
        'projectPath': tempDir.path,
        'featureName': 'notes',
        'className': 'Note',
        'jsonSchema': {'id': 1, 'title': 'Hi'},
      });
      expect(genCubit['stateManagement'], equals('bloc'));
      expect(genCubit['blocStyle'], equals('cubit'));
      expect(
        genCubit['created'],
        contains(
          'lib/features/notes/presentation/cubit/note_cubit.dart',
        ),
      );

      // 4. Override to Riverpod via MCP generate + stack-aware AI skills
      final genRiverpod = await executeMcpTool('fcg_generate_feature', {
        'projectPath': tempDir.path,
        'featureName': 'tasks',
        'className': 'Task',
        'jsonSchema': {'id': 2, 'name': 'Do'},
        'state': 'riverpod',
      });
      expect(genRiverpod['stateManagement'], equals('riverpod'));
      expect(genRiverpod['di'], equals('riverpod'));
      expect(genRiverpod['blocStyle'], isNull);
      expect(
        genRiverpod['created'],
        contains(
          'lib/features/tasks/presentation/notifiers/task_notifier.dart',
        ),
      );

      final aiSkills = await executeMcpTool('fcg_setup_ai_skills', {
        'projectPath': tempDir.path,
        'state': 'riverpod',
        'targets': ['skill'],
      });
      expect(aiSkills['stateManagement'], equals('riverpod'));
      expect(
        File(
          p.join(
            tempDir.path,
            '.agents',
            'skills',
            'fast-clean-architecture',
            'SKILL.md',
          ),
        ).readAsStringSync(),
        contains('Riverpod (AsyncNotifier)'),
      );
    });
  });
}
