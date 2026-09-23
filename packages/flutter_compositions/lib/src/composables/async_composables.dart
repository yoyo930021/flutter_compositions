import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/src/framework.dart';
import 'package:flutter_compositions/src/framework.dart' as fw;

/// Creates a reactive reference that tracks a Stream's latest value.
///
/// The returned [Ref] will update its value whenever the stream emits a new
/// value. The stream is automatically canceled when the component unmounts.
///
/// Example:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final stream = Stream.periodic(
///     const Duration(seconds: 1),
///     (count) => count,
///   );
///
///   final count = useStream(stream, initialValue: 0);
///
///   return (context) => Text('Count: ${count.value}');
/// }
/// ```
///
/// Example with error handling:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final error = ref<Object?>(null);
///   final data = useStream<String?>(
///     fetchDataStream(),
///     initialValue: null,
///     onError: (e, s) => error.value = e,
///   );
///
///   return (context) {
///     if (error.value != null) {
///       return Text('Error: ${error.value}');
///     }
///     return Text('Data: ${data.value ?? "Loading..."}');
///   };
/// }
/// ```
Ref<T> useStream<T>(
  Stream<T> stream, {
  required T initialValue,
  void Function(Object error, StackTrace stackTrace)? onError,
}) {
  final value = ref<T>(initialValue);

  late StreamSubscription<T> subscription;

  // Subscribe to the stream
  subscription = stream.listen(
    (newValue) {
      value.value = newValue;
    },
    // When [onError] is null, errors propagate to the zone unchanged
    // (same behavior as before this parameter existed).
    onError: onError,
  );

  // Cancel subscription on unmount
  onUnmounted(() {
    unawaited(subscription.cancel());
  });

  return value;
}

/// Creates a StreamController with automatic lifecycle management.
///
/// Returns a tuple of `(controller, stream)` where:
/// - controller: StreamController for adding events
/// - stream: Reactive Ref that tracks the latest stream value
///
/// The controller is automatically closed when the component unmounts.
///
/// Example:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final (controller, stream) = useStreamController<int>(initialValue: 0);
///
///   return (context) => Column(
///     children: [
///       Text('Value: ${stream.value}'),
///       ElevatedButton(
///         onPressed: () => controller.add(stream.value + 1),
///         child: const Text('Increment'),
///       ),
///     ],
///   );
/// }
/// ```
(StreamController<T>, Ref<T>) useStreamController<T>({
  required T initialValue,
}) {
  final controller = StreamController<T>.broadcast();
  final stream = useStream(controller.stream, initialValue: initialValue);

  onUnmounted(controller.close);

  return (controller, stream);
}

/// Result of an async operation tracked by [useFuture].
///
/// This is a sealed class similar to [AsyncSnapshot] with four possible states:
/// - [AsyncIdle]: No connection, no data
/// - [AsyncLoading]: Waiting for data
/// - [AsyncData]: Has data
/// - [AsyncError]: Has error
///
/// Unlike [AsyncSnapshot], this is a sealed class that enables exhaustive
/// pattern matching.
sealed class AsyncValue<T> {
  const AsyncValue();

  /// Creates an idle state (no connection).
  const factory AsyncValue.idle() = AsyncIdle<T>;

  /// Creates a loading state (waiting).
  const factory AsyncValue.loading() = AsyncLoading<T>;

  /// Creates a data state with the result.
  const factory AsyncValue.data(T data) = AsyncData<T>;

  /// Creates an error state.
  const factory AsyncValue.error(Object error, [StackTrace? stackTrace]) =
      AsyncError<T>;

  /// Whether the operation hasn't started yet.
  bool get isIdle => this is AsyncIdle<T>;

  /// Whether the operation is in progress (ConnectionState.waiting).
  bool get isLoading => this is AsyncLoading<T>;

  /// Whether the operation completed successfully (ConnectionState.done with
  /// data).
  bool get isData => this is AsyncData<T>;

