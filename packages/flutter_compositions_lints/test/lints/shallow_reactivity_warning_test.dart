import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:flutter_compositions_lints/src/lints/shallow_reactivity_warning.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(ShallowReactivityWarningTest);
  });
}

@reflectiveTest
class ShallowReactivityWarningTest extends AnalysisRuleTest {
  @override
  void setUp() {
    newPackage('flutter_compositions').addFile(
      'lib/flutter_compositions.dart',
      '''
class Ref<T> {
  T get value => throw '';
  set value(T v) {}
}
Ref<T> ref<T>(T v) => throw '';
''',
    );
    rule = ShallowReactivityWarning();
    super.setUp();
  }

  Future<void> test_indexAssignmentOnValue() async {
    await assertDiagnostics(
      '''
class Ref<T> {
  Ref(this._v);
  T _v;
  T get value => _v;
  set value(T v) { _v = v; }
}

void f() {
  final items = Ref<List<int>>([1, 2, 3]);
  items.value[0] = 10;
}
''',
      [lint(148, 19)],
    );
  }

  Future<void> test_propertyAssignmentOnValue() async {
    await assertDiagnostics(
      '''
class Ref<T> {
  Ref(this._v);
  T _v;
  T get value => _v;
  set value(T v) { _v = v; }
}

class User {
  String name = '';
}

void f() {
  final user = Ref<User>(User());
  user.value.name = 'Jane';
}
''',
      [lint(175, 24)],
    );
  }

  Future<void> test_mutatingMethodOnValue() async {
    await assertDiagnostics(
      '''
class Ref<T> {
  Ref(this._v);
  T _v;
  T get value => _v;
  set value(T v) { _v = v; }
}

void f() {
  final items = Ref<List<int>>([1, 2, 3]);
  items.value.add(4);
}
''',
      [lint(148, 18)],
    );
  }

  Future<void> test_reassigningValue_noDiagnostic() async {
    await assertNoDiagnostics('''
class Ref<T> {
  Ref(this._v);
  T _v;
  T get value => _v;
  set value(T v) { _v = v; }
}

void f() {
  final items = Ref<List<int>>([1, 2, 3]);
  items.value = [...items.value, 4];
}
''');
  }

  Future<void> test_threeLevelChain() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class Address {
  String city = '';
}

class User {
  final Address address = Address();
}

void f() {
  final user = ref(User());
  user.value.address.city = 'Taipei';
}
''',
      [lint(199, 34)],
    );
  }

  Future<void> test_nonRefValueAccess_noDiagnostic() async {
    // ValueNotifier 風格的 .value —— 非 flutter_compositions ref，不得誤報
    await assertNoDiagnostics('''
class Box {
  int count = 0;
}

class MyNotifier {
  Box get value => Box();
}

void f() {
  final notifier = MyNotifier();
  notifier.value.count = 1;
  notifier.value.count++;
}
''');
  }

  Future<void> test_setRemoveAll() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

void f() {
  final tags = ref(<int>{1, 2});
  tags.value.removeAll([1]);
}
''',
      [lint(112, 25)],
    );
  }

  Future<void> test_nestedCollectionMutation() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class Model {
  final List<int> items = [];
}

void f() {
  final model = ref(Model());
  model.value.items.add(1);
}
''',
      [lint(156, 24)],
    );
  }

  Future<void> test_wholeValueReassignment_noDiagnostic() async {
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

void f() {
  final count = ref(0);
  count.value = 5;
}
''');
  }
}
