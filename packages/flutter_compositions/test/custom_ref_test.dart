import 'package:flutter/foundation.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('customRef', () {
    test('trigger() notifies dependents', () {
      var external = 0;
      final custom = customRef<int>(
        getter: (track) {
          track();
          return external;
        },
        setter: (v, trigger) {
          external = v;
          trigger();
        },
      );

      final doubled = computed(() => custom.value * 2);
      expect(doubled.value, 0);

      external = 5; // 外部變更但未 trigger
      expect(doubled.value, 0); // computed 不應失效

      custom.trigger();
      expect(doubled.value, 10);
    });

    test('setter controls when updates are triggered', () {
      var internal = 0;
      final custom = customRef<int>(
        getter: (track) {
          track();
          return internal;
        },
        setter: (v, trigger) {
          internal = v; // 刻意不呼叫 trigger（debounce 情境）
        },
      );

      final mirror = computed(() => custom.value);
      expect(mirror.value, 0);

      custom.value = 3;
      expect(mirror.value, 0); // setter 未 trigger，不更新

      custom.trigger();
      expect(mirror.value, 3);
    });

    test('.raw reads without establishing a dependency', () {
      var external = 0;
      final custom = ReadonlyCustomRef<int>(
        getter: (track) {
          track();
          return external;
        },
      );

      var computeCount = 0;
      final viaRaw = computed(() {
        computeCount++;
        return custom.raw;
      });

      expect(viaRaw.value, 0);
      expect(computeCount, 1);

      external = 1;
      custom.trigger();

      // .raw 未建立依賴 -> computed 不失效、不重算
      expect(viaRaw.value, 0);
      expect(computeCount, 1);
    });

    test(
      'trigger() inside a reactive computation does not subscribe it '
      'to the internal version signal (alien_signals 2.x re-entrance guard)',
      () {
        var runs = 0;
        final custom = ReadonlyCustomRef<int>(
          getter: (track) {
            track();
            return 0;
          },
        );

        // 此 computed「不讀 value」，只呼叫 trigger()
        final c = computed(() {
          runs++;
          custom.trigger();
          return runs;
        });

        expect(c.value, 1);

        // 若 trigger() 內部使用 tracked read（_version.value++ 而非 .raw+1），
        // 上面的 computed 會意外訂閱 _version，這裡就會被重算而變成 2。
        custom.trigger();
        expect(c.value, 1);
      },
    );

    test('wrapping a Listenable', () {
      final notifier = ValueNotifier<int>(0);
      final custom = ReadonlyCustomRef<ValueNotifier<int>>(
        getter: (track) {
          track();
          return notifier;
        },
      );
      notifier.addListener(custom.trigger);

      final v = computed(() => custom.value.value);
      expect(v.value, 0);

      notifier.value = 7;
      expect(v.value, 7);

      notifier.removeListener(custom.trigger);
      notifier.dispose();
    });
  });
}
