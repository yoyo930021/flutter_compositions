import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('watch change during loading issues a new request', (
    tester,
  ) async {
    final completers = <int, Completer<String>>{};
    final requested = <int>[];
    late Ref<int> id;
    late ReadonlyRef<AsyncValue<String>> status;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          id = ref(1);
          final (s, _) = useAsyncData<String, int>(
            (value) {
              requested.add(value);
              return (completers[value] = Completer<String>()).future;
            },
            watch: () => id.value,
          );
          status = s;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump(); // onMounted -> fetch(1)
    expect(requested, [1]);

    id.value = 2; // fetch(1) 尚未完成時切換
    await tester.pump();
    // 修正前：因 isLoading 早退，第二次請求被丟棄，requested 仍為 [1]
    expect(requested, [1, 2]);

    completers[1]!.complete('user1'); // 過期結果較晚才回來
    await tester.pump();
    // 過期結果不得覆蓋狀態（此時應仍在等待 fetch(2)）
    expect(status.value.isLoading, isTrue);

    completers[2]!.complete('user2');
    await tester.pump();
    expect(status.value.dataOrNull, 'user2');
  });

  testWidgets('stale error is also dropped', (tester) async {
    final completers = <int, Completer<String>>{};
    late Ref<int> id;
    late ReadonlyRef<AsyncValue<String>> status;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          id = ref(1);
          final (s, _) = useAsyncData<String, int>(
            (value) => (completers[value] = Completer<String>()).future,
            watch: () => id.value,
          );
          status = s;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump();
    id.value = 2;
    await tester.pump();

    completers[1]!.completeError(StateError('stale failure'));
    await tester.pump();
    expect(status.value.isError, isFalse); // 過期錯誤不得寫入

    completers[2]!.complete('fresh');
    await tester.pump();
    expect(status.value.dataOrNull, 'fresh');
  });
}
