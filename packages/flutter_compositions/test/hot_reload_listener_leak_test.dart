import 'dart:async';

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

    // `AutomatedTestWidgetsFlutterBinding.reassembleApplication()` awaits
    // `endOfFrame`, which only resolves once another frame is pumped. It
    // must not be awaited directly here (it would deadlock); this mirrors
    // the pattern Flutter's own test suite uses, e.g.
    // `packages/flutter/test/widgets/shadow_test.dart`.
    unawaited(tester.binding.reassembleApplication());
    await tester.pump();
    expect(notifier.listenerCount, 1); // 修正前：2

    unawaited(tester.binding.reassembleApplication());
    await tester.pump();
    expect(notifier.listenerCount, 1); // 修正前：3

    await tester.pumpWidget(const SizedBox()); // unmount
    expect(notifier.listenerCount, 0);

    notifier.dispose();
  });
}
