import 'dart:io';

import 'package:path/path.dart' as p;

import '../exceptions/generator_exception.dart';
import '../helpers/file_helpers.dart';

/// Default configuration filename stored at a Flutter project root.
const String kFcgConfigFileName = 'fcg.yaml';

/// Current schema version written to `fcg.yaml`.
const int kFcgConfigSchemaVersion = 2;

/// Supported state-management stacks.
enum StateType {
  /// GetX controllers, bindings, and optional GetConnect/GetPage integration.
  getx('getx'),

  /// `flutter_bloc` (BLoC or Cubit) with `get_it` DI and `go_router`.
  bloc('bloc'),

  /// `flutter_riverpod` `AsyncNotifier` providers with `go_router`.
  riverpod('riverpod');

  /// Canonical CLI and YAML string representation.
  final String wireName;

  const StateType(this.wireName);

  /// Parses [raw] into a [StateType], throwing [GenerationException] if invalid.
  static StateType parse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.wireName == normalized) {
        return value;
      }
    }
    throw GenerationException(
      'Invalid state management stack "$raw".',
      'Allowed values: ${values.map((v) => v.wireName).join(', ')}.',
    );
  }
}

/// Supported HTTP client integrations.
enum HttpClientType {
  /// `dio` HTTP client.
  dio('dio'),

  /// GetX `GetConnect` HTTP client (only valid with [StateType.getx]).
  getConnect('get_connect');

  /// Canonical YAML string representation.
  final String wireName;

  const HttpClientType(this.wireName);

  /// CLI flag string representation (`dio` or `get` for v1.x compatibility).
  String get cliName => this == getConnect ? 'get' : 'dio';

  /// Parses [raw] (accepting `'get'` as an alias for `'get_connect'`).
  static HttpClientType parse(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'dio') {
      return HttpClientType.dio;
    }
    if (normalized == 'get' ||
        normalized == 'get_connect' ||
        normalized == 'getconnect') {
      return HttpClientType.getConnect;
    }
    throw GenerationException(
      'Invalid HTTP client "$raw".',
      'Allowed values: dio, get, get_connect.',
    );
  }
}

/// Supported routing libraries.
enum RouterType {
  /// GetX `GetPage` routing (only valid with [StateType.getx]).
  getx('getx'),

  /// Declarative `go_router` routing.
  goRouter('go_router');

  /// Canonical CLI and YAML string representation.
  final String wireName;

  const RouterType(this.wireName);

  /// Parses [raw] into a [RouterType], throwing [GenerationException] if invalid.
  static RouterType parse(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'getx') {
      return RouterType.getx;
    }
    if (normalized == 'go_router' || normalized == 'gorouter') {
      return RouterType.goRouter;
    }
    throw GenerationException(
      'Invalid router "$raw".',
      'Allowed values: getx, go_router.',
    );
  }
}

/// Supported dependency-injection mechanisms.
enum DiType {
  /// GetX `Bindings` and `Get.lazyPut`/`Get.find`.
  getx('getx'),

  /// `get_it` service locator (`final sl = GetIt.instance;`).
  getIt('get_it'),

  /// Pure Riverpod `Provider` graph.
  riverpod('riverpod');

  /// Canonical CLI and YAML string representation.
  final String wireName;

  const DiType(this.wireName);

  /// Parses [raw] into a [DiType], throwing [GenerationException] if invalid.
  static DiType parse(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'getx') {
      return DiType.getx;
    }
    if (normalized == 'get_it' || normalized == 'getit') {
      return DiType.getIt;
    }
    if (normalized == 'riverpod') {
      return DiType.riverpod;
    }
    throw GenerationException(
      'Invalid dependency injection type "$raw".',
      'Allowed values: getx, get_it, riverpod.',
    );
  }
}

/// Presentation class style used by the BLoC stack.
enum BlocStyle {
  /// Event-driven `Bloc<Event, State>` with Dart 3 `sealed class` events.
  bloc('bloc'),

  /// Lightweight method-driven `Cubit<State>`.
  cubit('cubit');

