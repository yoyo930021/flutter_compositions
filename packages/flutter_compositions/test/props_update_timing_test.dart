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
    'props update renders in the same frame with a single element build',
    (tester) async {
      _builderRuns = 0;

      await tester.pumpWidget(const _Label(text: 'A'));
      expect(find.text('A'), findsOneWidget);
      expect(_builderRuns, 1);

      // Count actual Element.rebuild() executions of the _Label element during
      // the props update. debugOnRebuildDirtyWidget fires after rebuild()'s
      // dirty/force guard, so it counts real builds only. With the fix (signal
      // set before super.update()) the update is one forced rebuild; with the
      // buggy ordering the element is re-marked dirty after its rebuild and
      // built a second time in the same frame.
      var labelRebuilds = 0;
      debugOnRebuildDirtyWidget = (Element element, bool builtOnce) {
        if (element.widget is _Label) {
          labelRebuilds++;
        }
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);

      await tester.pumpWidget(const _Label(text: 'B'));

      expect(find.text('B'), findsOneWidget);
      expect(_builderRuns, 2); // builder ran exactly once for the update
      expect(labelRebuilds, 1); // no redundant intra-frame rebuild
    },
  );
}
