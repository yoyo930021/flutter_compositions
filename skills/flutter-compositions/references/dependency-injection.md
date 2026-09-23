# Dependency injection: provide / inject

```dart
class InjectionKey<T> { const InjectionKey(this.symbol); final String symbol; }

void provide<T>(InjectionKey<T> key, T value);
T inject<T>(InjectionKey<T> key, {Object? defaultValue /* optional */});
```

- Both **must be called inside `setup()`**, in either `CompositionWidget` or
  `CompositionBuilder`.
- Lookup walks up the chain of ancestor composition elements. It starts with the
  current element's own `provide` calls, then the nearest ancestor, and so on. This
  is not an `InheritedWidget`, and providing never causes rebuilds.
- `inject` runs once, in setup. It **returns whatever was provided**. If you want
  consumers to react to changes, provide a `Ref` or `ReadonlyRef`, or an object
  whose fields are refs, not a plain value.
- If the key is missing and no `defaultValue` is given, `inject` throws a
  `StateError` with instructions.
- Two keys are equal when they have the same runtime type (including `T`) and the
  same `symbol`. Declare keys once, as top-level `const` or `static final`.

## Defining keys

```dart
// ✅ top-level const, namespaced symbol
const authServiceKey = InjectionKey<AuthService>('app.authService');
const themeModeKey = InjectionKey<Ref<ThemeMode>>('app.themeMode');

// ✅ grouped
abstract final class AppKeys {
  static const cart = InjectionKey<CartStore>('app.cart');
  static const user = InjectionKey<ReadonlyRef<User?>>('app.user');
}
```

```dart
// ❌ does not compile: InjectionKey's constructor requires a symbol
class AuthKey extends InjectionKey<AuthService> { const AuthKey(); }
// ✅ if you really want a subclass, forward the symbol
class AuthKey extends InjectionKey<AuthService> { const AuthKey() : super('app.auth'); }
```

```dart
// ❌ these APIs do not exist
provide(service);
provide<Service>(service, key: k);
inject<Service>();
```

## Providing reactive state

```dart
class App extends CompositionWidget {
  const App({super.key});

  @override
  Widget Function(BuildContext) setup() {
    final themeMode = ref(ThemeMode.system);
    provide(themeModeKey, themeMode);                    // share the Ref itself
    provide(authServiceKey, AuthService());

    return (context) => MaterialApp(themeMode: themeMode.value, home: const HomePage());
  }
}

class ThemeToggle extends CompositionWidget {
  const ThemeToggle({super.key});

  @override
  Widget Function(BuildContext) setup() {
    final themeMode = inject(themeModeKey);              // Ref<ThemeMode>
    final isDark = computed(() => themeMode.value == ThemeMode.dark);
    void toggle() => themeMode.value = isDark.value ? ThemeMode.light : ThemeMode.dark;

    return (context) => Switch(value: isDark.value, onChanged: (_) => toggle());
  }
}
```

If only the provider should be able to write, provide a read-only view and pass
mutations as functions:

```dart
const counterKey = InjectionKey<(ReadonlyRef<int>, void Function())>('counter');
final count = ref(0);
provide(counterKey, (computed(() => count.value), () => count.value++));
// consumer: final (count, increment) = inject(counterKey);
```

## Store pattern (a class of refs)

```dart
class CartStore {
  final items = ref(<CartItem>[]);
  late final total = computed(() => items.value.fold(0.0, (s, i) => s + i.price));
  void add(CartItem i) => items.value = [...items.value, i];
}
const cartKey = InjectionKey<CartStore>('app.cart');

// root:     provide(cartKey, CartStore());
// consumer: final cart = inject(cartKey); ... Text('${cart.total.value}')
```

## Optional dependencies

```dart
const loggerKey = InjectionKey<Logger>('app.logger');
final logger = inject(loggerKey, defaultValue: const NoopLogger());

// A null default requires a nullable key type
const analyticsKey = InjectionKey<Analytics?>('app.analytics');
final analytics = inject(analyticsKey, defaultValue: null); // Analytics?
```

`inject(InjectionKey<Logger>(...), defaultValue: null)` fails the cast at runtime,
because `T` is non-nullable.

## Scoping and overriding

A nearer provider shadows a farther one with the same key. This lets you override
a service for a subtree, or in tests:

```dart
CompositionBuilder(
  setup: () {
    provide(authServiceKey, FakeAuthService());
    return (context) => const ProfilePage();
  },
)
```

`provide` and `inject` do not cross navigator routes unless the provider is above
the `Navigator`. That means the app shell, or a widget that wraps `MaterialApp` or
sits in its `builder:`.
