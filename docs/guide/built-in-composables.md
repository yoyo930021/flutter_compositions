# Built-in Composables

`flutter_compositions` provides two categories of composable utilities to help you integrate Flutter objects with the reactive system: **`use*` functions** and **`manage*` functions**.

## Understanding `use*` vs `manage*`

### `use*` Functions - Create and Manage

Functions prefixed with `use` (like `useScrollController`, `useTextEditingController`) **create new instances** and **automatically manage their lifecycle**:

- **Creates**: Returns a new instance of the controller/object
- **Disposes**: Automatically calls `dispose()` when the widget is unmounted
- **Returns**: A reactive `Ref` wrapping the controller

**When to use**: When you need a new controller for your widget.

```dart
// ✅ Use when you need a new controller
final scrollController = useScrollController();
// Automatically disposed on unmount
```

### `manage*` Functions - Integrate Existing

Functions prefixed with `manage` (like `manageValueListenable`, `manageChangeNotifier`) **integrate existing instances** into the reactive system with **automatic lifecycle management**:

- **Requires**: You pass in an existing object
- **Automatic Cleanup**: Always removes listeners on unmount
- **Automatic Disposal** (when applicable):
  - `manageListenable` / `manageValueListenable`: Can't dispose (`Listenable` has no `dispose()`)
  - `manageChangeNotifier`: Automatically calls `dispose()` on unmount
- **Returns**: A reactive `Ref` that syncs with the object

**When to use**: When you have an existing controller/notifier from somewhere else (e.g., inherited from parent, shared state, third-party libraries) that you want to integrate into the reactive system.

```dart
// ✅ Use for Listenable objects (e.g., Animation)
// Automatically removes listener, but can't dispose (Listenable has no dispose method)
final animation = ...; // From AnimationController
final reactiveAnimation = manageListenable(animation);

// ✅ Use for ChangeNotifier objects (e.g., ScrollController)
// Automatically removes listener AND disposes
final controller = ScrollController();
final reactiveController = manageChangeNotifier(controller);
```

## Key Differences

| Feature | `use*` Functions | `manage*` Functions |
|---------|-----------------|---------------------|
| **Creates Instance** | ✅ Yes | ❌ No (you provide it) |
| **Auto Cleanup** | ✅ Always | ✅ Always (removes listeners) |
| **Auto Dispose** | ✅ Always | `manageChangeNotifier`: ✅<br>`manageListenable`: N/A (no dispose method) |
| **Use Case** | New controllers for this widget | Integrate existing objects |
| **Example** | `useScrollController()` | `manageValueListenable(existing)` |

## Full Composables Index

Every composable exported by `flutter_compositions`, grouped by category. Entries documented in detail below link to their section; others link to their dedicated guide page.

### Controllers

