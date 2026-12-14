import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:testapp3/components/read_aloud.dart';
import 'package:testapp3/util/read_aloud.dart';

/// Speaks instantly unless [hold] is set, which pauses on each part.
class FakeEngine implements SpeechEngine {
  final spoken = <String>[];
  void Function(int, int)? onWord;
  Completer<bool>? hold;
  bool works = true;
  int stops = 0;

  @override
  Future<void> setUp(void Function(int start, int end) onWord) async =>
      this.onWord = onWord;

  @override
  Future<bool> speak(String text) async {
    spoken.add(text);
    if (hold != null) return hold!.future;
    return works;
  }

  @override
  Future<void> stop() async {
    stops++;
    hold?.complete(true);
    hold = null;
  }
}

void main() {
  late FakeEngine engine;
  setUp(() {
    engine = FakeEngine();
    ReadAloud.engine = engine;
  });
  tearDown(() => ReadAloud.instance.stop());

  test('reads every part in order, then goes quiet', () async {
    expect(await ReadAloud.instance.speak('q', ['Who?', '', 'A. Pig']), true);
    expect(engine.spoken, ['Who?', 'A. Pig']);
    expect(ReadAloud.instance.position.value, isNull);
  });

  test('reports when the phone cannot speak', () async {
    engine.works = false;
    expect(await ReadAloud.instance.speak('q', ['Hi']), false);
    expect(ReadAloud.instance.position.value, isNull);
  });

  testWidgets('button reads, highlights the word, and stops', (tester) async {
    engine.hold = Completer<bool>();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ReadAloudButton(id: 'q', parts: ['Who is the pig?']),
              ReadAloudText('Who is the pig?', id: 'q', part: 0),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pump();
    expect(engine.spoken, ['Who is the pig?']);
    expect(find.byTooltip('Stop reading'), findsOneWidget);

    engine.onWord!(7, 10); // "the"
    await tester.pump();
    final rich = tester.widget<Text>(find.byType(Text).last).textSpan!;
    final words = <String>[];
    rich.visitChildren((span) {
      if (span is TextSpan && span.style?.backgroundColor != null) {
        words.add(span.text!);
      }
      return true;
    });
    expect(words, ['the']);

    await tester.tap(find.byTooltip('Stop reading'));
    await tester.pump();
    expect(engine.stops, 1);
    expect(find.byTooltip('Read aloud'), findsOneWidget);
  });

  testWidgets('answers skip the spoken letter when highlighting', (
    tester,
  ) async {
    engine.hold = Completer<bool>();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReadAloudText('Spider', id: 'q', part: 1, skip: 3),
        ),
      ),
    );
    unawaited(ReadAloud.instance.speak('q', ['Q', 'A. Spider']));
    await tester.pump();
    await tester.pump();
    engine.hold!.complete(true);
    engine.hold = Completer<bool>();
    await tester.pump();
    engine.onWord!(3, 9);
    await tester.pump();
    final rich = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(
      rich.children!.whereType<TextSpan>().map((s) => s.text),
      ['', 'Spider', ''],
    );
  });

  testWidgets('a failed read shows a friendly message', (tester) async {
    engine.works = false;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReadAloudButton(id: 'q', parts: ['Hi'])),
      ),
    );
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Read aloud is not working'), findsOneWidget);
  });

  testWidgets('leaving the page stops reading', (tester) async {
    engine.hold = Completer<bool>();
    await tester.pumpWidget(
      const MaterialApp(home: ReadAloudButton(id: 'q', parts: ['Hi'])),
    );
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump();
    expect(engine.stops, 1);
    expect(ReadAloud.instance.position.value, isNull);
  });

  test('picks the best offline US voice and skips novelty voices', () {
    expect(
      ReadAloud.bestVoice([
        {'name': 'en-us-x-net', 'locale': 'en-US', 'network_required': '1'},
        {'name': 'Zarvox', 'locale': 'en-US', 'quality': 'enhanced'},
        {'name': 'Samantha', 'locale': 'en-US', 'quality': 'default'},
        {'name': 'Ava', 'locale': 'en-US', 'quality': 'enhanced'},
        {'name': 'Amelie', 'locale': 'fr-FR', 'quality': 'premium'},
      ]),
      {'name': 'Ava', 'locale': 'en-US'},
    );
    expect(
      ReadAloud.bestVoice([
        {'name': 'Samantha', 'locale': 'en-US'},
      ]),
      isNull,
    );
    expect(ReadAloud.bestVoice(null), isNull);
  });
}
