import 'package:flutter/material.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ref holds mutable values', () {
    final counter = ref(0);

    expect(counter.value, 0);

    counter.value++;

    expect(counter.value, 1);
  });

  test('writableComputed can derive and write values', () {
    final source = ref(10);

    final doubleValue = writableComputed<int>(
      get: () => source.value * 2,
      set: (int next) => source.value = next ~/ 2,
    );

    expect(doubleValue.value, 20);

    doubleValue.value = 12;

    expect(source.value, 6);
    expect(doubleValue.value, 12);
  });

  testWidgets('watch notifies on changes and stops after dispose', (
    tester,
  ) async {
    final values = <String>[];
    Ref<int>? countRef;

    await tester.pumpWidget(
      MaterialApp(
        home: WatchTestHarness(
          onValue: (value) => values.add(value),
          onCountRef: (ref) => countRef = ref,
        ),
      ),
    );

    // Initial watch with immediate: true should trigger
    expect(values, ['new:0 old:null']);

    // Change the value
    await tester.tap(find.text('Increment'));
    await tester.pump();

    expect(values, ['new:0 old:null', 'new:1 old:0']);

    // Dispose the widget (stops watching)
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    // The effectScope is disposed, so watch should be stopped
    expect(values, ['new:0 old:null', 'new:1 old:0']);

    // Change the ref externally after widget is disposed
    countRef!.value = 99;
    await tester.pump();

    // watch was disposed, so no new value should be added
    expect(values, ['new:0 old:null', 'new:1 old:0']);
  });

  testWidgets('watchEffect re-runs on dependency changes and can be disposed', (
    tester,
  ) async {
    final samples = <int>[];
    Ref<int>? countRef;

    await tester.pumpWidget(
      MaterialApp(
        home: WatchEffectTestHarness(
          onSample: (sample) => samples.add(sample),
          onCountRef: (ref) => countRef = ref,
        ),
      ),
    );

    // Initial watchEffect should run immediately
    expect(samples, [0]);

    // Change the value
    await tester.tap(find.text('Set to 3'));
    await tester.pump();

    expect(samples, [0, 3]);

    // Dispose the widget (stops watching)
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    // The effectScope is disposed, so watchEffect should be stopped
    expect(samples, [0, 3]);

    // Change the ref externally after widget is disposed
    countRef!.value = 99;
    await tester.pump();

    // watchEffect was disposed, so no new sample should be added
    expect(samples, [0, 3]);
  });

  test('read-only computed returns ReadonlyRef', () {
    final source = ref(10);
    final doubled = computed(() => source.value * 2);

    // computed() returns ReadonlyRef which doesn't have a setter
    expect(doubled, isA<ReadonlyRef<int>>());
    expect(doubled.value, 20);

    source.value = 5;
    expect(doubled.value, 10);
  });

  test('computed infers type from getter return type', () {
    final count = ref(5);
    final doubled = computed(() => count.value * 2);

    // Type should be inferred as int
    expect(doubled.value, isA<int>());
    expect(doubled.value, 10);
  });

  test('writable computed returns WritableRef', () {
    final source = ref(10);
    final doubled = writableComputed(
      get: () => source.value * 2,
      set: (int value) => source.value = value ~/ 2,
    );

    // writableComputed() returns WritableRef which has both getter and setter
    expect(doubled, isA<WritableRef<int>>());
    expect(doubled.value, 20);

    doubled.value = 30;
    expect(source.value, 15);
    expect(doubled.value, 30);
  });

  group('onWatcherCleanup', () {
    Widget host(void Function() setup) => MaterialApp(
      home: CompositionBuilder(
        setup: () {
          setup();
          return (context) => const SizedBox();
        },
      ),
    );

    testWidgets('runs the previous cleanup before the effect re-runs', (
      tester,
    ) async {
      final log = <String>[];
      late Ref<int> count;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          watchEffect(() {
            final value = count.value;
            log.add('run:$value');
            onWatcherCleanup(() => log.add('cleanup:$value'));
          });
        }),
      );

      expect(log, ['run:0']);

      count.value = 1;
      expect(log, ['run:0', 'cleanup:0', 'run:1']);

      count.value = 2;
      expect(log, ['run:0', 'cleanup:0', 'run:1', 'cleanup:1', 'run:2']);
    });

    testWidgets('runs the cleanup exactly once when stopped', (tester) async {
      final log = <String>[];
      late Ref<int> count;
      late void Function() stop;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          stop = watchEffect(() {
            final value = count.value;
            log.add('run:$value');
            onWatcherCleanup(() => log.add('cleanup:$value'));
          });
        }),
      );

      stop();
      expect(log, ['run:0', 'cleanup:0']);

      stop();
      count.value = 1;
      expect(log, ['run:0', 'cleanup:0']);

      // Unmounting must not run the already-consumed cleanup again.
      await tester.pumpWidget(const SizedBox());
      expect(log, ['run:0', 'cleanup:0']);
    });

    testWidgets('runs the cleanup when the owning widget unmounts', (
      tester,
    ) async {
      final log = <String>[];
      late Ref<int> count;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          watchEffect(() {
            final value = count.value;
            log.add('run:$value');
            onWatcherCleanup(() => log.add('cleanup:$value'));
          });
        }),
      );

      count.value = 1;
      await tester.pumpWidget(const SizedBox());
      expect(log, ['run:0', 'cleanup:0', 'run:1', 'cleanup:1']);

      count.value = 2;
      expect(log, ['run:0', 'cleanup:0', 'run:1', 'cleanup:1']);
    });

    testWidgets('runs every registered cleanup in registration order', (
      tester,
    ) async {
      final log = <String>[];
      late Ref<int> count;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          watchEffect(() {
            count.value;
            onWatcherCleanup(() => log.add('a'));
            onWatcherCleanup(() => log.add('b'));
            onWatcherCleanup(() => log.add('c'));
          });
        }),
      );

      count.value = 1;
      expect(log, ['a', 'b', 'c']);
    });

    testWidgets('reads inside a cleanup are not tracked', (tester) async {
      var runs = 0;
      late Ref<int> count;
      late Ref<int> other;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          other = ref(0);
          watchEffect(() {
            count.value;
            runs++;
            onWatcherCleanup(() => other.value);
          });
        }),
      );

      // Trigger a re-run so the cleanup (which reads `other`) executes
      // while the effect is active.
      count.value = 1;
      expect(runs, 2);

      other.value = 1;
      other.value = 2;
      expect(runs, 2);
    });

    testWidgets('nested watchEffects register with the innermost effect', (
      tester,
    ) async {
      final log = <String>[];
      late Ref<int> outer;
      late Ref<int> inner;

      await tester.pumpWidget(
        host(() {
          outer = ref(0);
          inner = ref(0);
          watchEffect(() {
            final o = outer.value;
            onWatcherCleanup(() => log.add('outer-cleanup:$o'));
            watchEffect(() {
              final i = inner.value;
              onWatcherCleanup(() => log.add('inner-cleanup:$o/$i'));
            });
          });
        }),
      );

      // Only the inner effect re-runs, so only its cleanup runs.
      inner.value = 1;
      expect(log, ['inner-cleanup:0/0']);

      log.clear();
      await tester.pumpWidget(const SizedBox());
      expect(log, containsAll(['inner-cleanup:0/1', 'outer-cleanup:0']));
      expect(log, hasLength(2));
      expect(outer.value, 0);
    });

    testWidgets('a throwing cleanup is reported and does not block others', (
      tester,
    ) async {
      final log = <String>[];
      late Ref<int> count;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          watchEffect(() {
            final value = count.value;
            log.add('run:$value');
            onWatcherCleanup(() => throw StateError('boom'));
            onWatcherCleanup(() => log.add('cleanup:$value'));
          });
        }),
      );

      count.value = 1;
      expect(log, ['run:0', 'cleanup:0', 'run:1']);
      expect(tester.takeException(), isA<StateError>());

      // The effect keeps reacting after a failed cleanup.
      count.value = 2;
      expect(log, ['run:0', 'cleanup:0', 'run:1', 'cleanup:1', 'run:2']);
      expect(tester.takeException(), isA<StateError>());

      // Unmount-time cleanups are reported the same way.
      await tester.pumpWidget(const SizedBox());
      expect(log.last, 'cleanup:2');
      expect(tester.takeException(), isA<StateError>());
    });

    testWidgets('cleanups registered before the callback throws still run', (
      tester,
    ) async {
      final log = <String>[];
      late Ref<int> count;
      late void Function() stop;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          stop = watchEffect(() {
            final value = count.value;
            onWatcherCleanup(() => log.add('cleanup:$value'));
            if (value == 1) throw StateError('run failed');
          });
        }),
      );

      expect(() => count.value = 1, throwsStateError);
      expect(log, ['cleanup:0']);

      stop();
      expect(log, ['cleanup:0', 'cleanup:1']);
    });

    test('throws an AssertionError outside of a watchEffect', () {
      expect(() => onWatcherCleanup(() {}), throwsA(isA<AssertionError>()));
    });

    testWidgets('throws an AssertionError when called directly in setup', (
      tester,
    ) async {
      Object? error;

      await tester.pumpWidget(
        host(() {
          try {
            onWatcherCleanup(() {});
          } on AssertionError catch (e) {
            error = e;
          }
        }),
      );

      expect(error, isA<AssertionError>());
    });

    testWidgets('throws an AssertionError inside a watch() callback', (
      tester,
    ) async {
      final errors = <Object>[];
      late Ref<int> count;

      await tester.pumpWidget(
        host(() {
          count = ref(0);
          watchEffect(() {
            // A watch() nested in a watchEffect must not leak its
            // callback's registrations into the outer watchEffect.
            watch(() => count.value, (_, _) {
              try {
                onWatcherCleanup(() {});
              } on AssertionError catch (e) {
                errors.add(e);
              }
            }, immediate: true);
          });
        }),
      );

      expect(errors, hasLength(1));
      expect(errors.single, isA<AssertionError>());
    });

    testWidgets('throws an AssertionError after an await', (tester) async {
      Object? error;

      await tester.pumpWidget(
        host(() {
          watchEffect(() {
            () async {
              await Future<void>.value();
              try {
                onWatcherCleanup(() {});
              } on AssertionError catch (e) {
                error = e;
              }
            }();
          });
        }),
      );
      await tester.pump();

      expect(error, isA<AssertionError>());
    });
  });
}