  /// Whether the operation failed (has error).
  bool get isError => this is AsyncError<T>;

  /// Returns the data if available, null otherwise.
  T? get dataOrNull => switch (this) {
    AsyncData<T>(:final value) => value,
    _ => null,
  };

  /// Returns the error if available, null otherwise.
  Object? get errorOrNull => switch (this) {
    AsyncError<T>(:final errorValue) => errorValue,
    _ => null,
  };

  /// Returns the stack trace if available, null otherwise.
  StackTrace? get stackTraceOrNull => switch (this) {
    AsyncError<T>(:final stackTrace) => stackTrace,
    _ => null,
  };

  /// Whether the operation has finished, either with data or with an error.
  bool get isSettled => isData || isError;

  /// Whether there is data or error available.
  @Deprecated(
    'Misleading name: this is also true on error. '
    'Use isSettled, or isData when you mean "has data".',
  )
  bool get hasData => isSettled;
}

/// Idle state - no connection, no data.
///
/// Corresponds to [ConnectionState.none].
final class AsyncIdle<T> extends AsyncValue<T> {
  /// Creates an idle state.
  const AsyncIdle();
}

/// Loading state - waiting for data.
///
/// Corresponds to [ConnectionState.waiting].
final class AsyncLoading<T> extends AsyncValue<T> {
  /// Creates a loading state.
  const AsyncLoading();
}

/// Data state - operation completed successfully.
///
/// Corresponds to [ConnectionState.done] with data.
final class AsyncData<T> extends AsyncValue<T> {
  /// Creates a data state with the result.
  const AsyncData(this.value);

  /// The successful result data.
  final T value;
}

/// Error state - operation failed.
///
/// Corresponds to [ConnectionState.done] with error.
final class AsyncError<T> extends AsyncValue<T> {
  /// Creates an error state with the error and optional stack trace.
  const AsyncError(this.errorValue, [this.stackTrace]);

  /// The error that occurred.
  final Object errorValue;

  /// The stack trace of the error, if available.
  final StackTrace? stackTrace;
}

/// Creates a reactive reference that tracks a Future's state and result.
///
/// Unlike [useStream], this provides access to loading/error states.
/// The future starts immediately when setup() runs.
///
/// Returns a [Ref] containing an [AsyncValue] that tracks the operation state.
///
/// Example with pattern matching (recommended):
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final userData = useFuture(() => fetchUserData(userId));
///
///   return (context) {
///     return switch (userData.value) {
///       AsyncLoading() => const CircularProgressIndicator(),
///       AsyncError(:final errorValue) => Text('Error: $errorValue'),
///       AsyncData(:final value) => Text('User: ${value.name}'),
///       AsyncIdle() => const SizedBox.shrink(),
///     };
///   };
/// }
/// ```
///
/// Example with is-checks and safe property access:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final userData = useFuture(() => fetchUserData(userId));
///
///   return (context) {
///     final snapshot = userData.value;
///
///     if (snapshot.isLoading) {
///       return const CircularProgressIndicator();
///     }
///
///     if (snapshot.isError) {
///       return Text('Error: ${snapshot.errorOrNull}');
///     }
///
///     if (snapshot.isData) {
///       return Text('User: ${snapshot.dataOrNull?.name}');
///     }
///
///     return const SizedBox.shrink();
///   };
/// }
/// ```
///
/// Example with manual refresh:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   Future<String> fetchData() => api.getData();
///
///   final data = useFuture(fetchData);
///
///   void refresh() {
///     data.value = const AsyncValue.loading();
///     fetchData().then(
///       (result) => data.value = AsyncValue.data(result),
///       onError: (e, s) => data.value = AsyncValue.error(e, s),
///     );
///   }
///
///   return (context) => Column(
///     children: [
///       if (data.value case AsyncData(:final value))
///         Text('Data: $value'),
///       ElevatedButton(
///         onPressed: refresh,
///         child: const Text('Refresh'),
///       ),
///     ],
///   );
/// }
/// ```
Ref<AsyncValue<T>> useFuture<T>(Future<T> Function() future) {
  final value = ref<AsyncValue<T>>(const AsyncValue.loading());

  // Start the future immediately during setup — a Future's completion is
  // always asynchronous, so the ref writes happen after setup returns.
  unawaited(
    future().then(
      (result) {
        value.value = AsyncValue.data(result);
      },
      onError: (Object error, StackTrace stackTrace) {
        value.value = AsyncValue.error(error, stackTrace);
      },
    ),
  );

  return value;
}

