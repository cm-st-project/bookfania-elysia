import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:testapp3/util/book_service.dart';
import 'package:testapp3/util/book_suggestions.dart';
import 'package:testapp3/util/openai_prompt.dart';

Map<String, dynamic> volume(
  String id,
  String title, {
  String maturity = 'NOT_MATURE',
  bool cover = true,
  String category = 'Juvenile Fiction',
}) => {
  'id': id,
  'volumeInfo': {
    'title': title,
    'authors': ['Someone'],
    'maturityRating': maturity,
    'categories': [category],
    if (cover) 'imageLinks': {'thumbnail': 'http://img/$id'},
  },
};

void main() {
  test('seeds prefer loved saved books, then recent, and skip low ratings', () {
    final seeds = BookSuggestions.seeds(
      recent: const [
        RecentBook(
          id: 'r1',
          title: 'Wonder',
          author: 'R. J. Palacio',
          genre: 'Juvenile Fiction / Social Themes',
        ),
      ],
      saved: [
        {
          'bookId': 'a',
          'title': 'Bad',
          'author': 'Disliked Author',
          'rating': 2,
        },
        {
          'bookId': 'b',
          'title': 'Matilda',
          'author': 'Roald Dahl',
          'rating': 5,
        },
        {'bookId': 'c', 'title': 'Ok', 'author': 'Fine Author', 'rating': 3},
      ],
    );
    expect(seeds.map((s) => s.query), [
      'inauthor:"Roald Dahl"',
      'inauthor:"R. J. Palacio"',
      'inauthor:"Fine Author"',
      'subject:"Juvenile Fiction / Social Themes"',
    ]);
    expect(seeds.first.reason, 'More by Roald Dahl');
    expect(seeds.last.reason, 'Because you liked Wonder');
  });

  test('broad genres are not used, specific ones are', () {
    List<String> genreSeeds(String genre) =>
        BookSuggestions.seeds(
          recent: [RecentBook(id: 'x', title: 'X', author: '', genre: genre)],
          saved: const [],
        ).map((s) => s.query).toList();
    expect(genreSeeds('Juvenile Nonfiction'), isEmpty);
    expect(genreSeeds('Juvenile Fiction / General'), isEmpty);
    expect(genreSeeds('Juvenile Fiction / Animals / Pigs'), [
      'subject:"Juvenile Fiction / Animals / Pigs"',
    ]);
  });

  test('no history means no suggestions and no searches', () async {
    var calls = 0;
    final service = BookService(
      client: MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    expect(
      await BookSuggestions(service).load(recent: const [], saved: const []),
      isEmpty,
    );
    expect(calls, 0);
  });

  test('suggestions are kid-safe, new to the reader, and mixed', () async {
    final service = BookService(
      client: MockClient((request) async {
        final q = request.url.queryParameters['q']!;
        expect(request.url.queryParameters['langRestrict'], 'en');
        final items =
            q.contains('Dahl')
                ? [
                  volume('m1', 'Matilda (Colour Edition)'), // Already saved.
                  volume('d1', 'The BFG'),
                  volume('d2', 'Grown-up Book', maturity: 'MATURE'),
                  volume('d3', 'No Cover', cover: false),
                  volume('d5', 'Letters', category: 'Biography'),
                  volume('d6', 'Matilda Signature Edition'),
                  volume('d4', 'The Witches'),
                ]
                : [volume('p1', 'Auggie & Me'), volume('d1', 'The BFG')];
        return http.Response(jsonEncode({'items': items}), 200);
      }),
    );
    final picks = await BookSuggestions(service).load(
      recent: const [
        RecentBook(id: 'w', title: 'Wonder', author: 'R. J. Palacio'),
      ],
      saved: [
        {
          'bookId': 'm',
          'title': 'Matilda',
          'author': 'Roald Dahl',
          'rating': 5,
        },
      ],
    );
    expect(picks.map((p) => p.book.title), [
      'The BFG',
      'Auggie & Me',
      'The Witches',
    ]);
    expect(picks.first.reason, 'More by Roald Dahl');
  });

  test('a failed search is skipped, not shown as an error', () async {
    final service = BookService(
      client: MockClient((request) async {
        if (request.url.queryParameters['q']!.contains('Dahl')) {
          return http.Response('busy', 429);
        }
        return http.Response(
          jsonEncode({
            'items': [volume('p1', 'Auggie & Me')],
          }),
          200,
        );
      }),
    );
    final picks = await BookSuggestions(service).load(
      recent: const [
        RecentBook(id: 'w', title: 'Wonder', author: 'R. J. Palacio'),
      ],
      saved: [
        {
          'bookId': 'm',
          'title': 'Matilda',
          'author': 'Roald Dahl',
          'rating': 5,
        },
      ],
    );
    expect(picks.map((p) => p.book.title), ['Auggie & Me']);
  });

  test(
    'when Google is busy, author ideas come from Open Library kids books',
    () async {
      final service = BookService(
        client: MockClient((request) async {
          if (request.url.host == 'www.googleapis.com') {
            return http.Response('quota', 429);
          }
          expect(request.url.queryParameters['author'], 'Roald Dahl');
          return http.Response(
            jsonEncode({
              'docs': [
                {
                  'key': '/works/OL1W',
                  'title': 'Matilda',
                  'cover_i': 1,
                  'subject': ['Juvenile fiction'],
                },
                {
                  'key': '/works/OL2W',
                  'title': 'The BFG',
                  'cover_i': 2,
                  'subject': ["Children's stories"],
                },
                {
                  'key': '/works/OL3W',
                  'title': 'Adult Stories',
                  'cover_i': 3,
                  'subject': ['Short stories'],
                },
                {
                  'key': '/works/OL4W',
                  'title': 'The Twits',
                  'subject': ['Juvenile fiction'],
                },
              ],
            }),
            200,
          );
        }),
      );
      final picks = await BookSuggestions(service).load(
        recent: const [],
        saved: [
          {
            'bookId': 'm',
            'title': 'Matilda',
            'author': 'Roald Dahl',
            'rating': 5,
          },
        ],
      );
      expect(picks.map((p) => p.book.title), ['The BFG']);
      expect(picks.single.book.id, 'openlibrary:OL2W');
    },
  );

  test(
    'search uses the Cloud Function, and falls back when it fails',
    () async {
      final sent = <Map<String, dynamic>>[];
      final viaCloud = BookService(
        cloud: (data) async {
          sent.add(data);
          return {
            'items': [volume('c1', 'From Cloud')],
          };
        },
      );
      expect(
        (await viaCloud.searchBooks('Matilda')).single.title,
        'From Cloud',
      );
      expect(
        (await viaCloud.kidSafeBooks('inauthor:"Roald Dahl"')).single.id,
        'c1',
      );
      expect(sent, [
        {'mode': 'search', 'query': 'Matilda'},
        {'mode': 'suggest', 'query': 'inauthor:"Roald Dahl"'},
      ]);

      var direct = 0;
      final fallback = BookService(
        cloud: (_) async => throw Exception('offline'),
        client: MockClient((request) async {
          direct++;
          return http.Response(
            jsonEncode({
              'items': [
                volume('d1', 'Direct'),
                volume('d2', 'Grown-up', maturity: 'MATURE'),
              ],
            }),
            200,
          );
        }),
      );
      expect((await fallback.searchBooks('Matilda')).map((b) => b.title), [
        'Direct',
      ]);
      expect(direct, 1);
    },
  );

  test('recent books keep the last five per account, newest first', () async {
    SharedPreferences.setMockInitialValues({});
    for (var i = 1; i <= 7; i++) {
      await RecentBooks.add(
        'kid',
        RecentBook(id: 'b$i', title: 'Book $i', author: 'A'),
      );
    }
    await RecentBooks.add(
      'kid',
      const RecentBook(id: 'b5', title: 'Book 5', author: 'A'),
    );
    final books = await RecentBooks.load('kid');
    expect(books.map((b) => b.id), ['b5', 'b7', 'b6', 'b4', 'b3']);
    expect(await RecentBooks.load('other'), isEmpty);
  });

  test('quiz explanations are kept, trimmed, and optional', () {
    final questions = OpenaiPrompt.validateQuestions([
      {
        'question': 'Who is Charlotte?',
        'choices': ['A pig', 'A spider', 'A rat', 'A goose'],
        'answer': 1,
        'explanation': '  Charlotte is a spider who writes in her web. ',
      },
      {
        'question': 'Where does Wilbur live?',
        'choices': ['A farm', 'A city', 'A boat', 'A zoo'],
        'answer': 0,
      },
    ], 2);
    expect(
      questions[0]['explanation'],
      'Charlotte is a spider who writes in her web.',
    );
    expect(questions[1].containsKey('explanation'), isFalse);
  });
}