// Test harness widgets

class WatchTestHarness extends CompositionWidget {
  const WatchTestHarness({
    required this.onValue,
    required this.onCountRef,
    super.key,
  });

  final void Function(String value) onValue;
  final void Function(Ref<int> ref) onCountRef;

  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);

    // Expose the ref to the test
    onCountRef(count);

    // Test watch with immediate: true
    watch(
      () => count.value,
      (newValue, oldValue) {
        onValue('new:$newValue old:${oldValue ?? 'null'}');
      },
      immediate: true,
    );

    return (context) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Count: ${count.value}'),
            ElevatedButton(
              onPressed: () => count.value++,
              child: const Text('Increment'),
            ),
          ],
        ),
      ),
    );
  }
}

class WatchEffectTestHarness extends CompositionWidget {
  const WatchEffectTestHarness({
    required this.onSample,
    required this.onCountRef,
    super.key,
  });

  final void Function(int sample) onSample;
  final void Function(Ref<int> ref) onCountRef;

  @override
  Widget Function(BuildContext) setup() {
    final count = ref(0);

    // Expose the ref to the test
    onCountRef(count);

    // Test watchEffect
    watchEffect(() {
      onSample(count.value);
    });

    return (context) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Count: ${count.value}'),
            ElevatedButton(
              onPressed: () => count.value = 3,
              child: const Text('Set to 3'),
            ),
          ],
        ),
      ),
    );
  }
}
