import 'package:test/test.dart';
import 'package:fast_clean_generator/src/generators/model_generator.dart';

void main() {
  group('ModelGenerator Tests', () {
    const projectName = 'test_project';
    const feature = 'booking';

    test('generateModel creates a valid model class inheriting from Entity',
        () {
      final data = {
        'id': 1,
        'title': 'Test',
      };

      final result = generateModel(
        className: 'Task',
        feature: feature,
        projectName: projectName,
        data: data,
        fileBase: {},
      );

      expect(result, contains('class TaskModel extends TaskEntity'));
      expect(result, contains('const TaskModel({'));
      expect(result, contains('super.id,'));
      expect(result, contains('super.title,'));
      expect(
          result,
          contains(
              "import 'package:test_project/features/booking/domain/entities/task_entity.dart';"));
    });

    test('generateModel creates fromJson and toJson methods', () {
      final data = {
        'id': 1,
        'title': 'Test',
      };

      final result = generateModel(
        className: 'Task',
        feature: feature,
        projectName: projectName,
        data: data,
        fileBase: {},
      );

      expect(result,
          contains('factory TaskModel.fromJson(Map<String, dynamic> json)'));
      expect(result, contains("id: (json['id'] as num?)?.toInt(),"));
      expect(result, contains("title: json['title'],"));
      expect(result, contains('Map<String, dynamic> toJson()'));
      expect(result, contains("'id': id,"));
      expect(result, contains("'title': title,"));
    });

    test('generateModel handles nested models correctly', () {
      final data = {
        'id': 1,
        'owner': {'name': 'Saeid'},
        'tags': [
          {'id': 1, 'name': 'dart'}
        ]
      };

      // Realistically, collectClasses would produce these keys using toPascal(key)
      final fileBase = {
        'Owner': 'owner_profile',
        'Tags': 'task_tag',
      };

      final result = generateModel(
        className: 'Task',
        feature: feature,
        projectName: projectName,
        data: data,
        fileBase: fileBase,
      );

      // Check imports
      expect(
          result,
          contains(
              "import 'package:test_project/features/booking/data/models/owner_profile_model.dart';"));
      expect(
          result,
          contains(
              "import 'package:test_project/features/booking/data/models/task_tag_model.dart';"));

      // Check fromJson for Map
      expect(
          result,
          contains(
              "owner: json['owner'] != null ? OwnerModel.fromJson(Map<String, dynamic>.from(json['owner'] as Map)) : null,"));

      // Check fromJson for List of Maps
      expect(
          result,
          contains(
              "tags: (json['tags'] as List?)?.map((e) => TagsModel.fromJson(Map<String, dynamic>.from(e as Map))).toList(),"));
    });

    test('generateModel recursive toJson for nested objects', () {
      final data = {
        'id': 1,
        'author': {'name': 'Saeid'},
        'comments': [
          {'id': 1, 'text': 'nice'}
        ]
      };

      final result = generateModel(
        className: 'Post',
        feature: feature,
        projectName: projectName,
        data: data,
        fileBase: {},
      );

      expect(
          result, contains('factory PostModel.fromEntity(PostEntity entity)'));
      expect(
        result,
        contains(
          'author: entity.author != null ? AuthorModel.fromEntity(entity.author!) : null,',
        ),
      );
      expect(
        result,
        contains(
          'comments: entity.comments?.map(CommentsModel.fromEntity).toList(),',
        ),
      );
      // Verify safe recursive toJson for both Models and raw Entities
      expect(
        result,
        contains(
          "'author': switch (author) {\n"
          '        final AuthorModel m => m.toJson(),\n'
          '        final m? => AuthorModel.fromEntity(m).toJson(),\n'
          '        null => null,\n'
          '      },',
        ),
      );
      expect(
        result,
        contains(
          "'comments': comments?.map((e) => e is CommentsModel ? e.toJson() : CommentsModel.fromEntity(e).toJson()).toList(),",
        ),
      );
    });

    test('generateModel handles primitive lists in fromJson and toJson', () {
      final data = {
        'id': 1,
        'tags': ['a', 'b'],
        'scores': [1, 2]
      };

      final result = generateModel(
        className: 'Task',
        feature: feature,
        projectName: projectName,
        data: data,
        fileBase: {},
      );

      expect(
          result,
          contains(
              "tags: json['tags'] != null ? List<String>.from(json['tags'] as List) : null,"));
      expect(
          result,
          contains(
              "scores: (json['scores'] as List?)?.map((e) => (e as num).toInt()).toList(),"));
      expect(result, contains("'tags': tags,"));
      expect(result, contains("'scores': scores,"));
    });

    test('generateModel handles fields correctly', () {
      final data = {
        'id': 1,
        'created_at': '2023-12-31',
      };

      final result = generateModel(
        className: 'Task',
        feature: feature,
        projectName: projectName,
        data: data,
        fileBase: {},
      );

      expect(result, contains("createdAt: json['created_at'],"));
      expect(result, contains("'created_at': createdAt,"));
    });

    test(
        'generateModel uses explicit Map<String, dynamic> cast in fromJsonList',
        () {
      final result = generateModel(
        className: 'Task',
        feature: feature,
        projectName: projectName,
        data: {'id': 1, 'title': 'Test'},
        fileBase: {},
      );

      expect(
        result,
        contains(
          'TaskModel.fromJson(Map<String, dynamic>.from(item as Map))',
        ),
      );
    });
  });
}
