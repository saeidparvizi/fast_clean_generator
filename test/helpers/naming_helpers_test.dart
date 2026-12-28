import 'dart:io';

import 'package:fast_clean_generator/src/helpers/naming_helpers.dart';
import 'package:test/test.dart';

void main() {
  group('NamingHelpers Tests', () {
    test('toPascal converts snake_case, kebab-case, spaces, and special chars',
        () {
      expect(toPascal('hello_world'), equals('HelloWorld'));
      expect(toPascal('hello-world'), equals('HelloWorld'));
      expect(toPascal('user'), equals('User'));
      expect(toPascal('user profile'), equals('UserProfile'));
      expect(toPascal('foo@bar/baz'), equals('FooBarBaz'));
      expect(toPascal('123item'), equals('Item123item'));
      expect(toPascal('   '), equals(''));
      expect(toPascal('---'), equals(''));
    });

    test('toCamel converts strings to camelCase and escapes reserved keywords',
        () {
      expect(toCamel('HelloWorld'), equals('helloWorld'));
      expect(toCamel('user_profile'), equals('userProfile'));
      expect(toCamel('APIClient'), equals('aPIClient'));
      expect(toCamel('class'), equals('classValue'));
      expect(toCamel('default'), equals('defaultValue'));
      expect(toCamel('return'), equals('returnValue'));
      expect(toCamel('switch'), equals('switchValue'));
      expect(toCamel('in'), equals('inValue'));
      expect(toCamel(''), equals(''));
    });

    test('toSnakeFromName and toSnakeFromKey handle edge cases', () {
      expect(toSnakeFromName('UserProfile'), equals('user_profile'));
      expect(toSnakeFromName('userProfile'), equals('user_profile'));
      expect(toSnakeFromName('XMLHttpClient'), equals('xml_http_client'));
      expect(toSnakeFromName('user profile'), equals('user_profile'));
      expect(toSnakeFromName('  foo--bar  '), equals('foo_bar'));
      expect(toSnakeFromName(''), equals(''));

      expect(toSnakeFromKey('first-name'), equals('first_name'));
      expect(toSnakeFromKey('First Name'), equals('first_name'));
      expect(toSnakeFromKey('_id'), equals('_id'));
    });

    test('pluralize handles basic and edge pluralization rules', () {
      expect(pluralize('Category'), equals('Categories'));
      expect(pluralize('User'), equals('Users'));
      expect(pluralize('Box'), equals('Boxes'));
      expect(pluralize('Wish'), equals('Wishes'));
      expect(pluralize('Address'), equals('Addresses'));
      expect(pluralize('Class'), equals('Classes'));
      expect(pluralize('Status'), equals('Statuses'));
      expect(pluralize('Day'), equals('Days'));
      expect(pluralize(''), equals(''));
    });

    test('toTitleCase converts various formats to Title Case', () {
      expect(toTitleCase('user_profile'), equals('User Profile'));
      expect(toTitleCase('user-profile'), equals('User Profile'));
      expect(toTitleCase('userProfile'), equals('User Profile'));
      expect(toTitleCase('a_b'), equals('A B'));
      expect(toTitleCase(''), equals(''));
    });

    test('dartTypeForEntity identifies correct Dart types', () {
      expect(dartTypeForEntity(1, 'id'), equals('int'));
      expect(dartTypeForEntity(1.5, 'price'), equals('double'));
      expect(dartTypeForEntity(true, 'isActive'), equals('bool'));
      expect(dartTypeForEntity('2023-12-31', 'createdAt'), equals('String'));
      expect(dartTypeForEntity({'key': 'value'}, 'data'), equals('DataEntity'));
      expect(
        dartTypeForEntity([
          {'key': 'value'},
        ], 'list'),
        equals('List<ListEntity>'),
      );
      expect(dartTypeForEntity(['a', 'b'], 'tags'), equals('List<String>'));
      expect(dartTypeForEntity([1, 2], 'scores'), equals('List<int>'));
      expect(dartTypeForEntity([true, false], 'flags'), equals('List<bool>'));
      expect(dartTypeForEntity([1.1, 2.2], 'prices'), equals('List<double>'));
      expect(dartTypeForEntity(const <dynamic>[], 'items'),
          equals('List<dynamic>'));
      expect(dartTypeForEntity('text', 'name'), equals('String'));
    });

    test('identifyIdField finds the correct ID field based on priority', () {
      expect(identifyIdField({'id': 1, 'uuid': 'abc'}), equals('id'));
      expect(identifyIdField({'uuid': 'abc', '_id': 123}), equals('uuid'));
      expect(identifyIdField({'_id': 123, 'identifier': 'id1'}), equals('_id'));
      expect(
        identifyIdField({'identifier': 'id1', 'uid': 'u1'}),
        equals('identifier'),
      );
      expect(identifyIdField({'uid': 'u1', 'name': 'test'}), equals('uid'));
      expect(
        identifyIdField({'booking_id': 9, 'user_id': 1}, 'Booking'),
        equals('booking_id'),
      );
      expect(
          identifyIdField({'custom_id': 42, 'name': 'x'}), equals('custom_id'));
      expect(identifyIdField({'name': 'test', 'title': 'hello'}), equals('id'));
    });

    test('escapeDartSingleQuoted escapes special literal characters', () {
      expect(
        escapeDartSingleQuoted("it's \$100\\ok\n\r"),
        equals(r"it\'s \$100\\ok\n\r"),
      );
    });

    test('isValidIdentifierInput and isValidDartPackageName validate strictly',
        () {
      expect(isValidIdentifierInput('booking'), isTrue);
      expect(isValidIdentifierInput('user_profile'), isTrue);
      expect(isValidIdentifierInput('user-profile'), isTrue);
      expect(isValidIdentifierInput('OrderItem2'), isTrue);
      expect(isValidIdentifierInput(''), isFalse);
      expect(isValidIdentifierInput('   '), isFalse);
      expect(isValidIdentifierInput('123item'), isFalse);
      expect(isValidIdentifierInput('../evil'), isFalse);
      expect(isValidIdentifierInput('foo/bar'), isFalse);
      expect(isValidIdentifierInput('foo bar'), isFalse);

      expect(isValidDartPackageName('my_awesome_app'), isTrue);
      expect(isValidDartPackageName('app1'), isTrue);
      expect(isValidDartPackageName('MyApp'), isFalse);
      expect(isValidDartPackageName('123app'), isFalse);
      expect(isValidDartPackageName('class'), isFalse);
      expect(isValidDartPackageName('my-app'), isFalse);
      expect(isValidDartPackageName('../app'), isFalse);
    });

    test('kGeneratorVersion strictly matches version in pubspec.yaml', () {
      final pubspecContent = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*(\S+)\s*(?:#.*)?$',
        multiLine: true,
      ).firstMatch(pubspecContent);

      expect(match, isNotNull, reason: 'pubspec.yaml must declare version:');
      expect(kGeneratorVersion, equals(match!.group(1)));
    });
  });
}
