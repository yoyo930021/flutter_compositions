# Testing

Use `flutter_test`. There is no special test utility package. There are two rules
to keep in mind:

1. `ref`, `computed`, `writableComputed`, `untracked`, and `customRef` work
   **anywhere**, including plain `test()`.
2. `watch`, `watchEffect`, `onMounted`, `onUnmounted`, `onBuild`, `provide`,
   `inject`, `widget()`, and every `use*`/`manage*` helper **need a setup
   context**. Calling them in a plain `test()` fails an assertion. Run them inside a
   `CompositionBuilder` in a `testWidgets`.

## Pure reactive logic

```dart
test('computed tracks refs', () {
  final first = ref('John');
  final last = ref('Doe');
  final full = computed(() => '${first.value} ${last.value}');
  expect(full.value, 'John Doe');
  first.value = 'Jane';
  expect(full.value, 'Jane Doe');          // synchronous, no pump needed
});
```

## Composables: the capture harness

Mount the composable in a `CompositionBuilder` and capture its results with `late`
variables:

```dart
testWidgets('useCounter clamps at max', (tester) async {
  late ReadonlyRef<int> count;
  late void Function() inc;

  await tester.pumpWidget(CompositionBuilder(
    setup: () {
      final (c, i, _) = useCounter(max: 2);
      count = c;
      inc = i;
      return (context) => const SizedBox();
    },
  ));

  inc(); inc(); inc();
  expect(count.value, 2);
});
```

For watchers, the callback runs synchronously on the write. UI changes need a
`pump`:

```dart
testWidgets('watch fires on change only', (tester) async {
  late Ref<int> source;
  final seen = <(int, int?)>[];

  await tester.pumpWidget(CompositionBuilder(
    setup: () {
      source = ref(0);
      watch(() => source.value, (n, o) => seen.add((n, o)));
      return (context) => Text('${source.value}', textDirection: TextDirection.ltr);
    },
  ));

  source.value = 1;
  expect(seen, [(1, 0)]);
  await tester.pump();                      // rebuild the widget
  expect(find.text('1'), findsOneWidget);
});
```

## Widgets and reactive props

```dart
testWidgets('updates when props change', (tester) async {
  await tester.pumpWidget(const MaterialApp(home: Greeting(name: 'Alice')));
  expect(find.text('Hello, Alice!'), findsOneWidget);

  await tester.pumpWidget(const MaterialApp(home: Greeting(name: 'Bob')));
  expect(find.text('Hello, Bob!'), findsOneWidget);   // same frame
});

testWidgets('button increments', (tester) async {
  await tester.pumpWidget(const MaterialApp(home: CounterPage()));
  await tester.tap(find.byIcon(Icons.add));
  await tester.pump();
  expect(find.text('1'), findsOneWidget);
});
```

## Lifecycle

```dart
testWidgets('mount/unmount hooks', (tester) async {
  var mounted = 0, unmounted = 0;
  await tester.pumpWidget(CompositionBuilder(setup: () {
    onMounted(() => mounted++);
    onUnmounted(() => unmounted++);
    return (context) => const SizedBox();
  }));
  expect(mounted, 1);                        // post-frame of the first pump

  await tester.pumpWidget(const SizedBox()); // unmount
  expect(unmounted, 1);
});
```

## Async: control completion with a Completer

```dart
testWidgets('useFuture shows loading then data', (tester) async {
  final completer = Completer<String>();
  await tester.pumpWidget(MaterialApp(home: CompositionBuilder(setup: () {
    final data = useFuture(() => completer.future);
    return (context) => switch (data.value) {
      AsyncData(:final value) => Text(value),
      AsyncError(:final errorValue) => Text('error $errorValue'),
      AsyncLoading() || AsyncIdle() => const CircularProgressIndicator(),
    };
  })));

  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  completer.complete('done');
  await tester.pump();                        // deliver the future, then rebuild
  expect(find.text('done'), findsOneWidget);
});
```

`useAsyncData` starts in `AsyncIdle` and fetches in `onMounted`, after the first
frame. Pump once more before you expect `AsyncLoading`.

## Mocking with provide/inject

Override services by providing a fake above the widget under test:

```dart
const apiKey = InjectionKey<Api>('app.api');   // the same key the app uses

testWidgets('profile shows user', (tester) async {
  final fake = FakeApi(user: const User(name: 'Alice'));
  await tester.pumpWidget(MaterialApp(
    home: CompositionBuilder(setup: () {
      provide(apiKey, fake);                   // provide(key, value): the key is required
      return (context) => const ProfilePage();
    }),
  ));
  await tester.pumpAndSettle();
  expect(find.text('Alice'), findsOneWidget);
});
```

Mocks from `mocktail` or `mockito` work the same way. Provide the mock instance
under the real key.

## Hot reload behavior (advanced)

```dart
Future<void> simulateHotReload(WidgetTester tester) async {
  unawaited(tester.binding.reassembleApplication()); // do not await, it deadlocks
  await tester.pump();
}
```

After this call, `ref` values are preserved by position, and `setup()` has re-run.

## Checklist

- Pump after state changes before you assert on the UI. Refs and computeds can be
  asserted immediately.
- Unmount (`pumpWidget(const SizedBox())`) to verify cleanup such as disposed
  controllers and cancelled timers.
- Prefer `Completer` over real delays for async.
- Text widgets outside `MaterialApp` need `textDirection:`, or wrap them in
  `Directionality`.
