import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../books/book.dart';
import 'book_service.dart';

/// A book the reader opened from search, remembered on this device only.
class RecentBook {
  final String id;
  final String title;
  final String author;
  final String genre;

  const RecentBook({
    required this.id,
    required this.title,
    required this.author,
    this.genre = '',
  });

  Map<String, String> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'genre': genre,
  };

  static RecentBook? fromJson(dynamic json) {
    if (json is! Map || json['title'] is! String) return null;
    return RecentBook(
      id: '${json['id'] ?? ''}',
      title: json['title'] as String,
      author: '${json['author'] ?? ''}',
      genre: '${json['genre'] ?? ''}',
    );
  }
}

/// The last few books each account opened, newest first.
class RecentBooks {
  static const keep = 5;
  static String _key(String uid) => 'recent_books_$uid';

  static Future<List<RecentBook>> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(uid));
      if (raw == null) return [];
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list.map(RecentBook.fromJson).whereType<RecentBook>().toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> add(String uid, RecentBook book) async {
    if (book.title.trim().isEmpty) return;
    try {
      final books = await load(uid);
      books.removeWhere(
        (b) =>
            (book.id.isNotEmpty && b.id == book.id) ||
            BookSuggestions.sameTitle(b.title, book.title),
      );
      books.insert(0, book);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(uid),
        jsonEncode(books.take(keep).map((b) => b.toJson()).toList()),
      );
    } catch (_) {
      // Suggestions are optional.
    }
  }
}

/// What to search for, and why, shown to the reader as [reason].
class SuggestionSeed {
  final String query;
  final String reason;

  /// Set for author searches, so Open Library can be used as a backup.
  final String? author;

  const SuggestionSeed(this.query, this.reason, {this.author});

  @override
  bool operator ==(Object other) =>
      other is SuggestionSeed && other.query == query;

  @override
  int get hashCode => query.hashCode;
}

class Suggestion {
  final Book book;
  final String reason;

  const Suggestion(this.book, this.reason);
}

/// Suggests books by the authors and genres the reader liked, using free
/// Google Books searches. No AI and no data leaves the phone except the
/// author or genre being searched.
class BookSuggestions {
  final BookService service;

  BookSuggestions(this.service);

  static String _plain(String title) =>
      title
          .toLowerCase()
          .split(RegExp(r'[:(]'))
          .first
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim();

  /// "Matilda" and "Matilda (Colour Edition)" count as the same book.
  static bool sameTitle(String a, String b) =>
      _plain(a).isNotEmpty && _plain(a) == _plain(b);

  /// Also catches other editions, such as "Charlotte's Web Signature
  /// Edition" when the reader has "Charlotte's Web". Short titles must
  /// match exactly, so "Boy" doesn't hide "Boy Meets Dog".
  static bool sameBook(String known, String other) {
    final a = _plain(known), b = _plain(other);
    return sameTitle(known, other) || (a.length >= 6 && b.startsWith('$a '));
  }

  // Too broad to be a useful suggestion.
  static const _vagueGenres = {
    'fiction',
    'nonfiction',
    'general',
    'books',
    'juvenile fiction',
    'juvenile nonfiction',
    'young adult fiction',
    'young adult nonfiction',
  };

  /// A specific genre such as "Juvenile Fiction / Animals / Pigs", or empty.
  /// Broad ones like "Juvenile Nonfiction" match random books.
  static String _specificGenre(String raw) {
    final parts =
        raw
            .split('/')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty && p.toLowerCase() != 'general')
            .toList();
    final genre = parts.join(' / ');
    return _vagueGenres.contains(genre.toLowerCase()) ? '' : genre;
  }

  /// Up to three authors and two genres, from 4–5 star saved books first,
  /// then recently opened books, then other saved books.
  static List<SuggestionSeed> seeds({
    required List<RecentBook> recent,
    required List<Map<String, dynamic>> saved,
  }) {
    int stars(Map<String, dynamic> b) => b['rating'] is int ? b['rating'] : 0;
    final loved = saved.where((b) => stars(b) >= 4);
    // Books rated 1-2 stars are not used.
    final others = saved.where((b) => stars(b) == 3);
    final ordered = <RecentBook>[
      for (final b in loved) _fromSaved(b),
      ...recent,
      for (final b in others) _fromSaved(b),
    ];
    final authors = <SuggestionSeed>[];
    final genres = <SuggestionSeed>[];
    for (final book in ordered) {
      final author = book.author.trim();
      if (author.isNotEmpty && authors.length < 3) {
        final seed = SuggestionSeed(
          'inauthor:"${author.replaceAll('"', '')}"',
          'More by $author',
          author: author,
        );
        if (!authors.contains(seed)) authors.add(seed);
      }
      final genre = _specificGenre(book.genre);
      if (genre.isNotEmpty &&
          !_vagueGenres.contains(genre.toLowerCase()) &&
          genres.length < 2) {
        final seed = SuggestionSeed(
          'subject:"${genre.replaceAll('"', '')}"',
          'Because you liked ${book.title}',
        );
        if (!genres.contains(seed)) genres.add(seed);
      }
    }
    return [...authors, ...genres];
  }

  static RecentBook _fromSaved(Map<String, dynamic> b) => RecentBook(
    id: '${b['bookId'] ?? ''}',
    title: '${b['title'] ?? ''}',
    author: '${b['author'] ?? ''}',
  );

  /// Up to [limit] books the reader hasn't opened or saved, mixing the seeds
  /// so one author doesn't fill the whole list.
  Future<List<Suggestion>> load({
    required List<RecentBook> recent,
    required List<Map<String, dynamic>> saved,
    int limit = 10,
  }) async {
    final seedList = seeds(recent: recent, saved: saved);
    if (seedList.isEmpty) return [];
    final results = await Future.wait(
      seedList.map((seed) async {
        try {
          return await service.kidSafeBooks(seed.query, author: seed.author);
        } catch (_) {
          return <Book>[]; // Skip a search that failed.
        }
      }),
    );
    final knownIds = {
      for (final b in recent) b.id,
      for (final b in saved) '${b['bookId'] ?? ''}',
    }..remove('');
    final knownTitles = [
      for (final b in recent) b.title,
      for (final b in saved) '${b['title'] ?? ''}',
    ];
    final picked = <Suggestion>[];
    bool known(Book book) =>
        knownIds.contains(book.id) ||
        knownTitles.any((t) => sameBook(t, book.title)) ||
        picked.any((s) => sameTitle(s.book.title, book.title));
    for (var round = 0; picked.length < limit; round++) {
      var added = false;
      for (var i = 0; i < seedList.length && picked.length < limit; i++) {
        // Each round takes the next unseen book from every seed.
        final list = results[i];
        while (list.isNotEmpty) {
          final book = list.removeAt(0);
          if (book.supportsQuiz && !known(book)) {
            picked.add(Suggestion(book, seedList[i].reason));
            added = true;
            break;
          }
        }
      }
      if (!added) break;
    }
    return picked;
  }
}