  /// Canonical CLI and YAML string representation.
  final String wireName;

  const BlocStyle(this.wireName);

  /// Parses [raw] into a [BlocStyle], throwing [GenerationException] if invalid.
  static BlocStyle parse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.wireName == normalized) {
        return value;
      }
    }
    throw GenerationException(
      'Invalid BLoC style "$raw".',
      'Allowed values: ${values.map((v) => v.wireName).join(', ')}.',
    );
  }
}

/// Origin from which a [StackConfig] was resolved.
enum StackConfigSource {
  /// Resolved with one or more explicit CLI or API overrides.
  cli('cli'),

  /// Loaded from `fcg.yaml` in the target project root.
  configFile('fcg.yaml'),

  /// Inferred from dependencies listed in `pubspec.yaml`.
  inferred('inferred'),

  /// Fell back to the v1.x-compatible GetX defaults.
  defaultFallback('default');

  /// Canonical string identifier for JSON output and MCP inspection.
  final String wireName;

  const StackConfigSource(this.wireName);
}

/// Immutable project architecture configuration controlling which strategies
/// generate code for a Flutter project.
class StackConfig {
  /// Schema version of the `fcg.yaml` configuration file.
  final int schemaVersion;

  /// Selected state-management library.
  final StateType state;

  /// Selected HTTP networking client.
  final HttpClientType http;

  /// Selected navigation router.
  final RouterType router;

  /// Selected dependency-injection container or mechanism.
  final DiType di;

  /// Selected BLoC style when [state] is [StateType.bloc].
  final BlocStyle? blocStyle;

  /// Origin from which this configuration was resolved.
  final StackConfigSource source;

  /// Creates an immutable [StackConfig].
  const StackConfig({
    this.schemaVersion = kFcgConfigSchemaVersion,
    required this.state,
    required this.http,
    required this.router,
    required this.di,
    this.blocStyle,
    this.source = StackConfigSource.defaultFallback,
  });

  /// Returns the effective [BlocStyle], defaulting to [BlocStyle.bloc].
  BlocStyle get effectiveBlocStyle => blocStyle ?? BlocStyle.bloc;

  /// Returns the default [StackConfig] for a given [state] management stack.
  factory StackConfig.defaultsFor(
    StateType state, {
    HttpClientType? http,
    RouterType? router,
    DiType? di,
    BlocStyle? blocStyle,
    StackConfigSource source = StackConfigSource.defaultFallback,
  }) {
    switch (state) {
      case StateType.getx:
        return StackConfig(
          state: StateType.getx,
          http: http ?? HttpClientType.getConnect,
          router: router ?? RouterType.getx,
          di: di ?? DiType.getx,
          blocStyle: blocStyle,
          source: source,
        ).validated();
      case StateType.bloc:
        return StackConfig(
          state: StateType.bloc,
          http: http ?? HttpClientType.dio,
          router: router ?? RouterType.goRouter,
          di: di ?? DiType.getIt,
          blocStyle: blocStyle ?? BlocStyle.bloc,
          source: source,
        ).validated();
      case StateType.riverpod:
        return StackConfig(
          state: StateType.riverpod,
          http: http ?? HttpClientType.dio,
          router: router ?? RouterType.goRouter,
          di: di ?? DiType.riverpod,
          blocStyle: blocStyle,
          source: source,
        ).validated();
    }
  }

