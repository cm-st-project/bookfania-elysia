import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:testapp3/components/page_guide.dart';
import 'package:testapp3/main.dart';
import 'package:testapp3/util/tutorial_store.dart';

void main() {
  for (final guide in PageGuide.values) {
    testWidgets('${guide.name} guide opens, fits a small phone, and closes', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MyApp(homeOverride: Scaffold(body: PageHelpButton(guide))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Got it!'), findsNothing);
      await tester.tap(find.byTooltip('How this page works'));
      await tester.pumpAndSettle();
      for (final tip in guide.tips) {
        expect(find.text(tip.text), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Got it!'));
      await tester.pumpAndSettle();
      expect(find.text('Got it!'), findsNothing);
    });
  }

  test('Each page guide is remembered on its own', () async {
    SharedPreferences.setMockInitialValues({});
    await TutorialStore.markSeen('a', page: 'books');
    expect(await TutorialStore.hasSeen('a', page: 'books'), isTrue);
    expect(await TutorialStore.hasSeen('a', page: 'quiz'), isFalse);
    expect(await TutorialStore.hasSeen('a'), isFalse);
    expect(await TutorialStore.hasSeen('b', page: 'books'), isFalse);
  });
}
