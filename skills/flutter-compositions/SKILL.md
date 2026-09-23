---
name: flutter-compositions
description: Write, review, and debug Flutter code that uses the flutter_compositions package (Vue 3 Composition API style reactivity on alien_signals). Use when code involves CompositionWidget, CompositionBuilder, ComputedBuilder, setup(), widget() props, ref/computed/writableComputed/watch/watchEffect/customRef, use* composables (useScrollController, useTextEditingController, useAnimationController, useFuture, useAsyncData, useAsyncState, useStream, useTheme, useContextRef...), onMounted/onUnmounted/onBuild, provide/inject with InjectionKey; when migrating a StatefulWidget to flutter_compositions; when writing tests for composables; or when fixing flutter_compositions_lints warnings (flutter_compositions_* diagnostics).
license: MIT
---

# Flutter Compositions

`flutter_compositions` brings Vue 3's Composition API to Flutter. State lives in
signals (`alien_signals`), and a widget describes itself with a `setup()` function
instead of a `State` class.

```dart
import 'package:flutter_compositions/flutter_compositions.dart';
```

## Mental model

1. **`setup()` runs once per element**, lazily on its first build. It creates the
   state (`ref`, `computed`, composables, watchers, lifecycle hooks) and **returns
   a builder** `(BuildContext) => Widget`.
2. **The builder is a reactive effect.** Every `.value` read inside it is tracked.
   When a tracked ref changes, only this widget's builder re-runs and the element is
   marked dirty. There is no `setState`.
3. **Props are a signal.** When the parent rebuilds with new constructor args, the
   `widget()` ref updates, and anything that read `props.value` recomputes. The
   widget's fields captured directly in `setup()` are frozen at their initial values.
4. **Everything created in `setup()` is disposed on unmount**, including effects,
   watchers, and controllers from `use*` helpers.
5. **Reactivity is shallow.** Only assigning `.value` notifies subscribers. Mutating
   the object that `.value` holds notifies nobody.

`CompositionWidget` extends `StatelessWidget` with a custom `Element`, so give it
`const` constructors and `final` fields just like any stateless widget.

## Hard rules for `setup()`

| # | Rule | Why |
|---|------|-----|
| 1 | **Synchronous.** Return type is `Widget Function(BuildContext)`, never `async`. Start async work with `onMounted`, `useFuture`, `useAsyncData`, or `useAsyncState`. | Setup must return the builder immediately. |
| 2 | **No conditional or looped composition calls.** Call `ref`, `computed`, `watch`, `use*`, `provide`, `inject`, and `on*` unconditionally at the top level, in the same order on every run. | Hot reload restores state by call position. |
| 3 | **No `BuildContext` in setup.** Read context in the builder, or use `useContextRef`, `useTheme`, `useMediaQuery`, or `useContext`. | There is no context yet while setup runs. |
| 4 | **Props go through `widget()`.** `final props = widget();` then `props.value.field`. | Direct field reads are not reactive. |
| 5 | **Keep the builder pure.** The only statements allowed in a block-bodied builder are props destructuring (`final MyWidget(:a, :b) = props.value;`) and `return`. Put derivations in `computed`. Collection-`if` and ternaries inside the returned widget expression are fine. | Keeps render cheap and logic testable. |
| 6 | **Pass controllers with `.raw`** (`controller: scroll.raw`). | `.value` makes the builder rebuild on every scroll or keystroke. |
| 7 | **Replace, don't mutate.** Write `items.value = [...items.value, x]`, not `items.value.add(x)`. | Reactivity is shallow. |
| 8 | **Derive with `computed`, not `watch`.** Use `watch` and `watchEffect` only for side effects such as I/O, navigation, logging, or imperative controller calls. | A computed is cached, lazy, and glitch-free. |
| 9 | **Create controllers with `use*` helpers** (`useScrollController`, `useController(() => TabController(...))`, and so on). If you create one manually, dispose it in `onUnmounted`. | Automatic disposal, reactive tracking, and state kept across hot reload. |

Rules 1, 2, 4, 5, 6, 7, and 9 are enforced by `flutter_compositions_lints`. See
[references/lints.md](references/lints.md).

## Which API do I use?

