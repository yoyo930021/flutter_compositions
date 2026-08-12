import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('watch callback reads are not tracked as dependencies', (
    tester,
  ) async {
    late Ref<int> a;
    late Ref<int> b;
    var calls = 0;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          a = ref(0);
          b = ref(0);
          watch(() => a.value, (_, __) {
            calls++;
            b.value; // 讀取 b —— 不應成為 watch 的依賴
          });
          return (context) => const SizedBox();
        },
      ),
    );

    a.value = 1;
    await tester.pump();
    expect(calls, 1);

    b.value = 99; // 修正前：這會再次觸發 callback
    await tester.pump();
    expect(calls, 1);
  });

  testWidgets('watch callback writing a ref it reads does not cascade', (
    tester,
  ) async {
    late Ref<int> trigger;
    late Ref<int> counter;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          trigger = ref(0);
          counter = ref(0);
          watch(() => trigger.value, (_, __) {
            // 讀 + 寫同一個 ref：不得讓 counter 成為 watch 的隱性依賴
            counter.value = counter.value + 1;
          });
          return (context) => const SizedBox();
        },
      ),
    );

    trigger.value = 1;
    await tester.pump();
    expect(counter.value, 1);

    // 外部寫入 counter：修正前 counter 是 watch 的隱性依賴，callback 會被
    // 再次觸發並把 counter 推到 11（或更多）；修正後 callback 不受影響。
    counter.value = 10;
    await tester.pump();
    expect(counter.value, 10);
  });

  testWidgets('immediate callback is also untracked', (tester) async {
    late Ref<int> a;
    late Ref<int> b;
    var calls = 0;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          a = ref(0);
          b = ref(0);
          watch(
            () => a.value,
            (_, __) {
              calls++;
              b.value;
            },
            immediate: true,
          );
          return (context) => const SizedBox();
        },
      ),
    );

    expect(calls, 1);
    b.value = 5;
    await tester.pump();
    expect(calls, 1); // immediate 分支的讀取也不應被追蹤
  });
}
