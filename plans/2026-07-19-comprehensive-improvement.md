# Flutter Compositions 全面改善計劃

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 修正五份審查發現的所有正確性 bug（核心框架 4 項、composables 3 項、lint 規則 4 項）、發佈流程風險與文件錯誤，並完成品質重構——全程零 breaking change。

**Architecture:** 依嚴重度分四個 Phase：P0 核心正確性 → P1 框架/lint 正確性與測試防護 → P2 發佈流程與文件 → P3 品質重構。每個 task 皆為獨立可測試、可獨立 commit 的單位，採 TDD（先寫失敗測試，再實作）。

**Tech Stack:** Flutter (fvm 3.44.6) / Dart / alien_signals 2.x / Melos workspace / analysis_server_plugin (analyzer ^12.1.0) / analyzer_testing / GitHub Actions / VitePress

## Global Constraints

- **零 breaking change**：所有公開 API 簽章與語意維持不變；語意修正一律走「新增 API + `@Deprecated` 舊 API」路徑。
- **analyzer 依賴停留在 `^12.1.0`**：analyzer 14 升級另開計劃，本計劃內不得變更 analyzer 版本。
- **每個 task 的 commit 必須同步在對應套件的 `CHANGELOG.md` 的 `## [Unreleased]` 下新增條目**（Keep a Changelog 格式：`### Added` / `### Changed` / `### Fixed` / `### Removed`）。核心套件改動 → `packages/flutter_compositions/CHANGELOG.md`；lints 改動 → `packages/flutter_compositions_lints/CHANGELOG.md`。
- **測試指令**：核心套件在 `packages/flutter_compositions/` 下跑 `fvm flutter test <file>`；lints 套件在 `packages/flutter_compositions_lints/` 下跑 `fvm dart test <file>`。
- **每個 task 完成後**：跑該 task 的測試 + `melos run analyze` 確認無新警告，然後 commit（conventional commits 格式）。
- Commit message 結尾附：
  ```
  Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>
  ```
- 搜尋一律用 `rg`，禁止 `grep`。

## 檔案結構總覽

| 檔案 | 變更 |
|---|---|
| `packages/flutter_compositions/lib/src/framework.dart` | Task 1, 6, 7, 7b, 8, 9, 23, 24 |
| `packages/flutter_compositions/lib/src/compositions.dart` | Task 2, 7b, 23 |
| `packages/flutter_compositions/lib/src/composables/async_composables.dart` | Task 3, 19, 21, 21b, 22 |
| `packages/flutter_compositions/lib/src/composables/animation_composables.dart` | Task 4 |
| `packages/flutter_compositions/lib/src/composables/listenable_composables.dart` | Task 8, 24 |
| `packages/flutter_compositions/lib/src/composables/inherited_widget_composables.dart` | Task 20 |
| `packages/flutter_compositions/lib/src/composables/framework_composables.dart` | Task 22 |
| `packages/flutter_compositions/lib/src/composition_builder.dart` | Task 7, 9, 23, 24 |
| `packages/flutter_compositions/lib/src/computed_builder.dart` | Task 23, 24 |
| `packages/flutter_compositions_lints/lib/src/utils/setup_utils.dart`（新建） | Task 11, 14 |
| `packages/flutter_compositions_lints/lib/src/lints/*.dart` | Task 11, 12, 13, 14 |
| `.github/workflows/publish.yml` / `test.yml` / `docs.yml` / `pr.yml` | Task 15, 16, 26 |
| `docs/lints/rules.md` / `docs/lints/index.md` / `docs/llms-full.txt` | Task 18 |
| `docs/guide/built-in-composables.md` / `docs/guide/custom-ref.md`（新建） | Task 18, 27 |
| `scripts/generate-llms.mjs`（新建） | Task 26 |
| 測試新檔：`test/props_update_timing_test.dart`、`test/watch_untracked_test.dart`、`test/use_async_data_race_test.dart`、`test/custom_ref_test.dart`、`test/hot_reloadable_container_test.dart`、`test/inherited_widget_builder_reactivity_test.dart`、`test/helpers/hot_reload_helpers.dart` | Task 1, 2, 3, 5, 9, 10, 25 |

---

# Phase 1 — P0 核心正確性修正

### Task 1: Props 更新延遲一幀修正

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart:1053-1062`
- Test: `packages/flutter_compositions/test/props_update_timing_test.dart`（新建）

**Interfaces:**
- Consumes: `_CompositionElement.update()`、`_widgetSignal`（框架內部）
- Produces: 無新 API；行為變更——props 更新在同一幀渲染

**問題**：`update()` 先呼叫 `super.update(newWidget)`（StatelessElement 會同步 rebuild，回傳舊的 `_cachedWidget`），之後才 `_widgetSignal.set(newWidget)`，導致新 props 慢一幀才顯示。

- [ ] **Step 1: 寫失敗測試**

建立 `packages/flutter_compositions/test/props_update_timing_test.dart`：

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

class _Label extends CompositionWidget {
  const _Label({required this.text});

  final String text;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();
    return (context) =>
        Text(props.value.text, textDirection: TextDirection.ltr);
  }
}

void main() {
  testWidgets('props update renders in the same frame', (tester) async {
    await tester.pumpWidget(const _Label(text: 'A'));
    expect(find.text('A'), findsOneWidget);

    await tester.pumpWidget(const _Label(text: 'B'));
    // 修正前：此 pump 完成後畫面仍是 'A'（慢一幀）
    expect(find.text('B'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/props_update_timing_test.dart`
Expected: FAIL —— `Expected: exactly one matching candidate / Actual: zero`（找到的是 'A'）

- [ ] **Step 3: 實作修正**

`framework.dart` 中 `_CompositionElement.update()` 由：

```dart
  @override
  void update(CompositionWidget newWidget) {
    super.update(newWidget);

    // Update the widget signal to trigger reactive updates for props

    if (_initialized) {
      _widgetSignal.set(newWidget);
    }
  }
```

改為（signal 更新移到 `super.update()` 之前，讓同步 rebuild 讀到新 props 產生的 cache）：

```dart
  @override
  void update(CompositionWidget newWidget) {
    // Set the signal BEFORE super.update() triggers the synchronous
    // rebuild, so the render effect refreshes the cached widget with the
    // new props within this frame instead of one frame late.
    if (_initialized) {
      _widgetSignal.set(newWidget);
    }

    super.update(newWidget);
  }
```

- [ ] **Step 4: 執行測試確認通過 + 跑全部核心測試（防回歸）**

Run: `cd packages/flutter_compositions && fvm flutter test test/props_update_timing_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

在 `packages/flutter_compositions/CHANGELOG.md` 的 `## [Unreleased]` 下新增：

```markdown
### Fixed

- `CompositionWidget` props updates now render in the same frame instead of one frame late.
```

```bash
git add packages/flutter_compositions/lib/src/framework.dart packages/flutter_compositions/test/props_update_timing_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: render props updates in the same frame"
```

---

### Task 2: `watch` callback 改為 untracked 執行

**Files:**
- Modify: `packages/flutter_compositions/lib/src/compositions.dart:248-285`
- Test: `packages/flutter_compositions/test/watch_untracked_test.dart`（新建）

**Interfaces:**
- Consumes: `watch<T>(source, callback, {immediate})`、`untracked<T>()`（同一 part 檔已定義）
- Produces: 無新 API；行為變更——callback 內的 reactive 讀取不再成為 watch 的依賴（對齊 Vue 語意）

**問題**：callback 直接在 effect body 內執行，callback 中任何 `ref.value` 讀取都被登記為依賴；callback 讀寫同一 ref 會造成同步無限迴圈（alien_signals 為同步 flush）。

- [ ] **Step 1: 寫失敗測試**

建立 `packages/flutter_compositions/test/watch_untracked_test.dart`：

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('watch callback reads are not tracked as dependencies',
      (tester) async {
    late Ref<int> a;
    late Ref<int> b;
    var calls = 0;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          a = ref(0);
          b = ref(0);
          watch(() => a.value, (_, __) {
            calls++;
            b.value; // 讀取 b —— 不應成為 watch 的依賴
          });
          return (context) => const SizedBox();
        },
      ),
    );

    a.value = 1;
    await tester.pump();
    expect(calls, 1);

    b.value = 99; // 修正前：這會再次觸發 callback
    await tester.pump();
    expect(calls, 1);
  });

  testWidgets('watch callback that reads and writes a ref does not loop',
      (tester) async {
    late Ref<int> trigger;
    late Ref<int> counter;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          trigger = ref(0);
          counter = ref(0);
          watch(() => trigger.value, (_, __) {
            // 讀 + 寫同一個 ref：修正前造成同步無限迴圈
            counter.value = counter.value + 1;
          });
          return (context) => const SizedBox();
        },
      ),
    );

    trigger.value = 1;
    await tester.pump();
    expect(counter.value, 1);
  });

  testWidgets('immediate callback is also untracked', (tester) async {
    late Ref<int> a;
    late Ref<int> b;
    var calls = 0;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          a = ref(0);
          b = ref(0);
          watch(
            () => a.value,
            (_, __) {
              calls++;
              b.value;
            },
            immediate: true,
          );
          return (context) => const SizedBox();
        },
      ),
    );

    expect(calls, 1);
    b.value = 5;
    await tester.pump();
    expect(calls, 1); // immediate 分支的讀取也不應被追蹤
  });
}
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/watch_untracked_test.dart`
Expected: FAIL（第 1、3 個測試 `calls` 變 2；第 2 個測試 stack overflow 或逾時）

- [ ] **Step 3: 實作修正**

`compositions.dart` 中 `watch` 的 effect body 由：

```dart
  final effect = signals.effect(() {
    final newValue = source();
    if (isFirst) {
      isFirst = false;
      if (immediate) {
        callback(newValue, null);
      }
      previousValue = newValue;
    } else {
      callback(newValue, previousValue);
      previousValue = newValue;
    }
  });
```

改為（callback 以 `untracked` 包裹，只有 `source()` 建立依賴，對齊 Vue 的 watch 語意）：

```dart
  final effect = signals.effect(() {
    final newValue = source();
    if (isFirst) {
      isFirst = false;
      if (immediate) {
        untracked(() => callback(newValue, null));
      }
      previousValue = newValue;
    } else {
      final oldValue = previousValue;
      untracked(() => callback(newValue, oldValue));
      previousValue = newValue;
    }
  });
```

- [ ] **Step 4: 執行測試確認通過 + 全套件回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/watch_untracked_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `watch` callbacks now run untracked (matching Vue semantics): reactive reads inside the callback no longer become hidden dependencies, and read-write of the same ref inside a callback no longer causes a synchronous infinite loop.
```

```bash
git add packages/flutter_compositions/lib/src/compositions.dart packages/flutter_compositions/test/watch_untracked_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: run watch callbacks untracked to match Vue semantics"
```

---

### Task 3: `useAsyncData` 競態修正（請求序號）+ docstring 修正

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/async_composables.dart:304-441`
- Test: `packages/flutter_compositions/test/use_async_data_race_test.dart`（新建）

**Interfaces:**
- Consumes: `ref`、`fw.watch`、`onMounted`、`AsyncValue<T>`
- Produces: 簽章不變 `(ReadonlyRef<AsyncValue<T>> status, void Function() refresh) useAsyncData<T, W>(Future<T> Function(W), {W Function()? watch})`；行為變更——新請求取代舊請求（最新優先），過期結果被丟棄

**問題**：(a) `refresh()` 開頭 `if (statusRef.value.isLoading) return;` 導致 watch 在載入中變更時新請求被靜默丟棄，畫面停留在過期資料；(b) 無 watch 且 `W` 非 nullable 時 `null as W` 丟 CastError；(c) docstring 宣稱回傳三元組 `(status, loading, refresh)`，實際為二元組，照文件寫會編譯失敗。

- [ ] **Step 1: 寫失敗測試**

建立 `packages/flutter_compositions/test/use_async_data_race_test.dart`：

```dart
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('watch change during loading issues a new request',
      (tester) async {
    final completers = <int, Completer<String>>{};
    final requested = <int>[];
    late Ref<int> id;
    late ReadonlyRef<AsyncValue<String>> status;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          id = ref(1);
          final (s, _) = useAsyncData<String, int>(
            (value) {
              requested.add(value);
              return (completers[value] = Completer<String>()).future;
            },
            watch: () => id.value,
          );
          status = s;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump(); // onMounted -> fetch(1)
    expect(requested, [1]);

    id.value = 2; // fetch(1) 尚未完成時切換
    await tester.pump();
    // 修正前：因 isLoading 早退，第二次請求被丟棄，requested 仍為 [1]
    expect(requested, [1, 2]);

    completers[1]!.complete('user1'); // 過期結果較晚才回來
    await tester.pump();
    // 過期結果不得覆蓋狀態（此時應仍在等待 fetch(2)）
    expect(status.value.isLoading, isTrue);

    completers[2]!.complete('user2');
    await tester.pump();
    expect(status.value.dataOrNull, 'user2');
  });

  testWidgets('stale error is also dropped', (tester) async {
    final completers = <int, Completer<String>>{};
    late Ref<int> id;
    late ReadonlyRef<AsyncValue<String>> status;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          id = ref(1);
          final (s, _) = useAsyncData<String, int>(
            (value) => (completers[value] = Completer<String>()).future,
            watch: () => id.value,
          );
          status = s;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump();
    id.value = 2;
    await tester.pump();

    completers[1]!.completeError(StateError('stale failure'));
    await tester.pump();
    expect(status.value.isError, isFalse); // 過期錯誤不得寫入

    completers[2]!.complete('fresh');
    await tester.pump();
    expect(status.value.dataOrNull, 'fresh');
  });
}
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/use_async_data_race_test.dart`
Expected: FAIL —— `expect(requested, [1, 2])` 得到 `[1]`

- [ ] **Step 3: 實作修正**

`async_composables.dart` 中 `useAsyncData` 的函式本體（`:397-441`）由現行實作改為：

```dart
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
```

重點差異：
1. 移除 `if (statusRef.value.isLoading) return;`（新請求取代舊請求）。
2. 以 `requestId` 序號守衛寫入，過期結果/錯誤一律丟棄。
3. 新增 `assert(watch != null || null is W, ...)`，把無 watch + 非 nullable `W` 的誤用從難懂的 CastError 變成明確的 assert 訊息。
4. 合併原本 if/else 兩個相同的 `onMounted(refresh)`。

- [ ] **Step 4: 修正 docstring（同檔 `:325-441` 的文件註解）**

將 doc 中「Returns a tuple of: `status` / `loading` / `refresh`」段落改為：

```
/// Returns a tuple of:
/// - `status`: Reactive AsyncValue with full state (idle/loading/data/error)
/// - `refresh`: Function to manually trigger the async operation
///
/// Use [useAsyncValue] to split the status into `data` / `error` / `loading`
/// refs when needed.
```

並把三個範例中所有 `final (status, loading, refresh) = useAsyncData<...>` 解構改為二元組，`loading.value` 的用法改為透過 `useAsyncValue`。以第一個範例為準（其餘兩個範例比照修改）：

```dart
/// final userId = ref(1);
///
/// final (status, refresh) = useAsyncData<User, int>(
///   (id) => api.fetchUser(id), // Receives userId
///   watch: () => userId.value, // Re-executes when userId changes
/// );
/// final (data, error, loading, _) = useAsyncValue(status);
///
/// return (context) => Column(
///   children: [
///     if (loading.value)
///       const CircularProgressIndicator()
///     else if (data.value != null)
///       Text('User: ${data.value!.name}'),
///     TextField(
///       onChanged: (value) => userId.value = int.parse(value),
///     ),
///   ],
/// );
```

同時修正 `useAsyncValue` docstring 中 `useAsyncData<String>(() => api.getData())` 的錯誤範例（`:474-495`）為：

```dart
/// final (statusRef, refresh) = useAsyncData<String, void>(
///   (_) => api.getData(),
/// );
/// final (data, error, loading, _) = useAsyncValue(statusRef);
```

新增行為說明到 `useAsyncData` doc：

```
/// **Concurrency**: if `refresh` is called (or the watched value changes)
/// while a previous request is still in flight, a new request is started and
/// the previous request's result is discarded (latest-wins).
```

- [ ] **Step 5: 執行測試確認通過 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/use_async_data_race_test.dart && fvm flutter test test/async_composables_test.dart && fvm flutter test`
Expected: 全部 PASS（若 `async_composables_test.dart` 有依賴「loading 中 refresh 被忽略」的舊測試，改寫該測試以符合 latest-wins 語意）

