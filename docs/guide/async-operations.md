# Async Operations

Flutter apps regularly talk to the network, disk, and other asynchronous sources. This guide shows how to keep those flows reactive when you build with Flutter Compositions.

## Goals

- Keep loading/error/data state co-located with the widget that needs it.
- Share asynchronous state with descendants without prop drilling.
- Make retries and refresh flows explicit.

## Choosing the Right Composable

| Use case | Recommended tool | Notes |
|----------|-----------------|-------|
| One-off future with simple UI | `useFuture` | Returns a `Ref<AsyncValue<T>>` that you can `switch` on. |
| Future that depends on other reactive values | `useAsyncData` | Automatically re-runs when the `watch` input changes. |
| Stream subscriptions | `useStream` | Keeps the latest event in a `Ref<T?>`. |
| Direct `state`/`isLoading`/`error` refs, no watch needed | `useAsyncState` | VueUse-aligned; returns already-split refs plus an `execute()` you can call manually. |
| Imperative refresh button | `useAsyncData` or `useAsyncState` | Both return a re-run function (`refresh` / `execute`) you can wire to the UI. |

## Example: Loading a Profile

```dart
class ProfilePage extends CompositionWidget {
  const ProfilePage({super.key, required this.userId});

  final String userId;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();

    final (status, refresh) = useAsyncData<User, String>(
      (id) => api.fetchUser(id),
      watch: () => props.value.userId,
    );

    return (context) => switch (status.value) {
          AsyncLoading() => const Center(child: CircularProgressIndicator()),
          AsyncError(:final errorValue) => ErrorView(
              message: '$errorValue',
              onRetry: refresh,
            ),
          AsyncData(:final value) => ProfileView(user: value),
          AsyncIdle() => const SizedBox.shrink(),
        };
  }
}
```

Key points:

- `useAsyncData` recalculates when `props.value.userId` changes.
- The `refresh` callback can be wired to pull-to-refresh or a retry button.
- Returning early for `AsyncIdle` covers the first frame before the request starts.

## Example: Direct State with useAsyncState

When you don't need `watch`-driven refetching, `useAsyncState` (modeled after VueUse's composable of the same name) returns already-split `state` / `isLoading` / `error` refs directly, so there's no `AsyncValue` to unpack:

```dart
class UserCard extends CompositionWidget {
  const UserCard({super.key, required this.userId});

  final String userId;

  @override
  Widget Function(BuildContext) setup() {
    final (state, isReady, isLoading, error, execute) = useAsyncState(
      () => api.fetchUser(userId),
      User.empty(),
    );

    return (context) {
      if (isLoading.value) return const CircularProgressIndicator();
      if (error.value != null) return Text('Error: ${error.value}');
      return Text('User: ${state.value.name}');
    };
  }
}
```

- `execute()` re-runs the future manually (e.g. from a refresh button); pass `immediate: false` to skip the initial run on mount.
- Like `useAsyncData`, concurrent calls to `execute()` are latest-wins — a stale in-flight call's result is discarded.
- `useAsyncValue` is deprecated in favor of `useAsyncState`: it required an extra unpacking step over an already-fetched `AsyncValue` ref, which `useAsyncState` now returns split from the start.

## Example: Streaming Updates

```dart
class NotificationsPanel extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final notifications = useStream<NotificationEvent?>(
      notificationBus.events,
      initialValue: null,
    );

    final recent = computed(() {
      final event = notifications.value;
      if (event == null) return <NotificationEvent>[];
      return [...previousEvents.value, event]
          .take(10)
          .toList(growable: false);
    });

    return (context) => NotificationList(events: recent.value);
  }
}
```

- `useStream` disposes the subscription automatically.
- Combine the latest emission with other refs (`previousEvents` here) to build derived state.

## Sharing Async State with Descendants

```dart
const todosKey = InjectionKey<ReadonlyRef<AsyncValue<List<Todo>>>>('todos');

class TodosProvider extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final (todos, refresh) = useAsyncData<List<Todo>, void>(
      (_) => api.fetchTodos(),
    );

    provide(todosKey, todos);

    return (context) => Column(
          children: [
            ElevatedButton(onPressed: refresh, child: const Text('Refresh')),
            const TodosList(),
          ],
        );
  }
}

class TodosList extends CompositionWidget {
  const TodosList({super.key});

  @override
  Widget Function(BuildContext) setup() {
    final todos = inject(todosKey);

    return (context) => switch (todos.value) {
          AsyncLoading() => const CircularProgressIndicator(),
          AsyncError(:final errorValue) => Text('Error: $errorValue'),
          AsyncData(:final value) => ListView(
              children: [for (final todo in value) TodoTile(todo: todo)],
            ),
          _ => const SizedBox.shrink(),
        };
  }
}
```

- Provide the entire `Ref<AsyncValue<T>>` to descendants to keep reactivity.
- Consumers stay lightweight—they just switch on the async state.

## Handling Parallel Requests

When you need to run multiple futures simultaneously, use `Future.wait` inside `useAsyncData`:

```dart
final (status, _) = useAsyncData<_DashboardPayload, void>(
  (_) async {
    final [user, stats, notifications] = await Future.wait([
      api.fetchUser(),
      api.fetchStats(),
      api.fetchNotifications(),
    ]);
    return _DashboardPayload(user, stats, notifications);
  },
);
```

Wrap heavy requests with caching (e.g., keep the last result in a `Ref` and early-return) to avoid unnecessary network calls during rebuilds.

## Testing Tips

- Pass in fake services through `InjectionKey`s so that composables stay deterministic.
- Pump frames with `tester.pump()` until the async request completes.
- For `useStream`, emit test events through a `StreamController` that you control inside the test.

## Next Steps

- [Dependency Injection](./dependency-injection.md) — keep async code modular
- [Best Practices](./best-practices.md) — larger end-to-end examples
