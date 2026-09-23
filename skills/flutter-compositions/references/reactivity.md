# Reactivity primitives

All of these are exported from `package:flutter_compositions/flutter_compositions.dart`.

## Type hierarchy

```
ReadonlyRef<T>            T get value (tracked); T get raw (untracked)
├─ WritableRef<T>         + set value(T)
│  ├─ Ref<T>              returned by ref()
│  ├─ WritableComputedRef<T>  the concrete type behind writableComputed()
│  └─ CustomRef<T>        returned by customRef(); + trigger()
├─ ComputedRef<T>         concrete type behind computed() and widget()
└─ ReadonlyCustomRef<T>   read-only custom ref; + trigger()
```

Declare parameters and return types with the interfaces (`ReadonlyRef<T>` or
`WritableRef<T>`). That way a caller can pass a `Ref`, a computed, or a custom ref
interchangeably.

## ref

```dart
Ref<T> ref<T>(T initialValue, {String? debugLabel});
```

```dart
final count = ref(0);
final user = ref<User?>(null);      // pass an explicit type for nullable or union values
count.value++;                      // write -> notifies
print(count.raw);                   // read without tracking
```

- Inside `setup()`, a ref is registered by **position** so its value survives hot
  reload. If the type at a position changes, the ref falls back to the new initial
  value.
- Outside `setup()`, for example in a plain unit test, `ref` still works. It just
  has no hot-reload tracking.
- A write notifies unless the new value is `identical` to the old one. The check is
  identity, not `==`, so assigning a new object with equal contents still notifies.
  Computed values propagate by identity as well. If you need `==` semantics, guard
  the write yourself: `if (v != r.value) r.value = v;`.

## computed

```dart
ReadonlyRef<T> computed<T>(T Function() getter);
```

```dart
final doubled = computed(() => count.value * 2);
final visible = computed(() => todos.value.where((t) => !t.done).toList());
```

- Lazy and cached. It recomputes only when a dependency changes and someone reads it.
- Keep the getter pure, with no side effects.
- Returns `ReadonlyRef<T>`, which has no setter.

## writableComputed

```dart
WritableRef<T> writableComputed<T>({
  required T Function() get,
  required void Function(T value) set,
});
```

```dart
final celsius = ref(0.0);
final fahrenheit = writableComputed(
  get: () => celsius.value * 9 / 5 + 32,
  set: (f) => celsius.value = (f - 32) * 5 / 9,
);
fahrenheit.value = 212; // celsius.value == 100
```

This is useful for two-way bindings, such as mapping a form field onto one field of
an immutable model:

```dart
final form = ref(const Profile(name: '', age: 0));
final name = writableComputed(
  get: () => form.value.name,
  set: (v) => form.value = form.value.copyWith(name: v),
);
```

## watch

```dart
void Function() watch<T>(
  T Function() source,
  void Function(T newValue, T? oldValue) callback, {
  bool immediate = false,
});
```

```dart
watch(() => props.value.userId, (id, prev) => analytics.track('user', id));

// Several sources: return a record
watch(() => (page.value, filter.value), (next, prev) {
  final (p, f) = next;
  load(p, f);
});

// Run once right away as well (oldValue == null on that first call)
watch(() => query.value, (q, _) => search(q), immediate: true);

// Stop early (it is otherwise auto-disposed on unmount)
final stop = watch(() => x.value, (_, __) {});
stop();
```

- **Must be called inside `setup()`**, or inside a composable called from setup. It
  asserts otherwise.
- `source` is tracked. The `callback` runs **untracked**, so refs you read or write
  inside it do not become dependencies.
- The source runs immediately when the watcher is created, which happens during setup.
- There are **no** `deep` or `flush` options. To react to nested data, return the
  nested field from `source`, or rely on immutable replacement.
- Use `watch` only for side effects. For derived values, use `computed`.

## watchEffect

```dart
void Function() watchEffect(void Function() callback);
```

```dart
watchEffect(() {
  debugPrint('count=${count.value}, name=${name.value}'); // tracks both
});
```

- Runs immediately, then again whenever anything it read changes. It must be called
  inside `setup()`.
- **Reads inside the callback are tracked.** If it writes a ref that it also reads,
  it can loop. Use `untracked` or `.raw` for reads that must not subscribe.

### onWatcherCleanup

