import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:fast_clean_generator/src/mcp/mcp_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final RegExp _ansiPattern = RegExp(r'\x1B\[[0-9;]*m');

void main() {
  group('fcg mcp subprocess E2E', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_mcp_e2e_');
      File(p.join(tempDir.path, 'pubspec.yaml'))
          .writeAsStringSync('name: e2e_mcp_app\n');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('emits strictly valid JSON-RPC on stdout and generates a real feature',
        () async {
      final repoRoot = Directory.current.path;
      final process = await Process.start(
        'dart',
        ['run', p.join('bin', 'fast_clean_generator.dart'), 'mcp'],
        workingDirectory: repoRoot,
      );

      final stdoutLines = <String>[];
      final stderrLines = <String>[];
      final pendingResponse = <Completer<Map<String, dynamic>>>[];
      final stdoutDone = Completer<void>();
      final stderrDone = Completer<void>();

      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          stdoutLines.add(line);
          expect(
            _ansiPattern.hasMatch(line),
            isFalse,
            reason: 'ANSI leak on stdout: $line',
          );
          final decoded = jsonDecode(line) as Map<String, dynamic>;
          expect(decoded['jsonrpc'], equals('2.0'));
          if (pendingResponse.isNotEmpty) {
            pendingResponse.removeAt(0).complete(decoded);
          }
        },
        onDone: stdoutDone.complete,
      );
      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stderrLines.add, onDone: stderrDone.complete);

      void sendNotification(Map<String, dynamic> frame) {
        process.stdin.writeln(jsonEncode(frame));
      }

      Future<Map<String, dynamic>> sendRequest(Object frame) async {
        final completer = Completer<Map<String, dynamic>>();
        pendingResponse.add(completer);
        process.stdin.writeln(frame is String ? frame : jsonEncode(frame));
        await process.stdin.flush();
        return completer.future.timeout(const Duration(seconds: 15));
      }

      Map<String, dynamic> toolPayload(Map<String, dynamic> resp) {
        final result = resp['result'] as Map<String, dynamic>;
        expect(result['isError'], isFalse, reason: '$resp');
        final first = (result['content'] as List).first as Map<String, dynamic>;
        return jsonDecode(first['text'] as String) as Map<String, dynamic>;
      }

      // 1. initialize
      final initResp = await sendRequest({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2025-03-26'},
      });
      expect(initResp['id'], equals(1));
      expect(
        (initResp['result'] as Map<String, dynamic>)['serverInfo'],
        equals({
          'name': 'fast_clean_generator',
          'version': kGeneratorVersion,
        }),
      );

      // 2. notifications/initialized (silent) followed by ping
      sendNotification({
        'jsonrpc': '2.0',
        'method': 'notifications/initialized',
      });
      final pingResp = await sendRequest({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'ping',
      });
      expect(pingResp['id'], equals(2));
      expect(pingResp['result'], isEmpty);

      // 3. tools/list
      final listResp = await sendRequest({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'tools/list',
      });
      expect(listResp['id'], equals(3));
      final listedTools =
          (listResp['result'] as Map<String, dynamic>)['tools'] as List;
      expect(listedTools.length, equals(4));

      // 4. malformed JSON recovery (-32700)
      final parseErrResp = await sendRequest('{corrupt json');
      expect(parseErrResp['id'], isNull);
      expect(
        (parseErrResp['error'] as Map)['code'],
        equals(kJsonRpcParseError),
      );

      // 5. fcg_inspect_project
      final inspectPayload = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_inspect_project',
            'arguments': {'projectPath': tempDir.path},
          },
        }),
      );
      expect(inspectPayload['packageName'], equals('e2e_mcp_app'));
      expect(inspectPayload['httpClient'], isNull);
      expect(inspectPayload['features'], isEmpty);

      // 6. fcg_init_project (dio)
      final initProjPayload = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 5,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_init_project',
            'arguments': {'projectPath': tempDir.path, 'httpClient': 'dio'},
          },
        }),
      );
      expect(initProjPayload['httpClient'], equals('dio'));
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'core',
            'data',
            'network',
            'api_provider.dart',
          ),
        ).existsSync(),
        isTrue,
      );

      // 7. dry-run generate — assert NO feature files exist yet on disk!
      final dryPayload = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 6,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': 'todo',
              'className': 'Task',
              'jsonSchema': {
                'id': 1,
                'title': 'Ship MCP',
                'done': false,
                'owner': {'name': 'Saeid'},
              },
              'crud': ['list', 'get', 'add', 'update', 'delete'],
              'components': ['all'],
              'dryRun': true,
            },
          },
        }),
      );
      expect(dryPayload['dryRun'], isTrue);
      expect(
        File(
          p.join(
            tempDir.path,
            'lib',
            'features',
            'todo',
            'domain',
            'entities',
            'task_entity.dart',
          ),
        ).existsSync(),
        isFalse,
      );

      // 8. real generate — verify every reported created file exists on disk!
      final genPayload = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 7,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': 'todo',
              'className': 'Task',
              'jsonSchema': {
                'id': 1,
                'title': 'Ship MCP',
                'done': false,
                'owner': {'name': 'Saeid'},
              },
              'crud': ['list', 'get', 'add', 'update', 'delete'],
              'components': ['all'],
              'dryRun': false,
            },
          },
        }),
      );
      expect(genPayload['dryRun'], isFalse);
      final created = (genPayload['created'] as List).cast<String>();
      expect(created, isNotEmpty);
      expect(
        created,
        contains('lib/features/todo/domain/entities/task_entity.dart'),
      );
      expect(
        created,
        contains('lib/features/todo/domain/entities/owner_entity.dart'),
      );
      expect(
        created,
        contains(
          'lib/features/todo/presentation/controllers/tasks_controller.dart',
        ),
      );
      for (final relPosix in created) {
        final fullPath = p.joinAll([tempDir.path, ...relPosix.split('/')]);
        expect(
          File(fullPath).existsSync(),
          isTrue,
          reason: 'Missing reported created file: $relPosix',
        );
      }

      // 9. fcg_setup_ai_skills
      final aiPayload = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 8,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_setup_ai_skills',
            'arguments': {'projectPath': tempDir.path},
          },
        }),
      );
      expect((aiPayload['created'] as List).length, equals(4));
      expect(
        File(
          p.join(
            tempDir.path,
            '.agents',
            'skills',
            'fast-clean-architecture',
            'SKILL.md',
          ),
        ).existsSync(),
        isTrue,
      );

      await process.stdin.close();
      final exitCode = await process.exitCode;
      await stdoutDone.future;
      await stderrDone.future;
      await stdoutSub.cancel();
      await stderrSub.cancel();

      expect(
        exitCode,
        equals(0),
        reason: 'stderr:\n${stderrLines.join('\n')}',
      );
      expect(
        stdoutLines.length,
        equals(9),
        reason: 'Expected 9 JSON-RPC response frames (1..8 + parse error).',
      );
    });

    test('supports BLoC and Riverpod stacks over real stdio subprocess',
        () async {
      final repoRoot = Directory.current.path;
      final process = await Process.start(
        'dart',
        ['run', p.join('bin', 'fast_clean_generator.dart'), 'mcp'],
        workingDirectory: repoRoot,
      );

      final pendingResponse = <Completer<Map<String, dynamic>>>[];
      final stdoutDone = Completer<void>();
      final stderrDone = Completer<void>();
      final stderrLines = <String>[];

      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          final decoded = jsonDecode(line) as Map<String, dynamic>;
          if (pendingResponse.isNotEmpty) {
            pendingResponse.removeAt(0).complete(decoded);
          }
        },
        onDone: stdoutDone.complete,
      );
      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(stderrLines.add, onDone: stderrDone.complete);

      Future<Map<String, dynamic>> sendRequest(
          Map<String, dynamic> frame) async {
        final completer = Completer<Map<String, dynamic>>();
        pendingResponse.add(completer);
        process.stdin.writeln(jsonEncode(frame));
        await process.stdin.flush();
        return completer.future.timeout(const Duration(seconds: 15));
      }

      Map<String, dynamic> toolPayload(Map<String, dynamic> resp) {
        final result = resp['result'] as Map<String, dynamic>;
        expect(result['isError'], isFalse, reason: '$resp');
        final first = (result['content'] as List).first as Map<String, dynamic>;
        return jsonDecode(first['text'] as String) as Map<String, dynamic>;
      }

      await sendRequest({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2025-03-26'},
      });

      final initBloc = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_init_project',
            'arguments': {
              'projectPath': tempDir.path,
              'state': 'bloc',
              'httpClient': 'dio',
            },
          },
        }),
      );
      expect(initBloc['stateManagement'], equals('bloc'));
      expect(initBloc['router'], equals('go_router'));

      final inspect = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 3,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_inspect_project',
            'arguments': {'projectPath': tempDir.path},
          },
        }),
      );
      expect(inspect['hasFcgConfig'], isTrue);
      expect(inspect['configSource'], equals('fcg.yaml'));
      expect(inspect['stateManagement'], equals('bloc'));

      final aiBloc = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_setup_ai_skills',
            'arguments': {
              'projectPath': tempDir.path,
              'targets': ['skill']
            },
          },
        }),
      );
      expect(aiBloc['stateManagement'], equals('bloc'));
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
        contains('BLoC (bloc)'),
      );

      final genRiverpod = toolPayload(
        await sendRequest({
          'jsonrpc': '2.0',
          'id': 5,
          'method': 'tools/call',
          'params': {
            'name': 'fcg_generate_feature',
            'arguments': {
              'projectPath': tempDir.path,
              'featureName': 'river_items',
              'className': 'RiverItem',
              'jsonSchema': {'id': 1, 'label': 'Stream'},
              'state': 'riverpod',
            },
          },
        }),
      );
      expect(genRiverpod['stateManagement'], equals('riverpod'));
      expect(
        genRiverpod['created'],
        contains(
          'lib/features/river_items/presentation/notifiers/river_item_notifier.dart',
        ),
      );

      await process.stdin.close();
      final exitCode = await process.exitCode;
      await stdoutDone.future;
      await stderrDone.future;
      await stdoutSub.cancel();
      await stderrSub.cancel();

      expect(exitCode, equals(0), reason: 'stderr:\n${stderrLines.join('\n')}');
    });
  });
}
