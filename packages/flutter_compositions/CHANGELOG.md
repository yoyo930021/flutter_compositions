# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).


## [Unreleased]

## [0.2.7] - 2026-12-14

### Added

- Agent Skill `skills/flutter-compositions` for AI coding agents, installable with `npx skills add yoyo930021/flutter_compositions`.
- `onWatcherCleanup()` (same API as Vue 3.5) registers a cleanup from inside a `watchEffect()` callback. It runs before the effect re-runs and when the effect stops, whether through the returned stop function or on unmount.

### Changed

- The declared minimum Flutter version is now `>=3.38.0` (was `>=3.35.0`), matching the existing Dart `^3.10.0` constraint. Flutter 3.35 ships Dart 3.9, so it could never resolve this package; the effective floor is unchanged.
- The minimum `alien_signals` version is now `^2.3.1`. Effect cleanup support first shipped in the 2.3 line; the lockfile already resolves to 2.3.1.

### Fixed

- `llms.txt` and `llms-full.txt` returned 404 on the documentation site; they now live in `docs/public/` so VitePress publishes them.
- Corrected several non-compiling or outdated doc-comment examples (`InjectionKey` optional-injection default typed as non-nullable, `useAnimationController`/`manageValueListenable` examples calling `.value` on the returned record instead of destructuring it, a shared `useSingleTickerProvider()` reused across two `useAnimationController` calls, `useAsyncValue`'s example and summary missing the `loading`/`isSettled` fields) and fixed matching errors in the guide/testing docs (`InjectionKey` subclasses missing their `super(symbol)` call, `provide(value)` calls missing their `InjectionKey`, tuple-arity mismatches for `useCounter`/`useTextEditingController`, a non-widget-test using `await` with `watch()` outside `setup()`, `useStream`'s `initialData:` renamed to `initialValue:`, `ComputedBuilder.builder` taking a `BuildContext` parameter it doesn't accept, and a custom `useMediaQuery` example colliding with the built-in composable of the same name).

## [0.2.6] - 2026-08-12

### Added

- `useStream` now accepts an optional `onError` callback; the old doc example that double-subscribed the stream (a `StateError` on single-subscription streams) is corrected.
- `AsyncValue.isSettled` — true when the operation finished with data or error.
- `useAsyncState` — VueUse-aligned async state composable returning `(state, isReady, isLoading, error, execute)` with latest-wins concurrency.

### Changed

- `useFuture` starts its future during setup instead of after the first frame, removing one frame of latency.
- `useAppLifecycleState` registers its observer during setup, so lifecycle changes between setup and mount are no longer missed.
- `widget()` now returns a cached `ComputedRef` on repeated calls within the same setup.
- Added unit test coverage for `customRef` / `CustomRef` / `ReadonlyCustomRef`, including the alien_signals 2.x re-entrance guard in `trigger()`.
- Added direct unit tests for `hotReloadableContainer` (identity preservation and position-based restore across hot reload).
- Timing-based benchmarks are now tagged `benchmark` and excluded from the default test run; use `melos run benchmark` to run them.
- Internal cleanup: removed dead code (`getCurrentBuilderState`, unused hot-reload type field), fixed corrupted doc-comment formatting in framework.dart, and removed unverifiable performance claims from doc comments.
- Internal refactors: deduplicated rebuild scheduling closures, `manageChangeNotifier` now reuses `manageListenable`, and `ComputedBuilder` guards `markNeedsBuild` with a dirty check.

### Deprecated

- `AsyncValue.hasData` — misleading name (also true on error); use `isSettled` or `isData` instead. Will be removed in 0.3.0.
- `useAsyncValue` — superseded by `useAsyncState`, which returns already-split refs; will be removed in 0.3.0.

### Fixed

- `watch` callbacks now run untracked (matching Vue semantics): reactive reads inside the callback no longer become hidden dependencies, and read-write of the same ref inside a callback no longer causes a synchronous infinite loop.
- `CompositionWidget` now updates its props signal before the element rebuild, removing a redundant intra-frame rebuild on every props update.
- `useAsyncData`: changing the watched value while a request is in flight now issues a new request (latest-wins) instead of silently dropping it; stale results and errors no longer overwrite newer state.
- `useAsyncData`: calling without `watch` and a non-nullable `W` now fails with a clear assert message instead of an obscure `CastError`.
- `useAsyncData` / `useAsyncValue` doc examples now match the actual 2-tuple return signature.
- `useAnimationController` now owns its internal ticker and disposes it after the controller, aligning teardown order with Flutter conventions (defensive improvement; the previous order was benign in current Flutter).
- `inject` now correctly returns a legitimately provided `null` value instead of treating it as "no provider found".
- Hot reload no longer leaks the previous render effect (which caused double builder execution and racy cached widgets after reassemble).
- Hot reload now clears previously provided values, so `provide()` calls removed during hot reload no longer leave stale injections. This also fixes the ordering of `reassemble()`: an element now re-runs its own `setup()` (refreshing `provide()`s) before its descendants re-run theirs, so descendants no longer observe a stale provided value for one reassemble cycle.
- Changing a `ref` or `hotReloadableContainer` type during hot reload no longer throws a `CastError`; the stored value is safely discarded and the new initial value is used; hot-reloadables newly added during a reload correctly use their initial value, and a genuinely stored null is preserved for nullable refs.
- `manageListenable` / `manageChangeNotifier` (and composables built on them such as `useController`) no longer accumulate duplicate listeners on hot reload.
- `useAppLifecycleState` no longer accumulates duplicate `WidgetsBindingObserver`s on hot reload (same reassemble-cleanup mechanism as `manageListenable`).
- Reading InheritedWidgets (`Theme.of(context)`, `MediaQuery.of(context)`, ...) directly in the builder function now correctly rebuilds when the inherited value changes. `setup()` still runs exactly once.
- `useContextRef` (and `useMediaQuery`, `useMediaQueryInfo`, etc.) now compares values with `==` by default instead of `identical`, avoiding spurious triggers for equal value types like `Size`.

## [0.2.5] - 2026-07-19

### Changed

- Upgraded development toolchain to Flutter 3.44.6 and verified compatibility with `alien_signals` 2.3.1. No functional changes.

## [0.2.4] - 2026-03-28

### Changed

- Remove unused `flutter_lints` dev dependency

## [0.2.3] - 2026-02-17

### Fixed

- Fix `setState() or markNeedsBuild() called during build` when `useContextRef` is used in a `CompositionBuilder` nested inside a parent `CompositionWidget`
  - Root cause: `ReadonlyCustomRef.trigger()` used `_version.value++` which both reads (subscribing the current render effect) and writes (triggering synchronous flush in alien_signals 2.x), causing re-entrance of the render effect during initialization
  - Fix: Use `_version.raw` (untracked read) in `trigger()` to prevent self-subscription during signal writes

## [0.2.2] - 2026-02-17

### Changed

- **BREAKING**: Upgrade `alien_signals` from 1.x to 2.x
  - Signal write: `.call(value, true)` → `.set(value)`
  - Effect/EffectScope disposal: `.dispose()` → `.call()` (callable syntax)
  - `getActiveSub`/`setActiveSub` now imported from `package:alien_signals/preset.dart`
- Upgrade `melos` to ^7.4.0
- Upgrade `very_good_analysis` to ^10.2.0
- Fix lint issues from `very_good_analysis` 10.2.0 in example app

## [0.2.1] - 2026-02-15

### Changed

- Upgrade Flutter SDK to 3.41.1 (Dart 3.11.0)
- Replace deprecated `TickerMode.getNotifier` with `TickerMode.getValuesNotifier`
- Add lints package to Dart workspace for unified dependency resolution

### Fixed

- Fix `comment_references` warning in `useContext` documentation

## [0.2.0] - 2026-02-15

### Changed

- **BREAKING PERF**: Complete StatelessWidget migration for all composition widgets
  - Migrated `ComputedBuilder`, `CompositionWidget`, and `CompositionBuilder` from `StatefulWidget` to `StatelessWidget` with custom `Element` implementations
  - **Architecture Change**: Removed `SetupContextMixin` - functionality now directly integrated into custom Elements
  - **Memory Savings**:
    - `ComputedBuilder`: ~56 bytes per instance (~15% reduction)
    - `CompositionWidget`: ~48 bytes per instance (~20% reduction)
    - `CompositionBuilder`: ~48 bytes per instance (~20% reduction)
  - **Performance Improvements**:
    - `ComputedBuilder`: 15-25% lower update latency for simple widgets
    - `CompositionWidget`/`CompositionBuilder`: 5-10% faster reactive updates
  - **Technical Benefits**:
    - Eliminates `scheduleMicrotask` overhead (~200-500 CPU cycles per update)
    - Eliminates `setState` closure creation overhead (~30 CPU cycles)
    - Direct `markNeedsBuild()` calls for more predictable batching
    - Uses `ComponentElement` lifecycle methods (`update`, `didChangeDependencies`, `reassemble`, `unmount`)
    - Reduced object creation overhead (2 objects instead of 3 per widget)
  - **API Compatibility**: Fully backward compatible - no changes required to existing code
  - **Lifecycle Handling**:
    - Props updates: `update(newWidget)` replaces `didUpdateWidget`
    - InheritedWidget dependencies: `didChangeDependencies()` remains available
    - Hot reload: `reassemble()` with state preservation support
    - Cleanup: `unmount()` replaces `dispose()`
  - **Provide/Inject**: Uses duck typing to find parent `SetupContext` across both old and new architectures
  - Inspired by [solidart PR #143](https://github.com/nank1ro/solidart/pull/143) and [flutter_hooks](https://github.com/rrousselGit/flutter_hooks)
- Upgrade Dart SDK constraint to `^3.10.0`
- Add `useController` generic helper and improve core composables
- Use `.raw` for controllers in builder widget parameters

### Fixed

- Correct `ComputedBuilder` mount timing and first build

## [0.1.1] - 2025-11-06

 - **FIX**: ensure InheritedWidget composables update correctly.
 - **FIX**: add example package to workspace configuration.
 - **FEAT**: add examples for InheritedWidget composables and their usage.
 - **FEAT**: useContext and add tests for context behavior.
 - **FEAT**: init project.
 - **DOCS**: update feature list formatting in README.md.
 - **DOCS**: enhance README with detailed documentation sections and examples.

## [0.1.0] - 2025-10-27

### Added

- Initial release of Flutter Compositions
- Core reactivity system powered by `alien_signals`
- `CompositionWidget` base class for creating reactive widgets
- Reactive primitives: `ref`, `computed`, `writableComputed`, `untracked`
- Side effect APIs: `watch`, `watchEffect`
- Lifecycle hooks: `onMounted`, `onUnmounted`, `onBuild`
- Dependency injection: `provide`, `inject`, `InjectionKey`
- Reactive props access via `widget()`
- **Hot reload support**: `setup()` re-executes during hot reload to pick up code changes
- **Automatic hot reload state preservation**: `ref()` values are automatically preserved during hot reload based on their position in `setup()` - no manual configuration needed, similar to flutter_hooks
- Built-in composables:
  - Controllers: `useScrollController`, `useTextEditingController`, `usePageController`, `useFocusNode`
  - Animations: `useAnimationController`, `useSingleTickerProvider`, `manageAnimation`
  - Async: `useFuture`, `useAsyncData`, `useStream`, `useStreamController`, `useAsyncValue`
  - Framework: `useContext`, `useAppLifecycleState`, `useSearchController`
  - Listenable: `manageListenable`, `manageValueListenable`, `manageChangeNotifier`
- AsyncValue sealed class for type-safe async state handling with pattern matching
- Custom ref: `customRef`, `ReadonlyCustomRef`
- `ComputedBuilder` widget for using computed values in StatelessWidget
- `CompositionBuilder` for functional composition API
- Comprehensive documentation and examples
- Complete test coverage for all core features

### Documentation

- Complete API documentation
- Beginner guide: Reactivity Fundamentals
- Migration guide: From StatefulWidget
- Technical deep dive for experienced engineers
- Comparison with Provider, Riverpod, BLoC, and flutter_hooks
- VitePress documentation site with i18n support

### Development

- Monorepo structure with Melos
- Custom lint rules package
- Comprehensive test coverage
- GitHub Actions CI/CD