- [ ] **Step 6: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `useAsyncData`: changing the watched value while a request is in flight now issues a new request (latest-wins) instead of silently dropping it; stale results and errors no longer overwrite newer state.
- `useAsyncData`: calling without `watch` and a non-nullable `W` now fails with a clear assert message instead of an obscure `CastError`.
- `useAsyncData` / `useAsyncValue` doc examples now match the actual 2-tuple return signature.
```

```bash
git add packages/flutter_compositions/lib/src/composables/async_composables.dart packages/flutter_compositions/test/use_async_data_race_test.dart packages/flutter_compositions/test/async_composables_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: latest-wins concurrency for useAsyncData and correct its docs"
```

---

### Task 4: `useAnimationController` ticker 釋放順序修正

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/animation_composables.dart:217-253`
- Test: `packages/flutter_compositions/test/animation_composables_test.dart`（新增測試案例）

**Interfaces:**
- Consumes: `SingleTickerProvider`（同檔）、`onBuild`、`onUnmounted`、`manageAnimation`
- Produces: 簽章不變；行為變更——內建 ticker 改由 `useAnimationController` 掌控生命週期，保證 `controller.dispose()` 先於 `ticker.dispose()`

**問題**：`vsync ?? useSingleTickerProvider()` 會先註冊 `onUnmounted(ticker.dispose)`，而 onUnmounted 為 FIFO 正序執行，導致 unmount 時 ticker 先於 controller 被釋放；若動畫仍在跑（`repeat()`），`controller.stop()/dispose()` 對已釋放的 ticker 操作會觸發 debug assertion。

- [ ] **Step 1: 寫失敗測試**

在 `packages/flutter_compositions/test/animation_composables_test.dart` 的 `main()` 內新增：

```dart
  testWidgets('unmounting while animation is running does not throw',
      (tester) async {
    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (controller, _) = useAnimationController(
            duration: const Duration(seconds: 1),
          );
          onMounted(controller.repeat);
          return (context) => const SizedBox();
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(const SizedBox()); // unmount 時動畫仍在跑
    expect(tester.takeException(), isNull);
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/animation_composables_test.dart`
Expected: FAIL —— unmount 時拋出 Ticker/AnimationController assertion（`takeException()` 非 null 或測試框架直接報 exception）

- [ ] **Step 3: 實作修正**

`animation_composables.dart` 的 `useAnimationController` 本體由：

```dart
  final tickerProvider = vsync ?? useSingleTickerProvider();
  ...
  onUnmounted(() {
    // Stop the controller before disposing to prevent "active ticker" assertion
    controller
      ..stop(canceled: false)
      ..dispose();
  });
```

改為（內建 ticker 不再走 `useSingleTickerProvider()` 的自我註冊路徑，改由本 composable 在同一個 `onUnmounted` 內以正確順序釋放）：

```dart
  // When no external vsync is given, this composable owns the internal
  // ticker provider so the controller is always disposed BEFORE its ticker.
  // (useSingleTickerProvider would register ticker.dispose first, and
  // onUnmounted callbacks run in FIFO order.)
  final internalTicker = vsync == null ? SingleTickerProvider() : null;
  if (internalTicker != null) {
    onBuild(internalTicker.updateTickerMode);
  }
  final tickerProvider = vsync ?? internalTicker!;

  final controller = AnimationController(
    value: value,
    duration: duration,
    reverseDuration: reverseDuration,
    debugLabel: debugLabel,
    lowerBound: lowerBound,
    upperBound: upperBound,
    vsync: tickerProvider,
    animationBehavior: animationBehavior,
  );

  // AnimationController is an Animation<double>, so we use manageAnimation
  // for listener management, and manually handle disposal
  final (managedController, animValue) =
      manageAnimation<AnimationController, double>(controller);

  onUnmounted(() {
    // Stop the controller before disposing to prevent "active ticker"
    // assertion, then dispose the internal ticker last.
    controller
      ..stop(canceled: false)
      ..dispose();
    internalTicker?.dispose();
  });

  return (managedController, animValue);
```

並在 `useSingleTickerProvider` 的 dartdoc 加註（外部 vsync 情境的已知限制）：

```
/// **Ordering note**: when you pass this provider to
/// [useAnimationController] via `vsync:`, call `useAnimationController`
/// AFTER `useSingleTickerProvider` in setup, and avoid leaving the
/// animation running at unmount, because this provider disposes its ticker
/// in FIFO order with other `onUnmounted` callbacks.
```

- [ ] **Step 4: 執行測試確認通過 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/animation_composables_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `useAnimationController`: the internally created ticker is now disposed after the controller, fixing a debug-mode assertion when unmounting while an animation is still running.
```

```bash
git add packages/flutter_compositions/lib/src/composables/animation_composables.dart packages/flutter_compositions/test/animation_composables_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: dispose internal ticker after AnimationController"
```

---

# Phase 2 — P1 框架與 lint 正確性

### Task 5: `custom_ref.dart` 單元測試補齊

**Files:**
- Test: `packages/flutter_compositions/test/custom_ref_test.dart`（新建；不修改實作）

**Interfaces:**
- Consumes: `customRef`、`CustomRef`、`ReadonlyCustomRef`、`computed`（皆為公開 export）
- Produces: 回歸保護——特別是 `trigger()` 內 `_version.value = _version.raw + 1` 的 re-entrance 防護邏輯

- [ ] **Step 1: 寫測試（此 task 為補測試，測試應直接通過；重點是鎖住現有行為）**

建立 `packages/flutter_compositions/test/custom_ref_test.dart`：

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('customRef', () {
    test('trigger() notifies dependents', () {
      var external = 0;
      final custom = customRef<int>(
        getter: (track) {
          track();
          return external;
        },
        setter: (v, trigger) {
          external = v;
          trigger();
        },
      );

      final doubled = computed(() => custom.value * 2);
      expect(doubled.value, 0);

      external = 5; // 外部變更但未 trigger
      expect(doubled.value, 0); // computed 不應失效

      custom.trigger();
      expect(doubled.value, 10);
    });

    test('setter controls when updates are triggered', () {
      var internal = 0;
      final custom = customRef<int>(
        getter: (track) {
          track();
          return internal;
        },
        setter: (v, trigger) {
          internal = v; // 刻意不呼叫 trigger（debounce 情境）
        },
      );

      final mirror = computed(() => custom.value);
      expect(mirror.value, 0);

      custom.value = 3;
      expect(mirror.value, 0); // setter 未 trigger，不更新

      custom.trigger();
      expect(mirror.value, 3);
    });

    test('.raw reads without establishing a dependency', () {
      var external = 0;
      final custom = ReadonlyCustomRef<int>(
        getter: (track) {
          track();
          return external;
        },
      );

      var computeCount = 0;
      final viaRaw = computed(() {
        computeCount++;
        return custom.raw;
      });

      expect(viaRaw.value, 0);
      expect(computeCount, 1);

      external = 1;
      custom.trigger();

      // .raw 未建立依賴 -> computed 不失效、不重算
      expect(viaRaw.value, 0);
      expect(computeCount, 1);
    });

    test(
        'trigger() inside a reactive computation does not subscribe it '
        'to the internal version signal (alien_signals 2.x re-entrance guard)',
        () {
      var runs = 0;
      final custom = ReadonlyCustomRef<int>(
        getter: (track) {
          track();
          return 0;
        },
      );

      // 此 computed「不讀 value」，只呼叫 trigger()
      final c = computed(() {
        runs++;
        custom.trigger();
        return runs;
      });

      expect(c.value, 1);

      // 若 trigger() 內部使用 tracked read（_version.value++ 而非 .raw+1），
      // 上面的 computed 會意外訂閱 _version，這裡就會被重算而變成 2。
      custom.trigger();
      expect(c.value, 1);
    });

    test('wrapping a Listenable', () {
      final notifier = ValueNotifier<int>(0);
      final custom = ReadonlyCustomRef<ValueNotifier<int>>(
        getter: (track) {
          track();
          return notifier;
        },
      );
      notifier.addListener(custom.trigger);

      final v = computed(() => custom.value.value);
      expect(v.value, 0);

      notifier.value = 7;
      expect(v.value, 7);

      notifier.removeListener(custom.trigger);
      notifier.dispose();
    });
  });
}
```

- [ ] **Step 2: 執行測試確認通過**

Run: `cd packages/flutter_compositions && fvm flutter test test/custom_ref_test.dart`
Expected: 全部 PASS（若 re-entrance guard 測試失敗，表示發現了真實回歸，回報而非改測試）

- [ ] **Step 3: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Changed

- Added unit test coverage for `customRef` / `CustomRef` / `ReadonlyCustomRef`, including the alien_signals 2.x re-entrance guard in `trigger()`.
```

```bash
git add packages/flutter_compositions/test/custom_ref_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "test: add unit tests for customRef and ReadonlyCustomRef"
```

---

### Task 6: `provide(key, null)` 與「未提供」可區分

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart:316-327`（`getProvided`）、`:730-786`（`inject`）
- Test: `packages/flutter_compositions/test/provide_inject_parent_child_test.dart`（新增案例）

**Interfaces:**
- Consumes: `SetupContextImpl.getProvided`、`inject<T>`、既有 sentinel `_NoDefaultValue`
- Produces: `getProvided` 內部改以 sentinel 表示「未找到」；`inject` 公開行為修正——合法提供的 `null` 能被注入

- [ ] **Step 1: 寫失敗測試**

在 `packages/flutter_compositions/test/provide_inject_parent_child_test.dart` 的 `main()` 內新增：

```dart
  testWidgets('provide(key, null) is distinguishable from missing provider',
      (tester) async {
    final key = InjectionKey<String?>('nullable-key');
    String? injected = 'untouched';

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          provide(key, null);
          return (context) => CompositionBuilder(
            setup: () {
              injected = inject(key, defaultValue: 'fallback');
              return (c) => const SizedBox();
            },
          );
        },
      ),
    );

    // 修正前：null 被當成「未提供」而回傳 'fallback'
    expect(injected, isNull);
  });

  testWidgets('a null provide shadows an ancestor non-null provide',
      (tester) async {
    final key = InjectionKey<String?>('shadow-key');
    String? injected = 'untouched';

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          provide(key, 'ancestor-value');
          return (context) => CompositionBuilder(
            setup: () {
              provide(key, null); // 子層以 null 覆蓋
              return (c) => CompositionBuilder(
                setup: () {
                  injected = inject(key, defaultValue: 'fallback');
                  return (cc) => const SizedBox();
                },
              );
            },
          );
        },
      ),
    );

    expect(injected, isNull); // 不是 'ancestor-value' 也不是 'fallback'
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/provide_inject_parent_child_test.dart`
Expected: 新增的兩個測試 FAIL（得到 `'fallback'`）

- [ ] **Step 3: 實作修正**

`framework.dart`：

(a) 在 `_NoDefaultValue` 類別旁新增未找到 sentinel：

```dart
/// Sentinel returned by [SetupContextImpl.getProvided] when no provider
/// exists for a key, so a legitimately provided `null` can be told apart
/// from "not found".
class _ProvidedNotFound {
  const _ProvidedNotFound();
}

const _providedNotFound = _ProvidedNotFound();
```

(b) `SetupContextImpl.getProvided` 改為：

```dart
  @override
  dynamic getProvided(Object key) {
    // Check current context
    if (_provided.containsKey(key)) {
      return _provided[key];
    }

    // Check parent contexts
    return parent?.getProvided(key) ?? _providedNotFound;
  }
```

（注意：`parent?.getProvided(key)` 找不到時，parent 鏈的最深層會回傳 `_providedNotFound`；parent 為 null 時 `??` 補上 sentinel。合法提供的 `null` 只會出現在 `containsKey` 為 true 的分支，不受 `??` 影響——但 parent 鏈中合法的 null 會被 `??` 吃掉！因此 parent 遞迴必須改寫如下，不能用 `??`）：

```dart
  @override
  dynamic getProvided(Object key) {
    // Check current context
    if (_provided.containsKey(key)) {
      return _provided[key];
    }

    // Check parent contexts
    final parent = this.parent;
    if (parent == null) {
      return _providedNotFound;
    }
    return parent.getProvided(key);
  }
```

（採用上面第二版；第一版 `??` 寫法是錯的，列出僅為警示。）

(c) `inject` 中的判斷由：

```dart
  final value = context.getProvided(key);

  if (value == null) {
```

改為：

```dart
  final value = context.getProvided(key);

  if (identical(value, _providedNotFound)) {
```

其餘錯誤訊息與 default 邏輯不變。

- [ ] **Step 4: 執行測試確認通過 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/provide_inject_parent_child_test.dart && fvm flutter test test/composition_builder_provide_inject_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `inject` now correctly returns a legitimately provided `null` value instead of treating it as "no provider found".
```

```bash
git add packages/flutter_compositions/lib/src/framework.dart packages/flutter_compositions/test/provide_inject_parent_child_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: distinguish provided null from missing provider in inject"
```

---

### Task 7: Hot reload 修正——釋放舊 render effect、清空 provided

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart`（`SetupContextImpl` 新增 `clearProvided()`；`_reassembleSetupContext` `:1109-1149`）
- Modify: `packages/flutter_compositions/lib/src/composition_builder.dart:274-300`（`_reassembleSetupContext`）
- Test: `packages/flutter_compositions/test/hot_reload_test.dart`（新增案例）

**Interfaces:**
- Consumes: `SetupContextImpl.disposeRenderEffect()`（已存在）、`clearCache()`、`initializeRenderEffect()`
- Produces: `SetupContextImpl.clearProvided()`（package 內部方法，簽章 `void clearProvided()`）

**問題**：(a) reassemble 從未呼叫 `disposeRenderEffect()`——render effect 建立於 effectScope 之外，`effectScope?.call()` 清不掉它，重建後舊 effect 仍訂閱 `_widgetSignal`，下次 props 更新時新舊兩個 effect 都觸發；(b) `_provided` 未清空，移除的 provide 殘留舊值。

- [ ] **Step 1: 寫失敗測試**

在 `packages/flutter_compositions/test/hot_reload_test.dart` 新增（測試檔頂層新增 widget 類別，`main()` 內新增案例）：

```dart
class _BuilderRunCounter extends CompositionWidget {
  const _BuilderRunCounter({super.key, required this.text});

  final String text;

  static int builderRuns = 0;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();
    return (context) {
      builderRuns++;
      return Text(props.value.text, textDirection: TextDirection.ltr);
    };
  }
}
```

```dart
  testWidgets('reassemble disposes the old render effect', (tester) async {
    _BuilderRunCounter.builderRuns = 0;

    await tester.pumpWidget(const _BuilderRunCounter(text: 'A'));
    await tester.binding.reassembleApplication();
    await tester.pump();

    final runsBeforeUpdate = _BuilderRunCounter.builderRuns;

    await tester.pumpWidget(const _BuilderRunCounter(text: 'B'));

    // 修正前：舊 + 新兩個 render effect 都訂閱 _widgetSignal，各執行一次 => +2
    expect(_BuilderRunCounter.builderRuns - runsBeforeUpdate, 1);
    expect(find.text('B'), findsOneWidget);
  });

  testWidgets('reassemble clears stale provided values', (tester) async {
    final key = InjectionKey<String>('reassemble-provided');
    var provideIt = true;
    String? injected;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          if (provideIt) {
            provide(key, 'stale');
          }
          return (context) => CompositionBuilder(
            setup: () {
              injected = inject(key, defaultValue: 'missing');
              return (c) => const SizedBox();
            },
          );
        },
      ),
    );
    expect(injected, 'stale');

    provideIt = false; // 模擬 hot reload 移除了 provide
    await tester.binding.reassembleApplication();
    await tester.pump();

    expect(injected, 'missing'); // 修正前：殘留 'stale'
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reload_test.dart`
Expected: 兩個新測試 FAIL

- [ ] **Step 3: 實作修正**

(a) `framework.dart` 的 `SetupContextImpl`（放在 `clearCallbacks()` 附近）新增：

```dart
  /// Clears all provided values (used for hot reload, so removed provide()
  /// calls do not leave stale values behind).
  void clearProvided() {
    _provided.clear();
  }
```

