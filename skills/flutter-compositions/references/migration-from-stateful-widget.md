# Migrating a StatefulWidget

## Mapping

| StatefulWidget | flutter_compositions |
|----------------|----------------------|
| `class X extends StatefulWidget` + `State<X>` | `class X extends CompositionWidget`, with a single `setup()` |
| Mutable field + `setState(() => f = v)` | `final f = ref(initial);` then `f.value = v` |
| Getter derived from fields | `computed(() => ...)` |
| `widget.foo` | `final props = widget();` then `props.value.foo` |
| `initState()` body | Body of `setup()` (synchronous) |
| Async work in `initState` | `useFuture`, `useAsyncData`, `useAsyncState`, or `onMounted(() async {...})` |
| `WidgetsBinding.instance.addPostFrameCallback` in `initState` | `onMounted(() {...})` |
| `didUpdateWidget(old)` comparing props | `watch(() => props.value.foo, (next, prev) {...})` |
| `didChangeDependencies()` / `X.of(context)` | Read in the builder, or `useContextRef(X.of)`, `useTheme()`, `useMediaQuery()` |
| `dispose()` | `onUnmounted(() {...})`, or nothing when you use `use*` helpers |
| `ScrollController()` + dispose | `useScrollController()` (pass `.raw`) |
| `TextEditingController()` + listener + dispose | `final (c, text, value) = useTextEditingController()` |
| `FocusNode()` + dispose | `useFocusNode()` |
| `PageController()` + dispose | `usePageController()` |
| `AnimationController(vsync: this)` + `SingleTickerProviderStateMixin` | `final (c, v) = useAnimationController(duration: ...)` |
| `TickerProviderStateMixin` with several controllers | Call `useAnimationController(...)` once per controller (each gets its own ticker) |
| `TabController(vsync: this)` | `final vsync = useSingleTickerProvider(); useController(() => TabController(length: n, vsync: vsync))` |
| `StreamSubscription` + cancel | `useStream(stream, initialValue: ...)` |
| `WidgetsBindingObserver` for lifecycle | `useAppLifecycleState()` |
| `ValueListenableBuilder` / `AnimatedBuilder` on an owned notifier | `manageValueListenable` / `manageListenable` + `computed` |
| `mounted` check after `await` | `useContext()` then `ctx.value?.mounted`, or rely on latest-wins async composables |
| `GlobalKey<FormState>` | Still fine: `final formKey = GlobalKey<FormState>();` in setup |
| InheritedWidget/Provider for shared state | `provide(key, ref)` / `inject(key)` |

## Procedure

1. Change `extends StatefulWidget` to `extends CompositionWidget`, and keep the
   constructor `const`.
2. Delete the `State` class. Move each field into `setup()` as a `ref`.
3. Replace every `widget.x` with `props.value.x`, where `final props = widget();`.
4. Turn getters and derived logic, including logic that lived at the top of
   `build()`, into `computed` values.
5. Replace controllers with `use*` helpers. Pass `.raw` to widgets.
6. Replace `didUpdateWidget` with `watch` on props. Replace `didChangeDependencies`
   with context refs.
7. Remove `setState` calls. A `.value` assignment is enough.
8. Return the old `build()` body as `(context) => ...`, reading `.value`. Keep only
   props destructuring as statements.
9. Replace in-place mutations (`list.add`) with reassignment.
10. Run the analyzer with `flutter_compositions_lints` enabled and fix what it
    reports.

## Before and after

```dart
// BEFORE
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.initialQuery});
  final String initialQuery;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController _controller;
  final _scroll = ScrollController();
  List<Hit> _hits = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    _controller.addListener(_search);
    _search();
  }

  Future<void> _search() async {
    setState(() => _loading = true);
    final hits = await api.search(_controller.text);
    if (!mounted) return;
    setState(() { _hits = hits; _loading = false; });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = _loading ? 'Searching…' : '${_hits.length} results';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(children: [
        TextField(controller: _controller),
        Expanded(child: ListView(controller: _scroll, children: [
          for (final h in _hits) ListTile(title: Text(h.title)),
        ])),
      ]),
    );
  }
}
```

```dart
// AFTER
class SearchPage extends CompositionWidget {
  const SearchPage({super.key, required this.initialQuery});
  final String initialQuery;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();
    final (controller, query, _) =
        useTextEditingController(text: props.value.initialQuery);
    final scroll = useScrollController();

    final (status, _) = useAsyncData<List<Hit>, String>(
      (q) => api.search(q),                  // latest-wins; no mounted check needed
      watch: () => query.value,
    );
    final hits = computed(() => status.value.dataOrNull ?? const <Hit>[]);
    final title = computed(() =>
        status.value.isLoading ? 'Searching…' : '${hits.value.length} results');

    return (context) => Scaffold(
      appBar: AppBar(title: Text(title.value)),
      body: Column(children: [
        TextField(controller: controller),
        Expanded(child: ListView(controller: scroll.raw, children: [
          for (final h in hits.value) ListTile(title: Text(h.title)),
        ])),
      ]),
    );
  }
}
```

## Gotchas while migrating

- `setup()` has no `context`. Move `Theme.of`, `MediaQuery.of`, and `Navigator.of`
  into the builder or event handlers, or use the context composables.
- `initState` logic that depended on `widget.x` changing later needs a `watch`.
  `setup()` never re-runs, except on hot reload.
- Code that used `setState` to force a rebuild after mutating an object needs
  immutable updates or `customRef` + `trigger()`.
- Keep `GlobalKey`s, `const` sub-widgets, and plain helper functions as they are.
  Only state becomes refs.
- `TickerProviderStateMixin` and `SingleTickerProviderStateMixin` are not needed.
  Never share one `useSingleTickerProvider()` between several controllers.
