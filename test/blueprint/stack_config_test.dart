import 'dart:io';

import 'package:fast_clean_generator/src/blueprint/stack_config.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('StackConfig enums & parsing', () {
    test('parses valid values and aliases', () {
      expect(StateType.parse('getx'), StateType.getx);
      expect(StateType.parse('BLOC'), StateType.bloc);
      expect(StateType.parse('riverpod'), StateType.riverpod);

      expect(HttpClientType.parse('dio'), HttpClientType.dio);
      expect(HttpClientType.parse('get'), HttpClientType.getConnect);
      expect(HttpClientType.parse('get_connect'), HttpClientType.getConnect);
      expect(HttpClientType.parse('getConnect'), HttpClientType.getConnect);
      expect(HttpClientType.getConnect.cliName, 'get');
      expect(HttpClientType.dio.cliName, 'dio');

      expect(RouterType.parse('getx'), RouterType.getx);
      expect(RouterType.parse('go_router'), RouterType.goRouter);
      expect(RouterType.parse('goRouter'), RouterType.goRouter);

      expect(DiType.parse('getx'), DiType.getx);
      expect(DiType.parse('get_it'), DiType.getIt);
      expect(DiType.parse('getIt'), DiType.getIt);
      expect(DiType.parse('riverpod'), DiType.riverpod);

      expect(BlocStyle.parse('bloc'), BlocStyle.bloc);
      expect(BlocStyle.parse('cubit'), BlocStyle.cubit);
    });

    test('throws GenerationException on invalid enum values', () {
      expect(
          () => StateType.parse('mobx'), throwsA(isA<GenerationException>()));
      expect(
        () => HttpClientType.parse('http'),
        throwsA(isA<GenerationException>()),
      );
      expect(
        () => RouterType.parse('auto_route'),
        throwsA(isA<GenerationException>()),
      );
      expect(() => DiType.parse('injectable'),
          throwsA(isA<GenerationException>()));
      expect(
        () => BlocStyle.parse('reactor'),
        throwsA(isA<GenerationException>()),
      );
    });
  });

  group('StackConfig validation', () {
    test('accepts valid defaults for all three stacks', () {
      final getx = StackConfig.defaultsFor(StateType.getx);
      expect(getx.http, HttpClientType.getConnect);
      expect(getx.router, RouterType.getx);
      expect(getx.di, DiType.getx);
      expect(getx.blocStyle, isNull);

      final bloc = StackConfig.defaultsFor(StateType.bloc);
      expect(bloc.http, HttpClientType.dio);
      expect(bloc.router, RouterType.goRouter);
      expect(bloc.di, DiType.getIt);
      expect(bloc.blocStyle, BlocStyle.bloc);

      final riverpod = StackConfig.defaultsFor(StateType.riverpod);
      expect(riverpod.http, HttpClientType.dio);
      expect(riverpod.router, RouterType.goRouter);
      expect(riverpod.di, DiType.riverpod);
      expect(riverpod.blocStyle, isNull);
    });

    test('rejects invalid stack combinations', () {
      expect(
        () => StackConfig.defaultsFor(
          StateType.bloc,
          http: HttpClientType.getConnect,
        ),
        throwsA(isA<GenerationException>()),
      );
      expect(
        () => StackConfig.defaultsFor(
          StateType.riverpod,
          http: HttpClientType.getConnect,
        ),
        throwsA(isA<GenerationException>()),
      );
      expect(
        () => StackConfig.defaultsFor(
          StateType.bloc,
          router: RouterType.getx,
        ),
        throwsA(isA<GenerationException>()),
      );
      expect(
        () => StackConfig.defaultsFor(
          StateType.riverpod,
          di: DiType.getx,
        ),
        throwsA(isA<GenerationException>()),
      );
      expect(
        () => StackConfig.defaultsFor(
          StateType.getx,
          di: DiType.riverpod,
        ),
        throwsA(isA<GenerationException>()),
      );
      expect(
        () => StackConfig.defaultsFor(
          StateType.riverpod,
          blocStyle: BlocStyle.cubit,
        ),
        throwsA(isA<GenerationException>()),
      );
    });
  });

  group('fcg.yaml parser, writer, and resolution precedence', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_stack_config_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('round-trips fcg.yaml with comments and quotes', () async {
      final original = StackConfig.defaultsFor(
        StateType.bloc,
        blocStyle: BlocStyle.cubit,
      );
      await writeFcgConfig(tempDir.path, original);

      final loaded = readFcgConfig(tempDir.path);
      expect(loaded, isNotNull);
      expect(loaded!.schemaVersion, kFcgConfigSchemaVersion);
      expect(loaded.state, StateType.bloc);
      expect(loaded.http, HttpClientType.dio);
      expect(loaded.router, RouterType.goRouter);
      expect(loaded.di, DiType.getIt);
      expect(loaded.blocStyle, BlocStyle.cubit);
      expect(loaded.source, StackConfigSource.configFile);

      final json = loaded.toJson();
      expect(json['stateManagement'], 'bloc');
      expect(json['blocStyle'], 'cubit');
      expect(json['configSource'], 'fcg.yaml');

      // Comments, inline comments, blank lines, and quoted values
      final parsed = parseFcgYaml('''
# top comment

schema_version: 2 # inline
state: "riverpod"
http: 'dio'
''');
      expect(
          parsed, {'schema_version': '2', 'state': 'riverpod', 'http': 'dio'});
    });

    test('rejects malformed or unknown fcg.yaml entries', () {
      expect(() => parseFcgYaml('  state: bloc'),
          throwsA(isA<GenerationException>()));
      expect(() => parseFcgYaml('not_a_pair'),
          throwsA(isA<GenerationException>()));
      expect(() => parseFcgYaml('BadKey: bloc'),
          throwsA(isA<GenerationException>()));
      expect(
          () => parseFcgYaml('state:   '), throwsA(isA<GenerationException>()));

      File(p.join(tempDir.path, kFcgConfigFileName))
          .writeAsStringSync('schema_version: 2\nunknown_key: foo\n');
      expect(() => readFcgConfig(tempDir.path),
          throwsA(isA<GenerationException>()));

      File(p.join(tempDir.path, kFcgConfigFileName))
          .writeAsStringSync('schema_version: zero\nstate: getx\n');
      expect(() => readFcgConfig(tempDir.path),
          throwsA(isA<GenerationException>()));
    });

    test('enforces CLI > fcg.yaml > pubspec.yaml > default precedence',
        () async {
      // 4. Default (no pubspec, no fcg.yaml)
      final defaultCfg = StackConfig.resolve(workingDirectory: tempDir.path);
      expect(defaultCfg.state, StateType.getx);
      expect(defaultCfg.http, HttpClientType.getConnect);
      expect(defaultCfg.source, StackConfigSource.defaultFallback);

      // 3. Auto-detection from pubspec.yaml
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: demo
dependencies:
  flutter_riverpod: ^2.5.1
  dio: ^5.4.1
''');
      final inferredRiverpod =
          StackConfig.resolve(workingDirectory: tempDir.path);
      expect(inferredRiverpod.state, StateType.riverpod);
      expect(inferredRiverpod.di, DiType.riverpod);
      expect(inferredRiverpod.router, RouterType.goRouter);
      expect(inferredRiverpod.source, StackConfigSource.inferred);

      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: demo
dependencies:
  flutter_bloc: ^8.1.6
''');
      final inferredBloc = StackConfig.resolve(workingDirectory: tempDir.path);
      expect(inferredBloc.state, StateType.bloc);
      expect(inferredBloc.di, DiType.getIt);
      expect(inferredBloc.source, StackConfigSource.inferred);

      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: demo
dependencies:
  get: ^4.6.6
  dio: ^5.4.1
''');
      final inferredGetx = StackConfig.resolve(workingDirectory: tempDir.path);
      expect(inferredGetx.state, StateType.getx);
      expect(inferredGetx.http, HttpClientType.dio);
      expect(inferredGetx.source, StackConfigSource.inferred);

      // 2. fcg.yaml overrides pubspec.yaml inference
      await writeFcgConfig(
        tempDir.path,
        StackConfig.defaultsFor(StateType.bloc, blocStyle: BlocStyle.cubit),
      );
      final fromFile = StackConfig.resolve(workingDirectory: tempDir.path);
      expect(fromFile.state, StateType.bloc);
      expect(fromFile.blocStyle, BlocStyle.cubit);
      expect(fromFile.source, StackConfigSource.configFile);

      // 1. CLI overrides fcg.yaml and adapts incompatible defaults cleanly
      final cliOverride = StackConfig.resolve(
        workingDirectory: tempDir.path,
        stateOverride: StateType.riverpod,
      );
      expect(cliOverride.state, StateType.riverpod);
      expect(cliOverride.di, DiType.riverpod);
      expect(cliOverride.router, RouterType.goRouter);
      expect(cliOverride.blocStyle, isNull);
      expect(cliOverride.source, StackConfigSource.cli);

      // Explicit incompatible override still throws
      expect(
        () => StackConfig.resolve(
          workingDirectory: tempDir.path,
          httpOverride: HttpClientType.getConnect,
        ),
        throwsA(isA<GenerationException>()),
      );
    });
  });
}