(b) `framework.dart` 的 `_CompositionElement._reassembleSetupContext` 開頭 cascade 改為：

```dart
    _setupContext
      ..previousHotReloadableValues = _captureHotReloadableValues()
      ..resetHotReload()
      ..disposeRenderEffect()
      ..effectScope?.call()
      ..clearCallbacks()
      ..clearHotReloadables()
      ..clearProvided()
      ..clearCache();
```

(c) `composition_builder.dart` 的 `_CompositionBuilderElement._reassembleSetupContext` 開頭 cascade 同樣加入 `..disposeRenderEffect()` 與 `..clearProvided()`：

```dart
    _setupContext
      ..previousHotReloadableValues = _captureHotReloadableValues()
      ..resetHotReload()
      ..disposeRenderEffect()
      ..effectScope?.call()
      ..clearCallbacks()
      ..clearHotReloadables()
      ..clearProvided()
      ..clearCache();
```

- [ ] **Step 4: 執行測試確認通過 + 全部 hot reload 相關測試回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reload_test.dart test/hot_reload_real_scenario_test.dart test/hot_reload_controller_test.dart test/manual_hot_reload_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- Hot reload no longer leaks the previous render effect (which caused double builder execution and racy cached widgets after reassemble).
- Hot reload now clears previously provided values, so `provide()` calls removed during hot reload no longer leave stale injections.
```

```bash
git add packages/flutter_compositions/lib/src/framework.dart packages/flutter_compositions/lib/src/composition_builder.dart packages/flutter_compositions/test/hot_reload_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: dispose old render effect and clear provided values on hot reload"
```

---

### Task 7b: Hot reload 型別變更不再拋 CastError

**Files:**
- Modify: `packages/flutter_compositions/lib/src/compositions.dart:105-124`（`ref()`）
- Modify: `packages/flutter_compositions/lib/src/framework.dart:56-80`（`hotReloadableContainer`）
- Test: `packages/flutter_compositions/test/hot_reload_test.dart`（新增案例）

**Interfaces:**
- Produces: 簽章不變。hot reload 中若某位置的 ref/container 型別改變（如 `ref(0)` 改成 `ref('x')`），舊值以 `is T` 檢查後安全捨棄、落回新的初始值，不再拋 `CastError`

- [ ] **Step 1: 寫失敗測試**

`hot_reload_test.dart` 新增：

```dart
  testWidgets('changing a ref type across hot reload falls back to initial',
      (tester) async {
    var useStringVariant = false;
    Object? currentValue;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          // 同一個位置的 ref，在「hot reload 後的新程式碼」改變了型別
          if (useStringVariant) {
            currentValue = ref('fresh').value;
          } else {
            currentValue = ref(0).value;
          }
          return (context) => const SizedBox();
        },
      ),
    );
    expect(currentValue, 0);

    useStringVariant = true; // 模擬 hot reload 改了型別
    await tester.binding.reassembleApplication();
    await tester.pump();

    // 修正前：`0 as String?` 拋 CastError；修正後安全落回新初始值
    expect(currentValue, 'fresh');
    expect(tester.takeException(), isNull);
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reload_test.dart`
Expected: FAIL —— reassemble 期間拋出 `TypeError`/`CastError`

- [ ] **Step 3: 實作修正**

(a) `compositions.dart` `ref()` 的還原邏輯由：

```dart
  final refInstance = Ref<T>(
    setupContext?.previousHotReloadableValues?[setupContext.hotReloadableIndex]
            as T? ??
        initialValue,
  );
```

改為：

```dart
  final storedValue =
      setupContext?.previousHotReloadableValues?[setupContext
          .hotReloadableIndex];

  // Use `is T` instead of a cast: if the ref's type changed during hot
  // reload, fall back to the new initial value instead of throwing.
  final refInstance = Ref<T>(storedValue is T ? storedValue : initialValue);
```

(b) `framework.dart` `hotReloadableContainer` 的還原邏輯由：

```dart
  final value =
      context!.previousHotReloadableValues?[context.hotReloadableIndex] as T? ??
      createFn();
```

改為：

```dart
  final storedValue =
      context!.previousHotReloadableValues?[context.hotReloadableIndex];

  // Use `is T` instead of a cast: if the container's type changed during
  // hot reload, recreate instead of throwing.
  final value = storedValue is T ? storedValue : createFn();
```

- [ ] **Step 4: 測試 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reload_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: CHANGELOG + commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` `### Fixed`：

```markdown
- Changing a `ref` or `hotReloadableContainer` type during hot reload no longer throws a `CastError`; the stored value is safely discarded and the new initial value is used.
```

```bash
git add packages/flutter_compositions/lib/src/compositions.dart packages/flutter_compositions/lib/src/framework.dart packages/flutter_compositions/test/hot_reload_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: tolerate type changes of hot-reloadable state during reassemble"
```

---

### Task 8: Hot reload 修正——`manage*` listener 累加洩漏

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart`（`SetupContextImpl` 新增 reassemble cleanup 機制）
- Modify: `packages/flutter_compositions/lib/src/composition_builder.dart`（reassemble 時執行 cleanups）
- Modify: `packages/flutter_compositions/lib/src/composables/listenable_composables.dart:35-103`
- Test: `packages/flutter_compositions/test/hot_reload_listener_leak_test.dart`（新建）

**Interfaces:**
- Consumes: `getCurrentSetupContext()`、`SetupContextImpl`
- Produces: `SetupContextImpl.addReassembleCleanup(VoidCallback callback)` 與 `SetupContextImpl.runReassembleCleanups()`（package 內部）；`manageListenable` / `manageChangeNotifier` 在 hot reload 時正確移除舊 listener

**問題**：`manage*` 在 setup body 直接 `addListener`，移除只靠 `onUnmounted`。但 reassemble 走 `clearCallbacks()`（清空但不執行 onUnmounted）＋重跑 setup，對 `hotReloadableContainer` 保留的物件（如 `useController` 的 controller）而言，舊 listener 沒被移除、新 setup 又加一次 → 每次 hot reload 累加一個 listener。

- [ ] **Step 1: 寫失敗測試**

建立 `packages/flutter_compositions/test/hot_reload_listener_leak_test.dart`：

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingNotifier extends ChangeNotifier {
  int listenerCount = 0;

  @override
  void addListener(VoidCallback listener) {
    listenerCount++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listenerCount--;
    super.removeListener(listener);
  }
}

void main() {
  testWidgets('hot reload does not accumulate manageListenable listeners',
      (tester) async {
    final notifier = _CountingNotifier();

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          manageListenable(notifier);
          return (context) => const SizedBox();
        },
      ),
    );
    expect(notifier.listenerCount, 1);

    await tester.binding.reassembleApplication();
    await tester.pump();
    expect(notifier.listenerCount, 1); // 修正前：2

    await tester.binding.reassembleApplication();
    await tester.pump();
    expect(notifier.listenerCount, 1); // 修正前：3

    await tester.pumpWidget(const SizedBox()); // unmount
    expect(notifier.listenerCount, 0);

    notifier.dispose();
  });
}
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reload_listener_leak_test.dart`
Expected: FAIL —— reassemble 後 `listenerCount` 為 2

- [ ] **Step 3: 實作 SetupContextImpl 的 reassemble cleanup 機制**

`framework.dart` 的 `SetupContextImpl` 新增欄位與方法（放在 `_buildCallbacks` 欄位與 `clearCallbacks()` 附近）：

```dart
  final List<VoidCallback> _reassembleCleanups = [];

  /// Registers [callback] to run right before setup() is re-executed during
  /// hot reload (reassemble).
  ///
  /// Used by composables that imperatively attach listeners to objects that
  /// survive hot reload (e.g. contents of [hotReloadableContainer]), so the
  /// stale listener from the previous setup() run is detached first.
  void addReassembleCleanup(VoidCallback callback) {
    _reassembleCleanups.add(callback);
  }

  /// Runs and clears all reassemble cleanups (used for hot reload).
  void runReassembleCleanups() {
    for (final callback in _reassembleCleanups) {
      callback();
    }
    _reassembleCleanups.clear();
  }
```

並在 `dispose()` 內加一行清理（unmount 路徑不執行、只釋放記憶體）：

```dart
    _reassembleCleanups.clear();
```

- [ ] **Step 4: 兩個 element 的 reassemble 呼叫 cleanups**

`framework.dart` 與 `composition_builder.dart` 的 `_reassembleSetupContext` cascade（Task 7 修改後的版本）在 `..disposeRenderEffect()` 之後插入 `..runReassembleCleanups()`：

```dart
    _setupContext
      ..previousHotReloadableValues = _captureHotReloadableValues()
      ..resetHotReload()
      ..disposeRenderEffect()
      ..runReassembleCleanups()
      ..effectScope?.call()
      ..clearCallbacks()
      ..clearHotReloadables()
      ..clearProvided()
      ..clearCache();
```

- [ ] **Step 5: `manageListenable` / `manageChangeNotifier` 註冊 cleanup**

`listenable_composables.dart` 的 `manageListenable` 改為：

```dart
ReadonlyRef<T> manageListenable<T extends Listenable>(T listenable) {
  final custom = ReadonlyCustomRef<T>(
    getter: (track) {
      track(); // Establish dependency
      return listenable;
    },
  );

  void listener() {
    custom.trigger(); // Manually trigger when listenable notifies
  }

  void detach() {
    listenable.removeListener(listener);
  }

  listenable.addListener(listener);

  onUnmounted(detach);

  // Hot reload re-runs setup() and re-attaches a listener; detach the stale
  // one first so listeners don't accumulate on hot-reload-preserved objects.
  final context = getCurrentSetupContext();
  if (context is SetupContextImpl) {
    context.addReassembleCleanup(detach);
  }

  return custom;
}
```

`manageChangeNotifier` 比照（listener 部分同樣加 `addReassembleCleanup(detach)`；`dispose` 仍只留在 `onUnmounted`）：

```dart
ReadonlyRef<T> manageChangeNotifier<T extends ChangeNotifier>(T notifier) {
  final custom = ReadonlyCustomRef<T>(
    getter: (track) {
      track();
      return notifier;
    },
  );

  void listener() {
    custom.trigger();
  }

  void detach() {
    notifier.removeListener(listener);
  }

  notifier.addListener(listener);

  onUnmounted(() {
    detach();
    notifier.dispose();
  });

  final context = getCurrentSetupContext();
  if (context is SetupContextImpl) {
    context.addReassembleCleanup(detach);
  }

  return custom;
}
```

注意：`listenable_composables.dart` 已 `import 'package:flutter_compositions/src/framework.dart'`，`SetupContextImpl` 與 `getCurrentSetupContext` 皆可直接使用。

- [ ] **Step 6: 執行測試確認通過 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reload_listener_leak_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 7: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `manageListenable` / `manageChangeNotifier` (and composables built on them such as `useController`) no longer accumulate duplicate listeners on hot reload.
```

```bash
git add packages/flutter_compositions/lib/src/framework.dart packages/flutter_compositions/lib/src/composition_builder.dart packages/flutter_compositions/lib/src/composables/listenable_composables.dart packages/flutter_compositions/test/hot_reload_listener_leak_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: detach stale listeners before re-running setup on hot reload"
```

---

### Task 9: Builder 對 InheritedWidget 具響應性（setup 不重跑）

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart`（`SetupContextImpl.initializeRenderEffect` `:329-372`、`_CompositionElement.didChangeDependencies` `:1064-1073`）
- Modify: `packages/flutter_compositions/lib/src/composition_builder.dart:239-244`（`didChangeDependencies`）
- Test: `packages/flutter_compositions/test/inherited_widget_builder_reactivity_test.dart`（新建）

**Interfaces:**
- Consumes: `signals.signal`、`signals.effect`、`triggerBuild`
- Produces: `SetupContextImpl.notifyDependenciesChanged()`（package 內部，簽章 `void notifyDependenciesChanged()`）；行為變更——builder 內直接 `Theme.of(context)` / `MediaQuery.of(context)` 等讀取會在 InheritedWidget 變更時正確更新（先前靜默失效）。**setup 絕不重跑**（僅 builder 重跑）。

**設計**：在 render effect 內讀取一個內部 `_dependenciesSignal`；`didChangeDependencies` 改為遞增該 signal，讓 effect 以新的 context 值重跑 builder 並更新 cache。原本 `didChangeDependencies` 直接呼叫的 `triggerBuild` 已在 effect 內執行，不會重複。

- [ ] **Step 1: 寫失敗測試**

建立 `packages/flutter_compositions/test/inherited_widget_builder_reactivity_test.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThemedText extends CompositionWidget {
  const _ThemedText();

  static int setupRuns = 0;

  @override
  Widget Function(BuildContext) setup() {
    setupRuns++;
    return (context) {
      // 直接在 builder 讀 InheritedWidget —— 應具響應性
      final brightness = Theme.of(context).brightness;
      return Text('$brightness', textDirection: TextDirection.ltr);
    };
  }
}

void main() {
  testWidgets(
      'builder re-runs when an InheritedWidget dependency changes '
      '(setup must NOT re-run)', (tester) async {
    _ThemedText.setupRuns = 0;

    await tester.pumpWidget(
      Theme(
        data: ThemeData(brightness: Brightness.light),
        child: const _ThemedText(),
      ),
    );
    expect(find.text('Brightness.light'), findsOneWidget);

    await tester.pumpWidget(
      Theme(
        data: ThemeData(brightness: Brightness.dark),
        child: const _ThemedText(),
      ),
    );
    // 修正前：cache 陳舊，仍顯示 Brightness.light
    expect(find.text('Brightness.dark'), findsOneWidget);
    expect(_ThemedText.setupRuns, 1);
  });

  testWidgets('CompositionBuilder builder also reacts to InheritedWidget',
      (tester) async {
    var setupRuns = 0;

    Widget app(Brightness brightness) => Theme(
          data: ThemeData(brightness: brightness),
          child: CompositionBuilder(
            key: const ValueKey('cb'),
            setup: () {
              setupRuns++;
              return (context) => Text(
                    '${Theme.of(context).brightness}',
                    textDirection: TextDirection.ltr,
                  );
            },
          ),
        );

    await tester.pumpWidget(app(Brightness.light));
    expect(find.text('Brightness.light'), findsOneWidget);

    await tester.pumpWidget(app(Brightness.dark));
    expect(find.text('Brightness.dark'), findsOneWidget);
    expect(setupRuns, 1);
  });
}
```

（注意第二個測試：`CompositionBuilder` 的 `setup` closure 每次 build 都是新實例，但 `update()` 不重跑 setup，加 `key` 確保 element 重用；`setupRuns` 斷言驗證這點。）

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/inherited_widget_builder_reactivity_test.dart`
Expected: FAIL —— 變更後仍顯示 `Brightness.light`

- [ ] **Step 3: 實作 `SetupContextImpl` 修改**

`framework.dart` 的 `SetupContextImpl` 新增欄位（放在 `_renderEffect` 附近）：

```dart
  /// Bumped by [notifyDependenciesChanged] so the render effect re-runs the
  /// builder when InheritedWidget dependencies of the element change.
  signals.WritableSignal<int>? _dependenciesSignal;

  int _dependenciesVersion = 0;
```

`initializeRenderEffect` 的 effect 建立段改為：

```dart
    _dependenciesSignal ??= signals.signal(0);
    final dependenciesSignal = _dependenciesSignal!;

    _renderEffect = signals.effect(() {
      // Track InheritedWidget dependency changes so builders that read
      // context (Theme.of, MediaQuery.of, ...) stay up to date.
      dependenciesSignal.call();

      // Trigger build callbacks before builder execution
      triggerBuild(context);

      final newWidget = builder(context);

      // Update cached widget
      _cachedWidget = newWidget;

      // For subsequent updates (not first build), schedule rebuild
      // The first build happens during effect creation
      if (!isFirstRun) {
        scheduleRebuild();
      }

      isFirstRun = false;
    });
```

並新增方法（放在 `disposeRenderEffect()` 附近）：

```dart
  /// Notifies the render effect that InheritedWidget dependencies changed.
  ///
  /// Called from the element's didChangeDependencies. The render effect
  /// re-runs the builder (and onBuild callbacks) with fresh context values;
  /// setup() is never re-executed.
  void notifyDependenciesChanged() {
    _dependenciesSignal?.set(++_dependenciesVersion);
  }