- [`useController`](#usecontroller) — wrap any self-created `ChangeNotifier` with hot-reload support and auto-dispose
- [`useScrollController`](#usescrollcontroller) — `ScrollController` with auto-dispose and reactive tracking
- [`usePageController`](#usepagecontroller) — `PageController` with auto-dispose and reactive tracking
- [`useFocusNode`](#usefocusnode) — `FocusNode` with auto-dispose and reactive tracking
- [`useTextEditingController`](#usetexteditingcontroller) — returns `(controller, text, value)` with writable reactive refs
- `useSearchController` — `SearchController` with auto-dispose, built on `useController`

### Animations

See the [Animations guide](./animations.md) for full examples.

- `useAnimationController` — `AnimationController` with an internal ticker and auto-dispose
- `useSingleTickerProvider` — low-level `TickerProvider` for custom animation setups
- `manageAnimation` — reactive ref for any existing `Animation`

### Async

See the [Async Operations guide](./async-operations.md) for full examples.

- `useFuture` — track a `Future` as a reactive `AsyncValue`
- `useAsyncData` — watch-driven async data fetching with manual refresh
- `useAsyncState` — VueUse-aligned async state as direct `state`/`isLoading`/`error` refs, with latest-wins concurrency
- `useAsyncValue` (deprecated) — split an `AsyncValue` ref into `data`/`error`/`loading` refs; use `useAsyncState` instead
- `useStream` — track a `Stream`'s latest value
- `useStreamController` — `StreamController` with auto-close

### Framework & context

- [`useContext`](#usecontext) — reactive ref to the `BuildContext`, for imperative APIs
- `useAppLifecycleState` — reactive `AppLifecycleState` of the app
- [`useContextRef`](#inheritedwidget-composables) — reactive ref for any context-derived value, with equality check
- [`useMediaQuery`](#usemediaquery) / [`useMediaQueryInfo`](#usemediaqueryinfo) — reactive `MediaQueryData` / size+orientation
- [`useTheme`](#usetheme) — reactive `ThemeData`
- [`useLocale`](#uselocale) — reactive `Locale`
- [`usePlatformBrightness`](#useplatformbrightness) — reactive platform brightness
- [`useTextScale`](#usetextscale) — reactive `TextScaler`

### Listenable helpers

- `manageListenable` — reactive tracking for any `Listenable` (no dispose)
- `manageChangeNotifier` — reactive tracking with auto-dispose for a `ChangeNotifier`
- [`manageValueListenable`](#managevaluelistenable) — returns `(listenable, value)` with a reactive value ref

## `useController`

A generic composable for creating any `ChangeNotifier` with hot-reload support and automatic lifecycle management. It combines `hotReloadableContainer` (for preserving state across hot reloads) with `manageChangeNotifier` (for reactive tracking and auto-disposal).

All specific controller composables (`useScrollController`, `usePageController`, `useFocusNode`, `useSearchController`) are built on top of `useController`.

```dart
@override
Widget Function(BuildContext) setup() {
  // Use with any ChangeNotifier subclass
  final controller = useController(() => MyCustomController());

  return (context) => MyWidget(controller: controller.raw); // .raw avoids unnecessary rebuilds
}
```

**Parameters:**
- `create`: A factory function that creates the `ChangeNotifier` instance
- `debugLabel`: Optional label for debugging

**Returns:** A `ReadonlyRef<T>` that tracks changes to the notifier.

## `useScrollController`

```dart
@override
Widget Function(BuildContext) setup() {
  // Create a ScrollController that will be disposed automatically
  final scrollController = useScrollController();

  // Create a computed property to track the scroll offset
  final scrollOffset = computed(() {
    // This will re-compute when the scrollController notifies listeners
    return scrollController.value.offset;
  });

  // Watch for changes in the scroll position
  watch(() => scrollOffset.value, (offset, _) {
    print('Scrolled to: $offset');
  });

  return (context) => ListView.builder(
    controller: scrollController.raw, // .raw avoids unnecessary rebuilds
    itemCount: 100,
    itemBuilder: (context, index) => ListTile(title: Text('Item $index')),
  );
}
```

## `usePageController`

Create an auto-disposed `PageController` and react to page changes without manual bookkeeping.

```dart
@override
Widget Function(BuildContext) setup() {
  final pageController = usePageController(initialPage: 0);
  final currentPage = ref(0);

  watchEffect(() {
    currentPage.value = pageController.value.page?.round() ?? 0;
  });

  return (context) => Column(
    children: [
      Text('Page: ${currentPage.value}'),
      Expanded(
        child: PageView(
          controller: pageController.raw, // .raw avoids unnecessary rebuilds
          children: const [Page1(), Page2(), Page3()],
        ),
      ),
    ],
  );
}
```

## `useFocusNode`

Manage focus state reactively with automatic disposal.

```dart
@override
Widget Function(BuildContext) setup() {
  final focusNode = useFocusNode();
  final hasFocus = ref(false);

  watchEffect(() {
    hasFocus.value = focusNode.value.hasFocus;
  });

  return (context) => Column(
    children: [
      TextField(
        focusNode: focusNode.raw, // .raw avoids unnecessary rebuilds
        decoration: InputDecoration(
          labelText: hasFocus.value ? 'Focused!' : 'Not focused',
        ),
      ),
      ElevatedButton(
        onPressed: () => focusNode.value.requestFocus(),
        child: const Text('Focus'),
      ),
    ],
  );
}
```

## `useTextEditingController`

This is a powerful utility for handling text input. It not only manages the `TextEditingController`'s lifecycle automatically but also provides two-way binding capabilities.

It returns a record: `(controller, text, value)`

- `controller`: The `TextEditingController` instance to pass to a `TextField`.
- `text`: A writable `ComputedRef<String>` that stays in sync with `controller.text`.
- `value`: A writable `ComputedRef<TextEditingValue>` that stays in sync with `controller.value`.

You can programmatically change the input's content by modifying `text.value`, and you can listen to changes in `text.value` to react to user input.

**Example: Two-Way Binding and Live Validation**

```dart
@override
Widget Function(BuildContext) setup() {
  final (usernameController, username, _) = useTextEditingController(text: 'guest');

  // A computed property for the greeting message
  final greeting = computed(() => 'Hello, ${username.value}!');

  // A computed property for simple validation logic
  final isValid = computed(() => username.value.length >= 3);

  return (context) => Column(
    children: [
      Text(greeting.value),
      TextField(
        controller: usernameController,
        decoration: InputDecoration(
          labelText: 'Username',
          errorText: isValid.value ? null : 'Minimum 3 characters required',
        ),
      ),
      ElevatedButton(
        onPressed: () => username.value = 'default', // Programmatically change the text
        child: const Text('Reset'),
      )
    ],
  );
}
```

## `manageValueListenable`

`manageValueListenable` is a bridge for when you need to integrate with existing `ValueNotifier`s or `ValueListenable`s from legacy code or third-party libraries.

It extracts and tracks the value from any `ValueListenable`, returning a tuple of `(listenable, value)`.

**Automatic Management**: This function automatically removes listeners on unmount. It cannot dispose the listenable because the `ValueListenable` interface doesn't have a `dispose()` method. If you're working with a `ChangeNotifier` (which extends both `Listenable` and has `dispose()`), use `manageChangeNotifier` instead.

**Example: Integrating an Existing `ValueNotifier`**

```dart
// Assume you have a ValueNotifier from another part of your app
final legacyCounter = ValueNotifier(0);

@override
Widget Function(BuildContext) setup() {
  // Integrate the existing ValueNotifier into the reactive system
  // Returns (listenable, value) tuple
  final (notifier, count) = manageValueListenable(legacyCounter);

  final doubled = computed(() => count.value * 2);

  return (context) => Column(
    children: [
      Text('Reactive Doubled: ${doubled.value}'),
      // You can also continue to use it with Flutter's native tools
      ValueListenableBuilder<int>(
        valueListenable: notifier,
        builder: (context, value, child) => Text('Legacy Value: $value'),
      ),
    ],
  );
}
```

**Note**:
- The returned value is **read-only**. To modify it, access the original listenable.
- If you're creating a new `ValueNotifier` specifically for this widget, use `ref()` instead.
- If you need to dispose a `ChangeNotifier`, use `manageChangeNotifier()` instead.

## `useContext`

Creates a reactive reference to the `BuildContext`. The context is only available after the first build, not during `setup()`.

**Prefer `useContextRef` for reactive InheritedWidget access.** `useContextRef` provides fine-grained reactivity with equality checks, so it only triggers updates when values actually change. Use `useContext` only when you need the raw `BuildContext` for imperative operations (e.g., `showDialog`, `Navigator.of`, `ScaffoldMessenger.of`).

```dart
@override
Widget Function(BuildContext) setup() {
  final context = useContext();

  onMounted(() {
    // ✅ Use context for imperative operations
    showDialog(
      context: context.value!,
      builder: (context) => const AlertDialog(
        content: Text('Widget mounted!'),
      ),
    );
  });

  return (buildContext) => const SizedBox();
}
```

**Anti-patterns:**
```dart
// ❌ WRONG: Accessing InheritedWidgets through useContext()
final context = useContext();
final theme = computed(() => Theme.of(context.value!));

// ✅ CORRECT: Use useContextRef for reactive InheritedWidget access
final theme = useContextRef(Theme.of);
```

## InheritedWidget Composables

`flutter_compositions` provides a set of composables for accessing Flutter's InheritedWidget data (such as `MediaQuery`, `Theme`, etc.) in a reactive way. These composables automatically track changes and **only trigger updates when values actually change**, significantly improving performance.

### `useContextRef` - Core Function

`useContextRef` is the foundation of all InheritedWidget composables. It converts any value from `BuildContext` into a reactive reference.

**Key Features:**
- ✅ **Performance Optimization**: Uses equality comparison to only trigger updates when values actually change
- ✅ **Custom Comparison**: Supports custom `equals` function for fine-grained control
- ✅ **Type Safe**: Full generic type support

```dart
@override
Widget Function(BuildContext) setup() {
  // Track screen width using default identical comparison
  final width = useContextRef<double>(
    (context) => MediaQuery.of(context).size.width,
  );

  // Track theme brightness with custom equality comparison
  final brightness = useContextRef<Brightness>(
    (context) => Theme.of(context).brightness,
    equals: (a, b) => a == b, // Value equality, not identity
  );

  final message = computed(() =>
    'Width: ${width.value}, Mode: ${brightness.value == Brightness.dark ? "Dark" : "Light"}'
  );

  return (context) => Text(message.value);
}
```

**Important:** `useContextRef` only triggers reactive updates when the equality comparison returns false. This means even if the InheritedWidget rebuilds, your component won't recompute if the value stays the same.

### `useMediaQuery`

Provides reactive access to the full `MediaQueryData`. Automatically updates when device orientation, size, or other properties change.

```dart
@override
Widget Function(BuildContext) setup() {
  final mediaQuery = useMediaQuery();

  final isPortrait = computed(() =>
    mediaQuery.value.orientation == Orientation.portrait
  );

  final screenWidth = computed(() => mediaQuery.value.size.width);

  final pixelRatio = computed(() => mediaQuery.value.devicePixelRatio);

  return (context) => Column(
    children: [
      Text('Width: ${screenWidth.value.toStringAsFixed(0)}'),
      Text('Orientation: ${isPortrait.value ? "Portrait" : "Landscape"}'),
      Text('Pixel ratio: ${pixelRatio.value}'),
    ],
  );
}
```

### `useMediaQueryInfo`

Separates `size` and `orientation` into independent reactive references for more fine-grained reactivity control.

**Why use this?** When you only need size or orientation, this avoids unnecessary recomputations.

```dart
@override
Widget Function(BuildContext) setup() {
  final (size, orientation) = useMediaQueryInfo();

  // Only recomputes when size changes
  final isSmallScreen = computed(() => size.value.width < 600);

  // Only recomputes when orientation changes
  final isPortrait = computed(() => orientation.value == Orientation.portrait);

  final columns = computed(() {
    if (isSmallScreen.value) return 1;
    return isPortrait.value ? 2 : 3;
  });

  return (context) => Text('Columns: ${columns.value}');
}
```

**Performance Benefit:** If only the screen size changes (no rotation), the `orientation` ref won't trigger updates, and computed properties depending on it won't re-execute.

### `useTheme`

Reactive access to current theme data. Automatically updates when the app theme changes.

```dart
@override
Widget Function(BuildContext) setup() {
  final theme = useTheme();

  final primaryColor = computed(() => theme.value.primaryColor);

  final isDark = computed(() => theme.value.brightness == Brightness.dark);

  final textStyle = computed(() => TextStyle(
    color: isDark.value ? Colors.white : Colors.black,
    fontSize: 16,
  ));

  return (context) => Container(
    color: primaryColor.value,
    child: Text(
      'Theme: ${isDark.value ? "Dark" : "Light"}',
      style: textStyle.value,
    ),
  );
}
```

### `usePlatformBrightness`

Tracks system brightness setting (light/dark mode). Automatically updates when the user switches system theme.

```dart
@override
Widget Function(BuildContext) setup() {
  final brightness = usePlatformBrightness();

  final isDark = computed(() => brightness.value == Brightness.dark);

  final statusMessage = computed(() =>
    'System theme: ${isDark.value ? "Dark mode" : "Light mode"}'
  );

  return (context) => Text(statusMessage.value);
}
```

### `useTextScale`

Tracks system text scale factor. Automatically updates when users change text size in system settings.

```dart
@override
Widget Function(BuildContext) setup() {
  final textScale = useTextScale();

  final fontSize = computed(() => 16.0 * textScale.value.scale(1.0));

  final scaleLabel = computed(() {
    final scale = textScale.value.scale(1.0);
    if (scale < 1.0) return 'Small';
    if (scale > 1.5) return 'Large';
    return 'Standard';
  });

  return (context) => Text(
    'Font size: ${scaleLabel.value}',
    style: TextStyle(fontSize: fontSize.value),
  );
}
```

### `useLocale`

Tracks current locale. Automatically updates when system language changes.

```dart
@override
Widget Function(BuildContext) setup() {
  final locale = useLocale();

  final languageCode = computed(() => locale.value.languageCode);

  final greeting = computed(() {
    switch (languageCode.value) {
      case 'zh': return '你好';
      case 'ja': return 'こんにちは';
      case 'es': return 'Hola';
      default: return 'Hello';
    }
  });

  return (context) => Text('${greeting.value} (${languageCode.value})');
}
```

### Responsive Design Example

Combine multiple InheritedWidget composables to create responsive layouts:

```dart
@override
Widget Function(BuildContext) setup() {
  final (size, orientation) = useMediaQueryInfo();
  final theme = useTheme();

  // Calculate breakpoints based on screen size
  final breakpoint = computed(() {
    final width = size.value.width;
    if (width < 600) return 'small';
    if (width < 900) return 'medium';
    return 'large';
  });

  // Calculate columns based on breakpoint and orientation
  final columns = computed(() {
    if (breakpoint.value == 'small') return 1;
    if (breakpoint.value == 'medium') {
      return orientation.value == Orientation.portrait ? 2 : 3;
    }
    return 4;
  });

  // Calculate font size based on breakpoint
  final fontSize = computed(() {
    switch (breakpoint.value) {
      case 'small': return 14.0;
      case 'medium': return 16.0;
      default: return 18.0;
    }
  });

  return (context) => Container(
    color: theme.value.scaffoldBackgroundColor,
    child: GridView.count(
      crossAxisCount: columns.value,
      children: List.generate(
        12,
        (i) => Card(
          child: Center(
            child: Text(
              'Item ${i + 1}',
              style: TextStyle(fontSize: fontSize.value),
            ),
          ),
        ),
      ),
    ),
  );
}
```

### Performance Best Practices

1. **Use specific composables**: Prefer `useMediaQueryInfo()` over `useMediaQuery()` if you only need size or orientation.

2. **Custom equality**: For complex objects, use custom `equals` functions to avoid unnecessary updates:

```dart
final customData = useContextRef<MyData>(
  (context) => MyInheritedWidget.of(context).data,
  equals: (a, b) => a.id == b.id, // Only update when ID changes
);
```

3. **Fine-grained computed**: Break computed properties into smaller parts to minimize recomputation:

```dart
// ✅ Good - Independent computed
final width = computed(() => size.value.width);
final height = computed(() => size.value.height);

// ❌ Worse - One large computed
final dimensions = computed(() => '${size.value.width}x${size.value.height}');
```
