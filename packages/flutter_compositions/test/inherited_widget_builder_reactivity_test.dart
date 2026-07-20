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