```

- [ ] **Step 4: 兩個 element 的 `didChangeDependencies` 改呼叫新方法**

`framework.dart` `_CompositionElement`：

```dart
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Re-run the builder (which also triggers build callbacks) when
    // InheritedWidget dependencies change.
    if (_initialized) {
      _setupContext.notifyDependenciesChanged();
    }
  }
```

`composition_builder.dart` `_CompositionBuilderElement`：

```dart
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      _setupContext.notifyDependenciesChanged();
    }
  }
```

- [ ] **Step 5: 執行測試確認通過 + 全套回歸（特別注意 useMediaQuery/useTheme 相關測試）**

Run: `cd packages/flutter_compositions && fvm flutter test test/inherited_widget_builder_reactivity_test.dart && fvm flutter test test/use_media_query_reactivity_test.dart test/use_media_query_dynamic_update_test.dart test/inherited_widget_composables_test.dart && fvm flutter test`
Expected: 全部 PASS。若 `useContextRef` 相關測試因「builder 額外重跑一次」的次數斷言失敗，檢視該斷言是否數的是 onBuild 次數——行為上 onBuild 觸發次數不變（原本 didChangeDependencies 也會 triggerBuild 一次），數 builder 次數的斷言才需要依新語意更新。

- [ ] **Step 6: 更新框架文件註解與 CHANGELOG 並 commit**

`framework.dart` 中 `CompositionWidget.setup` 的 dartdoc（`:919-923` 附近）：

原文：
```
/// Note: Do NOT access InheritedWidgets (Theme, MediaQuery, etc.) in setup.
/// Access them in the returned builder function instead, as setup only runs
/// once.
```

維持不變（此描述在修正後成立——builder 內存取現在真正具響應性）。

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- Reading InheritedWidgets (`Theme.of(context)`, `MediaQuery.of(context)`, ...) directly in the builder function now correctly rebuilds when the inherited value changes. `setup()` still runs exactly once.
```

```bash
git add packages/flutter_compositions/lib/src/framework.dart packages/flutter_compositions/lib/src/composition_builder.dart packages/flutter_compositions/test/inherited_widget_builder_reactivity_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: make builder reactive to InheritedWidget dependency changes"
```

---

### Task 10: `hotReloadableContainer` 直接測試

**Files:**
- Test: `packages/flutter_compositions/test/hot_reloadable_container_test.dart`（新建；不修改實作）

**Interfaces:**
- Consumes: `hotReloadableContainer<T>(T Function() createFn, {String? debugLabel})`（公開 export）

- [ ] **Step 1: 寫測試（鎖住現有行為）**

建立 `packages/flutter_compositions/test/hot_reloadable_container_test.dart`：

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('preserves the same instance across hot reload',
      (tester) async {
    final created = <Object>[];
    late Object current;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          current = hotReloadableContainer(() {
            final instance = Object();
            created.add(instance);
            return instance;
          });
          return (context) => const SizedBox();
        },
      ),
    );

    final first = current;
    expect(created, hasLength(1));

    await tester.binding.reassembleApplication();
    await tester.pump();

    expect(identical(current, first), isTrue); // 同一實例被保留
    expect(created, hasLength(1)); // createFn 不重跑
  });

  testWidgets('multiple containers are restored by position', (tester) async {
    late String a;
    late int b;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          a = hotReloadableContainer(() => 'first');
          b = hotReloadableContainer(() => 42);
          return (context) => const SizedBox();
        },
      ),
    );
    expect((a, b), ('first', 42));

    await tester.binding.reassembleApplication();
    await tester.pump();
    expect((a, b), ('first', 42)); // 位置對應恢復，型別不錯亂
  });

  test('throws outside of setup()', () {
    expect(
      () => hotReloadableContainer(() => 1),
      throwsA(isA<AssertionError>()),
    );
  });
}
```

- [ ] **Step 2: 執行測試確認通過**

Run: `cd packages/flutter_compositions && fvm flutter test test/hot_reloadable_container_test.dart`
Expected: 全部 PASS（若失敗即為真實 bug，回報而非改測試）

- [ ] **Step 3: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]`（併入 Task 5 建立的 `### Changed` 段落）：

```markdown
- Added direct unit tests for `hotReloadableContainer` (identity preservation and position-based restore across hot reload).
```

```bash
git add packages/flutter_compositions/test/hot_reloadable_container_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "test: add direct tests for hotReloadableContainer"
```

---

### Task 11: Lints 共用 setup 判斷 util（修正 no_conditional_composition 邏輯反轉 + 間接繼承漏抓）

**Files:**
- Create: `packages/flutter_compositions_lints/lib/src/utils/setup_utils.dart`
- Modify: `packages/flutter_compositions_lints/lib/src/lints/no_conditional_composition.dart:104-124`
- Modify: `packages/flutter_compositions_lints/lib/src/lints/no_async_setup.dart:49-61`、`controller_lifecycle.dart:67-79`、`ensure_reactive_props.dart:49-61`、`no_logic_in_builder.dart:59-71`、`prefer_raw_controller.dart:65-77`
- Test: `packages/flutter_compositions_lints/test/lints/no_conditional_composition_test.dart`、`no_async_setup_test.dart`（新增案例）

**Interfaces:**
- Consumes: analyzer 12 AST/element API（`ClassDeclaration.declaredFragment?.element`、`InterfaceElement.allSupertypes`）
- Produces: `bool isCompositionWidgetSetup(MethodDeclaration node)`——6 條規則共用；修正兩個 bug：(a) no_conditional_composition 在 `classNode == null`（頂層/區域函式名為 setup）時未 return；(b) 全部規則對間接繼承（`class Foo extends BaseWidget`，`BaseWidget extends CompositionWidget`）失效

- [ ] **Step 1: 寫失敗測試**

`no_conditional_composition_test.dart` 的測試類別內新增：

```dart
  Future<void> test_topLevelSetupFunction_noDiagnostic() async {
    // 頂層函式剛好叫 setup，與 CompositionWidget 無關——不得檢查
    await assertNoDiagnostics('''
Object? ref(int v) => null;

Object? setup() {
  if (true) {
    return ref(0);
  }
  return null;
}
''');
  }

  Future<void> test_indirectInheritance() async {
    // 經由中介基底類別繼承 CompositionWidget，規則仍應生效
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

abstract class BaseWidget extends CompositionWidget {}

class MyWidget extends BaseWidget {
  @override
  Widget Function(BuildContext) setup() {
    if (true) {
      final count = ref(0);
    }
    return (context) => Widget();
  }
}
''',
      [lint(0, 0)], // 佔位：先跑一次測試，將錯誤訊息回報的實際 offset/length 填回
    );
  }
```

`no_async_setup_test.dart` 的測試類別內新增：

```dart
  Future<void> test_indirectInheritance_asyncSetup() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

abstract class BaseWidget extends CompositionWidget {}

class MyWidget extends BaseWidget {
  @override
  Future<Widget Function(BuildContext)> setup() async {
    return (context) => Widget();
  }
}
''',
      [lint(0, 0)], // 佔位：同上，以實際回報值填回
    );
  }
```

（`lint(offset, length)` 的實際數值：analyzer_testing 失敗訊息會列出實際診斷位置，跑完 Step 2 後把數值填回、再跑一次確認 PASS 的斷言位置正確。這是此測試框架的標準流程，與既有測試的 magic offset 一致。）

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions_lints && fvm dart test test/lints/no_conditional_composition_test.dart test/lints/no_async_setup_test.dart`
Expected: FAIL —— `test_topLevelSetupFunction_noDiagnostic` 出現不該有的診斷；兩個 indirectInheritance 測試沒有任何診斷（或 offset 不符——依訊息填回正確值）

- [ ] **Step 3: 建立共用 util**

建立 `packages/flutter_compositions_lints/lib/src/utils/setup_utils.dart`：

```dart
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// Returns whether [node] is the `setup()` method of a class whose
/// superclass chain reaches `CompositionWidget`.
///
/// Uses the resolved element model so indirect inheritance
/// (`class Base extends CompositionWidget {}` then `class Foo extends Base`)
/// is recognized. Falls back to the syntactic superclass name when
/// resolution is unavailable.
bool isCompositionWidgetSetup(MethodDeclaration node) {
  if (node.name.lexeme != 'setup') return false;

  final classNode = node.thisOrAncestorOfType<ClassDeclaration>();
  if (classNode == null) return false;

  final element = classNode.declaredFragment?.element;
  if (element != null) {
    return element.allSupertypes
        .any((type) => type.element.name == 'CompositionWidget');
  }

  // Fallback: syntactic check on the direct superclass only.
  return classNode.extendsClause?.superclass.name.lexeme ==
      'CompositionWidget';
}

/// Collects every builder function returned from anywhere inside a setup()
/// body — including returns nested in `if`/`switch` — without descending
/// into nested function expressions (their returns are not setup's).
List<FunctionExpression> collectReturnedBuilders(FunctionBody body) {
  if (body is ExpressionFunctionBody) {
    final expression = body.expression;
    return [if (expression is FunctionExpression) expression];
  }

  final collector = _ReturnedBuilderCollector();
  body.visitChildren(collector);
  return collector.builders;
}

class _ReturnedBuilderCollector extends RecursiveAstVisitor<void> {
  final List<FunctionExpression> builders = [];

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // Do not descend into nested functions.
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    final expression = node.expression;
    if (expression is FunctionExpression) {
      builders.add(expression);
    }
    super.visitReturnStatement(node);
  }
}
```

（`collectReturnedBuilders` 供 Task 14 使用，一併建立。若 analyzer 12 的 element API 名稱與上面不符——例如 `declaredFragment?.element` 或 `allSupertypes` 編譯錯誤——依編譯器提示改用對應的新命名（`element3` 等），不得改回 `toString()` 字串比對。）

- [ ] **Step 4: 六條規則改用共用 util**

以 `no_conditional_composition.dart` 為例，`_Visitor.visitMethodDeclaration` 改為：

```dart
import 'package:flutter_compositions_lints/src/utils/setup_utils.dart';
```

```dart
  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (!isCompositionWidgetSetup(node)) return;

    // Visit the setup method body to find composition
    // API calls
    final bodyVisitor = _ConditionalCompositionVisitor(rule);
    node.body.visitChildren(bodyVisitor);
  }
```

其餘 5 個檔案（`no_async_setup.dart`、`controller_lifecycle.dart`、`ensure_reactive_props.dart`、`no_logic_in_builder.dart`、`prefer_raw_controller.dart`）將各自 `visitMethodDeclaration` 開頭那段「name 檢查 + classNode + extendsClause + superclass 字串比對」全部替換為同一行 `if (!isCompositionWidgetSetup(node)) return;`，其後邏輯不動。

- [ ] **Step 5: 執行全部 lints 測試**

Run: `cd packages/flutter_compositions_lints && fvm dart test`
Expected: 全部 PASS（含既有測試——mock 的 `class MyWidget extends CompositionWidget` 在 element 模型下 `allSupertypes` 包含 `CompositionWidget`，行為相容）

- [ ] **Step 6: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions_lints/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `flutter_compositions_no_conditional_composition` no longer analyzes unrelated top-level or local functions named `setup`.
- All rules now recognize widgets that extend `CompositionWidget` indirectly through an intermediate base class.

### Changed

- Extracted the shared "is this a CompositionWidget setup()" check into an internal utility used by all rules.
```

```bash
git add packages/flutter_compositions_lints/lib/src/utils/setup_utils.dart packages/flutter_compositions_lints/lib/src/lints/ packages/flutter_compositions_lints/test/lints/no_conditional_composition_test.dart packages/flutter_compositions_lints/test/lints/no_async_setup_test.dart packages/flutter_compositions_lints/CHANGELOG.md
git commit -m "fix(lints): shared type-based CompositionWidget setup detection"
```

---

### Task 12: `shallow_reactivity_warning` 重寫（型別檢查 + 鏈結偵測修正）

**Files:**
- Modify: `packages/flutter_compositions_lints/lib/src/lints/shallow_reactivity_warning.dart`（visitor 邏輯全面重寫）
- Test: `packages/flutter_compositions_lints/test/lints/shallow_reactivity_warning_test.dart`（新增多個案例）

**Interfaces:**
- Consumes: `DartType` / `InterfaceType`（`package:analyzer/dart/element/type.dart`）
- Produces: 規則行為修正——(a) 只對 flutter_compositions 的 ref 型別（`Ref`/`ComputedRef`/`WritableComputedRef`/`CustomRef`/`ReadonlyCustomRef`/`ReadonlyRef`/`WritableRef`）警告，`ValueNotifier.value` 等不再誤報；(b) `ref.value.a.b = x` 三層以上鏈結正確偵測；(c) 補 `removeAll`/`retainAll`

- [ ] **Step 1: 寫失敗測試**

`shallow_reactivity_warning_test.dart` 的測試類別內新增（若 setUp 的 mock package 缺 `Ref` 定義則比照 `no_conditional_composition_test.dart` 的 mock 補上）：

```dart
  Future<void> test_threeLevelChain() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class Address {
  String city = '';
}

class User {
  final Address address = Address();
}

void f() {
  final user = ref(User());
  user.value.address.city = 'Taipei';
}
''',
      [lint(0, 0)], // 佔位：跑測試後以實際 offset/length 填回
    );
  }

  Future<void> test_nonRefValueAccess_noDiagnostic() async {
    // ValueNotifier 風格的 .value —— 非 flutter_compositions ref，不得誤報
    await assertNoDiagnostics('''
class Box {
  int count = 0;
}

class MyNotifier {
  Box get value => Box();
}

void f() {
  final notifier = MyNotifier();
  notifier.value.count = 1;
  notifier.value.count++;
}
''');
  }

  Future<void> test_setRemoveAll() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

void f() {
  final tags = ref(<int>{1, 2});
  tags.value.removeAll([1]);
}
''',
      [lint(0, 0)], // 佔位：同上
    );
  }

  Future<void> test_nestedCollectionMutation() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class Model {
  final List<int> items = [];
}

void f() {
  final model = ref(Model());
  model.value.items.add(1);
}
''',
      [lint(0, 0)], // 佔位：同上
    );
  }

  Future<void> test_wholeValueReassignment_noDiagnostic() async {
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

void f() {
  final count = ref(0);
  count.value = 5;
}
''');
  }
```

（mock 需求：mock 的 `Ref<T>` 需有 `T get value` 與 setter，且 `ref<T>(T v)` 回傳 `Ref<T>`——既有 mock 已符合即不動。）

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions_lints && fvm dart test test/lints/shallow_reactivity_warning_test.dart`
Expected: `test_threeLevelChain` / `test_nestedCollectionMutation` 無診斷（false negative）；`test_nonRefValueAccess_noDiagnostic` 出現誤報；`test_setRemoveAll` 無診斷。依失敗訊息把佔位 offset/length 填回。

- [ ] **Step 3: 重寫規則偵測邏輯**

`shallow_reactivity_warning.dart`——保留類別宣告、`LintCode`、`registerNodeProcessors` 結構，新增 import 與 ref 型別清單，並將兩個 visitor 與底部 helper 函式整段改為：

```dart
import 'package:analyzer/dart/element/type.dart';
```

`ShallowReactivityWarning` 類別內新增：

```dart
  /// flutter_compositions reactive reference type names.
  static const refTypeNames = {
    'Ref',
    'ComputedRef',
    'WritableComputedRef',
    'CustomRef',
    'ReadonlyCustomRef',
    'ReadonlyRef',
    'WritableRef',
  };
```

visitor 與 helper 整段：

```dart
class _AssignmentVisitor extends SimpleAstVisitor<void> {
  _AssignmentVisitor(this.rule);

  final ShallowReactivityWarning rule;

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final leftHandSide = node.leftHandSide;

    // `ref.value = x` is the correct usage — never report it.
    if (_isRefValueAccess(leftHandSide)) return;

    // `ref.value[i] = x`, `ref.value.a = x`, `ref.value.a.b = x`,
    // `ref.value.items[0] = x`, ... — any chain rooted at `ref.value`.
    final Expression? target = switch (leftHandSide) {
      IndexExpression(:final target) => target,
      PropertyAccess(:final target) => target,
      _ => null,
    };

    if (target != null && _chainRootsAtRefValue(target)) {
      rule.reportAtNode(node);
    }
  }
}

