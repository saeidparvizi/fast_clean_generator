import 'dart:io';

import 'package:fast_clean_generator/src/blueprint/schema_parser.dart';
import 'package:fast_clean_generator/src/blueprint/stack_config.dart';
import 'package:fast_clean_generator/src/exceptions/generator_exception.dart';
import 'package:fast_clean_generator/src/models/generate_options.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('SchemaParser & FeatureBlueprint', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcg_schema_parser_');
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: demo_app\nversion: 1.0.0\n',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('parses complex schema once with nested models, keywords, and types',
        () async {
      const parser = SchemaParser();
      final blueprint = await parser.parse(
        workingDirectory: tempDir.path,
        jsonOrPath: '''
{
  "category_id": 7,
  "title": "Books",
  "default": true,
  "price": 19.99,
  "published_at": "2026-05-01",
  "tags": ["fiction", "new"],
  "scores": [1, 2, 3],
  "ratios": [0.5, 1.0],
  "flags": [true, false],
  "empty_list": [],
  "author": {"name": "Alice"},
  "reviews": [{"rating": 5}]
}
''',
        rootClass: 'Category',
        feature: 'catalogItems',
        crudMethods: ['list', 'GET', 'list', 'delete'],
        options: GenerateOptions(crudMethods: ['list', 'get', 'delete']),
        stack: StackConfig.defaultsFor(StateType.getx),
      );

      expect(blueprint.projectName, 'demo_app');
      expect(blueprint.featureName, 'catalogItems');
      expect(blueprint.pascalFeature, 'CatalogItems');
      expect(blueprint.camelFeature, 'catalogItems');
      expect(blueprint.snakeFeature, 'catalog_items');
      expect(blueprint.crudMethods, ['list', 'get', 'delete']);
      expect(blueprint.hasList, isTrue);
      expect(blueprint.hasGet, isTrue);
      expect(blueprint.hasAdd, isFalse);
      expect(blueprint.hasUpdate, isFalse);
      expect(blueprint.hasDelete, isTrue);
      expect(blueprint.needsListState, isTrue);
      expect(blueprint.needsSingleState, isTrue);
      expect(blueprint.needsModelImport, isTrue);

      final root = blueprint.rootModel;
      expect(root.pascalName, 'Category');
      expect(root.pluralPascalName, 'Categories');
      expect(root.pluralCamelName, 'categories');
      expect(root.pluralSnakeName, 'categories');
      expect(root.idFieldKey, 'category_id');
      expect(root.idFieldName, 'categoryId');
      expect(root.hasExplicitIdField, isTrue);
      expect(root.hasDateTimeField, isTrue);
      expect(root.hasNumberField, isTrue);

      final byKey = {for (final f in root.fields) f.jsonKey: f};
      expect(byKey['category_id']!.isId, isTrue);
      expect(byKey['category_id']!.isInt, isTrue);
      expect(byKey['default']!.fieldName, 'defaultValue');
      expect(byKey['default']!.isBool, isTrue);
      expect(byKey['price']!.isDouble, isTrue);
      expect(byKey['published_at']!.isDateString, isTrue);
      expect(byKey['title']!.isString, isTrue);
      expect(byKey['tags']!.isPrimitiveList, isTrue);
      expect(byKey['tags']!.primitiveListElementType, 'String');
      expect(byKey['scores']!.primitiveListElementType, 'int');
      expect(byKey['ratios']!.primitiveListElementType, 'double');
      expect(byKey['flags']!.primitiveListElementType, 'bool');
      expect(byKey['empty_list']!.isComplex, isTrue);
      expect(byKey['author']!.isNestedObject, isTrue);
      expect(byKey['author']!.nestedClassName, 'Author');
      expect(byKey['reviews']!.isNestedObjectList, isTrue);
      expect(byKey['reviews']!.nestedClassName, 'Reviews');
      expect(blueprint.models.map((m) => m.pascalName), [
        'Category',
        'Author',
        'Reviews',
      ]);
      expect(root.editableFields.any((f) => f.isId), isFalse);
    });

    test('rejects invalid identifiers and conflicting schema inputs', () async {
      const parser = SchemaParser();
      await expectLater(
        parser.parse(
          workingDirectory: tempDir.path,
          jsonOrPath: '{}',
          rootClass: 'Item',
          feature: '../escape',
          crudMethods: ['list'],
          options: GenerateOptions(crudMethods: ['list']),
          stack: StackConfig.defaultsFor(StateType.getx),
        ),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        parser.parse(
          workingDirectory: tempDir.path,
          jsonOrPath: '{}',
          rootClass: '123Bad',
          feature: 'items',
          crudMethods: ['list'],
          options: GenerateOptions(crudMethods: ['list']),
          stack: StackConfig.defaultsFor(StateType.getx),
        ),
        throwsA(isA<GenerationException>()),
      );
      await expectLater(
        parser.parse(
          workingDirectory: tempDir.path,
          jsonOrPath: '{}',
          jsonFilePath: 'schema.json',
          rootClass: 'Item',
          feature: 'items',
          crudMethods: ['list'],
          options: GenerateOptions(crudMethods: ['list']),
          stack: StackConfig.defaultsFor(StateType.getx),
        ),
        throwsA(isA<GenerationException>()),
      );
    });
  });
}
