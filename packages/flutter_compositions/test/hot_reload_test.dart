import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Hot Reload State Preservation', () {
    testWidgets('should preserve ref values after reassemble', (
      WidgetTester tester,
    ) async {
      // Build the widget
      await tester.pumpWidget(const MaterialApp(home: TestCounter()));

      // Verify initial state
      expect(find.text('Count: 0'), findsOneWidget);

      // Increment the counter
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(find.text('Count: 1'), findsOneWidget);

      // Increment again
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(find.text('Count: 2'), findsOneWidget);

      // Simulate hot reload by calling reassemble
      final element = tester.element(find.byType(TestCounter));
      final state = element.findAncestorStateOfType<State>();
      // ignore: invalid_use_of_protected_member
      state?.reassemble();
      await tester.pump();

      // Verify state is preserved after hot reload
      expect(find.text('Count: 2'), findsOneWidget);
    });

    testWidgets('should preserve multiple ref values in correct positions', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: TestMultipleRefs()));

      // Verify initial state
      expect(find.text('Count: 0'), findsOneWidget);
      expect(find.text('Name: Alice'), findsOneWidget);

      // Update both refs
      await tester.tap(find.text('Increment'));
      await tester.pump();
      await tester.tap(find.text('Change Name'));
      await tester.pump();

      expect(find.text('Count: 1'), findsOneWidget);
      expect(find.text('Name: Bob'), findsOneWidget);

      // Simulate hot reload
      final element = tester.element(find.byType(TestMultipleRefs));
      final state = element.findAncestorStateOfType<State>();
      // ignore: invalid_use_of_protected_member
      state?.reassemble();
      await tester.pump();

      // Verify both states are preserved
      expect(find.text('Count: 1'), findsOneWidget);
      expect(find.text('Name: Bob'), findsOneWidget);
    });

    testWidgets('should handle hot reload with computed values', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: TestWithComputed()));

      // Verify initial state
      expect(find.text('Count: 0'), findsOneWidget);
      expect(find.text('Doubled: 0'), findsOneWidget);

      // Increment
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(find.text('Count: 5'), findsOneWidget);
      expect(find.text('Doubled: 10'), findsOneWidget);

      // Simulate hot reload
      final element = tester.element(find.byType(TestWithComputed));
      final state = element.findAncestorStateOfType<State>();
      // ignore: invalid_use_of_protected_member
      state?.reassemble();
      await tester.pump();

      // Verify state is preserved and computed still works
      expect(find.text('Count: 5'), findsOneWidget);
      expect(find.text('Doubled: 10'), findsOneWidget);

      // Verify reactivity still works after hot reload
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(find.text('Count: 10'), findsOneWidget);
      expect(find.text('Doubled: 20'), findsOneWidget);
    });
  });

  group('Hot Reload Cleanup', () {
    testWidgets('reassemble disposes the old render effect', (tester) async {
      _BuilderRunCounter.builderRuns = 0;

      await tester.pumpWidget(const _BuilderRunCounter(text: 'A'));
      // `AutomatedTestWidgetsFlutterBinding.reassembleApplication()` awaits
      // `endOfFrame`, which only resolves once another frame is pumped. It
      // must not be awaited directly here (it would deadlock); this mirrors
      // the pattern Flutter's own test suite uses, e.g.
      // `packages/flutter/test/widgets/shadow_test.dart`.
      unawaited(tester.binding.reassembleApplication());
      await tester.pump();

      final runsBeforeUpdate = _BuilderRunCounter.builderRuns;

      await tester.pumpWidget(const _BuilderRunCounter(text: 'B'));

      // 修正前：舊 + 新兩個 render effect 都訂閱 _widgetSignal，各執行一次 => +2
      expect(_BuilderRunCounter.builderRuns - runsBeforeUpdate, 1);
      expect(find.text('B'), findsOneWidget);
    });

    testWidgets('reassemble clears stale provided values', (tester) async {
      final key = InjectionKey<String>('reassemble-provided');
      var provideIt = true;
      String? injected;

      await tester.pumpWidget(
        CompositionBuilder(
          setup: () {
            if (provideIt) {
              provide(key, 'stale');
            }
            return (context) => CompositionBuilder(
              setup: () {
                injected = inject(key, defaultValue: 'missing');
                return (c) => const SizedBox();
              },
            );
          },
        ),
      );
      expect(injected, 'stale');

      provideIt = false; // 模擬 hot reload 移除了 provide
      // `AutomatedTestWidgetsFlutterBinding.reassembleApplication()` awaits
      // `endOfFrame`, which only resolves once another frame is pumped. It
      // must not be awaited directly here (it would deadlock); this mirrors
      // the pattern Flutter's own test suite uses, e.g.
      // `packages/flutter/test/widgets/shadow_test.dart`.
      unawaited(tester.binding.reassembleApplication());
      await tester.pump();

      expect(injected, 'missing'); // 修正前：殘留 'stale'
    });

    testWidgets('changing a ref type across hot reload falls back to initial', (
      tester,
    ) async {
      var useStringVariant = false;
      Object? currentValue;

      await tester.pumpWidget(
        CompositionBuilder(
          setup: () {
            // 同一個位置的 ref，在「hot reload 後的新程式碼」改變了型別
            if (useStringVariant) {
              currentValue = ref('fresh').value;
            } else {
              currentValue = ref(0).value;
            }
            return (context) => const SizedBox();
          },
        ),
      );
      expect(currentValue, 0);

      useStringVariant = true; // 模擬 hot reload 改了型別
      // `AutomatedTestWidgetsFlutterBinding.reassembleApplication()` awaits
      // `endOfFrame`, which only resolves once another frame is pumped. It
      // must not be awaited directly here (it would deadlock); this mirrors
      // the pattern Flutter's own test suite uses, e.g.
      // `packages/flutter/test/widgets/shadow_test.dart`.
      unawaited(tester.binding.reassembleApplication());
      await tester.pump();

      // 修正前：`0 as String?` 拋 CastError；修正後安全落回新初始值
      expect(currentValue, 'fresh');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a ref newly added during hot reload uses its initial value', (
      tester,
    ) async {
      var includeSecond = false;
      Object? secondValue = 'unset';

      await tester.pumpWidget(
        CompositionBuilder(
          setup: () {
            ref(0);
            if (includeSecond) {
              secondValue = ref<bool?>(true).value;
            }
            return (context) => const SizedBox();
          },
        ),
      );

      includeSecond = true; // 模擬 hot reload 在既有 refs 之後新增了一個 ref
      unawaited(tester.binding.reassembleApplication());
      await tester.pump();

      // 缺鍵（新 index）不得被當成「存了 null」而覆蓋 initialValue
      expect(secondValue, isTrue);
    });

    testWidgets('a genuinely stored null is preserved across hot reload', (
      tester,
    ) async {
      // Characterization：nullable ref 真正持有的 null 是合法狀態，
      // hot reload 應保留它，而非重設回 initialValue。
      late Ref<String?> nullable;

      await tester.pumpWidget(
        CompositionBuilder(
          setup: () {
            nullable = ref<String?>('start');
            return (context) => const SizedBox();
          },
        ),
      );

      nullable.value = null;
      unawaited(tester.binding.reassembleApplication());
      await tester.pump();

      expect(nullable.raw, isNull);
    });
  });
}