class _MethodVisitor extends SimpleAstVisitor<void> {
  _MethodVisitor(this.rule);

  final ShallowReactivityWarning rule;

  // List of common mutating methods
  static const _mutatingMethods = {
    // List methods
    'add', 'addAll', 'insert', 'insertAll', 'remove', 'removeAt',
    'removeLast', 'removeRange', 'removeWhere', 'retainWhere', 'clear',
    'sort', 'shuffle', 'fillRange', 'setRange', 'setAll',
    // Set methods
    'removeAll', 'retainAll',
    // Map methods
    'putIfAbsent', 'update', 'updateAll', 'addEntries',
  };

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    if (target == null) return;

    if (!_mutatingMethods.contains(node.methodName.name)) return;

    // Report `ref.value.add(...)` and deeper chains like
    // `ref.value.items.add(...)`.
    if (_chainRootsAtRefValue(target)) {
      rule.reportAtNode(node);
    }
  }
}

/// Whether [type] is one of the flutter_compositions ref types.
bool _isRefType(DartType? type) {
  if (type is! InterfaceType) return false;
  return ShallowReactivityWarning.refTypeNames.contains(type.element.name);
}

/// Whether [expr] is exactly a `.value` access on a flutter_compositions
/// ref (checked by the target's static type, not by name alone).
bool _isRefValueAccess(Expression? expr) {
  if (expr is PropertyAccess) {
    return expr.propertyName.name == 'value' &&
        _isRefType(expr.target?.staticType);
  }
  if (expr is PrefixedIdentifier) {
    return expr.identifier.name == 'value' &&
        _isRefType(expr.prefix.staticType);
  }
  return false;
}

/// Walks DOWN the target chain of [expr] and returns true when the chain
/// bottoms out at a `.value` access on a ref, e.g. the `ref.value.a.b`
/// part of `ref.value.a.b.c = x`.
bool _chainRootsAtRefValue(Expression expr) {
  Expression? current = expr;
  while (current != null) {
    if (_isRefValueAccess(current)) return true;
    current = switch (current) {
      PropertyAccess(:final target) => target,
      IndexExpression(:final target) => target,
      _ => null,
    };
  }
  return false;
}
```

（關鍵差異：舊版 `_hasRefValueInChain` 是從節點往「祖先」爬（方向錯誤），新版從 LHS 往「target 鏈」下探；舊版純字串比對 `value`，新版以 `staticType` 確認是 ref 型別。）

- [ ] **Step 4: 執行測試確認通過（含既有測試）**

Run: `cd packages/flutter_compositions_lints && fvm dart test test/lints/shallow_reactivity_warning_test.dart && fvm dart test`
Expected: 全部 PASS（既有 4 個測試若因 mock 無型別解析而失敗，補強 mock 的 `Ref` 定義讓 `staticType` 可解析）

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions_lints/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `flutter_compositions_shallow_reactivity` now checks the target's static type, eliminating false positives on `ValueNotifier.value`, `Animation.value`, and other non-ref `.value` accessors.
- `flutter_compositions_shallow_reactivity` now detects mutations through nested chains (`ref.value.a.b = x`, `ref.value.items.add(...)`), which were previously missed entirely.
- `flutter_compositions_shallow_reactivity` now also flags `Set.removeAll` / `Set.retainAll`.
```

```bash
git add packages/flutter_compositions_lints/lib/src/lints/shallow_reactivity_warning.dart packages/flutter_compositions_lints/test/lints/shallow_reactivity_warning_test.dart packages/flutter_compositions_lints/CHANGELOG.md
git commit -m "fix(lints): type-based and chain-aware shallow reactivity detection"
```

---

### Task 13: `controller_lifecycle` 型別鏈判斷

**Files:**
- Modify: `packages/flutter_compositions_lints/lib/src/lints/controller_lifecycle.dart:96-133`
- Test: `packages/flutter_compositions_lints/test/lints/controller_lifecycle_test.dart`（新增案例）

**Interfaces:**
- Consumes: `InterfaceType.element.allSupertypes`
- Produces: 行為修正——controller 子類別（`class MyScrollController extends ScrollController`）會被檢查；名稱雷同的非 controller 型別（`ScrollControllerConfig`）不再誤報

- [ ] **Step 1: 寫失敗測試**

`controller_lifecycle_test.dart` 的測試類別內新增（mock package 需含 `class ScrollController {}`，若無則在 setUp 的 mock 檔補上）：

```dart
  Future<void> test_controllerSubclass() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyScrollController extends ScrollController {}

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final controller = MyScrollController();
    return (context) => Widget();
  }
}
''',
      [lint(0, 0)], // 佔位：跑測試後以實際 offset/length 填回
    );
  }

  Future<void> test_lookalikeTypeName_noDiagnostic() async {
    // 名稱以 ScrollController 開頭但不是 controller —— 不得誤報
    await assertNoDiagnostics('''
import 'package:flutter_compositions/flutter_compositions.dart';

class ScrollControllerConfig {}

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final config = ScrollControllerConfig();
    return (context) => Widget();
  }
}
''');
  }

  Future<void> test_nonCompositionWidget_noDiagnostic() async {
    await assertNoDiagnostics('''
class OtherClass {
  void setup() {
    final controller = Object();
  }
}
''');
  }
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions_lints && fvm dart test test/lints/controller_lifecycle_test.dart`
Expected: `test_controllerSubclass` 無診斷；`test_lookalikeTypeName_noDiagnostic` 出現誤報

- [ ] **Step 3: 實作修正**

`controller_lifecycle.dart`：新增 import 與 helper，替換 `visitVariableDeclaration` 的型別判斷，並順手修正 `List<AstNode>` 強制轉型（審查 L1）：

```dart
import 'package:analyzer/dart/element/type.dart';
```

`_ControllerVisitor` 內：

```dart
  final List<VariableDeclaration> controllers = [];
```

```dart
  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;

    // Check for controller instantiation (including subclasses)
    if (initializer is InstanceCreationExpression &&
        _isControllerType(initializer.staticType)) {
      controllers.add(node);
    }

    // Check for use* helper calls
    if (initializer is MethodInvocation) {
      final methodName = initializer.methodName.name;
      if (methodName.startsWith('use') &&
          (methodName.contains('Controller') ||
              methodName == 'useFocusNode' ||
              methodName == 'useTextEditingController')) {
        useHelperControllers.add(node.name.lexeme);
      }
    }

    super.visitVariableDeclaration(node);
  }

  /// Whether [type] (or any of its supertypes) is a known controller type.
  static bool _isControllerType(DartType? type) {
    if (type is! InterfaceType) return false;

    bool matches(String? name) =>
        name != null && ControllerLifecycle.controllerTypes.contains(name);

    if (matches(type.element.name)) return true;
    return type.element.allSupertypes
        .any((supertype) => matches(supertype.element.name));
  }
```

`_Visitor.visitMethodDeclaration` 的迴圈同步移除轉型：

```dart
    for (final controller in bodyVisitor.controllers) {
      final variableName = controller.name.lexeme;
      if (!bodyVisitor.disposedControllers.contains(variableName) &&
          !bodyVisitor.useHelperControllers.contains(variableName)) {
        rule.reportAtNode(controller);
      }
    }
```

- [ ] **Step 4: 執行測試確認通過**

Run: `cd packages/flutter_compositions_lints && fvm dart test test/lints/controller_lifecycle_test.dart && fvm dart test`
Expected: 全部 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions_lints/CHANGELOG.md` `[Unreleased]` `### Fixed` 段新增：

```markdown
- `flutter_compositions_controller_lifecycle` now matches controller types through the supertype chain: user-defined controller subclasses are checked, and unrelated types whose names merely start with a controller name are no longer flagged.
```

```bash
git add packages/flutter_compositions_lints/lib/src/lints/controller_lifecycle.dart packages/flutter_compositions_lints/test/lints/controller_lifecycle_test.dart packages/flutter_compositions_lints/CHANGELOG.md
git commit -m "fix(lints): supertype-aware controller type detection"
```

---

### Task 14: Lints 小修集（欄位判斷、巢狀 return、參數清單、測試補洞）

**Files:**
- Modify: `packages/flutter_compositions_lints/lib/src/lints/ensure_reactive_props.dart:142`
- Modify: `packages/flutter_compositions_lints/lib/src/lints/no_logic_in_builder.dart:73-125`
- Modify: `packages/flutter_compositions_lints/lib/src/lints/prefer_raw_controller.dart:42-47, 79-91`
- Test: 對應四個測試檔新增案例

**Interfaces:**
- Consumes: Task 11 建立的 `collectReturnedBuilders(FunctionBody body)`
- Produces: (a) `ensure_reactive_props` 改用型別安全的 `element is FieldElement`；(b) `no_logic_in_builder` / `prefer_raw_controller` 能檢查巢狀在 `if` 內的 `return (context) {...}`；(c) `prefer_raw_controller` 參數清單補齊；(d) `no_async_setup` expression body 測試補洞

- [ ] **Step 1: 寫失敗測試**

`no_logic_in_builder_test.dart` 新增：

```dart
  Future<void> test_nestedReturnBuilder() async {
    // 巢狀在 if 內的 builder 也要被檢查
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  final bool flag = true;

  @override
  Widget Function(BuildContext) setup() {
    if (flag) {
      return (context) {
        final x = 1 + 1;
        return Widget();
      };
    }
    return (context) => Widget();
  }
}
''',
      [lint(0, 0)], // 佔位：跑測試後填回實際 offset/length
    );
  }
```

`prefer_raw_controller_test.dart` 新增：

```dart
  Future<void> test_pageControllerParam() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class PageView {
  PageView({Object? pageController});
}

class MyWidget extends CompositionWidget {
  @override
  Widget Function(BuildContext) setup() {
    final controller = usePageController();
    return (context) => PageView(pageController: controller.value);
  }
}
''',
      [lint(0, 0)], // 佔位：同上
    );
  }
```

`no_async_setup_test.dart` 新增（覆蓋已實作但未測試的 expression body 分支）：

```dart
  Future<void> test_asyncSetup_expressionBody() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  @override
  Future<Widget Function(BuildContext)> setup() async =>
      (context) => Widget();
}
''',
      [lint(0, 0)], // 佔位：同上
    );
  }
```

`ensure_reactive_props_test.dart` 新增（裸露欄位存取——規則已實作此分支但無測試）：

```dart
  Future<void> test_bareFieldAccess() async {
    await assertDiagnostics(
      '''
import 'package:flutter_compositions/flutter_compositions.dart';

class MyWidget extends CompositionWidget {
  final String userId = '';

  @override
  Widget Function(BuildContext) setup() {
    final id = userId;
    return (context) => Widget();
  }
}
''',
      [lint(0, 0)], // 佔位：同上
    );
  }
```

- [ ] **Step 2: 執行測試確認狀態**

Run: `cd packages/flutter_compositions_lints && fvm dart test`
Expected: `test_nestedReturnBuilder` / `test_pageControllerParam` FAIL（無診斷）；`test_asyncSetup_expressionBody` / `test_bareFieldAccess` 應 PASS（既有實作已涵蓋，僅補測試；若 FAIL 即發現真 bug，需修）。所有佔位 offset 依訊息填回。

- [ ] **Step 3: 實作修正**

(a) `ensure_reactive_props.dart:142`：

```dart
import 'package:analyzer/dart/element/element.dart';
```

```dart
    // Check if this is a field reference
    final element = node.element;
    if (element is FieldElement) {
```

（取代 `element != null && element.kind.toString() == 'FIELD'`；若 analyzer 12 的類別名為 `FieldElement2`，依編譯提示調整。）

(b) `no_logic_in_builder.dart`：

- import util：`import 'package:flutter_compositions_lints/src/utils/setup_utils.dart';`（Task 11 已加）
- `visitMethodDeclaration` 中尋找 builder 的迴圈（`:73-85`）改為：

```dart
    for (final builder in collectReturnedBuilders(node.body)) {
      _checkBuilderFunction(builder);
    }
```

- 刪除 `_isAllowedInBuilder` 上方文件註解中過時的第三點「VariableDeclarationStatement with a pattern destructure on .value」（實作從未支援，且官方建議寫法是 `PatternVariableDeclarationStatement`）：

```dart
  /// Checks if a statement is allowed inside the builder
  /// function.
  ///
  /// Allowed:
  /// - ReturnStatement (returning the widget tree)
  /// - PatternVariableDeclarationStatement
  ///   (props destructuring)
```

(c) `prefer_raw_controller.dart`：

- 參數清單（`:42-47`）擴充為：

```dart
  /// Named parameters that typically accept controllers.
  static const controllerParamNames = {
    'controller',
    'focusNode',
    'scrollController',
    'animationController',
    'pageController',
    'tabController',
    'textEditingController',
    'transformationController',
    'searchController',
  };
```

- 尋找 builder 的迴圈（`:79-91`）同樣改為：

```dart
    for (final builder in collectReturnedBuilders(node.body)) {
      _checkBuilderFunction(builder);
    }
```

- [ ] **Step 4: 執行全部 lints 測試 + analyze**

Run: `cd packages/flutter_compositions_lints && fvm dart test && cd ../.. && melos run analyze`
Expected: 全部 PASS、無新警告

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions_lints/CHANGELOG.md` `[Unreleased]` 新增：

```markdown
### Fixed

- `flutter_compositions_no_logic_in_builder` / `flutter_compositions_prefer_raw_controller` now also check builder functions returned from nested control flow (e.g. inside `if`) and expression-bodied `setup()`.
- `flutter_compositions_prefer_raw_controller` now recognizes more controller parameter names (`pageController`, `tabController`, `textEditingController`, `transformationController`, `searchController`).
- `flutter_compositions_ensure_reactive_props` uses a type-safe field-element check instead of comparing `ElementKind.toString()`.
```

```bash
git add packages/flutter_compositions_lints/lib/src/lints/ packages/flutter_compositions_lints/test/lints/ packages/flutter_compositions_lints/CHANGELOG.md
git commit -m "fix(lints): nested builder detection, field check, and param list fixes"
```

---

# Phase 3 — P2 發佈流程與文件正確性

### Task 15: publish.yml 假成功修正

**Files:**
- Modify: `.github/workflows/publish.yml:52-60`

**Interfaces:**
- Produces: 發佈步驟只在「版本已存在」時視為成功跳過；其他任何失敗（憑證、驗證、網路）都讓 job fail，不再產生假的「Published successfully」

- [ ] **Step 1: 實作修正**

`publish.yml` 中兩個發佈步驟由：

```yaml
      - name: Publish flutter_compositions
        working-directory: packages/flutter_compositions
        continue-on-error: true  # Skip if version already exists on pub.dev
        run: dart pub publish --force

      - name: Publish flutter_compositions_lints
        working-directory: packages/flutter_compositions_lints
        continue-on-error: true  # Skip if version already exists on pub.dev
        run: dart pub publish --force
```

改為（移除 `continue-on-error`，僅在輸出含「已存在」訊息時忽略失敗）：

```yaml
      - name: Publish flutter_compositions
        working-directory: packages/flutter_compositions
        run: |
          set +e
          output=$(dart pub publish --force 2>&1)
          status=$?
          echo "$output"
          if [ $status -ne 0 ]; then
            if echo "$output" | grep -qiE "already exists|has already been published"; then
              echo "::notice::Version already published; skipping."
            else
              exit $status
            fi
          fi

      - name: Publish flutter_compositions_lints
        working-directory: packages/flutter_compositions_lints
        run: |
          set +e
          output=$(dart pub publish --force 2>&1)
          status=$?
          echo "$output"
          if [ $status -ne 0 ]; then
            if echo "$output" | grep -qiE "already exists|has already been published"; then
              echo "::notice::Version already published; skipping."
            else
              exit $status
            fi
          fi