  /// Validates that this combination of stack choices is supported and returns
  /// `this`.
  ///
  /// Throws a [GenerationException] for incompatible combinations (such as
  /// `get_connect`, `router: getx`, or `di: getx` outside [StateType.getx]).
  StackConfig validated() {
    if (http == HttpClientType.getConnect && state != StateType.getx) {
      throw GenerationException(
        'HTTP client "get_connect" is only supported with state "getx".',
        'Use --http=dio when targeting "${state.wireName}".',
      );
    }
    if (router == RouterType.getx && state != StateType.getx) {
      throw GenerationException(
        'Router "getx" is only supported with state "getx".',
        'Use --router=go_router when targeting "${state.wireName}".',
      );
    }
    if (di == DiType.getx && state != StateType.getx) {
      throw GenerationException(
        'DI "getx" is only supported with state "getx".',
        'Use "${_defaultDiFor(state).wireName}" with "${state.wireName}".',
      );
    }
    if (di == DiType.riverpod && state != StateType.riverpod) {
      throw GenerationException(
        'DI "riverpod" is only supported with state "riverpod".',
        'Use "${_defaultDiFor(state).wireName}" with "${state.wireName}".',
      );
    }
    if (state != StateType.bloc && blocStyle != null) {
      throw GenerationException(
        'Option "bloc_style" (${blocStyle!.wireName}) is only valid with state "bloc".',
        'Remove --bloc-style / bloc_style or set state to "bloc".',
      );
    }
    return this;
  }

  /// Resolves the effective [StackConfig] for [workingDirectory].
  ///
  /// Resolution precedence:
  /// 1. Explicit overrides (`stateOverride`, `httpOverride`, `routerOverride`,
  ///    `diOverride`, `blocStyleOverride`).
  /// 2. Project `fcg.yaml` file at [workingDirectory].
  /// 3. Auto-detection from `pubspec.yaml` dependencies (`flutter_bloc` ->
  ///    `bloc`, `flutter_riverpod` -> `riverpod`, `get` -> `getx`).
  /// 4. Default v1.x-compatible GetX configuration.
  static StackConfig resolve({
    required String workingDirectory,
    StateType? stateOverride,
    HttpClientType? httpOverride,
    RouterType? routerOverride,
    DiType? diOverride,
    BlocStyle? blocStyleOverride,
  }) {
    final hasAnyOverride = stateOverride != null ||
        httpOverride != null ||
        routerOverride != null ||
        diOverride != null ||
        blocStyleOverride != null;

    final fileConfig = readFcgConfig(workingDirectory);
    final baseConfig = fileConfig ?? inferFromProject(workingDirectory);

    final effectiveState = stateOverride ?? baseConfig.state;
    final stateChanged =
        stateOverride != null && stateOverride != baseConfig.state;

    // When switching state via CLI override, reset incompatible stack fields
    // from the project file/inferred config unless explicitly overridden too.
    final resolvedHttp = httpOverride ??
        (stateChanged &&
                baseConfig.http == HttpClientType.getConnect &&
                effectiveState != StateType.getx
            ? HttpClientType.dio
            : baseConfig.http);
    final resolvedRouter = routerOverride ??
        (stateChanged ? _defaultRouterFor(effectiveState) : baseConfig.router);
    final resolvedDi = diOverride ??
        (stateChanged ? _defaultDiFor(effectiveState) : baseConfig.di);
    final resolvedBlocStyle = blocStyleOverride ??
        (effectiveState == StateType.bloc
            ? (stateChanged
                ? BlocStyle.bloc
                : (baseConfig.blocStyle ?? BlocStyle.bloc))
            : null);

    final source = hasAnyOverride ? StackConfigSource.cli : baseConfig.source;

    return StackConfig(
      schemaVersion: kFcgConfigSchemaVersion,
      state: effectiveState,
      http: resolvedHttp,
      router: resolvedRouter,
      di: resolvedDi,
      blocStyle: resolvedBlocStyle,
      source: source,
    ).validated();
  }

