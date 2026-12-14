import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:http/http.dart' as http;

import '../books/book.dart';
import 'service_exception.dart';

/// Calls the searchBooks Cloud Function. Replaced in tests.
typedef CloudSearch = Future<Object?> Function(Map<String, dynamic> data);

class BookService {
  final http.Client? _client;
  final CloudSearch? _cloud;

  /// Searches go through the searchBooks Cloud Function, which uses the
  /// project's Google Books key. If it fails, the app asks Google Books and
  /// Open Library directly. Tests that pass [client] skip the function.
  BookService({http.Client? client, CloudSearch? cloud})
    : _client = client,
      _cloud = cloud ?? (client == null ? _callCloud : null);

  static Future<Object?> _callCloud(Map<String, dynamic> data) async {
    final callable = FirebaseFunctions.instanceFor(
      region: 'us-central1',
    ).httpsCallable(
      'searchBooks',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 20)),
    );
    return (await callable.call<Object?>(data)).data;
  }

  /// Books from the Cloud Function, or null if it is unavailable.
  Future<List<Book>?> _cloudBooks(String mode, String query) async {
    final cloud = _cloud;
    if (cloud == null) return null;
    try {
      final data = await cloud({'mode': mode, 'query': query});
      final items = data is Map ? data['items'] : null;
      if (items is! List) return null;
      return _googleBooks({
        'items':
            items
                .whereType<Map>()
                .map((item) => jsonDecode(jsonEncode(item)))
                .toList(),
      });
    } catch (_) {
      return null; // Not signed in, offline, or over a limit.
    }
  }

  final Map<String, List<Book>> _cache = {};

  Future<Map<String, dynamic>> _get(
    Uri uri, {
    required String unavailableMessage,
    required String rateLimitMessage,
  }) async {
    try {
      final response = await (_client == null
              ? http.get(uri)
              : _client.get(uri))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 429) {
        throw ServiceException(rateLimitMessage);
      }
      if (response.statusCode != 200) {
        throw ServiceException(unavailableMessage);
      }
      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) throw const FormatException();
      return data;
    } on TimeoutException {
      throw ServiceException(unavailableMessage);
    } on http.ClientException {
      throw ServiceException(unavailableMessage);
    } on FormatException {
      throw ServiceException(unavailableMessage);
    }
  }

  Future<Map<String, dynamic>> getVolume(String id) {
    if (Book.hasOpenLibraryWorkId(id)) return _getOpenLibraryWork(id);
    if (!Book.hasGoogleVolumeId(id)) {
      throw const ServiceException(
        'Choose a book with a valid catalog entry to start a quiz.',
      );
    }
    return _get(
      Uri.https('www.googleapis.com', '/books/v1/volumes/$id'),
      unavailableMessage:
          'Book details are temporarily unavailable. Please retry.',
      rateLimitMessage: 'Book details are busy. Please try again shortly.',
    );
  }

  Future<Map<String, dynamic>> _getOpenLibraryWork(String id) async {
    final workId = id.substring('openlibrary:'.length);
    final work = await _get(
      Uri.https('openlibrary.org', '/works/$workId.json'),
      unavailableMessage:
          'Book details are temporarily unavailable. Please retry.',
      rateLimitMessage: 'Book details are busy. Please try again shortly.',
    );
    final title = work['title'];
    final rawAuthors = work['authors'];
    if (work['key'] != '/works/$workId' ||
        title is! String ||
        title.trim().isEmpty ||
        rawAuthors is! List ||
        rawAuthors.isEmpty ||
        rawAuthors.length > 10) {
      throw const ServiceException(
        'This catalog entry is missing a verified title or author. Try another edition.',
      );
    }
    final names = <String>[];
    // Fetch in sequence to respect the public catalog's request limit.
    for (final entry in rawAuthors) {
      final author = entry is Map ? entry['author'] : null;
      final key = author is Map ? author['key'] : null;
      if (key is! String || !RegExp(r'^/authors/OL[0-9]+A$').hasMatch(key)) {
        throw const ServiceException(
          'This book has no verified author. Try another edition.',
        );
      }
      await Future<void>.delayed(const Duration(seconds: 1));
      final data = await _get(
        Uri.https('openlibrary.org', '$key.json'),
        unavailableMessage:
            'Book author details are temporarily unavailable. Please retry.',
        rateLimitMessage: 'Book details are busy. Please try again shortly.',
      );
      final name = data['name'];
      if (data['key'] != key || name is! String || name.trim().isEmpty) {
        throw const ServiceException(
          'This book has no verified author. Try another edition.',
        );
      }
      names.add(name.trim());
    }
    return {
      'id': id,
      'volumeInfo': {'title': title.trim(), 'authors': names},
    };
  }

  Future<List<Book>> searchBooks(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    if (trimmed.length > 200) {
      throw const ServiceException('Please use a shorter search.');
    }

    final key = trimmed.toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;

    var books = await _cloudBooks('search', trimmed);
    if (books == null) {
      try {
        books = await _searchGoogleBooks(trimmed);
      } on ServiceException {
        books = await _searchOpenLibrary(trimmed);
      }
    }

    if (_cache.length >= 30) _cache.remove(_cache.keys.first);
    _cache[key] = books;
    return books;
  }

  Future<List<Book>> _searchGoogleBooks(String query) async {
    final data = await _get(
      Uri.https('www.googleapis.com', '/books/v1/volumes', {
        'q': query,
        'maxResults': '20',
        'printType': 'books',
      }),
      unavailableMessage: 'Google Books is temporarily unavailable.',
      rateLimitMessage: 'Google Books is busy.',
    );
    final items = data['items'];
    if (items is List) {
      // This is a kids app: hide books Google marks as mature.
      data['items'] =
          items.where((item) {
            final info = item is Map ? item['volumeInfo'] : null;
            return !(info is Map && info['maturityRating'] == 'MATURE');
          }).toList();
    }
    return _googleBooks(data);
  }

  Future<List<Book>> _searchOpenLibrary(String query) async {
    final data = await _get(
      Uri.https('openlibrary.org', '/search.json', {
        'q': query,
        'limit': '20',
        'fields':
            'key,title,author_name,number_of_pages_median,cover_i,subject',
      }),
      unavailableMessage:
          'Book search is temporarily unavailable. Please try again shortly.',
      rateLimitMessage: 'Book search is busy. Please try again shortly.',
    );
    final rawDocs = data['docs'];
    if (rawDocs is! List) {
      throw const ServiceException('Book search returned invalid results.');
    }
    return rawDocs
        .whereType<Map<String, dynamic>>()
        .map((item) {
          try {
            return Book.fromOpenLibraryJson(item);
          } catch (_) {
            return null;
          }
        })
        .whereType<Book>()
        .toList();
  }

  /// Google Books results for a suggestion query such as `inauthor:"Roald
  /// Dahl"`. Keeps only books Google marks as not for mature readers, in
  /// English, with a cover. If Google is unavailable and [author] is given,
  /// uses Open Library's children's books by that author instead.
  Future<List<Book>> kidSafeBooks(String query, {String? author}) async {
    final fromCloud = await _cloudBooks('suggest', query);
    if (fromCloud != null) {
      return fromCloud.where((book) => book.thumbnailUrl.isNotEmpty).toList();
    }
    try {
      return await _kidSafeGoogleBooks(query);
    } on ServiceException {
      if (author == null || author.trim().isEmpty) rethrow;
      return _kidSafeOpenLibraryBooks(author.trim());
    }
  }

  Future<List<Book>> _kidSafeOpenLibraryBooks(String author) async {
    final data = await _get(
      Uri.https('openlibrary.org', '/search.json', {
        'author': author,
        'limit': '20',
        'language': 'eng',
        'fields':
            'key,title,author_name,number_of_pages_median,cover_i,subject',
      }),
      unavailableMessage: 'Book suggestions are temporarily unavailable.',
      rateLimitMessage: 'Book suggestions are busy.',
    );
    final docs = data['docs'];
    if (docs is! List) return [];
    // Open Library has no maturity rating, so keep only books it files
    // under children's or juvenile subjects.
    bool forKids(Map item) {
      final subjects = item['subject'];
      return subjects is List &&
          subjects.whereType<String>().any((s) {
            final lower = s.toLowerCase();
            return lower.contains('juvenile') || lower.contains('children');
          });
    }

    return docs
        .whereType<Map<String, dynamic>>()
        .where(forKids)
        .map(Book.fromOpenLibraryJson)
        .where((book) => book.thumbnailUrl.isNotEmpty)
        .toList();
  }

  Future<List<Book>> _kidSafeGoogleBooks(String query) async {
    final data = await _get(
      Uri.https('www.googleapis.com', '/books/v1/volumes', {
        'q': query,
        'maxResults': '20',
        'printType': 'books',
        'langRestrict': 'en',
      }),
      unavailableMessage: 'Google Books is temporarily unavailable.',
      rateLimitMessage: 'Google Books is busy.',
    );
    final items = data['items'];
    if (items is! List) return [];
    return _googleBooks({
      'items':
          items.where((item) {
            final info = item is Map ? item['volumeInfo'] : null;
            final categories = info is Map ? info['categories'] : null;
            // Authors like E. B. White also wrote books for adults, so only
            // suggest books filed as children's or teen books.
            return info is Map &&
                info['maturityRating'] == 'NOT_MATURE' &&
                categories is List &&
                categories.whereType<String>().any(
                  (c) => RegExp(
                    'juvenile|young adult',
                    caseSensitive: false,
                  ).hasMatch(c),
                );
          }).toList(),
    }).where((book) => book.thumbnailUrl.isNotEmpty).toList();
  }

  List<Book> _googleBooks(Map<String, dynamic> data) {
    final rawItems = data['items'];
    if (rawItems != null && rawItems is! List) {
      throw const ServiceException(
        'Google Books returned invalid search results.',
      );
    }
    return (rawItems as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map((item) {
          try {
            return Book.fromJson(item);
          } catch (_) {
            return null;
          }
        })
        .whereType<Book>()
        .toList();
  }
}