```

（CI shell script 內的 `grep` 為 GitHub Actions runner 環境，不受本機 rg 規範限制。）

- [ ] **Step 2: 驗證 YAML 正確性**

Run: `pnpm dlx js-yaml .github/workflows/publish.yml > /dev/null && echo YAML_OK`
Expected: `YAML_OK`（無 YAML 解析錯誤）

- [ ] **Step 3: Commit**

（workflow 檔案不屬於任一套件，CHANGELOG 免更新。）

```bash
git add .github/workflows/publish.yml
git commit -m "ci: fail publish job on real errors instead of swallowing them"
```

---

### Task 16: CI Flutter 版本與 .fvmrc 同步 + workflow 死分支清理

**Files:**
- Modify: `.github/workflows/test.yml`（3 處 `version: latest`、`:6` PR branches）
- Modify: `.github/workflows/publish.yml`（1 處 `version: latest`）
- Modify: `.github/workflows/docs.yml`（push branches 含不存在的 `master`）

**Interfaces:**
- Produces: CI 與本地 fvm 使用同一 Flutter 版本（`3.44.6`），單一事實來源註解指向 `.fvmrc`

- [ ] **Step 1: 實作修正**

(a) `test.yml` 與 `publish.yml` 中所有：

```yaml
      - name: Setup Flutter
        uses: flutter-actions/setup-flutter@v4
        with:
          channel: stable
          version: latest
```

改為（`test.yml` 有 3 處、`publish.yml` 有 1 處，全部替換）：

```yaml
      - name: Setup Flutter
        uses: flutter-actions/setup-flutter@v4
        with:
          channel: stable
          version: 3.44.6  # keep in sync with .fvmrc
```

(b) `test.yml:3-8` 觸發條件清理（移除不存在的 `develop` 分支）：

```yaml
on:
  push:  # Run on push to any branch
  pull_request:
    branches: [main]  # Run on PRs targeting main
  workflow_dispatch:
  workflow_call:  # Allow publish workflow to call this
```

(c) `docs.yml` 的 push 觸發分支由 `[master, main]` 改為 `[main]`（保留其餘設定不動）。

(d) `.github/workflows/pr.yml` 若含 `develop`/`master` 分支引用，一併改為僅 `main`。

- [ ] **Step 2: 驗證與 commit**

Run: `rg -n "version: latest|develop|master" .github/workflows/`
Expected: 無輸出（或僅剩合理引用，如 action 名稱中的字串）

```bash
git add .github/workflows/
git commit -m "ci: pin Flutter to .fvmrc version and remove dead branch refs"
```

---

### Task 17: Benchmark 移出一般測試流程

**Files:**
- Modify: `packages/flutter_compositions/test/computed_builder_benchmark.dart`（檔案頂部加 tag）
- Create: `packages/flutter_compositions/dart_test.yaml`
- Modify: `pubspec.yaml`（root workspace 的 melos `test` script）

**Interfaces:**
- Produces: `melos run test` 與 CI 不再執行 timing-based benchmark；新增 `melos run benchmark` 供手動執行

- [ ] **Step 1: 為 benchmark 檔案加上 tag**

`packages/flutter_compositions/test/computed_builder_benchmark.dart` 檔案最頂部（import 之前）加：

```dart
@Tags(['benchmark'])
library;
```

（若檔案已有 `library;` 或其他 library 指令，將 annotation 放在其上方。）

- [ ] **Step 2: 宣告 tag**

建立 `packages/flutter_compositions/dart_test.yaml`：

```yaml
tags:
  benchmark:
    # Timing-based benchmarks are excluded from the default test run
    # (they are flaky on shared CI runners). Run with:
    #   fvm flutter test --tags benchmark
```

- [ ] **Step 3: 調整 melos scripts**

根目錄 `pubspec.yaml` 的 melos scripts 段由：

```yaml
  scripts:
    analyze:
      run: melos exec -- flutter analyze
    test:
      run: |
        melos exec --no-flutter --depends-on="test" -- dart test --coverage=coverage
        melos exec --flutter --depends-on="flutter_test" -- flutter test --coverage
```

改為：

```yaml
  scripts:
    analyze:
      run: melos exec -- flutter analyze
    test:
      run: |
        melos exec --no-flutter --depends-on="test" -- dart test --coverage=coverage
        melos exec --flutter --depends-on="flutter_test" -- flutter test --coverage --exclude-tags=benchmark
    benchmark:
      run: melos exec --flutter --depends-on="flutter_test" -- flutter test --tags benchmark
```

- [ ] **Step 4: 驗證**

Run: `cd packages/flutter_compositions && fvm flutter test --exclude-tags=benchmark | tail -5 && fvm flutter test --tags benchmark | tail -5`
Expected: 前者跑完整測試但不含 benchmark；後者只跑 benchmark 且 PASS

- [ ] **Step 5: 更新 CHANGELOG 並 commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` `### Changed` 段新增：

```markdown
- Timing-based benchmarks are now tagged `benchmark` and excluded from the default test run; use `melos run benchmark` to run them.
```

```bash
git add packages/flutter_compositions/test/computed_builder_benchmark.dart packages/flutter_compositions/dart_test.yaml pubspec.yaml packages/flutter_compositions/CHANGELOG.md
git commit -m "test: exclude timing benchmarks from the default test run"
```

---

### Task 18: 文件修正——`useValueNotifier` 錯誤引用 + built-in composables 索引補齊

**Files:**
- Modify: `docs/lints/rules.md:182`、`docs/lints/index.md:141`、`docs/llms-full.txt:7010`、`docs/llms-full.txt:7471`
- Modify: `docs/guide/built-in-composables.md`

**Interfaces:**
- Produces: 文件不再引用不存在的 `useValueNotifier`；built-in composables 總覽頁完整列出所有 export 的 composables

- [ ] **Step 1: 修正 `useValueNotifier` 引用（4 處）**

四個位置皆為「Flagged composition APIs」清單中的 `` `useValueNotifier` ``，替換為 `` `manageValueListenable` ``。以 `docs/lints/rules.md:182` 為例：

原文：
```markdown
- Controllers: `useController`, `useScrollController`, `usePageController`, `useFocusNode`, `useTextEditingController`, `useValueNotifier`, `useAnimationController`, `manageListenable`, `manageValueListenable`
```

改為：
```markdown
- Controllers: `useController`, `useScrollController`, `usePageController`, `useFocusNode`, `useTextEditingController`, `useAnimationController`, `manageListenable`, `manageValueListenable`
```

（此行已含 `manageValueListenable`，直接移除 `useValueNotifier` 即可。`docs/lints/index.md:141` 與 `llms-full.txt:7010` 行末是 `etc.` 且無 `manageValueListenable`，將 `` `useValueNotifier` `` 替換為 `` `manageValueListenable` ``；`llms-full.txt:7471` 比照 rules.md 直接移除。）

- [ ] **Step 2: 補齊 `docs/guide/built-in-composables.md` 索引**

在該頁既有清單之後（或依該頁結構整併），補上缺漏的 composables 完整索引段落：

```markdown
## Full Composables Index

### Controllers
- `useScrollController` — ScrollController with auto-dispose and reactive tracking
- `usePageController` — PageController with auto-dispose and reactive tracking
- `useFocusNode` — FocusNode with auto-dispose and reactive tracking
- `useTextEditingController` — returns `(controller, text, value)` with writable reactive refs
- `useSearchController` — SearchController with auto-dispose
- `useController` — wrap any self-created ChangeNotifier with hot-reload support and auto-dispose

### Animations
- `useAnimationController` — AnimationController with internal ticker and auto-dispose ([details](/guide/animations))
- `useSingleTickerProvider` — low-level TickerProvider ([details](/guide/animations))
- `manageAnimation` — reactive ref for any existing Animation ([details](/guide/animations))

### Async
- `useFuture` — track a Future as a reactive `AsyncValue` ([details](/guide/async-operations))
- `useAsyncData` — watch-driven async data with manual refresh ([details](/guide/async-operations))
- `useAsyncValue` — split an `AsyncValue` ref into data/error/loading refs ([details](/guide/async-operations))
- `useStream` — track a Stream's latest value ([details](/guide/async-operations))
- `useStreamController` — StreamController with auto-close ([details](/guide/async-operations))

### Framework & context
- `useContext` — reactive ref to the BuildContext (for imperative APIs)
- `useContextRef` — reactive ref for any context-derived value with equality check
- `useAppLifecycleState` — reactive app lifecycle state
- `useMediaQuery` / `useMediaQueryInfo` — reactive MediaQuery data / size+orientation
- `useTheme` — reactive ThemeData
- `useLocale` — reactive Locale
- `usePlatformBrightness` — reactive platform brightness
- `useTextScale` — reactive TextScaler

### Listenable helpers
- `manageListenable` — reactive tracking for any Listenable (no dispose)
- `manageChangeNotifier` — reactive tracking + auto-dispose for a ChangeNotifier
- `manageValueListenable` — returns `(listenable, value)` with a reactive value ref
```

（連結路徑依該頁既有連結格式調整；若既有頁面已有部分條目，以「總覽完整、細節連到專門頁」為原則整併，避免重複段落。）

- [ ] **Step 3: 驗證**

Run: `rg -n "useValueNotifier" docs/`
Expected: 無輸出

- [ ] **Step 4: Commit**

（docs/ 不屬於套件，CHANGELOG 免更新。）

```bash
git add docs/lints/rules.md docs/lints/index.md docs/llms-full.txt docs/guide/built-in-composables.md
git commit -m "docs: remove nonexistent useValueNotifier and complete composables index"
```

---

# Phase 4 — P3 品質改善

### Task 19: `useStream` 錯誤處理

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/async_composables.dart:1-68`
- Test: `packages/flutter_compositions/test/async_composables_test.dart`（新增案例）

**Interfaces:**
- Produces: `Ref<T> useStream<T>(Stream<T> stream, {required T initialValue, void Function(Object error, StackTrace stackTrace)? onError})`——新增可選參數，預設行為不變（非破壞）

**問題**：`stream.listen` 未給 onError，stream 錯誤成為未處理例外；且 doc 範例教使用者「再 listen 一次處理錯誤」，對 single-subscription stream 會丟 StateError。

- [ ] **Step 1: 寫失敗測試**

`async_composables_test.dart` 新增：

```dart
  testWidgets('useStream forwards errors to onError', (tester) async {
    final controller = StreamController<int>();
    Object? received;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          useStream<int>(
            controller.stream,
            initialValue: 0,
            onError: (error, stackTrace) => received = error,
          );
          return (context) => const SizedBox();
        },
      ),
    );

    controller.addError(StateError('boom'));
    await tester.pump();

    expect(received, isA<StateError>());
    await controller.close();
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/async_composables_test.dart`
Expected: FAIL —— `onError` 參數不存在（編譯錯誤）

- [ ] **Step 3: 實作**

`useStream` 改為：

```dart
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
```

並把 doc 中「Example with error handling」的錯誤範例（重複 `stream.listen(onError: ...)`，`:27-48`）替換為：

```dart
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
```

- [ ] **Step 4: 測試 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/async_composables_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: CHANGELOG + commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]`：

```markdown
### Added

- `useStream` now accepts an optional `onError` callback; the old doc example that double-subscribed the stream (a `StateError` on single-subscription streams) is corrected.
```

```bash
git add packages/flutter_compositions/lib/src/composables/async_composables.dart packages/flutter_compositions/test/async_composables_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "feat: add onError to useStream and fix its error-handling docs"
```

---

