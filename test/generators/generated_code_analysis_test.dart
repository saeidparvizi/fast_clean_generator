import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:fast_clean_generator/src/commands/init_project_command.dart';
import 'package:fast_clean_generator/src/generate_code.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Writes lightweight offline stub packages so `dart analyze` can type-check
/// generated Flutter + GetX + Dartz + Equatable + Dio code with zero network.
void _writeStubPackages(String rootDir) {
  void writePkg(String name, String libRelPath, String content) {
    final pkgDir = p.join(rootDir, 'stubs', name);
    File(p.join(pkgDir, 'pubspec.yaml'))
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'name: $name\n'
        'version: 1.0.0\n'
        'environment:\n'
        "  sdk: '>=3.0.0 <4.0.0'\n",
      );
    File(p.join(pkgDir, 'lib', libRelPath))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  writePkg(
    'equatable',
    'equatable.dart',
    '''
abstract class Equatable {
  const Equatable();
  List<Object?> get props;
}
''',
  );

  writePkg(
    'dartz',
    'dartz.dart',
    '''
abstract class Either<L, R> {
  const Either();
  B fold<B>(B Function(L l) ifLeft, B Function(R r) ifRight);
}

class Left<L, R> extends Either<L, R> {
  const Left(this.value);
  final L value;

  @override
  B fold<B>(B Function(L l) ifLeft, B Function(R r) ifRight) => ifLeft(value);
}

class Right<L, R> extends Either<L, R> {
  const Right(this.value);
  final R value;

  @override
  B fold<B>(B Function(L l) ifLeft, B Function(R r) ifRight) => ifRight(value);
}
''',
  );

  writePkg(
    'dio',
    'dio.dart',
    '''
class BaseOptions {
  BaseOptions({this.baseUrl, this.connectTimeout, this.receiveTimeout});
  final String? baseUrl;
  final Duration? connectTimeout;
  final Duration? receiveTimeout;
}

class Options {
  Options({this.headers});
  final Map<String, String>? headers;
}

class Response<T> {
  Response({this.data});
  final T? data;
}

class DioException implements Exception {
  DioException({this.message});
  final String? message;
}

class Dio {
  Dio([BaseOptions? options]);
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async =>
      Response<T>();
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Options? options,
  }) async =>
      Response<T>();
  Future<Response<T>> put<T>(
    String path, {
    dynamic data,
    Options? options,
  }) async =>
      Response<T>();
  Future<Response<T>> delete<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async =>
      Response<T>();
}
''',
  );

  writePkg(
    'flutter',
    'material.dart',
    '''
typedef VoidCallback = void Function();

class Key {
  const Key(this.value);
  final String value;
}

class BuildContext {
  bool get mounted => true;
}

class Navigator {
  static Navigator of(BuildContext context) => Navigator();
  void pop([Object? result]) {}
}

class SnackBar extends Widget {
  const SnackBar({
    required Widget content,
    Color? backgroundColor,
    super.key,
  });
}

class ScaffoldMessenger {
  static ScaffoldMessenger of(BuildContext context) => ScaffoldMessenger();
  void showSnackBar(SnackBar snackBar) {}
}

class WidgetsFlutterBinding {
  static void ensureInitialized() {}
}

class RouterConfig<T> {}

class MaterialApp extends Widget {
  const MaterialApp.router({
    String? title,
    ThemeData? theme,
    ThemeData? darkTheme,
    ThemeMode? themeMode,
    RouterConfig<Object>? routerConfig,
    bool? debugShowCheckedModeBanner,
    super.key,
  });
}

class Size {
  const Size.fromHeight(double height);
}

const double kToolbarHeight = 56.0;

abstract class Widget {
  const Widget({this.key});
  final Key? key;
}

abstract class StatelessWidget extends Widget {
  const StatelessWidget({super.key});
  Widget build(BuildContext context);
}

abstract class PreferredSizeWidget implements Widget {
  Size get preferredSize;
}

abstract class StatefulWidget extends Widget {
  const StatefulWidget({super.key});
  State<StatefulWidget> createState();
}

abstract class State<T extends StatefulWidget> {
  T get widget => throw UnimplementedError();
  void initState() {}
  void dispose() {}
  void setState(void Function() fn) => fn();
  Widget build(BuildContext context);
}

class GlobalKey<T> extends Key {
  GlobalKey() : super('');
  T? get currentState => null;
}

class FormState {
  bool validate() => true;
}

class TextEditingController {
  String text = '';
  void dispose() {}
}

class TextInputType {
  static const number = TextInputType._();
  static const text = TextInputType._();
  const TextInputType._();
}

class Color {
  const Color(int value);
}

class Colors {
  static const red = Color(0xFFFF0000);
  static const green = Color(0xFF00FF00);
  static const white = Color(0xFFFFFFFF);
}

class TextStyle {
  const TextStyle({this.fontWeight, this.fontSize});
  final FontWeight? fontWeight;
  final double? fontSize;
}

class FontWeight {
  static const bold = FontWeight._();
  const FontWeight._();
}

class TextAlign {
  static const center = TextAlign._();
  const TextAlign._();
}

class MainAxisSize {
  static const min = MainAxisSize._();
  const MainAxisSize._();
}

class MainAxisAlignment {
  static const spaceEvenly = MainAxisAlignment._();
  const MainAxisAlignment._();
}

class CrossAxisAlignment {
  static const start = CrossAxisAlignment._();
  const CrossAxisAlignment._();
}

class EdgeInsets {
  const EdgeInsets.all(double value);
  const EdgeInsets.symmetric({double vertical = 0, double horizontal = 0});
}

class Icons {
  static const add = 1;
  static const arrow_back = 2;
  static const visibility = 3;
  static const edit = 4;
  static const delete = 5;
  static const calendar_today = 6;
  static const warning_amber_rounded = 7;
}

class Icon extends Widget {
  const Icon(int code, {Color? color, double? size, super.key});
}

class Text extends Widget {
  const Text(String data, {TextStyle? style, TextAlign? textAlign, super.key});
}

class Builder extends Widget {
  const Builder({
    required Widget Function(BuildContext context) builder,
    super.key,
  });
}

class Center extends Widget {
  const Center({Widget? child, super.key});
}

class CircularProgressIndicator extends Widget {
  const CircularProgressIndicator({super.key});
}

class Padding extends Widget {
  const Padding({required EdgeInsets padding, Widget? child, super.key});
}

class Expanded extends Widget {
  const Expanded({required Widget child, super.key});
}

class SizedBox extends Widget {
  const SizedBox({double? height, double? width, super.key});
}

class SingleChildScrollView extends Widget {
  const SingleChildScrollView({EdgeInsets? padding, Widget? child, super.key});
}

class Column extends Widget {
  const Column({
    MainAxisSize? mainAxisSize,
    CrossAxisAlignment? crossAxisAlignment,
    List<Widget> children = const [],
    super.key,
  });
}

class Row extends Widget {
  const Row({
    MainAxisSize? mainAxisSize,
    CrossAxisAlignment? crossAxisAlignment,
    List<Widget> children = const [],
    super.key,
  });
}

class Card extends Widget {
  const Card({
    double? elevation,
    EdgeInsets? margin,
    Widget? child,
    super.key,
  });
}

class ListTile extends Widget {
  const ListTile({
    Widget? title,
    Widget? subtitle,
    Widget? trailing,
    super.key,
  });
}

class ListView extends Widget {
  const ListView.builder({
    EdgeInsets? padding,
    required int itemCount,
    required Widget Function(BuildContext, int) itemBuilder,
    super.key,
  });
}

class IconButton extends Widget {
  const IconButton({
    required Widget icon,
    void Function()? onPressed,
    super.key,
  });
}

class TextButton extends Widget {
  const TextButton({
    void Function()? onPressed,
    required Widget child,
    super.key,
  });
}

class ButtonStyle {
  const ButtonStyle();
}

class ElevatedButton extends Widget {
  const ElevatedButton({
    ButtonStyle? style,
    void Function()? onPressed,
    required Widget child,
    super.key,
  });

  static ButtonStyle styleFrom({Color? backgroundColor, Color? foregroundColor}) =>
      const ButtonStyle();
}

class AlertDialog extends Widget {
  const AlertDialog({
    Widget? icon,
    Widget? title,
    Widget? content,
    MainAxisAlignment? actionsAlignment,
    List<Widget>? actions,
    super.key,
  });
}

class OutlineInputBorder {
  const OutlineInputBorder();
}

class InputDecoration {
  const InputDecoration({
    String? labelText,
    OutlineInputBorder? border,
    Widget? suffixIcon,
  });
}

class TextFormField extends Widget {
  const TextFormField({
    TextEditingController? controller,
    InputDecoration? decoration,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    bool obscureText = false,
    super.key,
  });
}

class Form extends Widget {
  const Form({Key? key, required Widget child}) : super(key: key);
}

class SwitchListTile extends Widget {
  const SwitchListTile({
    Widget? title,
    required bool value,
    required void Function(bool) onChanged,
    super.key,
  });
}

class InkWell extends Widget {
  const InkWell({void Function()? onTap, Widget? child, super.key});
}

class InputDecorator extends Widget {
  const InputDecorator({
    required InputDecoration decoration,
    required Widget child,
    super.key,
  });
}

class AppBar extends Widget {
  const AppBar({
    Widget? title,
    List<Widget>? actions,
    Widget? leading,
    bool centerTitle = true,
    super.key,
  });
}

class Scaffold extends Widget {
  const Scaffold({PreferredSizeWidget? appBar, Widget? body, super.key});
}

class Locale {
  const Locale(String languageCode, [String? countryCode]);
}

class Brightness {
  static const dark = Brightness._();
  const Brightness._();
}

class ColorScheme {
  const ColorScheme();
  factory ColorScheme.fromSeed({
    required Color seedColor,
    Color? primary,
    Color? secondary,
    Color? error,
    Color? surface,
    Brightness? brightness,
  }) =>
      const ColorScheme();
}

class AppBarTheme {
  const AppBarTheme({bool? centerTitle, double? elevation});
}

class ThemeData {
  ThemeData({
    bool? useMaterial3,
    ColorScheme? colorScheme,
    AppBarTheme? appBarTheme,
    Brightness? brightness,
  });
}

class ThemeMode {
  static const system = ThemeMode._();
  const ThemeMode._();
}

void runApp(Widget app) {}

Future<DateTime?> showDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) async =>
    null;

Future<T?> showDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
}) async =>
    null;
''',
  );

  writePkg(
    'get',
    'get.dart',
    '''
import 'package:flutter/material.dart';

class RxBool {
  RxBool(this.value);
  bool value;
}

class RxString {
  RxString(this.value);
  String value;
}

class RxList<T> {
  RxList(this.value);
  List<T> value;
  int get length => value.length;
  bool get isEmpty => value.isEmpty;
  T operator [](int index) => value[index];
  void operator []=(int index, T item) => value[index] = item;
  int indexWhere(bool Function(T element) test, [int start = 0]) =>
      value.indexWhere(test, start);
  void add(T item) => value.add(item);
  void removeWhere(bool Function(T element) test) => value.removeWhere(test);
}

extension BoolObsExt on bool {
  RxBool get obs => RxBool(this);
}

extension StringObsExt on String {
  RxString get obs => RxString(this);
}

extension ListObsExt<T> on List<T> {
  RxList<T> get obs => RxList<T>(this);
}

abstract class GetxController {
  void onInit() {}
  void update() {}
}

abstract class GetView<T> extends StatelessWidget {
  const GetView({super.key});
  T get controller => Get.find<T>();
}

abstract class Bindings {
  void dependencies();
}

class GetPage {
  const GetPage({
    required this.name,
    required this.page,
    this.binding,
  });
  final String name;
  final Widget Function() page;
  final Bindings? binding;
}

class SnackPosition {
  static const BOTTOM = SnackPosition._();
  const SnackPosition._();
}

class ResponseStatus {
  bool get hasError => false;
}

class Response<T> {
  Response({this.body, this.statusText});
  final T? body;
  final String? statusText;
  ResponseStatus get status => ResponseStatus();
}

class GetHttpClient {
  String? baseUrl;
  Duration timeout = const Duration(seconds: 30);
}

class GetConnect {
  final GetHttpClient httpClient = GetHttpClient();
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async =>
      Response<T>();
  Future<Response<T>> post<T>(
    String path,
    dynamic body, {
    Map<String, String>? headers,
  }) async =>
      Response<T>();
  Future<Response<T>> put<T>(
    String path,
    dynamic body, {
    Map<String, String>? headers,
  }) async =>
      Response<T>();
  Future<Response<T>> delete<T>(
    String path, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async =>
      Response<T>();
}

abstract class Translations {
  Map<String, Map<String, String>> get keys;
}

class GetMaterialApp extends Widget {
  const GetMaterialApp({
    String? title,
    ThemeData? theme,
    ThemeData? darkTheme,
    ThemeMode? themeMode,
    Translations? translations,
    Locale? locale,
    Locale? fallbackLocale,
    String? initialRoute,
    List<GetPage>? getPages,
    bool? debugShowCheckedModeBanner,
    super.key,
  });
}

class Get {
  static dynamic arguments;
  static Map<String, String?> parameters = {};
  static Locale? get deviceLocale => const Locale('en', 'US');
  static void lazyPut<T>(T Function() builder) {}
  static T find<T>() => throw UnimplementedError();
  static void back() {}
  static Future<dynamic>? toNamed(
    String route, {
    dynamic arguments,
    Map<String, String>? parameters,
  }) =>
      null;
  static void snackbar(
    String title,
    String message, {
    SnackPosition? snackPosition,
    Color? backgroundColor,
    Color? colorText,
  }) {}
}

class GetBuilder<T extends GetxController> extends Widget {
  const GetBuilder({required Widget Function(T controller) builder, super.key});
}
''',
  );

  writePkg(
    'get_it',
    'get_it.dart',
    '''
class GetIt {
  GetIt._();
  static final GetIt instance = GetIt._();
  bool isRegistered<T extends Object>() => false;
  void registerLazySingleton<T extends Object>(T Function() factoryFunc) {}
  void registerFactory<T extends Object>(T Function() factoryFunc) {}
  T call<T extends Object>() => throw UnimplementedError();
}
''',
  );

  writePkg(
    'go_router',
    'go_router.dart',
    '''
import 'package:flutter/material.dart';

class GoRouterState {
  Uri get uri => Uri.parse('/');
  Object? get extra => null;
}

abstract class RouteBase {}

class GoRoute extends RouteBase {
  GoRoute({
    required this.path,
    this.name,
    this.builder,
  });
  final String path;
  final String? name;
  final Widget Function(BuildContext context, GoRouterState state)? builder;
}

class GoRouter extends RouterConfig<Object> {
  GoRouter({
    String? initialLocation,
    required List<RouteBase> routes,
    Widget Function(BuildContext context, GoRouterState state)? errorBuilder,
  });
}

extension GoRouterContextExt on BuildContext {
  Future<T?> push<T extends Object?>(String location, {Object? extra}) async =>
      null;
  void go(String location, {Object? extra}) {}
  void pop<T extends Object?>([T? result]) {}
}
''',
  );

  writePkg(
    'flutter_bloc',
    'flutter_bloc.dart',
    '''
import 'package:flutter/material.dart';

class Emitter<State> {
  void call(State state) {}
}

abstract class Cubit<State> {
  Cubit(State initialState);
  void emit(State state) {}
}

abstract class Bloc<Event, State> extends Cubit<State> {
  Bloc(super.initialState);
  void on<E extends Event>(
    Future<void> Function(E event, Emitter<State> emit) handler,
  ) {}
  void add(Event event) {}
}

class BlocProvider<T extends Cubit<Object?>> extends Widget {
  const BlocProvider({
    required T Function(BuildContext context) create,
    required Widget child,
    super.key,
  });
}

class BlocBuilder<B extends Cubit<S>, S> extends Widget {
  const BlocBuilder({
    required Widget Function(BuildContext context, S state) builder,
    super.key,
  });
}

class BlocConsumer<B extends Cubit<S>, S> extends Widget {
  const BlocConsumer({
    required void Function(BuildContext context, S state) listener,
    required Widget Function(BuildContext context, S state) builder,
    super.key,
  });
}

extension BlocReadContext on BuildContext {
  T read<T>() => throw UnimplementedError();
}
''',
  );

  writePkg(
    'flutter_riverpod',
    'flutter_riverpod.dart',
    '''
import 'package:flutter/material.dart';

class AsyncValue<T> {
  const AsyncValue.data(T value);
  const AsyncValue.loading();
  const AsyncValue.error(Object error, StackTrace stackTrace);

  R when<R>({
    required R Function(T data) data,
    required R Function(Object error, StackTrace stackTrace) error,
    required R Function() loading,
  }) =>
      loading();

  static Future<AsyncValue<T>> guard<T>(Future<T> Function() future) async {
    try {
      return AsyncValue<T>.data(await future());
    } catch (e, s) {
      return AsyncValue<T>.error(e, s);
    }
  }
}

class _AutoDisposeFutureProvider<T> extends _ProviderBase<AsyncValue<T>> {
  const _AutoDisposeFutureProvider();
}

class _AutoDisposeFutureProviderFamily<T, Arg> {
  const _AutoDisposeFutureProviderFamily();
  _AutoDisposeFutureProvider<T> call(Arg arg) =>
      _AutoDisposeFutureProvider<T>();
}

abstract class Ref {
  T watch<T>(_ProviderBase<T> provider);
  T read<T>(_ProviderBase<T> provider);
  void invalidateSelf();
}

class _ProviderBase<T> {
  const _ProviderBase();
}

class Provider<T> extends _ProviderBase<T> {
  Provider(T Function(Ref ref) create);
}

class FutureProvider<T> extends _ProviderBase<AsyncValue<T>> {
  FutureProvider(Future<T> Function(Ref ref) create);
  static const autoDispose = _FutureProviderAutoDispose();
}

class _FutureProviderAutoDispose {
  const _FutureProviderAutoDispose();
  _AutoDisposeFutureProviderFamily<T, Arg> family<T, Arg>(
    Future<T> Function(Ref ref, Arg arg) create,
  ) =>
      _AutoDisposeFutureProviderFamily<T, Arg>();
}

abstract class AsyncNotifier<State> {
  Ref get ref => throw UnimplementedError();
  AsyncValue<State> get state => throw UnimplementedError();
  set state(AsyncValue<State> value) {}
  Future<State> build();
}

class AsyncNotifierProvider<N extends AsyncNotifier<T>, T>
    extends _ProviderBase<AsyncValue<T>> {
  AsyncNotifierProvider(N Function() create);
  _ProviderBase<N> get notifier => _ProviderBase<N>();
}

abstract class WidgetRef {
  T watch<T>(_ProviderBase<T> provider);
  T read<T>(_ProviderBase<T> provider);
}

abstract class ConsumerWidget extends Widget {
  const ConsumerWidget({super.key});
  Widget build(BuildContext context, WidgetRef ref);
}

class ProviderScope extends Widget {
  const ProviderScope({required Widget child, super.key});
}
''',
  );
}