  /// Infers a [StackConfig] from `pubspec.yaml` dependencies in
  /// [workingDirectory], falling back to GetX defaults when undetected.
  static StackConfig inferFromProject(String workingDirectory) {
    final pubspecFile = File(p.join(workingDirectory, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      return StackConfig.defaultsFor(
        StateType.getx,
        source: StackConfigSource.defaultFallback,
      );
    }

    final deps = parsePubspecDependencies(pubspecFile.readAsStringSync());
    final hasDio = deps.contains('dio');

    if (deps.contains('flutter_bloc')) {
      return StackConfig.defaultsFor(
        StateType.bloc,
        http: HttpClientType.dio,
        router: RouterType.goRouter,
        di: DiType.getIt,
        blocStyle: BlocStyle.bloc,
        source: StackConfigSource.inferred,
      );
    }
    if (deps.contains('flutter_riverpod')) {
      return StackConfig.defaultsFor(
        StateType.riverpod,
        http: HttpClientType.dio,
        router: RouterType.goRouter,
        di: DiType.riverpod,
        source: StackConfigSource.inferred,
      );
    }
    if (deps.contains('get')) {
      return StackConfig.defaultsFor(
        StateType.getx,
        http: hasDio ? HttpClientType.dio : HttpClientType.getConnect,
        router: RouterType.getx,
        di: DiType.getx,
        source: StackConfigSource.inferred,
      );
    }

    // Preserve v1.x default compatibility while noticing dio when present.
    return StackConfig.defaultsFor(
      StateType.getx,
      http: hasDio ? HttpClientType.dio : HttpClientType.getConnect,
      router: RouterType.getx,
      di: DiType.getx,
      source: StackConfigSource.defaultFallback,
    );
  }

  /// Serializes this configuration as a flat, human-readable `fcg.yaml` file.
  String toYaml() {
    final b = StringBuffer()
      ..writeln('# fast_clean_generator project configuration')
      ..writeln('schema_version: $schemaVersion')
      ..writeln('state: ${state.wireName}')
      ..writeln('http: ${http.wireName}')
      ..writeln('router: ${router.wireName}')
      ..writeln('di: ${di.wireName}');
    if (state == StateType.bloc) {
      b.writeln('bloc_style: ${effectiveBlocStyle.wireName}');
    }
    return b.toString();
  }

  /// Returns a JSON-encodable representation of this configuration.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': schemaVersion,
        'stateManagement': state.wireName,
        'httpClient': http.wireName,
        'router': router.wireName,
        'di': di.wireName,
        'blocStyle':
            state == StateType.bloc ? effectiveBlocStyle.wireName : null,
        'configSource': source.wireName,
      };

  static RouterType _defaultRouterFor(StateType state) =>
      state == StateType.getx ? RouterType.getx : RouterType.goRouter;

  static DiType _defaultDiFor(StateType state) {
    switch (state) {
      case StateType.getx:
        return DiType.getx;
      case StateType.bloc:
        return DiType.getIt;
      case StateType.riverpod:
        return DiType.riverpod;
    }
  }
}

/// Reads and validates `fcg.yaml` from [workingDirectory], or returns `null`
/// if no config file exists.
StackConfig? readFcgConfig(String workingDirectory) {
  final file = File(p.join(workingDirectory, kFcgConfigFileName));
  if (!file.existsSync()) {
    return null;
  }

  final raw = file.readAsStringSync();
  final map = parseFcgYaml(raw);

  const allowedKeys = <String>{
    'schema_version',
    'state',
    'http',
    'router',
    'di',
    'bloc_style',
  };
  final unknownKeys = map.keys.where((k) => !allowedKeys.contains(k)).toList();
  if (unknownKeys.isNotEmpty) {
    throw GenerationException(
      'Unknown key(s) in $kFcgConfigFileName: ${unknownKeys.join(', ')}.',
      'Allowed keys: ${allowedKeys.join(', ')}.',
    );
  }

  final schemaVersionRaw = map['schema_version'];
  final schemaVersion = schemaVersionRaw == null
      ? kFcgConfigSchemaVersion
      : int.tryParse(schemaVersionRaw);
  if (schemaVersion == null || schemaVersion < 1) {
    throw GenerationException(
      'Invalid "schema_version" value "$schemaVersionRaw" in $kFcgConfigFileName.',
      'Expected a positive integer (for example: 2).',
    );
  }

  final state =
      map['state'] != null ? StateType.parse(map['state']!) : StateType.getx;
  final http = map['http'] != null ? HttpClientType.parse(map['http']!) : null;
  final router =
      map['router'] != null ? RouterType.parse(map['router']!) : null;
  final di = map['di'] != null ? DiType.parse(map['di']!) : null;
  final blocStyle =
      map['bloc_style'] != null ? BlocStyle.parse(map['bloc_style']!) : null;

  return StackConfig(
    schemaVersion: schemaVersion,
    state: state,
    http: http ??
        (state == StateType.getx
            ? HttpClientType.getConnect
            : HttpClientType.dio),
    router: router ??
        (state == StateType.getx ? RouterType.getx : RouterType.goRouter),
    di: di ??
        (state == StateType.getx
            ? DiType.getx
            : state == StateType.bloc
                ? DiType.getIt
                : DiType.riverpod),
    blocStyle: blocStyle ?? (state == StateType.bloc ? BlocStyle.bloc : null),
    source: StackConfigSource.configFile,
  ).validated();
}