### Task 20: `useContextRef` 預設相等比較改用 `==`

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/inherited_widget_composables.dart:30-72`
- Test: `packages/flutter_compositions/test/inherited_widget_composables_test.dart`（新增案例）

**Interfaces:**
- Produces: `useContextRef` 的 `equals` 預設由 `identical` 改為 `==`。對未覆寫 `==` 的型別行為不變（Object 的 `==` 即 identity）；對 `Size` 等 value 型別修正「值相同仍過度觸發」的問題

- [ ] **Step 1: 寫失敗測試**

`inherited_widget_composables_test.dart` 新增：

```dart
  testWidgets('useContextRef does not re-trigger for equal values',
      (tester) async {
    var triggers = 0;

    Widget app(double width, String label) => MediaQuery(
          data: MediaQueryData(size: Size(width, 600)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: CompositionBuilder(
              key: const ValueKey('sizeWatcher'),
              setup: () {
                final size = useContextRef(MediaQuery.sizeOf);
                watch(() => size.value, (_, __) => triggers++);
                return (context) => Text(label);
              },
            ),
          ),
        );

    await tester.pumpWidget(app(400, 'a'));
    final baseline = triggers;

    // 重建 MediaQuery（新的 MediaQueryData 實例）但 size「值」相同
    await tester.pumpWidget(app(400, 'b'));
    expect(triggers, baseline); // 修正前：identical 比較失敗而多觸發一次

    await tester.pumpWidget(app(500, 'c'));
    expect(triggers, baseline + 1); // 值真的變了才觸發
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/inherited_widget_composables_test.dart`
Expected: FAIL —— 相同 size 也觸發

- [ ] **Step 3: 實作**

`useContextRef` 的比較段（`:61-63`）由：

```dart
    final areEqual =
        equals?.call(currentValue as T, newValue) ??
        identical(currentValue, newValue);
```

改為：

```dart
    final areEqual =
        equals?.call(currentValue as T, newValue) ?? currentValue == newValue;
```

並修正參數 doc（`:15`）：`(defaults to \`identical\`)` → `(defaults to \`==\`)`。

- [ ] **Step 4: 測試 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/inherited_widget_composables_test.dart test/use_media_query_reactivity_test.dart test/use_media_query_dynamic_update_test.dart && fvm flutter test`
Expected: 全部 PASS

- [ ] **Step 5: CHANGELOG + commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` `### Fixed`：

```markdown
- `useContextRef` (and `useMediaQuery`, `useMediaQueryInfo`, etc.) now compares values with `==` by default instead of `identical`, avoiding spurious triggers for equal value types like `Size`.
```

```bash
git add packages/flutter_compositions/lib/src/composables/inherited_widget_composables.dart packages/flutter_compositions/test/inherited_widget_composables_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "fix: default useContextRef equality to == instead of identical"
```

---

### Task 21: `AsyncValue.isSettled` 新增、`hasData` 標註 deprecated

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/async_composables.dart:163-165, 497-510`
- Test: `packages/flutter_compositions/test/async_composables_test.dart`（新增案例）

**Interfaces:**
- Produces: `bool get isSettled`（`isData || isError`）；`hasData` 保留原語意但加 `@Deprecated`（非破壞）；`useAsyncValue` 內部改用 `isSettled`

- [ ] **Step 1: 寫失敗測試**

`async_composables_test.dart` 新增：

```dart
  test('AsyncValue.isSettled is true for data and error, false otherwise', () {
    expect(const AsyncValue<int>.idle().isSettled, isFalse);
    expect(const AsyncValue<int>.loading().isSettled, isFalse);
    expect(const AsyncValue<int>.data(1).isSettled, isTrue);
    expect(AsyncValue<int>.error(StateError('x')).isSettled, isTrue);
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/async_composables_test.dart`
Expected: FAIL —— `isSettled` 不存在（編譯錯誤）

- [ ] **Step 3: 實作**

`AsyncValue` 中 `hasData` 段（`:163-164`）改為：

```dart
  /// Whether the operation has finished, either with data or with an error.
  bool get isSettled => isData || isError;

  /// Whether there is data or error available.
  @Deprecated(
    'Misleading name: this is also true on error. '
    'Use isSettled, or isData when you mean "has data".',
  )
  bool get hasData => isSettled;
```

`useAsyncValue`（`:497-510`）：回傳型別中的具名位置欄位註記與內部實作改用 `isSettled`（位置欄位名稱僅為文件性質，非型別的一部分，變更不破壞相容）：

```dart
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
```

- [ ] **Step 4: 測試 + analyze（確認套件自身無 deprecated 使用警告）**

Run: `cd packages/flutter_compositions && fvm flutter test && fvm flutter analyze`
Expected: 全部 PASS、無 deprecation 警告（`lib/` 內已無 `hasData` 使用；若 example/ 有使用一併改為 `isSettled`）

- [ ] **Step 5: CHANGELOG + commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]`：

```markdown
### Added

- `AsyncValue.isSettled` — true when the operation finished with data or error.

### Deprecated

- `AsyncValue.hasData` — misleading name (also true on error); use `isSettled` or `isData` instead. Will be removed in 0.3.0.
```

```bash
git add packages/flutter_compositions/lib/src/composables/async_composables.dart packages/flutter_compositions/test/async_composables_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "feat: add AsyncValue.isSettled and deprecate misleading hasData"
```

---

### Task 21b: 新增 `useAsyncState`（VueUse 對齊）並棄用 `useAsyncValue`

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/async_composables.dart`（新增 `useAsyncState`、`useAsyncValue` 加 `@Deprecated`、`useAsyncData` docstring 改掉對 `useAsyncValue` 的引用）
- Modify: `packages/flutter_compositions/lib/flutter_compositions.dart`（export `useAsyncState`）
- Test: `packages/flutter_compositions/test/use_async_state_test.dart`（新建）

**Interfaces:**
- Consumes: `ref`、`onMounted`、`Ref`/`ReadonlyRef`
- Produces:

```dart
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
})
```

**設計依據**（VueUse `useAsyncState` 對照，回傳採位置 record——使用者裁定的套件現行風格）：
- 對應欄位：`state`（可寫）/ `isReady` / `isLoading` / `error` / `execute`，語意與 VueUse 相同（`isReady`＝最近一次執行成功完成；`error` 在成功後歸 null）。
- 選項對應：`immediate`（預設 true）、`resetOnExecute`（預設 true）、`throwError`（預設 false）、`onSuccess`、`onError` 全部保留。
- 刻意省略並在 dartdoc 註明：`shallow`（本框架本來就是淺層響應式，無深層可選）、`delay`（呼叫端 `Future.delayed` 即可）、`executeImmediate` / `then`（`execute` 無 delay 參數，且 Dart 直接 `await execute()`）。
- 併發語意與 Task 3 一致：requestId latest-wins，過期結果丟棄。
- `useFuture` **保留**（sealed `AsyncValue` 的窮舉比對是其獨特價值）；`useAsyncValue` 棄用——`useAsyncState` 直接回傳拆好的欄位，拆解器失去存在必要。

- [ ] **Step 1: 寫失敗測試**

建立 `packages/flutter_compositions/test/use_async_state_test.dart`：

```dart
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('immediate execution resolves into state', (tester) async {
    late Ref<String> state;
    late ReadonlyRef<bool> isReady;
    late ReadonlyRef<bool> isLoading;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, ready, loading, _, _) = useAsyncState(
            () async => 'loaded',
            'initial',
          );
          state = s;
          isReady = ready;
          isLoading = loading;
          return (context) => const SizedBox();
        },
      ),
    );

    expect(state.value, 'initial');
    expect(isLoading.value, isTrue);
    expect(isReady.value, isFalse);

    await tester.pump();
    expect(state.value, 'loaded');
    expect(isReady.value, isTrue);
    expect(isLoading.value, isFalse);
  });

  testWidgets('immediate: false waits for execute()', (tester) async {
    late Ref<int> state;
    late Future<int?> Function() execute;
    var started = 0;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () async {
              started++;
              return 7;
            },
            0,
            immediate: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump();
    expect(started, 0);
    expect(state.value, 0);

    final result = await execute();
    expect(result, 7);
    expect(state.value, 7);
    expect(started, 1);
  });

  testWidgets('error is captured and onError fires; throwError rethrows',
      (tester) async {
    late ReadonlyRef<Object?> error;
    late ReadonlyRef<bool> isReady;
    Object? callbackError;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (_, ready, _, err, _) = useAsyncState<int>(
            () async => throw StateError('boom'),
            0,
            onError: (e, s) => callbackError = e,
          );
          error = err;
          isReady = ready;
          return (context) => const SizedBox();
        },
      ),
    );

    await tester.pump();
    expect(error.value, isA<StateError>());
    expect(callbackError, isA<StateError>());
    expect(isReady.value, isFalse);
  });

  testWidgets('resetOnExecute resets state; false keeps previous value',
      (tester) async {
    final gate = <Completer<String>>[];
    late Ref<String> state;
    late Future<String?> Function() execute;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () {
              final completer = Completer<String>();
              gate.add(completer);
              return completer.future;
            },
            'initial',
            immediate: false,
            resetOnExecute: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    unawaited(execute());
    gate[0].complete('first');
    await tester.pump();
    expect(state.value, 'first');

    unawaited(execute());
    await tester.pump();
    expect(state.value, 'first'); // resetOnExecute: false -> 保留舊值

    gate[1].complete('second');
    await tester.pump();
    expect(state.value, 'second');
  });

  testWidgets('latest execute wins over stale completions', (tester) async {
    final gate = <Completer<int>>[];
    late Ref<int> state;
    late Future<int?> Function() execute;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          final (s, _, _, _, exec) = useAsyncState(
            () {
              final completer = Completer<int>();
              gate.add(completer);
              return completer.future;
            },
            0,
            immediate: false,
          );
          state = s;
          execute = exec;
          return (context) => const SizedBox();
        },
      ),
    );

    unawaited(execute());
    unawaited(execute());
    gate[1].complete(2); // 較新的先完成
    await tester.pump();
    expect(state.value, 2);

    gate[0].complete(1); // 過期結果
    await tester.pump();
    expect(state.value, 2); // 不得被過期結果覆蓋
  });
}
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/use_async_state_test.dart`
Expected: FAIL —— `useAsyncState` 不存在（編譯錯誤）

- [ ] **Step 3: 實作 `useAsyncState`**

在 `async_composables.dart` 的 `useAsyncData` 之後新增：

```dart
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
```

- [ ] **Step 4: 棄用 `useAsyncValue` 並清理引用**

(a) `useAsyncValue` 加上：

```dart
@Deprecated(
  'Use useAsyncState for direct state/isLoading/error refs, or pattern '
  'match on the AsyncValue directly. Will be removed in 0.3.0.',
)
```

(b) `useAsyncData` 的 docstring 範例（Task 3 改寫後的版本）中 `useAsyncValue` 的用法改為 computed 取值，例如：

```dart
/// final (status, refresh) = useAsyncData<User, int>(
///   (id) => api.fetchUser(id),
///   watch: () => userId.value,
/// );
/// final loading = computed(() => status.value.isLoading);
```

（`useAsyncValue` 自己的 docstring 保留但於開頭註明 deprecated 與替代方案。）

(c) `lib/flutter_compositions.dart` 的 async export 清單加入 `useAsyncState`（`useAsyncValue` 保留 export——deprecated 但未移除）。

- [ ] **Step 5: 測試 + 回歸 + analyze**

Run: `cd packages/flutter_compositions && fvm flutter test test/use_async_state_test.dart && fvm flutter test && fvm flutter analyze`
Expected: 全部 PASS；analyze 無警告（lib/example/test 內若有 `useAsyncValue` 使用處，改用 `useAsyncState` 或 computed；`useAsyncValue` 既有測試在呼叫處加 `// ignore: deprecated_member_use_from_same_package` 保留回歸覆蓋）

- [ ] **Step 6: 文件同步**

`docs/guide/async-operations.md`（若存在對應段落）：新增 `useAsyncState` 介紹段落、`useAsyncValue` 標註 deprecated 與遷移寫法；Task 18 的 built-in composables 索引中 Async 段補 `useAsyncState` 並在 `useAsyncValue` 後標 `(deprecated)`。

- [ ] **Step 7: CHANGELOG + commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]`：

```markdown
### Added

- `useAsyncState` — VueUse-aligned async state composable returning `(state, isReady, isLoading, error, execute)` with latest-wins concurrency.

### Deprecated

- `useAsyncValue` — superseded by `useAsyncState`, which returns already-split refs; will be removed in 0.3.0.
```

```bash
git add packages/flutter_compositions/lib/ packages/flutter_compositions/test/ docs/ packages/flutter_compositions/CHANGELOG.md
git commit -m "feat: add VueUse-aligned useAsyncState and deprecate useAsyncValue"
```

---

### Task 22: `useFuture` 立即啟動 + `useAppLifecycleState` 於 setup 註冊 observer

**Files:**
- Modify: `packages/flutter_compositions/lib/src/composables/async_composables.dart:286-302`（`useFuture`）
- Modify: `packages/flutter_compositions/lib/src/composables/framework_composables.dart:190-208`（`useAppLifecycleState`）
- Test: `packages/flutter_compositions/test/async_composables_test.dart`、`test/framework_composables_test.dart`（調整/新增案例）

**Interfaces:**
- Produces: 簽章不變。`useFuture` 在 setup 期即啟動 future（省一個 frame 的延遲）；`useAppLifecycleState` 在 setup 期即註冊 observer（不漏 setup→mount 間的狀態變化）

- [ ] **Step 1: 寫失敗測試**

`async_composables_test.dart` 新增：

```dart
  testWidgets('useFuture starts the future during setup, not post-frame',
      (tester) async {
    var started = false;

    await tester.pumpWidget(
      CompositionBuilder(
        setup: () {
          useFuture(() {
            started = true;
            return Future<int>.value(1);
          });
          // setup 尚未結束，future 應已啟動
          expect(started, isTrue);
          return (context) => const SizedBox();
        },
      ),
    );
  });
```

- [ ] **Step 2: 執行測試確認失敗**

Run: `cd packages/flutter_compositions && fvm flutter test test/async_composables_test.dart`
Expected: FAIL —— `started` 為 false（future 延到 post-frame 才啟動）

- [ ] **Step 3: 實作 `useFuture`**

```dart
Ref<AsyncValue<T>> useFuture<T>(Future<T> Function() future) {
  final value = ref<AsyncValue<T>>(const AsyncValue.loading());

  // Start the future immediately during setup — a Future's completion is
  // always asynchronous, so the ref writes happen after setup returns.
  future().then(
    (result) {
      value.value = AsyncValue.data(result);
    },
    onError: (Object error, StackTrace stackTrace) {
      value.value = AsyncValue.error(error, stackTrace);
    },
  );

  return value;
}
```

並更新 doc：`The future is executed when the component mounts.` → `The future starts immediately when setup() runs.`

- [ ] **Step 4: 實作 `useAppLifecycleState`**

`framework_composables.dart` 中間段由 `onMounted(() { ... addObserver ... })` 改為：

```dart
  final observer = _LifecycleObserver((state) {
    lifecycleState.value = state;
  });

  WidgetsBinding.instance.addObserver(observer);

  onUnmounted(() {
    WidgetsBinding.instance.removeObserver(observer);
  });
```

- [ ] **Step 5: 測試 + 回歸**

Run: `cd packages/flutter_compositions && fvm flutter test test/async_composables_test.dart test/framework_composables_test.dart && fvm flutter test`
Expected: 全部 PASS（既有 useFuture 測試若依賴「mount 後才 loading→data」的 pump 次數，依新時序調整——通常只是少一次 `pump`）

- [ ] **Step 6: CHANGELOG + commit**

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` `### Changed`：

```markdown
- `useFuture` starts its future during setup instead of after the first frame, removing one frame of latency.
- `useAppLifecycleState` registers its observer during setup, so lifecycle changes between setup and mount are no longer missed.
```

```bash
git add packages/flutter_compositions/lib/src/composables/async_composables.dart packages/flutter_compositions/lib/src/composables/framework_composables.dart packages/flutter_compositions/test/ packages/flutter_compositions/CHANGELOG.md
git commit -m "perf: start useFuture eagerly and register lifecycle observer in setup"
```

---

### Task 23: 排版修復、死代碼與誇大註解清理

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart`（doc comment 排版、`_HotReloadableSignal.type`、`onBuild` doc）
- Modify: `packages/flutter_compositions/lib/src/compositions.dart:105-124`（`ref()` 的 `type: T` 引數）
- Modify: `packages/flutter_compositions/lib/src/composition_builder.dart:312-320`（刪 `getCurrentBuilderState`）
- Modify: `packages/flutter_compositions/lib/src/computed_builder.dart:150-158, 191-200`（誇大效能註解）

- [ ] **Step 1: 修復 framework.dart doc comment 排版**

`framework.dart` 約 104-1150 區間存在大量「`///` 行之間插入空行」的損毀排版。以 perl 批次修復（僅動空白行）後跑 format：

```bash
perl -0777 -pi -e 's{(///[^\n]*\n)(?:[ \t]*\n)+(?=[ \t]*///)}{$1}g' packages/flutter_compositions/lib/src/framework.dart
perl -0777 -pi -e 's{(///[^\n]*\n)(?:[ \t]*\n)+(?=[ \t]*(?!///)\S)}{$1}g' packages/flutter_compositions/lib/src/framework.dart
cd packages/flutter_compositions && fvm dart format lib/src/framework.dart
```

第二條 regex 把「doc 區塊與其宣告之間」的空行移除（doc comment 必須緊貼宣告才能正確附著）。跑完後用 `git diff` 目視確認變更僅為空白行移除與 format 調整，無語意變更。

- [ ] **Step 2: 移除死代碼**

(a) `framework.dart` `_HotReloadableSignal`：刪除從未被讀取的 `type` 欄位與建構子參數：

```dart
class _HotReloadableSignal<T> implements HotReloadable<T> {
  _HotReloadableSignal({
    required this.signal,
    required this.debugLabel,
  });

  final signals.WritableSignal<T> signal;
  @override
  final String? debugLabel;

  @override
  T get raw => untracked(signal.call);
}
```

(b) `compositions.dart` `ref()` 中對應移除 `type: T,` 引數：

```dart
  setupContext?.addHotReloadable(
    _HotReloadableSignal(
      signal: refInstance._signal,
      debugLabel: debugLabel,
    ),
  );
```

(c) `composition_builder.dart`：整段刪除檔案底部的 `getCurrentBuilderState()`（`:312-320`，內部函式、未被 export、註解自述為向後相容保留——`rg -n "getCurrentBuilderState" packages/` 確認無其他使用處後刪除）。

- [ ] **Step 3: 清理誇大效能註解**

`computed_builder.dart`：

(a) `:150-158` 的「Implementation Notes」段落改為（移除無佐證的百分比數字）：

```dart
/// ## Implementation Notes
///
/// This widget uses a custom Element implementation:
/// - Direct `markNeedsBuild()` calls instead of `setState()`
/// - No microtask scheduling overhead
/// - No State object allocation
```

(b) `:191-200` 的 `_ComputedBuilderElement` doc 改為：

```dart
/// Custom Element implementation for [ComputedBuilder].
///
/// This Element manages a reactive effect that directly calls markNeedsBuild()
/// when dependencies change, avoiding the overhead of setState() and
/// scheduleMicrotask().
```

- [ ] **Step 4: `onBuild` doc 措辭修正**

`framework.dart` 的 `onBuild` doc 中：

```
/// **Note**: This is an internal API primarily used by composables like
/// [useSingleTickerProvider]. Most users should not need to call this
/// directly.
```

改為（公開匯出的 API 不應自稱 internal）：

```
/// **Note**: This is an advanced API intended for composable authors
/// (used internally by [useSingleTickerProvider] and [useContextRef]).
/// Most application code should not need to call this directly.
```

- [ ] **Step 5: 驗證 + commit**

Run: `cd packages/flutter_compositions && fvm dart format --set-exit-if-changed lib/ && fvm flutter analyze && fvm flutter test`
Expected: format 無變更、analyze 乾淨、測試全 PASS

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` `### Changed`：

```markdown
- Internal cleanup: removed dead code (`getCurrentBuilderState`, unused hot-reload type field), fixed corrupted doc-comment formatting in framework.dart, and removed unverifiable performance claims from doc comments.
```

```bash
git add packages/flutter_compositions/lib/ packages/flutter_compositions/CHANGELOG.md
git commit -m "chore: clean up dead code, doc formatting, and unverifiable perf claims"
```

---

### Task 24: 小重構——scheduleRebuild 抽取、manageChangeNotifier 重用、widget() 快取、ComputedBuilder guard

**Files:**
- Modify: `packages/flutter_compositions/lib/src/framework.dart`（`_CompositionElement`、`CompositionWidgetExtension`、`SetupContextImpl`）
- Modify: `packages/flutter_compositions/lib/src/composition_builder.dart`（`_CompositionBuilderElement`）
- Modify: `packages/flutter_compositions/lib/src/composables/listenable_composables.dart`（`manageChangeNotifier`）
- Modify: `packages/flutter_compositions/lib/src/computed_builder.dart:218-232`
- Test: 既有測試回歸 + `composition_widget_test.dart` 新增 widget() 快取測試

- [ ] **Step 1: scheduleRebuild closure 抽為方法**

`framework.dart` `_CompositionElement` 新增方法，並讓 `_initialize()` 與 `_reassembleSetupContext()` 中兩處重複的 closure 改傳 `_scheduleRebuild`：

```dart
  void _scheduleRebuild() {
    if (mounted && !dirty) {
      markNeedsBuild();
    }
  }
```

```dart
    _setupContext.initializeRenderEffect(
      this,
      _builder,
      _scheduleRebuild,
    );
```

