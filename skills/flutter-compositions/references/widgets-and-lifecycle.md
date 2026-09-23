# Widgets, lifecycle, and hot reload

## CompositionWidget

```dart
abstract class CompositionWidget extends StatelessWidget {
  const CompositionWidget({super.key});
  Widget Function(BuildContext) setup();
}
// extension on every CompositionWidget subclass:
ComputedRef<T> widget();   // T = the concrete widget class. Only valid in setup().
```

```dart
class UserCard extends CompositionWidget {
  const UserCard({super.key, required this.userId, this.compact = false});

  final String userId;
  final bool compact;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();                        // ComputedRef<UserCard>
    final (status, _) = useAsyncData<User, String>(
      (id) => api.user(id),
      watch: () => props.value.userId,
    );
    final name = computed(() => status.value.dataOrNull?.name ?? '…');

    return (context) {
      final UserCard(:compact) = props.value;      // props destructuring is allowed
      return ListTile(dense: compact, title: Text(name.value));
    };
  }
}
```

- `widget()` returns a cached `ComputedRef` (calling it twice returns the same
  ref). It updates **before** the element rebuilds, so the new props render in the
  same frame.
- Callbacks passed as props, such as `onTap`, should also be read through
  `props.value.onTap` at call time. Otherwise the widget keeps calling the first
  closure it was given.
- To seed state from an initial-value prop, read it once through props:
  `final count = ref(props.value.initialCount);`. Later changes to that prop are
  intentionally ignored. Do not use a bare field read here, because the lint flags it.

## CompositionBuilder

```dart
typedef CompositionBuilderCallback = Widget Function(BuildContext context);
typedef CompositionSetup = CompositionBuilderCallback Function();

const CompositionBuilder({required CompositionSetup setup, Key? key});
```

```dart
CompositionBuilder(
  setup: () {
    final count = ref(0);
    return (context) => TextButton(
      onPressed: () => count.value++,
      child: Text('${count.value}'),
    );
  },
)
```

- This is the same machinery without a class. It has **no props**: `widget()`
  asserts here. Capture the enclosing values instead.
- `setup` runs once. Passing a different `setup` closure later is ignored, which
  matches `StatefulWidget` semantics. Give it a new `Key` to force a new setup.
- The lint rules only analyze `CompositionWidget.setup()`, so follow the same rules
  here manually.

## ComputedBuilder

```dart
const ComputedBuilder({required Widget Function() builder, Key? key});
```

The builder takes **no `BuildContext`**:

```dart
return (context) => Column(children: [
  ComputedBuilder(builder: () => Text('${progress.value}')), // only this rebuilds
  const ExpensiveStaticSubtree(),
]);
```

Use it to isolate high-frequency updates, such as animation values, timers, and
scroll offsets, from a large parent builder. Refs read inside the `ComputedBuilder`
are **not** tracked by the parent builder. You can use it inside any widget,
including plain `StatelessWidget`s.

## Lifecycle hooks

```dart
void onMounted(VoidCallback callback);          // post-frame callback after first mount
void onUnmounted(VoidCallback callback);        // when the element unmounts
void onBuild(void Function(BuildContext) cb);   // before every builder run (advanced)
```

Order of events:

```
first build of the element
  → setup() runs (inside an effect scope); refs, computeds, watchers created
  → builder runs inside the render effect (onBuild callbacks run first)
end of that frame
  → onMounted callbacks (FIFO)
ref change / new props / InheritedWidget dependency change
  → onBuild callbacks → builder re-runs → element rebuilt next frame
unmount
  → render effect stopped (no more rebuilds)
  → onUnmounted callbacks (FIFO, in registration order)
  → effect scope disposed (all watch/watchEffect/computed stopped)
```

- Callbacks are called in registration order (FIFO), not reversed like a stack. If
  cleanup order matters, register the dependent cleanup first.
- Writing refs inside `onUnmounted` is safe, because the builder no longer re-runs.
- `onBuild` is for composable authors, for example to capture context values. It
  runs inside the render effect, so avoid writing refs that the builder reads. Use
  `useContextRef` instead of hand-rolled `onBuild` + `ref`.
- Timers and subscriptions you create yourself need
  `onUnmounted(() => timer.cancel())`.

## InheritedWidget reactivity

The element re-runs the builder when its InheritedWidget dependencies change
(`didChangeDependencies`). This means `Theme.of(context)` or `MediaQuery.sizeOf(context)`
read **inside the builder** stays current, and `setup()` does not re-run. To derive
values from context in setup, use `useContextRef`, `useTheme`, and similar, which are
covered in composables.md.

## Hot reload

On hot reload (reassemble), `setup()` **runs again** and the builder is replaced:

- `ref(...)` values are restored **by position** in setup, as long as each position
  keeps the same type. Reordering refs swaps their state. Inserting a new ref before
  existing ones shifts them. If a type changed at a position, that ref resets to its
  initial value.
- Controllers from `useController`, `useScrollController`, `usePageController`,
  `useFocusNode`, `useSearchController`, and `useTextEditingController` are
  preserved, because they use `hotReloadableContainer`.
- `computed`, `watch`, `watchEffect`, `onMounted`, `onUnmounted`, and `onBuild`
  registrations, plus `provide` values, are recreated. `onMounted` does **not**
  fire again.
- Composables that are not container-backed re-run their setup code. For example,
  `useAnimationController` builds a new controller, `useFuture` and `useAsyncState`
  (with `immediate`) start their future again, and `useStream` resubscribes. Any
  refs they hold are still restored by position. Work triggered from `onMounted`,
  such as the first fetch of `useAsyncData`, does not re-run.
- Hot restart resets everything, as usual.

This is another reason to keep composition calls unconditional and in a stable order.
