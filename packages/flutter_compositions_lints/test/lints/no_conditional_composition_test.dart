import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:flutter_compositions_lints/src/lints/no_conditional_composition.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(NoConditionalCompositionTest);
  });
}

@reflectiveTest
class NoConditionalCompositionTest extends AnalysisRuleTest {
  @override
  void setUp() {
    newPackage('flutter_compositions').addFile(
      'lib/flutter_compositions.dart',
      '''
class CompositionWidget {
  Widget Function(BuildContext) setup() => throw '';
}
class Widget {}
class BuildContext {}
class Ref<T> {
  T get value => throw '';
  set value(T v) {}
}
Ref<T> ref<T>(T v) => throw '';
void onMounted(void Function() cb) {}
void onUnmounted(void Function() cb) {}
''',
    );
    rule = NoConditionalComposition();
    super.setUp();
  }

  Future<void> test_refInsideIf() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    if (true) {
      final count = ref(0);
    }
    return (context) => Widget();
  }
}
''',
      [lint(199, 6)],
    );
  }

  Future<void> test_refInsideForLoop() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    for (var i = 0; i < 3; i++) {
      final item = ref(i);
    }
    return (context) => Widget();
  }
}
''',
      [lint(216, 6)],
    );
  }

  Future<void> test_topLevelRef_noDiagnostic() async {
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);
    return (context) => Widget();
  }
}
''');
  }

  Future<void> test_conditionalValueAssignment_noDiagnostic() async {
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);
    if (true) {
      count.value = 10;
    }
    return (context) => Widget();
  }
}
''');
  }

  Future<void> test_nonCompositionWidget_noDiagnostic() async {
    await assertNoDiagnostics('''
class OtherWidget {
  void setup() {
    if (true) {
      print('ok');
    }
  }
}
''');
  }

  Future<void> test_topLevelSetupFunction_noDiagnostic() async {
    // 頂層函式剛好叫 setup，與 CompositionWidget 無關——不得檢查
    // (以參數而非字面 true 作為條件，避免觸發與此規則無關的
    // analyzer dead_code 診斷)
    await assertNoDiagnostics('''
Object? ref(int v) => null;

Object? setup(bool flag) {
  if (flag) {
    return ref(0);
  }
  return null;
}
''');
  }

  Future<void> test_indirectInheritance() async {
    // 經由中介基底類別繼承 CompositionWidget，規則仍應生效
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

abstract class BaseWidget extends CompositionWidget {}

class MyWidget extends BaseWidget {
  @override
  Widget Function(BuildContext) setup() {
    if (true) {
      final count = ref(0);
    }
    return (context) => Widget();
  }
}
''',
      [lint(248, 6)],
    );
  }
}