/// Creates a reactive async operation that re-executes when watch function
/// changes.
///
/// Unlike [useFuture], this composable:
/// 1. Tracks changes in the watch function
/// 2. Automatically re-executes when watch function returns different value
/// 3. Passes watch value to the future function (if watch provided)
/// 4. Provides manual `refresh` function for triggering
/// 5. Returns detailed status and loading state
///
/// Type Parameters:
/// - `T`: The type of data returned by the future
/// - `W`: The type of value returned by the watch function (defaults to void)
///
/// Parameters:
/// - `future`: The async function to execute. Receives watch value if watch
///   function is provided
/// - `watch`: Optional function that returns a value to watch. When the
///   returned value changes, the future is automatically re-executed with the
///   new value
///
/// Returns a tuple of:
/// - `status`: Reactive AsyncValue with full state (idle/loading/data/error)
/// - `refresh`: Function to manually trigger the async operation
///
/// Derive `data` / `error` / `loading` refs from `status` with [computed]
/// when needed, or use [useAsyncState] instead if you don't need the raw
/// [AsyncValue] for pattern matching.
///
/// **Concurrency**: if `refresh` is called (or the watched value changes)
/// while a previous request is still in flight, a new request is started and
/// the previous request's result is discarded (latest-wins).
///
/// Example with watch function:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final userId = ref(1);
///
///   final (status, refresh) = useAsyncData<User, int>(
///     (id) => api.fetchUser(id), // Receives userId
///     watch: () => userId.value, // Re-executes when userId changes
///   );
///   final data = computed(() => status.value.dataOrNull);
///   final loading = computed(() => status.value.isLoading);
///
///   return (context) => Column(
///     children: [
///       if (loading.value)
///         const CircularProgressIndicator()
///       else if (data.value != null)
///         Text('User: ${data.value!.name}'),
///       TextField(
///         onChanged: (value) => userId.value = int.parse(value),
///       ),
///     ],
///   );
/// }
/// ```
///
/// Example without watch (executes once on mount):
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final (status, refresh) = useAsyncData<String, void>(
///     (_) => fetchData(),
///   );
///
///   return (context) {
///     return switch (status.value) {
///       AsyncLoading() => const CircularProgressIndicator(),
///       AsyncError(:final errorValue) => Text('Error: $errorValue'),
///       AsyncData(:final value) => Text('Data: $value'),
///       AsyncIdle() => ElevatedButton(
///           onPressed: refresh,
///           child: const Text('Load'),
///         ),
///     };
///   };
/// }
/// ```
///
/// Example with manual refresh:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final (status, refresh) = useAsyncData<List<Item>, void>(
///     (_) => api.fetchItems(),
///   );
///   final loading = computed(() => status.value.isLoading);
///
///   return (context) => Column(
///     children: [
///       if (status.value case AsyncData(:final value))
///         ...value.map((item) => ListTile(title: Text(item.name))),
///       ElevatedButton(
///         onPressed: loading.value ? null : refresh,
///         child: const Text('Refresh'),
///       ),
///     ],
///   );
/// }
/// ```
(ReadonlyRef<AsyncValue<T>> status, void Function() refresh) useAsyncData<T, W>(
  Future<T> Function(W watchValue) future, {
  W Function()? watch,
}) {
  assert(
    watch != null || null is W,
    'useAsyncData: when no `watch` function is provided, the watch type `W` '
    'must be `void` or nullable, e.g. useAsyncData<T, void>((_) => ...).',
  );

  final statusRef = ref<AsyncValue<T>>(const AsyncValue.idle());

  // Monotonically increasing request id. A newer request supersedes older
  // in-flight ones: stale completions are dropped instead of new requests.
  var requestId = 0;

  Future<void> refresh() async {
    final id = ++requestId;

    statusRef.value = const AsyncValue.loading();

    final watchValue = (watch != null ? watch() : null) as W;

    try {
      final result = await future(watchValue);
      if (id == requestId) {
        statusRef.value = AsyncValue.data(result);
      }
    } on Object catch (error, stackTrace) {
      if (id == requestId) {
        statusRef.value = AsyncValue.error(error, stackTrace);
      }
    }
  }

  // Watch the function and re-execute when it changes
  if (watch != null) {
    final watchFn = watch; // Capture to avoid shadowing
    fw.watch(watchFn, (newVal, oldVal) {
      // Only refresh if value actually changed
      if (newVal != oldVal) {
        unawaited(refresh());
      }
    });
  }

  // Execute once on mount for initial load
  onMounted(refresh);

  return (statusRef, refresh);
}

/// Reactive async state, modeled after VueUse's `useAsyncState`.
///
/// Runs [future] and exposes its progress as individual reactive refs,
/// so no wrapper type needs to be unpacked:
///
/// ```dart
/// final (state, isReady, isLoading, error, execute) = useAsyncState(
///   () => api.fetchUser(userId),
///   User.empty(),
/// );
///
/// return (context) {
///   if (isLoading.value) return const CircularProgressIndicator();
///   if (error.value != null) return Text('Error: ${error.value}');
///   return Text('User: ${state.value.name}');
/// };
/// ```
///
/// Returns a tuple of:
/// - `state`: writable [Ref] holding [initialState] until the first
///   successful execution completes
/// - `isReady`: true once the latest execution completed successfully
/// - `isLoading`: true while an execution is in flight
/// - `error`: the error of the latest failed execution, null otherwise
/// - `execute`: re-runs [future]; resolves to its result, or null on failure
///   (unless `throwError` is set)
///
/// Options (mirroring VueUse):
/// - [immediate] (default true): execute once during setup
/// - [resetOnExecute] (default true): reset `state` to [initialState] when a
///   new execution starts
/// - [throwError] (default false): rethrow from `execute` instead of only
///   capturing into `error`
/// - [onSuccess] / [onError]: completion callbacks
///
/// Differences from VueUse, by design:
/// - No `shallow` option — reactivity here is always shallow.
/// - No `delay` / `executeImmediate` — wrap the call in `Future.delayed`
///   if needed; `await execute()` replaces `then`.
///
/// **Concurrency**: like [useAsyncData], executions are latest-wins — results
/// of superseded executions are discarded.
///
/// **Callbacks vs state**: `onSuccess` / `onError` fire once per execution
/// (each `execute()` caller gets its own callbacks, matching VueUse), while
/// the shared `state` / `error` refs are latest-wins — a superseded
/// execution still fires its callbacks but never overwrites newer state.
///
/// **throwError + immediate**: with `throwError: true`, prefer
/// `immediate: false` and `await execute()` yourself — the immediate
/// kickoff is unawaited, so a rethrown error would surface as an
/// unhandled asynchronous exception.
///
/// See also [useFuture] if you prefer a single [AsyncValue] ref with
/// exhaustive pattern matching, and [useAsyncData] for watch-driven refetch.
(
  Ref<T> state,
  ReadonlyRef<bool> isReady,
  ReadonlyRef<bool> isLoading,
  ReadonlyRef<Object?> error,
  Future<T?> Function() execute,
)
useAsyncState<T>(
  Future<T> Function() future,
  T initialState, {
  bool immediate = true,
  bool resetOnExecute = true,
  bool throwError = false,
  void Function(T data)? onSuccess,
  void Function(Object error, StackTrace stackTrace)? onError,
}) {
  final state = ref<T>(initialState);
  final isReady = ref(false);
  final isLoading = ref(false);
  final errorRef = ref<Object?>(null);

  var requestId = 0;

  Future<T?> execute() async {
    final id = ++requestId;

    if (resetOnExecute) {
      state.value = initialState;
    }
    errorRef.value = null;
    isReady.value = false;
    isLoading.value = true;

    try {
      final result = await future();
      if (id == requestId) {
        state.value = result;
        isReady.value = true;
      }
      onSuccess?.call(result);
      return result;
    } on Object catch (e, stackTrace) {
      if (id == requestId) {
        errorRef.value = e;
      }
      onError?.call(e, stackTrace);
      if (throwError) {
        rethrow;
      }
      return null;
    } finally {
      if (id == requestId) {
        isLoading.value = false;
      }
    }
  }

  if (immediate) {
    // Start during setup — a Future's completion is always asynchronous,
    // so ref writes happen after setup returns.
    unawaited(execute());
  }

  return (state, isReady, isLoading, errorRef, execute);
}

/// Creates separate reactive refs for data, error, and status
/// from an AsyncValue.
///
/// **Deprecated**: prefer [useAsyncState], which returns already-split
/// `state` / `isLoading` / `error` refs directly instead of requiring this
/// extra unpacking step. If you need the raw [AsyncValue] for exhaustive
/// pattern matching, read from the ref returned by [useFuture] or
/// [useAsyncData] directly instead of calling this function.
///
/// This is a convenience composable that splits an [AsyncValue] into individual
/// reactive references for easier access to data, error, and the full status.
///
/// Returns a tuple of:
/// - `data`: Reactive reference to the result data (null if not available)
/// - `error`: Reactive reference to the error (null if no error)
/// - `loading`: Reactive reference to whether the operation is in progress
/// - `isSettled`: Reactive reference to whether the operation has completed
///   (either with data or an error)
///
/// Example:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final statusRef = useFuture(() => fetchUserData());
///   final (data, error, loading, isSettled) = useAsyncValue(statusRef);
///
///   return (context) => Column(
///     children: [
///       if (error.value != null)
///         Text('Error: ${error.value}')
///       else if (data.value != null)
///         Text('User: ${data.value!.name}')
///       else
///         const CircularProgressIndicator(),
///     ],
///   );
/// }
/// ```
///
/// Example with useAsyncData:
/// ```dart
/// @override
/// Widget Function(BuildContext) setup() {
///   final (statusRef, refresh) = useAsyncData<String, void>(
///     (_) => api.getData(),
///   );
///   final (data, error, loading, _) = useAsyncValue(statusRef);
///
///   return (context) => Column(
///     children: [
///       if (error.value != null)
///         Text('Error: ${error.value}'),
///       if (data.value != null)
///         Text('Data: ${data.value}'),
///       ElevatedButton(
///         onPressed: loading.value ? null : refresh,
///         child: const Text('Refresh'),
///       ),
///     ],
///   );
/// }
/// ```
@Deprecated(
  'Use useAsyncState for direct state/isLoading/error refs, or pattern '
  'match on the AsyncValue directly. Will be removed in 0.3.0.',
)
(
  ReadonlyRef<T?> data,
  ReadonlyRef<Object?> error,
  ReadonlyRef<bool> loading,
  ReadonlyRef<bool> isSettled,
)
useAsyncValue<T>(ReadonlyRef<AsyncValue<T>> statusRef) {
  final dataRef = computed(() => statusRef.value.dataOrNull);
  final errorRef = computed(() => statusRef.value.errorOrNull);
  final loadingRef = computed(() => statusRef.value.isLoading);
  final settledRef = computed(() => statusRef.value.isSettled);

  return (dataRef, errorRef, loadingRef, settledRef);
}
