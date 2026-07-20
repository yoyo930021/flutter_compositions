import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('preserves the same instance across hot reload',
      (tester) async {
    final created = <Object>[];
    late Object current;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          current = hotReloadableContainer(() {
            final instance = Object();
            created.add(instance);
            return instance;
          });
          return (context) => const SizedBox();
        },
      ),
    );

    final first = current;
    expect(created, hasLength(1));

    unawaited(tester.binding.reassembleApplication());
    await tester.pump();

    expect(identical(current, first), isTrue); // 同一實例被保留
    expect(created, hasLength(1)); // createFn 不重跑
  });

  testWidgets('multiple containers are restored by position', (tester) async {
    late String a;
    late int b;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          a = hotReloadableContainer(() => 'first');
          b = hotReloadableContainer(() => 42);
          return (context) => const SizedBox();
        },
      ),
    );
    expect((a, b), ('first', 42));

    unawaited(tester.binding.reassembleApplication());
    await tester.pump();
    expect((a, b), ('first', 42)); // 位置對應恢復，型別不錯亂
  });

  test('throws outside of setup()', () {
    expect(
      () => hotReloadableContainer(() => 1),
      throwsA(isA<AssertionError>()),
    );
  });
}
