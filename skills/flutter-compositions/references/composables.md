# Built-in composables

Every one of these must be called **inside `setup()`**, unconditionally. Anything
the composable creates is cleaned up on unmount.

## Controllers (`ChangeNotifier`-based, auto-disposed, kept across hot reload)

```dart
ReadonlyRef<ScrollController> useScrollController({
  double initialScrollOffset = 0.0,
  bool keepScrollOffset = true,
  String? debugLabel,
});

ReadonlyRef<PageController> usePageController({
  int initialPage = 0,
  bool keepPage = true,
  double viewportFraction = 1.0,
});

ReadonlyRef<FocusNode> useFocusNode({
  String? debugLabel,
  FocusOnKeyEventCallback? onKeyEvent,
  bool skipTraversal = false,
  bool canRequestFocus = true,
  bool descendantsAreFocusable = true,
  bool descendantsAreTraversable = true,
});

ReadonlyRef<SearchController> useSearchController();

// Generic: any ChangeNotifier you construct
ReadonlyRef<T> useController<T extends ChangeNotifier>(
  T Function() create, {
  String? debugLabel,
});
```

The ref **re-notifies whenever the controller notifies**, for example on each scroll
offset change or focus change.

- To pass the controller to a widget, use `.raw`, which is not tracked.
- To react to controller state, read `.value` inside a `computed`.

```dart
final scroll = useScrollController();
final showFab = computed(() => scroll.value.hasClients && scroll.value.offset > 200);
final focus = useFocusNode();
final isFocused = computed(() => focus.value.hasFocus);

return (context) => Scaffold(
  body: ListView(controller: scroll.raw, children: [TextField(focusNode: focus.raw)]),
  floatingActionButton: showFab.value ? const BackToTopButton() : null,
);
```

Imperative calls from callbacks can use either `.raw` or `.value`, for example
`scroll.raw.animateTo(0, ...)`.

Other controllers go through `useController`:

```dart
final vsync = useSingleTickerProvider();
final tabs = useController(() => TabController(length: 3, vsync: vsync));
final tabIndex = computed(() => tabs.value.index);
return (context) => TabBar(controller: tabs.raw, tabs: const [...]);
```

### useTextEditingController (different shape)

```dart
(TextEditingController, WritableRef<String>, WritableRef<TextEditingValue>)
useTextEditingController({String? text});
```

```dart
final (controller, text, value) = useTextEditingController(text: 'hi');
final isEmpty = computed(() => text.value.isEmpty);
final cursor = computed(() => value.value.selection.baseOffset);
text.value = '';                         // writes through to controller.text

return (context) => TextField(controller: controller); // plain controller, no .raw
```

The first element is the **plain controller**, not a ref. The `text` and `value`
refs are two-way bound to it.

## Listenable integration (for objects you already have)

```dart
// Re-notifies when the listenable notifies. Does NOT dispose it.
ReadonlyRef<T> manageListenable<T extends Listenable>(T listenable);

// Same, and also disposes it on unmount.
ReadonlyRef<T> manageChangeNotifier<T extends ChangeNotifier>(T notifier);

// Returns the listenable and a ref of its .value. Does NOT dispose it.
(L, ReadonlyRef<T>) manageValueListenable<L extends ValueListenable<T>, T>(L listenable);
```

```dart
// An app-wide ValueNotifier owned elsewhere
final (_, currentUser) = manageValueListenable(authService.userNotifier);
final greeting = computed(() => 'Hi ${currentUser.value?.name ?? 'guest'}');

// A ChangeNotifier created here and owned here
final model = manageChangeNotifier(CartModel());
final total = computed(() => model.value.total);
```

Choose based on ownership:

- You create it and it has a `use*` helper: use the helper.
- You create it and there is no helper: use `useController(() => ...)`, which also
  survives hot reload, or `manageChangeNotifier(...)`.
- Someone else owns it: use `manageListenable` or `manageValueListenable`.

