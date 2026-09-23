# flutter_compositions_lints

This is an `analysis_server_plugin` plugin. Analyzer plugins require Dart 3.10
(Flutter 3.38) or later — note this is a higher floor than `flutter_compositions`
itself, which only requires `flutter >=3.35.0`. Diagnostics appear in the IDE
and in `dart analyze` / `flutter analyze`.

## Enable

```yaml
# pubspec.yaml
dev_dependencies:
  flutter_compositions_lints: ^0.2.6
```

```yaml
# analysis_options.yaml, at the package or workspace root.
# `plugins:` is a TOP-LEVEL key, not under `analyzer:`.
plugins:
  flutter_compositions_lints: ^0.2.6
  # or a local checkout (a relative path resolves against this file's directory):
  # flutter_compositions_lints:
  #   path: ../flutter_compositions/packages/flutter_compositions_lints
```

- All seven rules are registered as plugin **warning rules**, so they are **on by
  default** once the plugin is listed. None of them declares a severity, so they are
  reported at **info** severity. `flutter analyze` does not fail on them unless you
  pass `--fatal-infos` or raise their severity. To change severity, or to disable a
  rule, set a value under `diagnostics:`. Accepted values are `true`, `false`,
  `info`, `warning`, and `error`:

  ```yaml
  plugins:
    flutter_compositions_lints:
      version: ^0.2.6
      diagnostics:
        flutter_compositions_no_async_setup: error
        flutter_compositions_no_conditional_composition: error
        flutter_compositions_ensure_reactive_props: warning
        flutter_compositions_no_logic_in_builder: false   # disable
  ```

- Restart the analysis server after you edit `plugins:`.
- The legacy `custom_lint` setup (`analyzer: plugins: - custom_lint`) is **not**
  used by this package.
- Suppress a diagnostic with the plugin-prefixed name:
  `// ignore: flutter_compositions_lints/flutter_compositions_ensure_reactive_props`
  or `// ignore_for_file: flutter_compositions_lints/<rule>`.

Most rules only inspect the `setup()` method of classes that extend
`CompositionWidget`, directly or indirectly. The exception is `shallow_reactivity`,
which applies everywhere. `CompositionBuilder(setup: ...)` closures are **not**
checked.

## Rules and fixes

### flutter_compositions_ensure_reactive_props

This rule flags `this.field` or a bare `field` of the widget read inside `setup()`,
including inside closures such as event handlers. Reads inside the returned
builder are not flagged, but they are **still stale**, because the builder closes
over the first widget instance.

```dart
// ❌
final label = computed(() => 'Hi $name');
void tap() => onTap?.call();
// ✅
final props = widget();
final label = computed(() => 'Hi ${props.value.name}');
void tap() => props.value.onTap?.call();
```

### flutter_compositions_no_async_setup

This rule flags an `async` `setup()`. Fix it with `useFuture`, `useAsyncData`,
`useAsyncState`, or `onMounted(() async {...})`. See async.md.

### flutter_compositions_controller_lifecycle

This rule flags `final x = ScrollController(...)` (and `PageController`,
`TextEditingController`, `TabController`, `AnimationController`,
`VideoPlayerController`, `WebViewController`, and their subclasses) declared in
`setup()` without a matching `x.dispose()` inside an `onUnmounted` closure.

```dart
// ❌
final scroll = ScrollController();
// ✅ preferred
final scroll = useScrollController();
final tabs = useController(() => TabController(length: 3, vsync: vsync));
// ✅ manual: the rule recognizes a closure containing x.dispose()
final ctrl = ScrollController();
onUnmounted(() => ctrl.dispose());
```

A tear-off, `onUnmounted(ctrl.dispose)`, is **not** recognized and still triggers
the lint. Use the closure form.

### flutter_compositions_shallow_reactivity

This rule flags in-place mutation of a ref's value: mutating methods on
`ref.value…` (`add`, `addAll`, `insert`, `insertAll`, `remove`, `removeAt`,
`removeLast`, `removeRange`, `removeWhere`, `retainWhere`, `clear`, `sort`,
`shuffle`, `fillRange`, `setRange`, `setAll`, `removeAll`, `retainAll`,
`putIfAbsent`, `update`, `updateAll`, `addEntries`), plus index or property
assignment (`ref.value[i] = x`, `ref.value.a.b = x`).

```dart
// ❌
todos.value.add(t);
todos.value[0] = t;
user.value.name = 'x';
// ✅
todos.value = [...todos.value, t];
todos.value = [t, ...todos.value.skip(1)];
user.value = user.value.copyWith(name: 'x');
```

### flutter_compositions_no_conditional_composition

This rule flags composition calls inside `if`, `?:`, `switch` (statements and
expressions), `for`, `while`, or `do` in `setup()`. It only flags calls whose
method name is in a **fixed, hardcoded list**: `ref`, `computed`,
`writableComputed`, `customRef`, `watch`, `watchEffect`, `onMounted`,
`onUnmounted`, `provide`, `inject`, `manageListenable`, `manageChangeNotifier`,
`manageValueListenable`, `useController`, `useScrollController`,
`usePageController`, `useFocusNode`, `useTextEditingController`, `useStream`,
`useStreamController`, `useFuture`, `useSingleTickerProvider`,
`useAnimationController`, `manageAnimation`, `useContext`, `useContextRef`,
`useSearchController`, and `useAppLifecycleState`.

**Known gap:** calls not on that list are *not* flagged even when conditional,
including `useAsyncData`, `useAsyncState`, `useTheme`, `useMediaQuery`,
`useMediaQueryInfo`, `usePlatformBrightness`, `useLocale`, `useTextScale`,
`onBuild`, `onWatcherCleanup`, and any custom `use*` composable you write. Follow
rule 2 in the hard-rules table for those too, since the lint will not catch a
violation.

```dart
// ❌
final c = props.value.enabled ? useScrollController() : null;
// ✅ create unconditionally, then branch on values
final c = useScrollController();
final active = computed(() => props.value.enabled);
```

### flutter_compositions_no_logic_in_builder

In a **block-bodied** builder returned from `setup()`, the only statements allowed
are `return` and pattern-variable declarations (props destructuring). Arrow
builders are never flagged. Ternaries, collection-`if`, and collection-`for`
inside the widget expression are fine.

```dart
// ❌
return (context) {
  final total = cart.value.fold(0.0, (s, i) => s + i.price);
  if (total == 0) return const EmptyCart();
  return CartView(total: total);
};
// ✅
final total = computed(() => cart.value.fold(0.0, (s, i) => s + i.price));
final isEmpty = computed(() => total.value == 0);
return (context) => isEmpty.value ? const EmptyCart() : CartView(total: total.value);

// ✅ destructuring is allowed
return (context) {
  final MyCard(:title, :subtitle) = props.value;
  return ListTile(title: Text(title), subtitle: Text(subtitle));
};
```

### flutter_compositions_prefer_raw_controller

Inside the returned builder, this rule flags `.value` passed to the named
arguments `controller`, `focusNode`, `scrollController`, `animationController`,
`pageController`, `tabController`, `textEditingController`,
`transformationController`, or `searchController`.

```dart
// ❌
ListView(controller: scroll.value)
// ✅
ListView(controller: scroll.raw)
```

The first element of `useTextEditingController()`'s tuple and of
`useAnimationController()`'s tuple is already a plain controller, so pass it
directly.