`composition_builder.dart` `_CompositionBuilderElement` 比照辦理（同名方法、兩處呼叫點）。

- [ ] **Step 2: `manageChangeNotifier` 重用 `manageListenable`**

`listenable_composables.dart`（保留 Task 8 的 reassemble cleanup 行為——它在 `manageListenable` 內，重用即繼承）：

```dart
ReadonlyRef<T> manageChangeNotifier<T extends ChangeNotifier>(T notifier) {
  final custom = manageListenable(notifier);

  // manageListenable already detaches its listener on unmount (registered
  // first, so it runs before this dispose in FIFO order).
  onUnmounted(notifier.dispose);

  return custom;
}
```

- [ ] **Step 3: `widget()` 每次呼叫不再新建 ComputedRef**

`framework.dart`：`SetupContextImpl` 新增欄位：

```dart
  /// Cache for [CompositionWidgetExtension.widget] so repeated calls within
  /// setup() share one ComputedRef instead of allocating a new one each time.
  Object? _widgetComputedRef;
```

`CompositionWidgetExtension.widget()` 改為：

```dart
  ComputedRef<T> widget() {
    final context = getCurrentSetupContext();

    assert(
      context != null,
      'widget() must be called within setup(). '
      'Similar to State.widget, but must be called during setup phase.',
    );

    final impl = context as SetupContextImpl?;
    final original = impl?.widgetSignal;
    assert(
      original != null,
      'widget() can only be called from CompositionWidget, not '
      'CompositionBuilder. CompositionBuilder does not have props.',
    );

    final cached = impl!._widgetComputedRef;
    if (cached is ComputedRef<T>) {
      return cached;
    }

    final created = ComputedRef<T>(() => original!() as T);
    impl._widgetComputedRef = created;
    return created;
  }
```

`composition_widget_test.dart` 新增（輔助 widget 放檔案頂層，承接變數用檔案頂層 late 變數）：

```dart
late Object _firstWidgetRef;
late Object _secondWidgetRef;

class _WidgetIdentityProbe extends CompositionWidget {
  const _WidgetIdentityProbe();

  @override
  Widget Function(BuildContext) setup() {
    _firstWidgetRef = widget();
    _secondWidgetRef = widget();
    return (context) => const SizedBox();
  }
}
```

```dart
  testWidgets('widget() returns the same ComputedRef on repeated calls',
      (tester) async {
    await tester.pumpWidget(const _WidgetIdentityProbe());

    expect(identical(_firstWidgetRef, _secondWidgetRef), isTrue);
  });
```

- [ ] **Step 4: `ComputedBuilder` 補 `!dirty` 保護**

`computed_builder.dart` `_setupEffect` 中：

```dart
      if (mounted && !dirty) {
        markNeedsBuild();
      }
```

- [ ] **Step 5: 全套回歸 + commit**

Run: `cd packages/flutter_compositions && fvm flutter test && fvm flutter analyze`
Expected: 全部 PASS

`packages/flutter_compositions/CHANGELOG.md` `[Unreleased]` `### Changed`：

```markdown
- `widget()` now returns a cached `ComputedRef` on repeated calls within the same setup.
- Internal refactors: deduplicated rebuild scheduling closures, `manageChangeNotifier` now reuses `manageListenable`, and `ComputedBuilder` guards `markNeedsBuild` with a dirty check.
```

```bash
git add packages/flutter_compositions/lib/ packages/flutter_compositions/test/composition_widget_test.dart packages/flutter_compositions/CHANGELOG.md
git commit -m "refactor: dedupe rebuild scheduling and cache widget() ComputedRef"
```

---

### Task 25: Hot reload 測試 helper 整併

**Files:**
- Create: `packages/flutter_compositions/test/helpers/hot_reload_helpers.dart`
- Modify: `test/hot_reload_test.dart`、`test/hot_reload_real_scenario_test.dart`、`test/hot_reload_controller_test.dart`、`test/manual_hot_reload_test.dart`、`test/hot_reload_listener_leak_test.dart`、`test/hot_reloadable_container_test.dart`

- [ ] **Step 1: 建立 helper**

建立 `packages/flutter_compositions/test/helpers/hot_reload_helpers.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';

/// Simulates a hot reload the way `flutter run` does: walks the element tree
/// calling reassemble(), then pumps a frame so rebuilt state takes effect.
Future<void> simulateHotReload(WidgetTester tester) async {
  await tester.binding.reassembleApplication();
  await tester.pump();
}
```

- [ ] **Step 2: 遷移各測試檔**

Run: `rg -n "reassembleApplication" packages/flutter_compositions/test/`

對列出的每一處，將「`await tester.binding.reassembleApplication();` + 後續緊接的 `await tester.pump();`」替換為：

```dart
await simulateHotReload(tester);
```

並在各檔案加 import：

```dart
import 'helpers/hot_reload_helpers.dart';
```

（若某處 reassemble 後刻意不 pump 或 pump 多次，保留原樣不強制套 helper。）

- [ ] **Step 3: 回歸 + commit**

Run: `cd packages/flutter_compositions && fvm flutter test`
Expected: 全部 PASS

```bash
git add packages/flutter_compositions/test/
git commit -m "test: extract shared simulateHotReload helper"
```

---

### Task 26: `llms-full.txt` 自動產生 + CI 漂移檢查

**Files:**
- Create: `scripts/generate-llms.mjs`
- Modify: `.github/workflows/docs.yml`（build 前加 freshness 檢查）
- Modify: `docs/llms-full.txt`（改為腳本產出）

- [ ] **Step 1: 建立產生腳本**

建立 `scripts/generate-llms.mjs`（純 Node，無外部相依；`node scripts/generate-llms.mjs` 直接執行）：

```js
#!/usr/bin/env node
// Regenerates docs/llms-full.txt from the markdown sources under docs/.
//
// Usage:
//   node scripts/generate-llms.mjs          # rewrite docs/llms-full.txt
//   node scripts/generate-llms.mjs --check  # exit 1 if the file is stale
import { readFile, writeFile } from 'node:fs/promises';
import { readdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const docsDir = path.join(root, 'docs');

// Section order defines the document order in llms-full.txt.
const sections = ['index.md', 'guide', 'internals', 'testing', 'lints'];

function collect(entry) {
  const full = path.join(docsDir, entry);
  if (entry.endsWith('.md')) return [full];
  return readdirSync(full)
    .filter((name) => name.endsWith('.md'))
    .sort()
    .map((name) => path.join(full, name));
}

const files = sections.flatMap(collect);

let out = '# flutter_compositions — full documentation for LLMs\n';
for (const file of files) {
  const rel = path.relative(docsDir, file);
  const content = await readFile(file, 'utf8');
  out += `\n\n---\n# Source: ${rel}\n---\n\n${content.trim()}\n`;
}

const target = path.join(docsDir, 'llms-full.txt');

if (process.argv.includes('--check')) {
  const current = await readFile(target, 'utf8').catch(() => '');
  if (current !== out) {
    console.error(
      'docs/llms-full.txt is out of date. Run: node scripts/generate-llms.mjs',
    );
    process.exit(1);
  }
  console.log('docs/llms-full.txt is up to date.');
} else {
  await writeFile(target, out);
  console.log(`Wrote ${path.relative(root, target)} (${out.length} bytes)`);
}
```

- [ ] **Step 2: 首次產生並檢視**

Run: `node scripts/generate-llms.mjs && node scripts/generate-llms.mjs --check`
Expected: 第一條寫出檔案、第二條回報 up to date。用 `git diff --stat docs/llms-full.txt` 檢視差異規模——內容改由 docs/ 原始檔驅動，取代先前手動維護版本（一次性大 diff 屬預期）。

- [ ] **Step 3: docs.yml 加入 freshness 檢查**

`.github/workflows/docs.yml` 的 build job 中，checkout 之後、build 之前插入：

```yaml
      - name: Check llms-full.txt freshness
        run: node scripts/generate-llms.mjs --check
```

- [ ] **Step 4: Commit**

```bash
git add scripts/generate-llms.mjs docs/llms-full.txt .github/workflows/docs.yml
git commit -m "docs: generate llms-full.txt from markdown sources with CI check"
```

---

### Task 27: `customRef` 教學文件頁

**Files:**
- Create: `docs/guide/custom-ref.md`
- Modify: `docs/.vitepress/config.js`（guide sidebar 加入連結）
- Modify: `docs/llms-full.txt`（重跑產生腳本）

- [ ] **Step 1: 撰寫文件頁**

建立 `docs/guide/custom-ref.md`（內容取材自 `lib/src/custom_ref.dart` 的 dartdoc，已驗證與實作一致）：

```markdown
# Custom Refs

`customRef` gives you full manual control over when a ref tracks dependencies
and when it triggers updates — the same idea as Vue's
[`customRef`](https://vuejs.org/api/reactivity-advanced.html#customref).

Use it when the built-in `ref` / `computed` reactivity doesn't fit:

- Wrapping external state systems (like `Listenable`) into reactivity
- Debouncing or throttling updates
- Custom validation or transformation logic

## API

```dart
CustomRef<T> customRef<T>({
  required T Function(void Function() track) getter,
  required void Function(T value, void Function() trigger) setter,
});
```

- `getter` receives a `track()` callback — call it to establish a reactive
  dependency for readers of `.value`.
- `setter` receives the new value and a `trigger()` callback — call it to
  notify dependents. You decide *when* (immediately, after a delay, or never).
- `CustomRef` also exposes `trigger()` directly for external notifications,
  and `.raw` for untracked reads.

For read-only wrapping (no setter), use `ReadonlyCustomRef`:

```dart
final custom = ReadonlyCustomRef<MyModel>(
  getter: (track) {
    track();
    return model;
  },
);
```

## Example — debounced ref

```dart
CustomRef<String> debouncedRef(String initial, Duration delay) {
  var internalValue = initial;
  Timer? timer;

  return customRef<String>(
    getter: (track) {
      track();
      return internalValue;
    },
    setter: (value, trigger) {
      internalValue = value;
      timer?.cancel();
      timer = Timer(delay, () {
        trigger(); // Only notify dependents after the delay
      });
    },
  );
}
```

## Example — wrapping a Listenable

```dart
final notifier = ValueNotifier<int>(0);

final custom = ReadonlyCustomRef<ValueNotifier<int>>(
  getter: (track) {
    track();
    return notifier;
  },
);
notifier.addListener(custom.trigger);

// Reactive: recomputes whenever the notifier fires
final current = computed(() => custom.value.value);
```

> [!TIP]
> For `Listenable` / `ChangeNotifier` wrapping, prefer the built-in
> [`manageListenable` / `manageChangeNotifier`](/guide/built-in-composables)
> composables — they implement exactly this pattern with lifecycle cleanup
> included.

## Relationship to `ref` and `computed`

| | tracks dependencies | triggers updates |
|---|---|---|
| `ref` | automatically on `.value` read | automatically on `.value` write |
| `computed` | automatically from the getter | automatically when inputs change |
| `customRef` | when *you* call `track()` | when *you* call `trigger()` |
```

- [ ] **Step 2: 加入 sidebar**

在 `docs/.vitepress/config.js` 的 guide sidebar 陣列中（`reactivity` 相關條目之後）插入：

```js
{ text: 'Custom Refs', link: '/guide/custom-ref' },
```

（依該檔既有的 sidebar 結構格式調整縮排與位置。）

- [ ] **Step 3: 重新產生 llms-full.txt、驗證 docs build**

Run: `node scripts/generate-llms.mjs && cd docs && pnpm install --frozen-lockfile && pnpm run build`
Expected: build 成功、新頁面包含於輸出；`llms-full.txt` 已含新頁內容

- [ ] **Step 4: Commit**

```bash
git add docs/guide/custom-ref.md docs/.vitepress/config.js docs/llms-full.txt
git commit -m "docs: add customRef guide page"
```

---

# 最終驗收（全部 task 完成後執行一次）

- [ ] `melos run analyze` —— 無錯誤無新警告
- [ ] `cd packages/flutter_compositions && fvm flutter test` —— 全 PASS
- [ ] `cd packages/flutter_compositions_lints && fvm dart test` —— 全 PASS
- [ ] `melos exec -- dart format --set-exit-if-changed .` —— 無未格式化檔案
- [ ] `node scripts/generate-llms.mjs --check` —— up to date
- [ ] `rg -n "useValueNotifier" docs/` —— 無輸出
- [ ] 兩份 CHANGELOG 的 `[Unreleased]` 覆蓋所有變更
- [ ] 檢視 `git log --oneline main..HEAD`，確認每個 commit 邊界清晰

---

# Roadmap（本計劃不展開，另行規劃）

1. **analyzer 12 → 14 升級**（使用者已裁定另開計劃）：含 `analyzer_testing` 升級與 API 遷移驗證、renovate/dependabot 導入。
2. **新 composables**：`useTabController`、`useDebounceFn` / `watchDebounced`、`useInterval` / `useTimeout`、`usePrevious`、`useToggle`、可寫版 `manageValueNotifier`、`useListenableSelector`。新 API 需先經設計討論（brainstorm）。
3. **`watch` 選項對齊 Vue**：`once` / `deep` / `flush`。
4. **Controller 回傳型別統一**（breaking，0.3.0）：統一 `use*Controller` 的回傳風格，搭配 migration guide。
5. **lint 別名逃逸限制文件化**：在 `docs/lints/` 明示語法層規則的已知限制（`final self = this` 等繞過）。
6. **GitHub Actions SHA pinning**、**release.sh 兩套件獨立版號**、**CONTRIBUTING.md 單一來源化**、**`SetupContextImpl` 集合 lazy-init**、**`llms.txt`（索引版）自動化**。
7. **`useAsyncData` abort/cancellation**：對接 `AbortSignal` 風格的取消機制。
8. **Render effect 排程化評估**（核心審查 M2）：builder 目前在事件處理器中同步執行（非 build phase），長期評估把 rebuild 改為排程式以符合 Flutter build phase 慣例。
9. **卸載順序語意**（核心審查 M4）：`onUnmounted` 執行時 watch effects 仍存活，需定義卸載期間 effect 的預期行為（先停 scope 或維持現狀並文件化）。
10. **`CustomRef` 內部 `_version` 佔用 hot-reload 位置槽**（核心審查 L9）：在 setup 中建立 CustomRef 會讓內部 version ref 註冊進 hotReloadables 序列；還原值無害但序列易受干擾，評估讓內部 ref 跳過註冊。
11. **Lint 訊息附文件連結**：analyzer 開放 `LintCode.url` 前，先在 `correctionMessage` 尾端附純文字文件網址；並文件化 `controller_lifecycle` 對 `onUnmounted(tearOff)` 形式的已知限制。
12. **測試 flaky 風險審視**：盤點各測試中的固定 `pump(Duration)` / `Future.delayed`，改用事件驅動等待；`docs/package.json` 的鎖死版號策略統一（改 `^` 或建立更新排程）。
13. **Vue/VueUse API 對齊審視**（2026-07-19 盤點，使用者裁定列 roadmap 不動）：`manage*` 前綴改 `use*`/`from*` 風格、`useContext` 為 React 命名、`useMediaQuery` 與 VueUse 同名異義、`usePlatformBrightness` vs `usePreferredDark`、`useMediaQueryInfo` vs `useWindowSize`+`useScreenOrientation`；`useFuture` 與 `useAsyncState` 重疊但因 sealed `AsyncValue` 窮舉比對價值而保留。
14. **`AsyncValue` 保留舊資料機制**（對齊 Riverpod `copyWithPrevious`）：refresh 期間保留前次成功資料，對搜尋/分頁場景有用。

---

# 執行備註

- **任務順序**：Phase 內任務彼此獨立可調序，但 Task 7 → Task 8（cascade 疊加）、Task 11 → Task 12/13/14（共用 util）、Task 26 → Task 27（產生腳本先就位）有先後依賴。
- **lint 測試的 `lint(0, 0)` 佔位**：analyzer_testing 的失敗訊息會列出實際診斷 offset/length，先跑、填回、再跑確認——與 repo 既有測試的 magic offset 寫法一致。
- **analyzer 12 element API 命名**：若 `declaredFragment?.element` / `allSupertypes` / `element.name` 與實際 API 不符，依編譯提示改用對應命名（可能為 `element3` / `name3` 系列）；禁止退回 `toString()` 字串比對。

