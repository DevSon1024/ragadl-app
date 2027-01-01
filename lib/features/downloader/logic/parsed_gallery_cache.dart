import 'dart:collection';

import 'package:ragadl_shared/ragadl_shared.dart';

import 'downloader_service.dart';

/// Immutable cached result of a successfully parsed gallery.
class CachedParsedGallery {
  final String canonicalUrl;
  final List<ImageData> images;
  final int totalPages;
  final String? galleryTitle;
  final bool isDirectImage;
  final DateTime cachedAt;

  CachedParsedGallery({
    required this.canonicalUrl,
    required List<ImageData> images,
    required this.totalPages,
    this.galleryTitle,
    this.isDirectImage = false,
    DateTime? cachedAt,
  })  : images = List<ImageData>.unmodifiable(images),
        cachedAt = cachedAt ?? DateTime.now();
}

/// Bounded in-memory LRU cache with TTL for parsed gallery results.
class ParsedGalleryCache {
  static final ParsedGalleryCache instance = ParsedGalleryCache();

  final int maxEntries;
  final Duration ttl;
  final DateTime Function() _clock;
  final LinkedHashMap<String, CachedParsedGallery> _entries =
      LinkedHashMap<String, CachedParsedGallery>();

  ParsedGalleryCache({
    this.maxEntries = 80,
    this.ttl = const Duration(minutes: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  int get length => _entries.length;

  CachedParsedGallery? get(String url) {
    final key = canonicalizeScrapeUrl(url);
    if (key.isEmpty) return null;

    final entry = _entries[key];
    if (entry == null) return null;

    if (_clock().difference(entry.cachedAt) > ttl) {
      _entries.remove(key);
      return null;
    }

    // Move to most-recently-used position.
    _entries.remove(key);
    _entries[key] = entry;
    return entry;
  }

  void put(String url, CachedParsedGallery entry) {
    if (entry.images.isEmpty) return;
    final key = canonicalizeScrapeUrl(url);
    if (key.isEmpty) return;

    _entries.remove(key);
    _entries[key] = entry;

    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void remove(String url) {
    final key = canonicalizeScrapeUrl(url);
    if (key.isEmpty) return;
    _entries.remove(key);
  }

  void clear() {
    _entries.clear();
  }
}
