import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// Simulates a hot reload the way `flutter run` does: walks the element tree
/// calling reassemble(), then pumps a frame so rebuilt state takes effect.
///
/// The reassembleApplication future is deliberately unawaited: under
/// AutomatedTestWidgetsFlutterBinding it only completes after a subsequent
/// pump, so awaiting it first deadlocks.
Future<void> simulateHotReload(WidgetTester tester) async {
  unawaited(tester.binding.reassembleApplication());
  await tester.pump();
}