class _BuilderRunCounter extends CompositionWidget {
  const _BuilderRunCounter({super.key, required this.text});

  final String text;

  static int builderRuns = 0;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();
    return (context) {
      builderRuns++;
      return Text(props.value.text, textDirection: TextDirection.ltr);
    };
  }
}

class TestCounter extends CompositionWidget {
  const TestCounter({super.key});

  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);

    return (context) => Scaffold(
      body: Column(
        children: [
          Text('Count: ${count.value}'),
          ElevatedButton(
            onPressed: () => count.value++,
            child: const Text('Increment'),
          ),
        ],
      ),
    );
  }
}

class TestMultipleRefs extends CompositionWidget {
  const TestMultipleRefs({super.key});

  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);
    final name = ref('Alice');

    return (context) => Scaffold(
      body: Column(
        children: [
          Text('Count: ${count.value}'),
          Text('Name: ${name.value}'),
          ElevatedButton(
            onPressed: () => count.value++,
            child: const Text('Increment'),
          ),
          ElevatedButton(
            onPressed: () => name.value = 'Bob',
            child: const Text('Change Name'),
          ),
        ],
      ),
    );
  }
}

class TestWithComputed extends CompositionWidget {
  const TestWithComputed({super.key});

  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);
    final doubled = computed(() => count.value * 2);

    return (context) => Scaffold(
      body: Column(
        children: [
          Text('Count: ${count.value}'),
          Text('Doubled: ${doubled.value}'),
          ElevatedButton(
            onPressed: () => count.value += 5,
            child: const Text('Add 5'),
          ),
        ],
      ),
    );
  }
}
