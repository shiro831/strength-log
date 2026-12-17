import 'package:flutter/material.dart';
import 'package:flutter_app/screens/today_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2025, 12, 17, 20);

  Future<void> pump(WidgetTester tester, bool ja, double width) async {
    await tester.binding.setSurfaceSize(Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleBanner(ja: ja, now: now),
        ),
      ),
    );
  }

  testWidgets('banner shows name, tagline and date on one line (ja)', (
    tester,
  ) async {
    await pump(tester, true, 390);
    expect(find.text('WinMyDay'), findsOneWidget);
    expect(find.text('今日も、勝つ一日に。'), findsOneWidget);
    expect(find.text('12/17(水)'), findsOneWidget);
    // One line: banner stays compact.
    expect(
      tester.getSize(find.byKey(const Key('app_title_banner'))).height,
      lessThan(60),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('banner (en) fits on one line', (tester) async {
    await pump(tester, false, 390);
    expect(find.text('Make today a win.'), findsOneWidget);
    expect(find.text('Wed 12/17'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