```dart
void onWatcherCleanup(void Function() cleanup);
```

Registers a cleanup for the **currently running `watchEffect` callback**, mirroring
Vue 3.5's `onWatcherCleanup()`. Call it synchronously inside the callback:

```dart
watchEffect(() {
  final id = userId.value;
  final sub = api.subscribe(id);
  onWatcherCleanup(() => sub.cancel());
});
```

- The cleanup runs **right before the effect re-runs** (because a tracked
  dependency changed) and **when the effect stops** — via the stop function
  `watchEffect` returns, or when the owning `effectScope` is disposed on unmount.
- You can register **multiple cleanups per run**; they run in **registration
  order**, each **at most once**.
- Cleanups run **untracked**, so refs read inside them are never added as
  dependencies.
- If a cleanup throws, the error is reported via `FlutterError.reportError` (not
  rethrown) — the remaining cleanups, and the next run, still happen.
- It is **`watchEffect`-only**. It has no effect when called from a `watch()`
  callback (a nested `watch()` inside a running `watchEffect` does not register
  with the outer effect), and it asserts in debug mode if called with no
  `watchEffect` callback currently running — for example directly in `setup()`,
  or after an `await`. Use `onUnmounted()` for those cases instead.
- Nested `watchEffect` calls register with the innermost currently-running effect.

## untracked and .raw

```dart
T untracked<T>(T Function() callback);
```

```dart
final total = computed(() {
  final qty = quantity.value;                 // tracked
  final rate = untracked(() => taxRate.value); // not tracked
  return qty * rate;
});

ListView(controller: scroll.raw);             // .raw is the one-ref shorthand for untracked
```

## customRef and ReadonlyCustomRef

```dart
CustomRef<T> customRef<T>({
  required T Function(void Function() track) getter,
  required void Function(T value, void Function() trigger) setter,
});

ReadonlyCustomRef<T>({required T Function(void Function() track) getter});
// Both expose: value, raw, trigger()
```

Use them when you need to control when dependents update, for example to debounce
or to wrap external mutable state.

```dart
import 'dart:async';

CustomRef<String> useDebouncedRef(String initial, Duration delay) {
  var inner = initial;
  Timer? timer;
  onUnmounted(() => timer?.cancel());

  return customRef<String>(
    getter: (track) {
      track();
      return inner;
    },
    setter: (value, trigger) {
      inner = value;
      timer?.cancel();
      timer = Timer(delay, trigger); // notify only after the pause
    },
  );
}
```

Wrapping an external mutable object:

```dart
final cart = ShoppingCart();               // mutable, not reactive
final cartRef = ReadonlyCustomRef<ShoppingCart>(getter: (track) {
  track();
  return cart;
});
void addItem(Item i) {
  cart.add(i);
  cartRef.trigger();                       // tell dependents that it changed
}
```

For a `Listenable`, prefer `manageListenable` (see composables.md), which calls
`trigger()` for you.

## Shallow reactivity

Only assignment to `.value` notifies. Methods that mutate in place do nothing
reactive.

```dart
final items = ref(<int>[1, 2]);
final map = ref(<String, int>{});
final user = ref(const User(name: 'A'));

items.value = [...items.value, 3];                     // add
items.value = items.value.where((i) => i != 2).toList(); // remove
items.value = [for (final i in items.value) i == 1 ? 10 : i]; // update
map.value = {...map.value, 'k': 1};
user.value = user.value.copyWith(name: 'B');
```

These are flagged by `flutter_compositions_shallow_reactivity`: `ref.value.add/
remove/clear/sort/...`, `ref.value[i] = x`, and `ref.value.field = x`. If you must
mutate, as with a large mutable model, call `trigger()` on a `customRef` or
`ReadonlyCustomRef`. Alternatively, reassign the same instance after cloning.

## Update timing

- Writes propagate synchronously. `computed` values are up to date on the next
  read, and `watch`/`watchEffect` callbacks run right after the write.
- A builder re-run marks its element dirty. The widget tree updates on the next
  frame, so call `await tester.pump()` in tests.

## hotReloadableContainer (advanced)

```dart
T hotReloadableContainer<T>(T Function() createFn, {String? debugLabel});
```

This keeps a non-ref object, such as a controller, alive across hot reloads by
position. `useController` and `useTextEditingController` use it internally. You
rarely need it directly.
