import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/hot_reload_helpers.dart';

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
  testWidgets('hot reload does not accumulate manageListenable listeners', (
    tester,
  ) async {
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

    await simulateHotReload(tester);
    expect(notifier.listenerCount, 1); // 修正前：2

    await simulateHotReload(tester);
    expect(notifier.listenerCount, 1); // 修正前：3

    await tester.pumpWidget(const SizedBox()); // unmount
    expect(notifier.listenerCount, 0);

    notifier.dispose();
  });
}
