import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('immediate execution resolves into state', (tester) async {
    final completer = Completer<String>();
    late Ref<String> state;
    late ReadonlyRef<bool> isReady;
    late ReadonlyRef<bool> isLoading;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, ready, loading, _, _) = useAsyncState(
            () => completer.future,
            'initial',
          );
          state = s;
          isReady = ready;
          isLoading = loading;
          return (context) => const SizedBox();
        },
      ),
    );

    // Completer 尚未完成：loading 窗口是確定性的
    expect(state.value, 'initial');
    expect(isLoading.value, isTrue);
    expect(isReady.value, isFalse);

    completer.complete('loaded');
    await tester.pump();

    expect(state.value, 'loaded');
    expect(isReady.value, isTrue);
    expect(isLoading.value, isFalse);
  });

  testWidgets('immediate: false waits for execute()', (tester) async {
    late Ref<int> state;
    late Future<int?> Function() execute;
    var started = 0;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () async {
              started++;
              return 7;
            },
            0,
            immediate: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump();
    expect(started, 0);
    expect(state.value, 0);

    final result = await execute();
    expect(result, 7);
    expect(state.value, 7);
    expect(started, 1);
  });

  testWidgets('error is captured and onError fires', (tester) async {
    late ReadonlyRef<Object?> error;
    late ReadonlyRef<bool> isReady;
    Object? callbackError;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (_, ready, _, err, _) = useAsyncState<int>(
            () async => throw StateError('boom'),
            0,
            onError: (e, s) => callbackError = e,
          );
          error = err;
          isReady = ready;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump();
    expect(error.value, isA<StateError>());
    expect(callbackError, isA<StateError>());
    expect(isReady.value, isFalse);
  });

  testWidgets('throwError: true rethrows from execute()', (tester) async {
    late Future<int?> Function() execute;
    late ReadonlyRef<Object?> error;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (_, _, _, err, exec) = useAsyncState<int>(
            () async => throw StateError('boom'),
            0,
            immediate: false,
            throwError: true,
          );
          error = err;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    await expectLater(execute(), throwsA(isA<StateError>()));
    expect(error.value, isA<StateError>()); // rethrow 前仍寫入 error ref
  });

  testWidgets('resetOnExecute resets state; false keeps previous value', (
    tester,
  ) async {
    final gate = <Completer<String>>[];
    late Ref<String> state;
    late Future<String?> Function() execute;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () {
              final completer = Completer<String>();
              gate.add(completer);
              return completer.future;
            },
            'initial',
            immediate: false,
            resetOnExecute: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    unawaited(execute());
    gate[0].complete('first');
    await tester.pump();
    expect(state.value, 'first');

    unawaited(execute());
    await tester.pump();
    expect(state.value, 'first'); // resetOnExecute: false -> 保留舊值

    gate[1].complete('second');
    await tester.pump();
    expect(state.value, 'second');
  });

  testWidgets('resetOnExecute (default) resets state on new execution', (
    tester,
  ) async {
    final gate = <Completer<String>>[];
    late Ref<String> state;
    late Future<String?> Function() execute;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () {
              final completer = Completer<String>();
              gate.add(completer);
              return completer.future;
            },
            'initial',
            immediate: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    unawaited(execute());
    gate[0].complete('first');
    await tester.pump();
    expect(state.value, 'first');

    unawaited(execute());
    await tester.pump();
    expect(state.value, 'initial'); // 預設 resetOnExecute: true → 重設

    gate[1].complete('second');
    await tester.pump();
    expect(state.value, 'second');
  });

  testWidgets('latest execute wins over stale completions', (tester) async {
    final gate = <Completer<int>>[];
    late Ref<int> state;
    late Future<int?> Function() execute;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () {
              final completer = Completer<int>();
              gate.add(completer);
              return completer.future;
            },
            0,
            immediate: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    unawaited(execute());
    unawaited(execute());
    gate[1].complete(2); // 較新的先完成
    await tester.pump();
    expect(state.value, 2);

    gate[0].complete(1); // 過期結果
    await tester.pump();
    expect(state.value, 2); // 不得被過期結果覆蓋
  });
}
