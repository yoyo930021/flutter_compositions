# Async data

`setup()` is synchronous. Async work always goes through one of these composables,
or through `onMounted`.

## Choosing

| Situation | Use |
|-----------|-----|
| Load once, render loading, error, and data by pattern matching | `useFuture` |
| Refetch automatically when a reactive value (id, query, page) changes, plus manual refresh | `useAsyncData` |
| Separate `state`, `isLoading`, and `error` refs, an initial value, `execute()` on demand (submit buttons, pull-to-refresh), callbacks | `useAsyncState` |
| A `Stream` | `useStream` |
| A local event bus / broadcast stream you push into | `useStreamController` |

## AsyncValue<T>

This is a sealed class, so `switch` over it exhaustively.

```dart
sealed class AsyncValue<T>
  AsyncIdle<T>()                          // not started
  AsyncLoading<T>()                       // in flight
  AsyncData<T>(T value)                   // field: value
  AsyncError<T>(Object errorValue, [StackTrace? stackTrace]) // fields: errorValue, stackTrace

// Factories: AsyncValue.idle(), .loading(), .data(v), .error(e, [st])
// Getters:   isIdle, isLoading, isData, isError, isSettled (data or error),
//            dataOrNull, errorOrNull, stackTraceOrNull
// Deprecated: hasData (true on error as well). Use isSettled or isData.
```

```dart
return (context) => switch (user.value) {
  AsyncIdle() || AsyncLoading() => const CircularProgressIndicator(),
  AsyncError(:final errorValue) => Text('Error: $errorValue'),
  AsyncData(:final value) => Text(value.name),
};
```

Note that the field is **`errorValue`**, not `error`, and the data field is `value`.

## useFuture

```dart
Ref<AsyncValue<T>> useFuture<T>(Future<T> Function() future);
```

- Starts **immediately during setup**. The initial state is `AsyncLoading`, never
  `AsyncIdle`.
- Runs exactly once. It does not refetch on its own. Use `useAsyncData` for
  refetching, or use `useAsyncState` for `execute()`.
- The returned ref is writable, so you can set it manually if you need to.

```dart
final props = widget();
final user = useFuture(() => api.fetchUser(props.value.id)); // uses the initial id only
```

The future closure runs once, so it only ever sees the props it had at that moment. For a
reactive id, use `useAsyncData`.

## useAsyncData

```dart
(ReadonlyRef<AsyncValue<T>> status, void Function() refresh) useAsyncData<T, W>(
  Future<T> Function(W watchValue) future, {
  W Function()? watch,
});
```

```dart
final props = widget();
final (status, refresh) = useAsyncData<User, String>(
  (id) => api.fetchUser(id),
  watch: () => props.value.userId,       // refetches when userId changes
);
final user = computed(() => status.value.dataOrNull);
final loading = computed(() => status.value.isLoading);

// No watch: W must be void (or nullable)
final (items, reload) = useAsyncData<List<Item>, void>((_) => api.items());
```

- The initial state is **`AsyncIdle`**. The first fetch starts in `onMounted`, after
  the first frame, so render the idle case too, typically the same way as loading.
- A refetch happens whenever the `watch` value changes (`!=`), and on every
  `refresh()` call.
- Concurrency is **latest-wins**: results of superseded requests are discarded.
- Every run sets the state to `AsyncLoading` first. Previous data is not kept during
  a refetch. If you want to keep it on screen, cache the last data in a `ref`
  yourself.

## useAsyncState

```dart
(
  Ref<T> state,
  ReadonlyRef<bool> isReady,
  ReadonlyRef<bool> isLoading,
  ReadonlyRef<Object?> error,
  Future<T?> Function() execute,
) useAsyncState<T>(
  Future<T> Function() future,
  T initialState, {
  bool immediate = true,        // run once during setup
  bool resetOnExecute = true,   // reset state to initialState when a run starts
  bool throwError = false,      // rethrow from execute() as well as setting error
  void Function(T data)? onSuccess,
  void Function(Object error, StackTrace stackTrace)? onError,
});
```

```dart
final (todos, ready, loading, error, reload) = useAsyncState(
  () => api.fetchTodos(),
  const <Todo>[],
  resetOnExecute: false,         // keep the old list visible while reloading
);

return (context) => RefreshIndicator(
  onRefresh: reload,             // Future<T?> Function() fits a Future<void> callback
  child: loading.value && !ready.value
      ? const Center(child: CircularProgressIndicator())
      : TodoListView(todos: todos.value),
);
```

For a submit action, use `immediate: false` and call `await execute()` from the
handler. `execute()` resolves to the result, or to `null` on failure unless
`throwError` is set. With `throwError: true`, also use `immediate: false`,
otherwise the unawaited initial run surfaces an unhandled error. Runs are
latest-wins for the shared refs, but `onSuccess` and `onError` fire for every run.

## useStream and useStreamController

```dart
Ref<T> useStream<T>(
  Stream<T> stream, {
  required T initialValue,
  void Function(Object error, StackTrace stackTrace)? onError,
});

(StreamController<T>, Ref<T>) useStreamController<T>({required T initialValue});
```

```dart
final position = useStream<Position?>(geo.positions, initialValue: null);
final lastError = ref<Object?>(null);
final ticks = useStream(
  Stream.periodic(const Duration(seconds: 1), (i) => i),
  initialValue: 0,
  onError: (e, _) => lastError.value = e,
);

final (bus, latest) = useStreamController<int>(initialValue: 0); // broadcast
void bump() => bus.add(latest.value + 1);
```

The parameter is **`initialValue`**, and it is required. There is no `initialData`.
The subscription is cancelled on unmount, and the controller from
`useStreamController` is closed on unmount. The stream is subscribed once, with the
instance passed during setup.

## Hand-rolled async with onMounted

```dart
final data = ref<String?>(null);
final ctx = useContext();
onMounted(() async {
  data.value = await api.load();
  final c = ctx.value;
  if (c != null && c.mounted) ScaffoldMessenger.of(c).showSnackBar(...);
});
```

Prefer the composables above. They handle races (latest-wins) and error state for
you.

## Deprecated

`useAsyncValue(statusRef)` returns `(data, error, loading, isSettled)`. It is
deprecated and slated for removal in 0.3.0. Instead, use `useAsyncState`, or
derive refs with `computed(() => status.value.dataOrNull)` and similar, or
pattern-match on the `AsyncValue`.