## Animation

```dart
(AnimationController, ReadonlyRef<double>) useAnimationController({
  TickerProvider? vsync,          // omitted -> an internal single ticker provider
  double? value,
  Duration? duration,
  Duration? reverseDuration,
  String? debugLabel,
  double lowerBound = 0.0,
  double upperBound = 1.0,
  AnimationBehavior animationBehavior = AnimationBehavior.normal,
});

SingleTickerProvider useSingleTickerProvider(); // a TickerProvider for exactly ONE ticker

(A, ReadonlyRef<T>) manageAnimation<A extends Animation<T>, T>(A animation); // no dispose
```

```dart
final (controller, progress) = useAnimationController(
  duration: const Duration(milliseconds: 300),
);
final (curved, eased) = manageAnimation(
  CurvedAnimation(parent: controller, curve: Curves.easeOut),
);
final opacity = computed(() => eased.value);

onMounted(controller.forward);

return (context) => Opacity(opacity: opacity.value, child: const Text('Hello'));
```

- The first tuple element is the **plain `AnimationController`**. It is stopped and
  disposed on unmount.
- `useSingleTickerProvider()` supports **one** ticker only, and a second
  `createTicker` asserts. Do not share one provider between two
  `useAnimationController(vsync: ...)` calls. Omit `vsync` and each controller gets
  its own ticker.
- Ticker muting follows `TickerMode` automatically.
- For high-frequency animation, you can scope rebuilds with `ComputedBuilder`, or
  pass the controller to a `*Transition` widget such as
  `FadeTransition(opacity: controller)`.

## InheritedWidget and context

```dart
ReadonlyRef<T> useContextRef<T>(
  T Function(BuildContext) selector, {
  bool Function(T, T)? equals,    // defaults to ==
});
ReadonlyRef<ThemeData> useTheme();                  // Theme.of
ReadonlyRef<MediaQueryData> useMediaQuery();        // MediaQuery.of
(ReadonlyRef<Size>, ReadonlyRef<Orientation>) useMediaQueryInfo(); // sizeOf / orientationOf
ReadonlyRef<Locale> useLocale();                    // Localizations.localeOf
ReadonlyRef<Brightness> usePlatformBrightness();    // MediaQuery.platformBrightnessOf
ReadonlyRef<TextScaler> useTextScale();             // MediaQuery.textScalerOf
Ref<BuildContext?> useContext();                    // null until the first build
```

```dart
final theme = useTheme();
final (size, _) = useMediaQueryInfo();
final isWide = computed(() => size.value.width >= 600);
final accent = computed(() => theme.value.colorScheme.primary);
final router = useContextRef(GoRouter.of);          // any `X.of(context)`
```

- Values are captured in `onBuild`, and dependents update only when the selected
  value changes (`equals` or `==`). Prefer narrow selectors such as
  `MediaQuery.sizeOf` over `MediaQuery.of`.
- **Reading one of these before the first build throws a `StateError`.** Consume
  them in a `computed` that the builder reads, in the builder itself, in event
  handlers, or after `onMounted`. Do not read them in a `watch` source or
  `watchEffect` during setup.
- Reading `Theme.of(context)` directly inside the builder also works and stays up
  to date, because the builder re-runs when inherited dependencies change. The refs
  are for deriving values in `setup()`.
- `useContext()` is for imperative APIs: `Navigator.of(ctx.value!)`, `showDialog`,
  and `ScaffoldMessenger`. Check `ctx.value?.mounted` after an `await`. Do not use
  it to read InheritedWidgets reactively; use `useContextRef` for that.

## App lifecycle

```dart
Ref<AppLifecycleState> useAppLifecycleState();
```

```dart
final lifecycle = useAppLifecycleState();
watch(() => lifecycle.value, (state, _) {
  if (state == AppLifecycleState.paused) saveDraft();
});
```

The observer is removed on unmount.
