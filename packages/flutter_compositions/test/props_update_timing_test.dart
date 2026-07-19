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
