import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:testapp3/main.dart';
import 'package:testapp3/tutorial.dart';
import 'package:testapp3/util/tutorial_store.dart';

Future<void> openTutorial(WidgetTester tester) async {
  await tester.pumpWidget(
    MyApp(
      homeOverride: Builder(
        builder:
            (context) => TextButton(
              onPressed: () => TutorialPage.show(context),
              child: const Text('open'),
            ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Next walks through all four steps, then closes', (tester) async {
    await openTutorial(tester);
    expect(find.text('1. Find a book'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('2. Save it and give it stars'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('1. Find a book'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('4. Earn points and keep your streak'), findsOneWidget);
    await tester.tap(find.text("Let's read!"));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialPage), findsNothing);
  });

  testWidgets('Skip closes the tutorial', (tester) async {
    await openTutorial(tester);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialPage), findsNothing);
  });

  testWidgets('Fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await openTutorial(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text("Let's read!"), findsOneWidget);
  });

  test('Seen is remembered separately for each account', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await TutorialStore.hasSeen('a'), isFalse);
    await TutorialStore.markSeen('a');
    expect(await TutorialStore.hasSeen('a'), isTrue);
    expect(await TutorialStore.hasSeen('b'), isFalse);
  });
}
