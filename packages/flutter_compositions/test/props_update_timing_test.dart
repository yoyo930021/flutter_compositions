import 'package:flutter/widgets.dart';
import 'package:flutter_compositions/flutter_compositions.dart';
import 'package:flutter_test/flutter_test.dart';

int _builderRuns = 0;

class _Label extends CompositionWidget {
  const _Label({required this.text});

  final String text;

  @override
  Widget Function(BuildContext) setup() {
    final props = widget();
    return (context) {
      _builderRuns++;
      return Text(props.value.text, textDirection: TextDirection.ltr);
    };
  }
}

void main() {
  testWidgets(
      'props update renders in the same frame with exactly one builder run',
      (tester) async {
    // Characterization test: Flutter's buildScope converges within one pass
    // even without the signal-before-super.update() ordering fix, so a
    // revert of that fix is not observable from public behavior alone. What
    // this test locks in is the user-visible contract: the new props are on
    // screen after a single pump, and the builder ran exactly once for the
    // update (no double execution).
    _builderRuns = 0;

    await tester.pumpWidget(const _Label(text: 'A'));
    expect(find.text('A'), findsOneWidget);
    expect(_builderRuns, 1);

    await tester.pumpWidget(const _Label(text: 'B'));
    expect(find.text('B'), findsOneWidget);
    expect(_builderRuns, 2);
  });
}
