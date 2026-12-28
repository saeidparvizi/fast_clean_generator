import 'dart:convert';
import 'dart:io';

import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/generate_code.dart';
import 'package:fast_clean_generator/src/generators/entity_generator.dart';
import 'package:fast_clean_generator/src/generators/model_generator.dart';
import 'package:fast_clean_generator/src/helpers/json_helpers.dart';
import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void _writeMinimalEquatablePackage(String pkgRoot) {
  final eqDir = p.join(pkgRoot, 'packages', 'equatable');
  File(p.join(eqDir, 'pubspec.yaml'))
    ..createSync(recursive: true)
    ..writeAsStringSync(
      "name: equatable\nversion: 1.0.0\nenvironment:\n  sdk: '>=3.0.0 <4.0.0'\n",
    );
  File(p.join(eqDir, 'lib', 'equatable.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync('''
abstract class Equatable {
  const Equatable();
  List<Object?> get props;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other.runtimeType != runtimeType) return false;
    final otherEq = other as Equatable;
    if (props.length != otherEq.props.length) return false;
    for (var i = 0; i < props.length; i++) {
      final a = props[i];
      final b = otherEq.props[i];
      if (a is List && b is List) {
        if (a.length != b.length) return false;
        for (var j = 0; j < a.length; j++) {
          if (a[j] != b[j]) return false;
        }
      } else if (a != b) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(props);
}
''');
}

void main() {
  group('Runtime JSON serialization & schema fuzzing torture suite', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_runtime_fuzz_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('executes real generated Dart round-trip & fuzz tests via dart test',
        () async {
      const pkgName = 'rt_fuzz_app';
      final testPkgRoot = tempDir.path;
      final testPkgUri = p.toUri(
        p.join(testPkgRoot, 'packages', 'equatable'),
      );
      _writeMinimalEquatablePackage(testPkgRoot);

      // Copy current repo's `test` package resolution? No — use standalone
      // pure Dart runner (`dart run bin/verify_runtime.dart`) so zero network
      // is ever needed!
      File(p.join(testPkgRoot, 'pubspec.yaml')).writeAsStringSync(
        'name: $pkgName\n'
        'version: 1.0.0\n'
        'publish_to: none\n'
        'environment:\n'
        "  sdk: '>=3.0.0 <4.0.0'\n"
        'dependencies:\n'
        '  equatable:\n'
        '    path: ${testPkgUri.path}\n',
      );

      final engine = GeneratorEngine(
        workingDirectory: testPkgRoot,
        logger: (_) {},
      );
      final domainModelOnly = GenerateOptions(
        crudMethods: const ['list', 'get'],
        generateEntity: true,
        generateModel: true,
        generateUseCases: false,
        generateRepository: false,
        generateBindings: false,
        generateRemoteData: false,
        generateController: false,
        generatePage: false,
        generateForm: false,
        generateRoute: false,
      );

      // 1. Empty schema
      await engine.generate(
        jsonOrPath: '{}',
        rootClass: 'Empty',
        feature: 'empty_case',
        crudMethods: const ['list'],
        options: domainModelOnly,
      );

      // 2. Null fields + empty array + numeric coercion + primitive lists +
      //    mixed numeric list + heterogeneous list + deep 3-level nesting +
      //    list of nested objects
      final complexSchema = {
        'id': 1,
        'bio': null,
        'count': null,
        'empty_items': <dynamic>[],
        'price': 19.99,
        'quantity': 3,
        'active': true,
        'tags': ['alpha', 'beta'],
        'scores': [1, 2, 3],
        'weights': [1.5, 2.5],
        'mixed_nums': [1, 2.5],
        'hetero_list': ['a', 1],
        'flags': [true, false],
        'level1': {
          'title': 'L1',
          'rating': 4.5,
          'level2': {
            'code': 'L2',
            'depth': 2,
            'level3': {
              'label': 'L3',
              'score': 9.25,
            },
          },
        },
        'children': [
          {
            'child_id': 10,
            'name': 'Child A',
            'cost': 5.5,
          },
        ],
      };
      await engine.generate(
        jsonOrPath: jsonEncode(complexSchema),
        rootClass: 'Order',
        feature: 'complex_orders',
        crudMethods: const ['list', 'get'],
        options: domainModelOnly,
      );

      // 3. All Dart reserved keywords as field names + risky class/feature names
      final reservedSchema = {
        'class': 'gold',
        'default': 'standard',
        'switch': 'auto',
        'return': 'yes',
        'in': 'box',
        'is': 'active',
        'final': 'done',
        'var': 'dynamic',
        'void': 'empty',
        'required': true,
        'async': false,
        'null': 'nullable',
      };
      for (final risk in [
        ('Default', 'default'),
        ('Class', 'class'),
        ('Order', 'order'),
        ('Category', 'category'),
        ('Child', 'child'),
        ('Status', 'status'),
      ]) {
        await engine.generate(
          jsonOrPath: jsonEncode(reservedSchema),
          rootClass: risk.$1,
          feature: 'risk_${risk.$2}',
          crudMethods: const ['list', 'get', 'add', 'update', 'delete'],
          options: domainModelOnly,
        );
      }

      // 4. Tricky JSON keys (including nested objects with $ and apostrophe)
      final trickySchema = {
        'user-id': 99,
        '2fa_enabled': true,
        'first name': 'Alice',
        r'$price': 42.5,
        "it's_key": 'quoted',
        '__meta': 'hidden',
        r'$pricing': {'amount': 12.5},
        "it's_meta": {'note': 'hello'},
      };
      await engine.generate(
        jsonOrPath: jsonEncode(trickySchema),
        rootClass: 'Tricky',
        feature: 'tricky_keys',
        crudMethods: const ['list'],
        options: domainModelOnly,
      );

      // Resolve only local path dep (offline!)
      final pubGet = await Process.run(
        'dart',
        ['pub', 'get', '--offline'],
        workingDirectory: testPkgRoot,
      );
      expect(
        pubGet.exitCode,
        equals(0),
        reason:
            'dart pub get --offline failed:\n${pubGet.stderr}\n${pubGet.stdout}',
      );

      // Write real runtime verifier script exercising every edge case
      final verifierPath = p.join(testPkgRoot, 'bin', 'verify_runtime.dart');
      File(verifierPath)
        ..createSync(recursive: true)
        ..writeAsStringSync('''
import 'dart:convert';
import 'package:$pkgName/features/empty_case/data/models/empty_model.dart';
import 'package:$pkgName/features/complex_orders/domain/entities/order_entity.dart';
import 'package:$pkgName/features/complex_orders/domain/entities/level1_entity.dart';
import 'package:$pkgName/features/complex_orders/domain/entities/level2_entity.dart';
import 'package:$pkgName/features/complex_orders/domain/entities/level3_entity.dart';
import 'package:$pkgName/features/complex_orders/domain/entities/children_entity.dart';
import 'package:$pkgName/features/complex_orders/data/models/order_model.dart';
import 'package:$pkgName/features/complex_orders/data/models/level1_model.dart';
import 'package:$pkgName/features/complex_orders/data/models/level2_model.dart';
import 'package:$pkgName/features/complex_orders/data/models/level3_model.dart';
import 'package:$pkgName/features/complex_orders/data/models/children_model.dart';
import 'package:$pkgName/features/risk_default/data/models/default_model.dart';
import 'package:$pkgName/features/risk_class/data/models/class_model.dart';
import 'package:$pkgName/features/risk_order/data/models/order_model.dart' as ro;
import 'package:$pkgName/features/risk_category/data/models/category_model.dart';
import 'package:$pkgName/features/risk_child/data/models/child_model.dart';
import 'package:$pkgName/features/risk_status/data/models/status_model.dart';
import 'package:$pkgName/features/tricky_keys/data/models/tricky_model.dart';

void check(bool condition, String message) {
  if (!condition) {
    throw StateError('ASSERTION FAILED: \$message');
  }
}

void main() {
  // 1. Empty schema round-trip
  final empty1 = EmptyModel.fromJson(const {});
  final emptyJson = empty1.toJson();
  check(emptyJson.isEmpty, 'EmptyModel.toJson should be empty');
  check(empty1 == EmptyModel.fromJson(emptyJson), 'EmptyModel equality');

  // 2. Nulls, empty arrays, int->double coercion, mixed lists, deep 3-level nesting
  final rawComplex = <String, dynamic>{
    'id': 7,
    'bio': null,
    'count': null,
    'empty_items': <dynamic>[],
    'price': 10, // INT passed for DOUBLE field!
    'quantity': 4.0, // DOUBLE/num passed for INT field!
    'active': true,
    'tags': <dynamic>['x', 'y'],
    'scores': <dynamic>[10, 20],
    'weights': <dynamic>[1, 2.5], // INT inside List<double>!
    'mixed_nums': <dynamic>[1, 2.5],
    'hetero_list': <dynamic>['a', 1],
    'flags': <dynamic>[true, false],
    'level1': <dynamic, dynamic>{ // Untyped Map<dynamic, dynamic>!
      'title': 'root',
      'rating': 5, // INT for double inside nested!
      'level2': <dynamic, dynamic>{
        'code': 'mid',
        'depth': 2,
        'level3': <dynamic, dynamic>{
          'label': 'leaf',
          'score': 9, // INT for double at level 3!
        },
      },
    },
    'children': <dynamic>[
      <dynamic, dynamic>{'child_id': 1, 'name': 'one', 'cost': 3}, // INT for double in nested list!
    ],
  };

  final order1 = OrderModel.fromJson(rawComplex);
  check(order1.price == 10.0, 'price int coerced to double 10.0');
  check(order1.quantity == 4, 'quantity coerced to int 4');
  check(order1.weights![0] == 1.0 && order1.weights![1] == 2.5, 'weights int coerced to double');
  check(order1.mixedNums![0] == 1.0 && order1.mixedNums![1] == 2.5, 'mixed_nums inferred as List<double>');
  check(order1.heteroList!.length == 2, 'hetero_list preserved');
  check(order1.level1 is Level1Model, 'level1 is Level1Model');
  check(order1.level1!.level2 is Level2Model, 'level2 is Level2Model');
  check(order1.level1!.level2!.level3 is Level3Model, 'level3 is Level3Model');
  check(order1.level1!.level2!.level3!.score == 9.0, 'level3 score coerced to double');
  check(order1.children!.single is ChildrenModel, 'children element is ChildrenModel');
  check(order1.children!.single.cost == 3.0, 'child cost coerced to double');

  // Ensure toJson produces pure JSON-encodable maps/lists (zero raw Dart instances!)
  final orderJson = order1.toJson();
  check(orderJson['level1'] is Map<String, dynamic>, 'level1 serialized as Map');
  check((orderJson['level1'] as Map)['level2'] is Map<String, dynamic>, 'level2 serialized as Map');
  check(orderJson['children'] is List && (orderJson['children'] as List).first is Map<String, dynamic>, 'children serialized as List<Map>');
  final roundTrippedJson = jsonDecode(jsonEncode(orderJson)) as Map<String, dynamic>;
  final order2 = OrderModel.fromJson(roundTrippedJson);
  check(order1 == order2, 'OrderModel round-trip Equatable equality');

  // Nullable nested object and nullable lists
  final nullOrder = OrderModel.fromJson(const {
    'id': 8,
    'bio': null,
    'count': null,
    'empty_items': null,
    'price': null,
    'quantity': null,
    'active': null,
    'tags': null,
    'scores': null,
    'weights': null,
    'mixed_nums': null,
    'hetero_list': null,
    'flags': null,
    'level1': null,
    'children': null,
  });
  check(nullOrder.level1 == null && nullOrder.children == null && nullOrder.tags == null, 'all nulls safe');
  check(nullOrder != order1, 'Equatable inequality');
  final nullRoundTrip = OrderModel.fromJson(jsonDecode(jsonEncode(nullOrder.toJson())) as Map<String, dynamic>);
  check(nullOrder == nullRoundTrip, 'null OrderModel round-trip equality');

  // fromJsonList with untyped Map<dynamic, dynamic>
  final listParsed = OrderModel.fromJsonList([rawComplex]);
  check(listParsed.length == 1 && listParsed.first == order1, 'fromJsonList handles untyped Map');

  // 3. Reserved keywords & risky class names
  final reservedJson = <String, dynamic>{
    'class': 'gold',
    'default': 'std',
    'switch': 'on',
    'return': 'ok',
    'in': 'inV',
    'is': 'isV',
    'final': 'fin',
    'var': 'vr',
    'void': 'vd',
    'required': true,
    'async': false,
    'null': 'nl',
  };
  check(DefaultModel.fromJson(reservedJson) == DefaultModel.fromJson(DefaultModel.fromJson(reservedJson).toJson()), 'DefaultModel');
  check(ClassModel.fromJson(reservedJson) == ClassModel.fromJson(ClassModel.fromJson(reservedJson).toJson()), 'ClassModel');
  check(ro.OrderModel.fromJson(reservedJson) == ro.OrderModel.fromJson(ro.OrderModel.fromJson(reservedJson).toJson()), 'ro.OrderModel');
  check(CategoryModel.fromJson(reservedJson) == CategoryModel.fromJson(CategoryModel.fromJson(reservedJson).toJson()), 'CategoryModel');
  check(ChildModel.fromJson(reservedJson) == ChildModel.fromJson(ChildModel.fromJson(reservedJson).toJson()), 'ChildModel');
  check(StatusModel.fromJson(reservedJson) == StatusModel.fromJson(StatusModel.fromJson(reservedJson).toJson()), 'StatusModel');

  // 4. Tricky JSON keys + nested objects with \$ and apostrophe
  final trickyJson = <String, dynamic>{
    'user-id': 99,
    '2fa_enabled': true,
    'first name': 'Alice',
    r'\$price': 42, // int -> double!
    "it's_key": 'quoted',
    '__meta': 'hidden',
    r'\$pricing': <String, dynamic>{'amount': 12},
    "it's_meta": <String, dynamic>{'note': 'hi'},
  };
  final tricky1 = TrickyModel.fromJson(trickyJson);
  check(tricky1.userId == 99, 'user-id');
  check(tricky1.item2faEnabled == true, '2fa_enabled');
  check(tricky1.firstName == 'Alice', 'first name');
  check(tricky1.price == 42.0, r'\$price int->double');
  check(tricky1.itSKey == 'quoted', "it's_key");
  check(tricky1.meta == 'hidden', '__meta');
  check(tricky1.pricing!.amount == 12.0, r'\$pricing nested');
  check(tricky1.itSMeta!.note == 'hi', "it's_meta nested");
  final tricky2 = TrickyModel.fromJson(jsonDecode(jsonEncode(tricky1.toJson())) as Map<String, dynamic>);
  check(tricky1 == tricky2, 'TrickyModel round-trip equality');

  // 5. Raw Entity instances inside Model.toJson() AND Model.fromEntity()
  const rawEntity = OrderEntity(
    id: 500,
    bio: 'Raw entity',
    count: '3',
    emptyItems: [],
    price: 99.5,
    quantity: 2,
    active: true,
    tags: ['raw'],
    scores: [1, 2],
    weights: [1.5],
    mixedNums: [1.0, 2.5],
    heteroList: ['x', 1],
    flags: [true],
    level1: Level1Entity(
      title: 'Raw L1',
      rating: 4.0,
      level2: Level2Entity(
        code: 'Raw L2',
        depth: 2,
        level3: Level3Entity(
          label: 'Raw L3',
          score: 8.5,
        ),
      ),
    ),
    children: [
      ChildrenEntity(childId: 77, name: 'Raw Child', cost: 11.25),
    ],
  );
  // Direct construction with RAW nested Entity instances (not Models!)
  const modelWithRawEntities = OrderModel(
    id: 500,
    bio: 'Raw entity',
    count: '3',
    emptyItems: [],
    price: 99.5,
    quantity: 2,
    active: true,
    tags: ['raw'],
    scores: [1, 2],
    weights: [1.5],
    mixedNums: [1.0, 2.5],
    heteroList: ['x', 1],
    flags: [true],
    level1: Level1Entity(
      title: 'Raw L1',
      rating: 4.0,
      level2: Level2Entity(
        code: 'Raw L2',
        depth: 2,
        level3: Level3Entity(
          label: 'Raw L3',
          score: 8.5,
        ),
      ),
    ),
    children: [
      ChildrenEntity(childId: 77, name: 'Raw Child', cost: 11.25),
    ],
  );
  final rawModelJson = modelWithRawEntities.toJson();
  final rawEncoded = jsonEncode(rawModelJson);
  final rawDecoded = OrderModel.fromJson(jsonDecode(rawEncoded) as Map<String, dynamic>);
  check(rawDecoded.level1 is Level1Model, 'raw entity nested promoted to Level1Model on round-trip');
  check(rawDecoded.level1!.level2!.level3!.score == 8.5, 'raw entity level3 score preserved');
  check(rawDecoded.children!.single.name == 'Raw Child', 'raw entity child preserved');

  final fromEntityModel = OrderModel.fromEntity(rawEntity);
  check(fromEntityModel.level1 is Level1Model, 'fromEntity converts nested Entity to Model');
  check(fromEntityModel.children!.single is ChildrenModel, 'fromEntity converts list of Entities to Models');
  final fromEntityEncoded = jsonEncode(fromEntityModel.toJson());
  check(fromEntityEncoded == rawEncoded, 'fromEntity.toJson matches direct raw-entity toJson');
  check(OrderModel.fromJson(jsonDecode(fromEntityEncoded) as Map<String, dynamic>) == rawDecoded, 'fromEntity round-trip equality');

  print('RUNTIME_FUZZ_ALL_PASSED');
}
''');

      // Analyze generated models + verifier with strict rules
      final analyze = await Process.run(
        'dart',
        ['analyze'],
        workingDirectory: testPkgRoot,
      );
      expect(
        analyze.exitCode,
        equals(0),
        reason:
            'dart analyze failed on generated runtime fuzz package:\n${analyze.stdout}\n${analyze.stderr}',
      );

      // Execute real compiled Dart runtime round-trip checks
      final runRes = await Process.run(
        'dart',
        ['run', verifierPath],
        workingDirectory: testPkgRoot,
      );
      expect(
        runRes.exitCode,
        equals(0),
        reason: 'Runtime verifier crashed:\n${runRes.stdout}\n${runRes.stderr}',
      );
      expect(runRes.stdout.toString(), contains('RUNTIME_FUZZ_ALL_PASSED'));
    });

    test('direct model & entity generation sanitizes tricky nested keys', () {
      final entity = generateEntity(
        'Wallet',
        {
          r'$pricing': {'amount': 12.5},
          "it's_meta": {'note': 'ok'},
        },
        const {},
      );
      final model = generateModel(
        className: 'Wallet',
        feature: 'wallet',
        projectName: 'demo_app',
        data: {
          r'$pricing': {'amount': 12.5},
          "it's_meta": {'note': 'ok'},
        },
        fileBase: const {},
      );

      expect(entity, contains("import 'pricing_entity.dart';"));
      expect(entity, contains("import 'it_s_meta_entity.dart';"));
      expect(model, contains('/pricing_model.dart'));
      expect(model, contains('/it_s_meta_model.dart'));
      expect(model, isNot(contains(r'/$pricing_model.dart')));
      expect(model, isNot(contains("it's_meta_model.dart")));
    });

    test('collectClasses rejects nested keys with no valid identifier chars',
        () {
      expect(
        () => collectClasses(
          'Root',
          {
            r'$$$': {'a': 1},
          },
          <String, Map<String, dynamic>>{},
          <String, String>{},
          jsonKeyForThisClass: 'root',
        ),
        throwsA(isA<JsonSchemaException>()),
      );
      expect(
        () => collectClasses(
          'Root',
          {
            '---': [
              {'a': 1},
            ],
          },
          <String, Map<String, dynamic>>{},
          <String, String>{},
          jsonKeyForThisClass: 'root',
        ),
        throwsA(isA<JsonSchemaException>()),
      );
    });

    test('naming helpers handle mixed numeric lists and key sanitization', () {
      expect(dartTypeForEntity([1, 2.5], 'values'), equals('List<double>'));
      expect(dartTypeForEntity([1, 2, 3], 'ints'), equals('List<int>'));
      expect(dartTypeForEntity(['a', 1], 'mixed'), equals('List<dynamic>'));
      expect(toSnakeFromKey(r'$price'), equals('price'));
      expect(toSnakeFromKey("it's_key"), equals('it_s_key'));
      expect(toSnakeFromKey('_id'), equals('_id'));
      expect(toSnakeFromKey('first-name'), equals('first_name'));
    });
  });
}