void main() {
  group('Gold standard generated code analysis', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_gold_analyze_');
      _writeStubPackages(tempDir.path);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<void> createPubspec() async {
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: sample_flutter_app
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.0.0 <4.0.0'
dependencies:
  equatable:
    path: stubs/equatable
  dartz:
    path: stubs/dartz
  get:
    path: stubs/get
  dio:
    path: stubs/dio
  flutter:
    path: stubs/flutter
''');
    }

    test('generated GetConnect project passes dart analyze --fatal-warnings',
        () async {
      await createPubspec();
      final initRunner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));
      await initRunner.run(['init', '--http=get']);

      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final allCrud = ['list', 'get', 'add', 'update', 'delete'];

      // 1. Complex feature with nested map, primitive list, bool, date, int, double
      await engine.generate(
        jsonOrPath: '''
{
  "id": 1,
  "title": "Ship release",
  "is_completed": false,
  "due_date": "2026-12-31",
  "estimate": 3,
  "cost": 12.5,
  "tags": ["dart", "flutter"],
  "metadata": {
    "author": "Saeid"
  }
}
''',
        rootClass: 'Task',
        feature: 'todo',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      // 2. Irregular plural & multi-word camelCase feature
      await engine.generate(
        jsonOrPath: '{"category_id": 10, "name": "Books"}',
        rootClass: 'Category',
        feature: 'userProfile',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      // 3. Reserved keyword class & field names
      await engine.generate(
        jsonOrPath: '{"id": 1, "class": "A", "switch": true, "in": "box"}',
        rootClass: 'Default',
        feature: 'settings',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      // 4. Incremental regeneration + second model in same feature
      await engine.generate(
        jsonOrPath: '{"id": 1, "total": 10.0}',
        rootClass: 'Order',
        feature: 'sales',
        crudMethods: ['list'],
        options: GenerateOptions(crudMethods: ['list']),
      );
      await engine.generate(
        jsonOrPath: '{"id": 1, "total": 10.0}',
        rootClass: 'Order',
        feature: 'sales',
        crudMethods: ['get', 'add', 'update', 'delete'],
        options:
            GenerateOptions(crudMethods: ['get', 'add', 'update', 'delete']),
      );
      await engine.generate(
        jsonOrPath: '{"id": 2, "amount": 25.0}',
        rootClass: 'Payment',
        feature: 'sales',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      final pubGet = await Process.run(
        'dart',
        ['--suppress-analytics', 'pub', 'get', '--offline'],
        workingDirectory: tempDir.path,
      );
      expect(
        pubGet.exitCode,
        equals(0),
        reason: 'Offline pub get failed:\n${pubGet.stdout}\n${pubGet.stderr}',
      );

      final analyze = await Process.run(
        'dart',
        ['--suppress-analytics', 'analyze', '--fatal-warnings'],
        workingDirectory: tempDir.path,
      );
      expect(
        analyze.exitCode,
        equals(0),
        reason: 'Generated code failed dart analyze:\n'
            '${analyze.stdout}\n${analyze.stderr}',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('generated Dio project with update CRUD passes dart analyze',
        () async {
      await createPubspec();
      final initRunner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));
      await initRunner.run(['init', '--http=dio']);

      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final allCrud = ['list', 'get', 'add', 'update', 'delete'];
      final result = await engine.generate(
        jsonOrPath: '''
{
  "id": 1,
  "name": "Wireless Keyboard",
  "tags": ["hardware", "usb"],
  "scores": [5, 4],
  "specs": {
    "layout": "ANSI",
    "wireless": true
  }
}
''',
        rootClass: 'Product',
        feature: 'catalog',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );
      expect(result.createdFiles, isNotEmpty);

      final listCtrl = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'controllers',
          'products_controller.dart',
        ),
      ).readAsStringSync();
      expect(listCtrl, contains('Future<void> updateProduct(ProductEntity'));

      final pubGet = await Process.run(
        'dart',
        ['--suppress-analytics', 'pub', 'get', '--offline'],
        workingDirectory: tempDir.path,
      );
      expect(pubGet.exitCode, equals(0), reason: '${pubGet.stderr}');

      final analyze = await Process.run(
        'dart',
        ['--suppress-analytics', 'analyze', '--fatal-warnings'],
        workingDirectory: tempDir.path,
      );
      expect(
        analyze.exitCode,
        equals(0),
        reason: 'Dio project failed dart analyze:\n'
            '${analyze.stdout}\n${analyze.stderr}',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    Future<void> createBlocPubspec() async {
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: sample_flutter_app
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.0.0 <4.0.0'
dependencies:
  equatable:
    path: stubs/equatable
  dartz:
    path: stubs/dartz
  dio:
    path: stubs/dio
  flutter_bloc:
    path: stubs/flutter_bloc
  get_it:
    path: stubs/get_it
  go_router:
    path: stubs/go_router
  flutter:
    path: stubs/flutter
''');
    }

    void assertNoGetxImports(String projectDir) {
      final libDir = Directory(p.join(projectDir, 'lib'));
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final content = entity.readAsStringSync();
          expect(
            content,
            isNot(contains('package:get/')),
            reason: 'Unexpected package:get/ import in ${entity.path}',
          );
        }
      }
    }

    test('Matrix 3: BLoC + Dio + get_it + go_router passes dart analyze',
        () async {
      await createBlocPubspec();
      final initRunner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));
      await initRunner.run(['init', '--state=bloc', '--http=dio']);

      expect(
        File(p.join(tempDir.path, 'fcg.yaml')).existsSync(),
        isTrue,
      );

      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final allCrud = ['list', 'get', 'add', 'update', 'delete'];

      // 1. Complex schema (nested object, primitive list, reserved keyword, irregular plural)
      await engine.generate(
        jsonOrPath: '''
{
  "category_id": 1,
  "title": "Books",
  "default": true,
  "price": 19.5,
  "due_date": "2026-12-31",
  "tags": ["fiction", "dart"],
  "metadata": {
    "author": "Saeid"
  }
}
''',
        rootClass: 'Category',
        feature: 'catalog',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      // 2. Second feature to verify incremental injection_container.dart & app_router.dart merges
      await engine.generate(
        jsonOrPath: '{"id": 10, "name": "Order 10", "total": 99.0}',
        rootClass: 'Order',
        feature: 'orders',
        crudMethods: ['list'],
        options: GenerateOptions(crudMethods: ['list']),
      );
      // Incremental CRUD expansion on second feature
      await engine.generate(
        jsonOrPath: '{"id": 10, "name": "Order 10", "total": 99.0}',
        rootClass: 'Order',
        feature: 'orders',
        crudMethods: ['get', 'add', 'update', 'delete'],
        options:
            GenerateOptions(crudMethods: ['get', 'add', 'update', 'delete']),
      );

      assertNoGetxImports(tempDir.path);

      final diContainer = File(
        p.join(tempDir.path, 'lib', 'core', 'di', 'injection_container.dart'),
      ).readAsStringSync();
      expect(diContainer, contains('initCatalogDependencies();'));
      expect(diContainer, contains('initOrdersDependencies();'));

      final appRouter = File(
        p.join(tempDir.path, 'lib', 'core', 'routes', 'app_router.dart'),
      ).readAsStringSync();
      expect(appRouter, contains('...catalogRoutes,'));
      expect(appRouter, contains('...ordersRoutes,'));

      final blocDir = p.join(
        tempDir.path,
        'lib',
        'features',
        'catalog',
        'presentation',
        'bloc',
      );
      final blocFile =
          File(p.join(blocDir, 'category_bloc.dart')).readAsStringSync();
      expect(blocFile, contains("part 'category_event.dart';"));
      expect(blocFile, contains("part 'category_state.dart';"));

      final blocEvent =
          File(p.join(blocDir, 'category_event.dart')).readAsStringSync();
      expect(blocEvent, startsWith("part of 'category_bloc.dart';"));
      expect(blocEvent, isNot(contains('import ')));

      final blocState =
          File(p.join(blocDir, 'category_state.dart')).readAsStringSync();
      expect(blocState, startsWith("part of 'category_bloc.dart';"));
      expect(blocState, isNot(contains('import ')));
      expect(blocState, contains('sealed class CategoryState'));

      final pagesDir = p.join(
        tempDir.path,
        'lib',
        'features',
        'catalog',
        'presentation',
        'pages',
      );
      final listScreen =
          File(p.join(pagesDir, 'categories_screen.dart')).readAsStringSync();
      expect(listScreen, contains('context.push<bool>'));
      expect(listScreen, contains('changed == true && context.mounted'));
      expect(listScreen, isNot(contains('category_event.dart')));
      expect(listScreen, isNot(contains('category_state.dart')));

      final addScreen =
          File(p.join(pagesDir, 'add_category_screen.dart')).readAsStringSync();
      expect(addScreen, contains('context.pop(true);'));
      expect(addScreen, isNot(contains('category_event.dart')));
      expect(addScreen, isNot(contains('category_state.dart')));

      final editScreen = File(p.join(pagesDir, 'edit_category_screen.dart'))
          .readAsStringSync();
      expect(editScreen, contains('context.pop(true);'));
      expect(editScreen, contains('if (resolved == null)'));
      expect(editScreen, contains('Go Back'));
      expect(editScreen, isNot(contains('category_event.dart')));
      expect(editScreen, isNot(contains('category_state.dart')));

      // Incremental Orders BLoC keeps part/part-of layout intact.
      final ordersBloc = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'orders',
          'presentation',
          'bloc',
          'order_bloc.dart',
        ),
      ).readAsStringSync();
      expect(ordersBloc, contains("part 'order_event.dart';"));
      expect(ordersBloc, contains("part 'order_state.dart';"));
      expect(
        ordersBloc.indexOf('import '),
        lessThan(ordersBloc.indexOf("part 'order_event.dart';")),
      );

      final pubGet = await Process.run(
        'dart',
        ['--suppress-analytics', 'pub', 'get', '--offline'],
        workingDirectory: tempDir.path,
      );
      expect(pubGet.exitCode, equals(0), reason: '${pubGet.stderr}');

      final analyze = await Process.run(
        'dart',
        ['--suppress-analytics', 'analyze', '--fatal-warnings'],
        workingDirectory: tempDir.path,
      );
      expect(
        analyze.exitCode,
        equals(0),
        reason: 'BLoC project failed dart analyze:\n'
            '${analyze.stdout}\n${analyze.stderr}',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Matrix 3b: Cubit + Dio + get_it + go_router passes dart analyze',
        () async {
      await createBlocPubspec();
      final initRunner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));
      await initRunner
          .run(['init', '--state=bloc', '--bloc-style=cubit', '--http=dio']);

      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final allCrud = ['list', 'get', 'add', 'update', 'delete'];

      await engine.generate(
        jsonOrPath: '''
{
  "category_id": 1,
  "title": "Electronics",
  "default": false,
  "tags": ["tech", "mobile"],
  "metadata": {
    "brand": "Acme"
  }
}
''',
        rootClass: 'Category',
        feature: 'catalog',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      await engine.generate(
        jsonOrPath: '{"id": 2, "label": "Invoice 2", "amount": 50.0}',
        rootClass: 'Invoice',
        feature: 'billing',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      assertNoGetxImports(tempDir.path);

      final cubitFile = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'cubit',
          'category_cubit.dart',
        ),
      );
      final cubitContent = cubitFile.readAsStringSync();
      expect(cubitFile.existsSync(), isTrue);
      expect(cubitContent, contains('extends Cubit<CategoryState>'));
      expect(cubitContent, contains("part 'category_state.dart';"));

      final cubitState = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'cubit',
          'category_state.dart',
        ),
      ).readAsStringSync();
      expect(cubitState, startsWith("part of 'category_cubit.dart';"));
      expect(cubitState, isNot(contains('import ')));

      final cubitListScreen = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'pages',
          'categories_screen.dart',
        ),
      ).readAsStringSync();
      expect(cubitListScreen, contains('context.push<bool>'));
      expect(cubitListScreen, contains('changed == true && context.mounted'));
      expect(cubitListScreen, isNot(contains('category_state.dart')));

      final cubitEditScreen = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'pages',
          'edit_category_screen.dart',
        ),
      ).readAsStringSync();
      expect(cubitEditScreen, contains('if (resolved == null)'));
      expect(cubitEditScreen, contains('Go Back'));

      final pubGet = await Process.run(
        'dart',
        ['--suppress-analytics', 'pub', 'get', '--offline'],
        workingDirectory: tempDir.path,
      );
      expect(pubGet.exitCode, equals(0), reason: '${pubGet.stderr}');

      final analyze = await Process.run(
        'dart',
        ['--suppress-analytics', 'analyze', '--fatal-warnings'],
        workingDirectory: tempDir.path,
      );
      expect(
        analyze.exitCode,
        equals(0),
        reason: 'Cubit project failed dart analyze:\n'
            '${analyze.stdout}\n${analyze.stderr}',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Matrix 4: Riverpod + Dio + go_router passes dart analyze', () async {
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: sample_flutter_app
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.0.0 <4.0.0'
dependencies:
  equatable:
    path: stubs/equatable
  dartz:
    path: stubs/dartz
  dio:
    path: stubs/dio
  flutter_riverpod:
    path: stubs/flutter_riverpod
  go_router:
    path: stubs/go_router
  flutter:
    path: stubs/flutter
''');

      final initRunner = CommandRunner<void>('fcg', 'test')
        ..addCommand(InitProjectCommand(workingDirectory: tempDir.path));
      await initRunner.run(['init', '--state=riverpod', '--http=dio']);

      final engine = GeneratorEngine(
        workingDirectory: tempDir.path,
        logger: (_) {},
      );
      final allCrud = ['list', 'get', 'add', 'update', 'delete'];

      // 1. Complex schema (nested object, primitive list, reserved keyword, irregular plural)
      await engine.generate(
        jsonOrPath: '''
{
  "category_id": 1,
  "title": "Books",
  "default": true,
  "price": 19.5,
  "due_date": "2026-12-31",
  "tags": ["fiction", "dart"],
  "metadata": {
    "author": "Saeid"
  }
}
''',
        rootClass: 'Category',
        feature: 'catalog',
        crudMethods: allCrud,
        options: GenerateOptions(crudMethods: allCrud),
      );

      // 2. Second feature + incremental CRUD expansion
      await engine.generate(
        jsonOrPath: '{"id": 10, "name": "Order 10", "total": 99.0}',
        rootClass: 'Order',
        feature: 'orders',
        crudMethods: ['list'],
        options: GenerateOptions(crudMethods: ['list']),
      );
      await engine.generate(
        jsonOrPath: '{"id": 10, "name": "Order 10", "total": 99.0}',
        rootClass: 'Order',
        feature: 'orders',
        crudMethods: ['get', 'add', 'update', 'delete'],
        options:
            GenerateOptions(crudMethods: ['get', 'add', 'update', 'delete']),
      );

      // 3. List+update feature without `get` to exercise direct null fallback
      await engine.generate(
        jsonOrPath: '{"id": 5, "label": "Urgent"}',
        rootClass: 'Tag',
        feature: 'tags',
        crudMethods: ['list', 'update'],
        options: GenerateOptions(crudMethods: ['list', 'update']),
      );

      // Assert Riverpod 2.x/3.x invariants across all generated Dart files
      final libDir = Directory(p.join(tempDir.path, 'lib'));
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final content = entity.readAsStringSync();
          expect(
            content,
            isNot(contains('package:get/')),
            reason: 'Unexpected package:get/ import in ${entity.path}',
          );
          expect(
            content,
            isNot(contains('package:get_it/')),
            reason: 'Unexpected package:get_it/ import in ${entity.path}',
          );
          expect(
            content,
            isNot(contains('valueOrNull')),
            reason: 'Unexpected valueOrNull in ${entity.path}',
          );
          expect(
            content,
            isNot(contains('apiProviderProvider')),
            reason: 'Unexpected apiProviderProvider in ${entity.path}',
          );
          expect(
            content,
            isNot(contains('AutoDisposeAsyncNotifier')),
            reason: 'Unexpected AutoDisposeAsyncNotifier in ${entity.path}',
          );
          expect(
            content,
            isNot(contains('StateNotifier')),
            reason: 'Unexpected StateNotifier in ${entity.path}',
          );
        }
      }

      final coreProviders = File(
        p.join(tempDir.path, 'lib', 'core', 'providers', 'core_providers.dart'),
      ).readAsStringSync();
      expect(coreProviders, contains('final apiClientProvider ='));

      final appRouter = File(
        p.join(tempDir.path, 'lib', 'core', 'routes', 'app_router.dart'),
      ).readAsStringSync();
      expect(appRouter, contains('...catalogRoutes,'));
      expect(appRouter, contains('...ordersRoutes,'));
      expect(appRouter, contains('...tagsRoutes,'));

      final notifierFile = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'notifiers',
          'category_notifier.dart',
        ),
      );
      final notifierContent = notifierFile.readAsStringSync();
      expect(
        notifierContent,
        contains('extends AsyncNotifier<List<CategoryEntity>>'),
      );
      expect(notifierContent, contains('ref.invalidateSelf();'));

      final riverpodAddScreen = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'pages',
          'add_category_screen.dart',
        ),
      ).readAsStringSync();
      expect(riverpodAddScreen, contains('context.pop();'));
      expect(riverpodAddScreen, isNot(contains('context.pop(true);')));

      final riverpodEditScreen = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'catalog',
          'presentation',
          'pages',
          'edit_category_screen.dart',
        ),
      ).readAsStringSync();
      expect(riverpodEditScreen, contains('context.pop();'));
      expect(riverpodEditScreen, isNot(contains('context.pop(true);')));
      expect(riverpodEditScreen, contains('_buildMissingDataFallback'));
      expect(riverpodEditScreen, contains('Go Back'));

      final tagEditScreen = File(
        p.join(
          tempDir.path,
          'lib',
          'features',
          'tags',
          'presentation',
          'pages',
          'edit_tag_screen.dart',
        ),
      ).readAsStringSync();
      expect(tagEditScreen, contains('_buildMissingDataFallback'));
      expect(tagEditScreen, contains('Go Back'));

      final pubGet = await Process.run(
        'dart',
        ['--suppress-analytics', 'pub', 'get', '--offline'],
        workingDirectory: tempDir.path,
      );
      expect(pubGet.exitCode, equals(0), reason: '${pubGet.stderr}');

      final analyze = await Process.run(
        'dart',
        ['--suppress-analytics', 'analyze', '--fatal-warnings'],
        workingDirectory: tempDir.path,
      );
      expect(
        analyze.exitCode,
        equals(0),
        reason: 'Riverpod project failed dart analyze:\n'
            '${analyze.stdout}\n${analyze.stderr}',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