/// Writes [config] to `fcg.yaml` inside [workingDirectory].
Future<void> writeFcgConfig(String workingDirectory, StackConfig config) async {
  final targetPath = p.join(workingDirectory, kFcgConfigFileName);
  await writeFile(targetPath, config.validated().toYaml());
}

/// Parses flat `key: value` pairs from [yaml], supporting comments, blank
/// lines, and single- or double-quoted scalar values without external packages.
///
/// Throws a [GenerationException] on malformed lines or nested indentation.
Map<String, String> parseFcgYaml(String yaml) {
  final result = <String, String>{};
  final lines = yaml.split(RegExp(r'\r?\n'));

  for (int i = 0; i < lines.length; i++) {
    final lineNumber = i + 1;
    final raw = lines[i];
    final stripped = _stripYamlComment(raw);
    if (stripped.trim().isEmpty) {
      continue;
    }

    if (raw.startsWith(' ') || raw.startsWith('\t')) {
      throw GenerationException(
        'Nested indentation is not supported in $kFcgConfigFileName (line $lineNumber).',
        'Use flat key: value entries only.',
      );
    }

    final colonIndex = stripped.indexOf(':');
    if (colonIndex <= 0) {
      throw GenerationException(
        'Malformed line $lineNumber in $kFcgConfigFileName: "${raw.trim()}".',
        'Expected flat "key: value" syntax.',
      );
    }

    final key = stripped.substring(0, colonIndex).trim();
    var value = stripped.substring(colonIndex + 1).trim();
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(key)) {
      throw GenerationException(
        'Invalid key "$key" on line $lineNumber of $kFcgConfigFileName.',
        'Keys must be lowercase snake_case.',
      );
    }
    if (value.isEmpty) {
      throw GenerationException(
        'Missing value for key "$key" on line $lineNumber of $kFcgConfigFileName.',
      );
    }

    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1);
    }

    result[key] = value;
  }

  return result;
}

String _stripYamlComment(String line) {
  String? quote;
  for (int i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      }
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
    } else if (ch == '#') {
      return line.substring(0, i);
    }
  }
  return line;
}

/// Extracts direct package dependency names listed under the top-level
/// `dependencies:` section of [pubspecContent].
Set<String> parsePubspecDependencies(String pubspecContent) {
  final deps = <String>{};
  bool inDependencies = false;
  final depKeyPattern = RegExp(r'^([a-zA-Z0-9_]+)\s*:');

  for (final raw in pubspecContent.split(RegExp(r'\r?\n'))) {
    final trimmed = raw.trim();
    final isTopLevel = raw.isNotEmpty &&
        !raw.startsWith(' ') &&
        !raw.startsWith('\t') &&
        !trimmed.startsWith('#');

    if (isTopLevel) {
      inDependencies = RegExp(r'^dependencies:\s*(?:#.*)?$').hasMatch(raw);
      continue;
    }

    if (inDependencies && trimmed.isNotEmpty && !trimmed.startsWith('#')) {
      final indentMatch = raw.startsWith('  ') || raw.startsWith('\t');
      if (!indentMatch) continue;
      final isNested = raw.startsWith('    ') || raw.startsWith('\t\t');
      if (isNested) continue;
      final match = depKeyPattern.firstMatch(trimmed);
      if (match != null) {
        deps.add(match.group(1)!);
      }
    }
  }

  return deps;
}