| Need | Use |
|------|-----|
| Mutable local state | `ref(initial)` returns `Ref<T>` |
| Derived value | `computed(() => ...)` returns `ReadonlyRef<T>` |
| Derived value that can also be written (two-way binding) | `writableComputed(get: ..., set: ...)` |
| Side effect when a specific value changes (old and new values) | `watch(() => src, (next, prev) {...}, immediate: false)` |
| Side effect that tracks everything it reads | `watchEffect(() {...})` |
| Undo a `watchEffect` side effect before its next run / on stop | `onWatcherCleanup(() {...})` (`watchEffect` only) |
| Read without subscribing | `ref.raw` or `untracked(() => ...)` |
| Manual track/trigger (debounce, wrap external state) | `customRef(getter: ..., setter: ...)` |
| Reactive props | `widget()` (`CompositionWidget` only) |
| Reusable widget with props | `class X extends CompositionWidget` |
| Inline or one-off reactive UI, and tests | `CompositionBuilder(setup: () {...})` |
| Rebuild only a small subtree | `ComputedBuilder(builder: () => ...)` (the builder takes no context) |
| Run once after the first frame | `onMounted(() {...})` |
| Cleanup | `onUnmounted(() {...})` |
| Theme, MediaQuery, Locale, or any InheritedWidget as a ref | `useTheme()`, `useMediaQuery()`, `useMediaQueryInfo()`, `useLocale()`, `usePlatformBrightness()`, `useTextScale()`, `useContextRef(selector)` |
| Raw `BuildContext` for `Navigator`, `showDialog`, etc. | `useContext()` (null until first build) or the builder's `context` |
| Scroll, page, focus, or search controller | `useScrollController()`, `usePageController()`, `useFocusNode()`, `useSearchController()` |
| Text field | `final (controller, text, value) = useTextEditingController(text: '')` |
| Animation | `final (controller, animValue) = useAnimationController(duration: ...)` |
| Any other `ChangeNotifier` controller | `useController(() => TabController(...))` |
| Existing `Listenable`, `ChangeNotifier`, or `ValueListenable` | `manageListenable`, `manageChangeNotifier`, `manageValueListenable`, `manageAnimation` |
| One-shot future with pattern matching | `useFuture(() => api.load())` returns `Ref<AsyncValue<T>>` |
| Refetch when a value changes | `useAsyncData<T, W>((w) => ..., watch: () => ...)` |
| Separate state, isLoading, and error refs | `useAsyncState(() => ..., initialState)` |
| Stream | `useStream(stream, initialValue: ...)`, `useStreamController<T>(initialValue: ...)` |
| App lifecycle | `useAppLifecycleState()` |
| Share state down the tree | `provide(key, value)` / `inject(key)` with `InjectionKey<T>` |

## Canonical example

```dart
import 'package:flutter/material.dart';
import 'package:flutter_compositions/flutter_compositions.dart';

class TodoList extends CompositionWidget {
  const TodoList({super.key, required this.title, this.onDone});

  final String title;
  final VoidCallback? onDone;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();                       // reactive props
    final items = ref(<String>[]);                // local state
    final (input, text, _) = useTextEditingController();
    final scroll = useScrollController();         // auto-disposed

    final count = computed(() => items.value.length);
    final canAdd = computed(() => text.value.trim().isNotEmpty);
    final heading = computed(() => '${props.value.title} (${count.value})');

    void add() {
      items.value = [...items.value, text.value.trim()]; // replace, don't mutate
      text.value = '';
    }

    watch(() => count.value, (next, prev) {       // side effect only
      if (next >= 10) props.value.onDone?.call();
    });

    return (context) => Column(
      children: [
        Text(heading.value, style: Theme.of(context).textTheme.titleLarge),
        TextField(controller: input),              // plain controller from the tuple
        ElevatedButton(
          onPressed: canAdd.value ? add : null,
          child: const Text('Add'),
        ),
        Expanded(
          child: ListView(
            controller: scroll.raw,                // .raw, not .value
            children: [for (final item in items.value) ListTile(title: Text(item))],
          ),
        ),
      ],
    );
  }
}
```

## Common pitfalls

**Reading props directly** (`ensure_reactive_props`):

```dart
// ❌ frozen at the first value
final greeting = computed(() => 'Hi $name');
// ✅
final props = widget();
final greeting = computed(() => 'Hi ${props.value.name}');
```

**Mutating a collection** (`shallow_reactivity`):

```dart
// ❌ no update
items.value.add(x);
user.value.name = 'Bob';
// ✅ assign a new value
items.value = [...items.value, x];
user.value = user.value.copyWith(name: 'Bob');
```

**Logic inside the builder** (`no_logic_in_builder`):

```dart
// ❌
return (context) {
  final visible = items.value.where((i) => i.visible).toList();
  return ItemList(items: visible);
};
// ✅
final visible = computed(() => items.value.where((i) => i.visible).toList());
return (context) => ItemList(items: visible.value);
```

**`.value` on a controller in the builder** (`prefer_raw_controller`):

```dart
// ❌ rebuilds on every scroll tick
ListView(controller: scroll.value)
// ✅
ListView(controller: scroll.raw)
```

**Async setup** (`no_async_setup`):

