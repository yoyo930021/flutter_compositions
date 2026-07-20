import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:flutter_compositions_lints/src/lints/controller_lifecycle.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(ControllerLifecycleTest);
  });
}

@reflectiveTest
class ControllerLifecycleTest extends AnalysisRuleTest {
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
  T get raw => throw '';
  set value(T v) {}
}
Ref<T> useScrollController() => throw '';
void onUnmounted(void Function() cb) {}
''',
    );
    newPackage('flutter').addFile('lib/widgets.dart', '''
class ScrollController {
  void dispose() {}
}
''');
    rule = ControllerLifecycle();
    super.setUp();
  }

  Future<void> test_controllerWithoutDisposal() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter/widgets.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final controller = ScrollController();
    return (context) => Widget();
  }
}
''',
      [lint(212, 31)],
    );
  }

  Future<void> test_controllerWithOnUnmounted_noDiagnostic() async {
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter/widgets.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final controller = ScrollController();
    onUnmounted(() => controller.dispose());
    return (context) => Widget();
  }
}
''');
  }

  Future<void> test_useHelper_noDiagnostic() async {
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final controller = useScrollController();
    return (context) => Widget();
  }
}
''');
  }

  Future<void> test_controllerSubclass() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter/widgets.dart';

class MyScrollController extends ScrollController {}

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final controller = MyScrollController();
    return (context) => Widget();
  }
}
''',
      [lint(266, 33)],
    );
  }

  Future<void> test_lookalikeTypeName_noDiagnostic() async {
    // 名稱以 ScrollController 開頭但不是 controller —— 不得誤報
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

class ScrollControllerConfig {}

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final config = ScrollControllerConfig();
    return (context) => Widget();
  }
}
''');
  }

  Future<void> test_nonCompositionWidget_noDiagnostic() async {
    await assertNoDiagnostics('''
class OtherClass {
  void setup() {
    final controller = Object();
  }
}
''');
  }
}
