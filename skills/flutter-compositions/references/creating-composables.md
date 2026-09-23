# Creating composables

A composable is a plain top-level function, **named `use*`**, that calls
composition APIs and returns reactive values plus functions. It inherits the
caller's setup context, so it can only be called from `setup()` or from another
composable, and it must be called unconditionally.

## Conventions

- **Return a record.** Put the reactive values first and the actions after them:
  `(ReadonlyRef<T> value, void Function() action)`. Use a small class instead when
  there are many members.
- **Expose read-only refs** (`ReadonlyRef<T>`) unless callers should write
  directly. Expose mutations as functions.
- **Accept reactive inputs as getters or refs** (`T Function()` or
  `ReadonlyRef<T>`), not plain values. Plain values are frozen at setup time.
- **Clean up** everything you create: timers, subscriptions, and controllers, in
  `onUnmounted`, or by using the `use*` and `manage*` helpers.
- **No `BuildContext` parameters.** Use `useContextRef` or `useContext` inside the
  composable.
- **Derive with `computed`.** Use `watch` only for effects.

## Example: counter with bounds

```dart
(ReadonlyRef<int> count, void Function() inc, void Function() dec) useCounter({
  int initial = 0,
  int min = 0,
  int max = 10,
}) {
  final count = ref(initial);
  void inc() { if (count.value < max) count.value++; }
  void dec() { if (count.value > min) count.value--; }
  return (count, inc, dec);
}
```

## Example: reactive input (getter parameter)

```dart
(ReadonlyRef<List<T>> page, ReadonlyRef<int> pageCount) usePagination<T>(
  ReadonlyRef<List<T>> source,
  int Function() pageSize,     // getter, so a prop can drive it
  ReadonlyRef<int> pageIndex,
) {
  final pageCount = computed(() => (source.value.length / pageSize()).ceil());
  final page = computed(() {
    final size = pageSize();
    final start = pageIndex.value * size;
    return source.value.skip(start).take(size).toList();
  });
  return (page, pageCount);
}

// in setup():
final props = widget();
final index = ref(0);
final (page, pages) = usePagination(items, () => props.value.pageSize, index);
```

## Example: debounced value with cleanup

```dart
import 'dart:async';

ReadonlyRef<T> useDebounced<T>(ReadonlyRef<T> source, Duration delay) {
  final debounced = ref(source.raw);
  Timer? timer;
  watch(() => source.value, (next, _) {
    timer?.cancel();
    timer = Timer(delay, () => debounced.value = next);
  });
  onUnmounted(() => timer?.cancel());
  return debounced;
}

// usage
final (controller, query, _) = useTextEditingController();
final debouncedQuery = useDebounced(query, const Duration(milliseconds: 300));
final (results, _) = useAsyncData<List<Hit>, String>(
  (q) => api.search(q),
  watch: () => debouncedQuery.value,
);
```

## Example: wrapping a third-party ChangeNotifier or controller

```dart
(VideoPlayerController, ReadonlyRef<VideoPlayerValue>) useVideoPlayer(Uri url) {
  final ctrl = useController(() => VideoPlayerController.networkUrl(url));
  final value = computed(() => ctrl.value.value);   // re-evaluates on notify
  onMounted(() => ctrl.raw.initialize());
  return (ctrl.raw, value);
}
```

`useController` takes care of `dispose()`, reactive notification, and hot-reload
preservation for any `ChangeNotifier`.

## Example: context-derived value

```dart
ReadonlyRef<bool> useIsWide([double breakpoint = 600]) {
  final width = useContextRef((ctx) => MediaQuery.sizeOf(ctx).width);
  return computed(() => width.value >= breakpoint);
}
```

Callers must read the result in the builder or in a computed, never eagerly in setup.

## Example: service from DI plus local state

```dart
(ReadonlyRef<User?> user, Future<void> Function(String, String) login, void Function() logout)
    useAuth() {
  final auth = inject(authServiceKey);
  final (_, user) = manageValueListenable(auth.currentUser); // ValueNotifier<User?>
  return (user, auth.login, auth.logout);
}
```

## Testing

Pure composables that only use `ref` and `computed` can be called directly in a
`test()`. Anything that uses `watch`, `watchEffect`, `on*`, `provide`, `inject`, or
the `use*`/`manage*` helpers needs a setup context, so mount it in a
`CompositionBuilder`. See testing.md.