```dart
// ❌
Future<Widget Function(BuildContext)> setup() async { ... }
// ✅
final user = useFuture(() => api.fetchUser());
return (context) => switch (user.value) {
  AsyncData(:final value) => Text(value.name),
  AsyncError(:final errorValue) => Text('$errorValue'),
  AsyncLoading() || AsyncIdle() => const CircularProgressIndicator(),
};
```

**Conditional composition** (`no_conditional_composition`):

```dart
// ❌
if (props.value.scrollable) { final c = useScrollController(); }
// ✅ always create it, then decide in the builder
final c = useScrollController();
```

**Subscribing to something that depends on a ref inside `watchEffect`**:

```dart
// ❌ leaks a subscription every time userId changes
watchEffect(() {
  api.subscribe(userId.value);
});
// ✅ register a cleanup, run before the next run and on stop
watchEffect(() {
  final sub = api.subscribe(userId.value);
  onWatcherCleanup(sub.cancel);
});
```

`onWatcherCleanup` only works synchronously inside a `watchEffect` callback: not
in a `watch()` callback, not after an `await`, and not directly in `setup()`. For
component-level cleanup (including inside `watch`), use `onUnmounted()` instead.

**Using `watch` to derive state**:

```dart
// ❌
final full = ref('');
watch(() => (first.value, last.value), (v, _) => full.value = '${v.$1} ${v.$2}');
// ✅
final full = computed(() => '${first.value} ${last.value}');
```

**Context in setup**:

```dart
// ❌ no context in setup, and Theme.of would never update
final color = Theme.of(context).primaryColor;
// ✅
final theme = useTheme();
final color = computed(() => theme.value.colorScheme.primary);
```

Context refs such as `useTheme()`, `useMediaQuery()`, and `useContextRef(...)` throw
a `StateError` if read before the first build. Read them in `computed` values that
the builder consumes, in the builder itself, or after mount. Never read them eagerly
in setup or in a `watch`/`watchEffect` source, because those run immediately while
setup is executing.

**Manually created controller that is never disposed** (`controller_lifecycle`):

```dart
// ❌
final tabs = TabController(length: 3, vsync: vsync);
// ✅
final tabs = useController(() => TabController(length: 3, vsync: vsync));
```

**`provide` without a key**: `provide(value)` does not exist. The signature is
`provide<T>(InjectionKey<T> key, T value)`. To make injected state reactive,
provide a `Ref`, not a plain value.

**Deprecated APIs**: `useAsyncValue(...)` is deprecated and slated for removal in
0.3.0. Use `useAsyncState`, or pattern-match on the `AsyncValue`.
`AsyncValue.hasData` is deprecated. Use `isSettled`, or `isData` when you mean
"has data".

## Setup checklist for a new project

```yaml
# pubspec.yaml
dependencies:
  flutter_compositions: ^0.2.6
dev_dependencies:
  flutter_compositions_lints: ^0.2.6
```

```yaml
# analysis_options.yaml (top-level `plugins:` key, Dart >= 3.10)
plugins:
  flutter_compositions_lints: ^0.2.6
```

Restart the Dart analysis server after changing `plugins:`.

## Reference files (read on demand)

- [references/reactivity.md](references/reactivity.md): read when you need exact
  signatures or semantics for `ref`, `computed`, `writableComputed`, `watch`,
  `watchEffect`, `untracked`, `.raw`, `customRef`, the Ref type hierarchy, update
  timing, or shallow reactivity.
- [references/composables.md](references/composables.md): read when you use any
  built-in `use*` or `manage*` helper (controllers, animation, InheritedWidget and
  context, lifecycle state) and need its parameters and return shape.
- [references/async.md](references/async.md): read for `AsyncValue`, `useFuture`,
  `useAsyncData`, `useAsyncState`, `useStream`, `useStreamController`, and how to
  choose between them.
- [references/dependency-injection.md](references/dependency-injection.md): read for
  `provide`/`inject`, `InjectionKey` definitions, scoping, defaults, and reactive
  injected state.
- [references/widgets-and-lifecycle.md](references/widgets-and-lifecycle.md): read
  for `CompositionWidget`, `CompositionBuilder`, and `ComputedBuilder` details,
  props destructuring, lifecycle order (`onMounted`, `onUnmounted`, `onBuild`),
  InheritedWidget updates, and hot reload behavior.
- [references/creating-composables.md](references/creating-composables.md): read
  when extracting logic into your own `use*` function.
- [references/migration-from-stateful-widget.md](references/migration-from-stateful-widget.md):
  read when converting a `StatefulWidget` or `State` class. It includes a mapping
  table and a before/after example.
- [references/testing.md](references/testing.md): read when writing unit or widget
  tests for composables or composition widgets.
- [references/lints.md](references/lints.md): read when enabling the lint plugin or
  fixing a `flutter_compositions_*` diagnostic.
