import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:ragadl_shared/ragadl_shared.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../shared/utils/celebrity_utils.dart';

final galleryCacheServiceProvider = Provider<GalleryCacheService>((ref) {
  return GalleryCacheService.instance;
});

/// Result of hydrating a list of gallery URLs against Layer 1 cache.
class GalleryHydrationResult {
  final Map<String, GalleryItem> cachedByUrl;
  final List<String> missingUrls;

  const GalleryHydrationResult({
    required this.cachedByUrl,
    required this.missingUrls,
  });
}

class _CachedCardEntry {
  final GalleryItem item;
  int lastAccessedAt;
  final bool isComplete;

  _CachedCardEntry({
    required this.item,
    required this.lastAccessedAt,
    required this.isComplete,
  });

  Map<String, dynamic> toJson() => {
    'url': item.url,
    'title': item.title,
    'thumbnailUrl': item.thumbnailUrl,
    'pages': item.pages,
    'date': item.date.toIso8601String(),
    'lastAccessedAt': lastAccessedAt,
    'isComplete': isComplete,
  };

  static _CachedCardEntry? fromJson(Map<String, dynamic> json) {
    final url = json['url'] as String?;
    final title = json['title'] as String?;
    final dateRaw = json['date'] as String?;
    if (url == null || url.isEmpty || title == null || dateRaw == null) {
      return null;
    }
    final parsedDate = DateTime.tryParse(dateRaw);
    if (parsedDate == null) return null;

    final item = GalleryItem(
      url: url,
      title: title,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      pages: (json['pages'] as num?)?.toInt() ?? 1,
      date: parsedDate,
    );
    final isComplete =
        (json['isComplete'] as bool?) ?? GalleryCacheService.isItemComplete(item);
    final lastAccessedAt =
        (json['lastAccessedAt'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;

    return _CachedCardEntry(
      item: item,
      lastAccessedAt: lastAccessedAt,
      isComplete: isComplete,
    );
  }
}

class _ProfileIndexEntry {
  final List<String> galleryUrls;
  final int updatedAt;

  const _ProfileIndexEntry({
    required this.galleryUrls,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'galleryUrls': galleryUrls,
    'updatedAt': updatedAt,
  };

  static _ProfileIndexEntry? fromJson(Map<String, dynamic> json) {
    final rawUrls = json['galleryUrls'];
    final updatedAt = (json['updatedAt'] as num?)?.toInt();
    if (rawUrls is! List || updatedAt == null) return null;
    return _ProfileIndexEntry(
      galleryUrls: rawUrls.whereType<String>().toList(),
      updatedAt: updatedAt,
    );
  }
}

/// Two-layer URL-keyed discovery cache:
/// - Layer 1: Permanent LRU-capped card metadata store keyed by canonical URL.
/// - Layer 2: Short-TTL profile URL index mapping profile URL -> gallery URLs.
class GalleryCacheService {
  static final GalleryCacheService instance = GalleryCacheService();

  static const String _favoriteKey = 'favorites';
  static const String _cardsFileName = 'gallery_cards_v1.json';
  static const String _profilesFileName = 'profile_index_v1.json';

  final int maxEntries;
  final Duration profileIndexTtl;
  final Duration debounceDuration;
  final Future<Directory> Function()? _directoryProvider;

  final Map<String, _CachedCardEntry> _cardsByCanonicalUrl = {};
  final Map<String, _ProfileIndexEntry> _profileIndexByCanonicalUrl = {};

  bool _initialized = false;
  Future<void>? _initFuture;
  bool _dirtyCards = false;
  bool _dirtyProfiles = false;
  Timer? _debounceTimer;
  Future<void> _writeChain = Future<void>.value();

  GalleryCacheService({
    this.maxEntries = 8000,
    this.profileIndexTtl = const Duration(hours: 6),
    this.debounceDuration = const Duration(milliseconds: 400),
    Future<Directory> Function()? directoryProvider,
  }) : _directoryProvider = directoryProvider;

  static bool isItemComplete(GalleryItem item) {
    return item.url.trim().isNotEmpty &&
        item.title.trim().isNotEmpty &&
        item.thumbnailUrl != null &&
        item.thumbnailUrl!.trim().isNotEmpty;
  }

  Future<void> _ensureInitialized() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _loadFromDisk();
  }

  Future<Directory> _resolveCacheDir() async {
    if (_directoryProvider != null) {
      final dir = await _directoryProvider();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }
    final supportDir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${supportDir.path}/discovery_cache');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  Future<void> _loadFromDisk() async {
    try {
      final dir = await _resolveCacheDir();
      final cardsFile = File('${dir.path}/$_cardsFileName');
      if (await cardsFile.exists()) {
        final raw = await cardsFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final entries = decoded['entries'];
          if (entries is Map<String, dynamic>) {
            for (final entry in entries.entries) {
              if (entry.value is Map<String, dynamic>) {
                final parsed = _CachedCardEntry.fromJson(
                  entry.value as Map<String, dynamic>,
                );
                if (parsed != null && parsed.isComplete) {
                  _cardsByCanonicalUrl[entry.key] = parsed;
                }
              }
            }
          }
        }
      }

      final profilesFile = File('${dir.path}/$_profilesFileName');
      if (await profilesFile.exists()) {
        final raw = await profilesFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final profiles = decoded['profiles'];
          if (profiles is Map<String, dynamic>) {
            for (final entry in profiles.entries) {
              if (entry.value is Map<String, dynamic>) {
                final parsed = _ProfileIndexEntry.fromJson(
                  entry.value as Map<String, dynamic>,
                );
                if (parsed != null) {
                  _profileIndexByCanonicalUrl[entry.key] = parsed;
                }
              }
            }
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('GalleryCacheService disk load error: $e');
      }
    } finally {
      _initialized = true;
      _initFuture = null;
    }
  }

  void _scheduleFlush() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      unawaited(flush());
    });
  }

  Future<void> flush() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;

    await _ensureInitialized();
    if (!_dirtyCards && !_dirtyProfiles) {
      await _writeChain;
      return;
    }

    final writeCards = _dirtyCards;
    final writeProfiles = _dirtyProfiles;
    _dirtyCards = false;
    _dirtyProfiles = false;

    final cardsSnapshot = writeCards
        ? {
            'version': 1,
            'entries': _cardsByCanonicalUrl.map(
              (key, value) => MapEntry(key, value.toJson()),
            ),
          }
        : null;

    final profilesSnapshot = writeProfiles
        ? {
            'version': 1,
            'profiles': _profileIndexByCanonicalUrl.map(
              (key, value) => MapEntry(key, value.toJson()),
            ),
          }
        : null;

    _writeChain = _writeChain.then((_) async {
      try {
        final dir = await _resolveCacheDir();
        if (cardsSnapshot != null) {
          await _atomicWriteJson(
            File('${dir.path}/$_cardsFileName'),
            cardsSnapshot,
          );
        }
        if (profilesSnapshot != null) {
          await _atomicWriteJson(
            File('${dir.path}/$_profilesFileName'),
            profilesSnapshot,
          );
        }
      } catch (e) {
        if (kDebugMode) {
          print('GalleryCacheService flush error: $e');
        }
      }
    });

    await _writeChain;
  }

  Future<void> _atomicWriteJson(File target, Map<String, dynamic> payload) async {
    final tmpFile = File('${target.path}.tmp');
    await tmpFile.writeAsString(jsonEncode(payload));
    if (await target.exists()) {
      await target.delete();
    }
    await tmpFile.rename(target.path);
  }

  void _evictIfNeeded() {
    if (_cardsByCanonicalUrl.length <= maxEntries) return;
    final sortedKeys = _cardsByCanonicalUrl.entries.toList()
      ..sort((a, b) => a.value.lastAccessedAt.compareTo(b.value.lastAccessedAt));
    final toRemove = _cardsByCanonicalUrl.length - maxEntries;
    for (var i = 0; i < toRemove; i++) {
      _cardsByCanonicalUrl.remove(sortedKeys[i].key);
    }
  }

  /// Hydrates [urls] in memory from Layer 1 without making network calls.
  Future<GalleryHydrationResult> hydrateUrls(List<String> urls) async {
    await _ensureInitialized();
    final now = DateTime.now().millisecondsSinceEpoch;
    final cachedByUrl = <String, GalleryItem>{};
    final missingUrls = <String>[];
    var touched = false;

    for (final url in urls) {
      final canonical = canonicalizeScrapeUrl(url);
      final entry = _cardsByCanonicalUrl[canonical];
      if (entry != null && entry.isComplete) {
        entry.lastAccessedAt = now;
        cachedByUrl[url] = entry.item;
        touched = true;
      } else {
        missingUrls.add(url);
      }
    }

    if (touched) {
      _dirtyCards = true;
      _scheduleFlush();
    }

    return GalleryHydrationResult(
      cachedByUrl: cachedByUrl,
      missingUrls: missingUrls,
    );
  }

  /// Stores a single resolved [GalleryItem] into Layer 1 if it is complete.
  Future<void> putItem(GalleryItem item) async {
    await putItems([item]);
  }

  /// Stores multiple resolved [GalleryItem]s into Layer 1 in one coalesced batch.
  Future<void> putItems(Iterable<GalleryItem> items) async {
    await _ensureInitialized();
    final now = DateTime.now().millisecondsSinceEpoch;
    var modified = false;

    for (final item in items) {
      if (!isItemComplete(item)) continue;
      final canonical = canonicalizeScrapeUrl(item.url);
      if (canonical.isEmpty) continue;
      _cardsByCanonicalUrl[canonical] = _CachedCardEntry(
        item: item,
        lastAccessedAt: now,
        isComplete: true,
      );
      modified = true;
    }

    if (!modified) return;
    _evictIfNeeded();
    _dirtyCards = true;
    _scheduleFlush();
  }

  /// Returns cached profile URLs only if Layer 2 entry is within [profileIndexTtl].
  Future<List<String>?> getFreshProfileUrls(String profileUrl) async {
    await _ensureInitialized();
    final canonical = canonicalizeScrapeUrl(profileUrl);
    final entry = _profileIndexByCanonicalUrl[canonical];
    if (entry == null) return null;
    final ageMs = DateTime.now().millisecondsSinceEpoch - entry.updatedAt;
    if (ageMs > profileIndexTtl.inMilliseconds) {
      return null;
    }
    return List<String>.from(entry.galleryUrls);
  }

  /// Clears both Layer 1 and Layer 2 caches in memory and on disk.
  Future<void> clearCaches() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _cardsByCanonicalUrl.clear();
    _profileIndexByCanonicalUrl.clear();
    _dirtyCards = false;
    _dirtyProfiles = false;

    await _writeChain;
    try {
      final dir = await _resolveCacheDir();
      for (final name in [_cardsFileName, _profilesFileName]) {
        final file = File('${dir.path}/$name');
        if (await file.exists()) {
          await file.delete();
        }
        final tmpFile = File('${dir.path}/$name.tmp');
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('GalleryCacheService clearCaches error: $e');
      }
    }
  }

  /// Returns total disk size in bytes for Layer 1 and Layer 2 cache files.
  Future<int> getCacheSizeBytes() async {
    await _writeChain;
    var total = 0;
    try {
      final dir = await _resolveCacheDir();
      for (final name in [_cardsFileName, _profilesFileName]) {
        final file = File('${dir.path}/$name');
        if (await file.exists()) {
          total += await file.length();
        }
      }
    } catch (_) {}
    return total;
  }

  // --- Backward-Compatible Wrappers (until Phases 2-3 migrate callers) ---

  Future<List<String>> loadCachedUrls(String profileUrl) async {
    await _ensureInitialized();
    final canonical = canonicalizeScrapeUrl(profileUrl);
    final entry = _profileIndexByCanonicalUrl[canonical];
    if (entry != null) {
      return List<String>.from(entry.galleryUrls);
    }

    // Legacy SharedPreferences fallback
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = 'gallery_urls_${profileUrl.hashCode}';
      final cachedData = prefs.getString(cacheKey);
      if (cachedData != null) {
        final List<dynamic> jsonData = jsonDecode(cachedData);
        return jsonData.cast<String>();
      }
    } catch (_) {}
    return [];
  }

  Future<void> cacheUrls(String profileUrl, List<String> urls) async {
    await _ensureInitialized();
    final canonical = canonicalizeScrapeUrl(profileUrl);
    _profileIndexByCanonicalUrl[canonical] = _ProfileIndexEntry(
      galleryUrls: List<String>.from(urls),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _dirtyProfiles = true;
    _scheduleFlush();
  }

  Future<Map<String, GalleryItem>> loadCachedItems(String profileUrl) async {
    final urls = await loadCachedUrls(profileUrl);
    if (urls.isNotEmpty) {
      final hydrated = await hydrateUrls(urls);
      if (hydrated.cachedByUrl.isNotEmpty) {
        return hydrated.cachedByUrl;
      }
    }

    // Legacy SharedPreferences fallback
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = 'gallery_items_${profileUrl.hashCode}';
      final cachedData = prefs.getString(cacheKey);
      if (cachedData != null) {
        final Map<String, dynamic> jsonData = jsonDecode(cachedData);
        return jsonData.map<String, GalleryItem>((url, data) => MapEntry(
          url,
          GalleryItem(
            url: data['url'],
            title: data['title'],
            thumbnailUrl: data['thumbnailUrl'],
            pages: data['pages'],
            date: DateTime.parse(data['date']),
          ),
        ));
      }
    } catch (_) {}
    return {};
  }

  Future<void> cacheItems(String profileUrl, Map<String, GalleryItem> items) async {
    await putItems(items.values);
  }

  // --- Favorites Logic ---

  Future<List<FavoriteItem>> _getFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final favoritesJson = prefs.getStringList(_favoriteKey) ?? [];
    return favoritesJson
        .map(
          (json) => FavoriteItem.fromJson(
            Map<String, String>.from(jsonDecode(json) as Map<String, dynamic>),
          ),
        )
        .toList();
  }

  Future<void> _saveFavorites(List<FavoriteItem> favorites) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _favoriteKey,
      favorites.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  Future<bool> isCelebrityInFavorites(String name, String url) async {
    final favorites = await _getFavorites();
    return favorites.any(
      (item) =>
          item.type == 'celebrity' && item.name == name && item.url == url,
    );
  }

  Future<bool> toggleCelebrityFavorite(
    String name,
    String url,
    String? thumbnailUrl,
  ) async {
    final favorites = await _getFavorites();
    final isFavorite = favorites.any(
      (fav) => fav.type == 'celebrity' && fav.name == name && fav.url == url,
    );

    if (isFavorite) {
      favorites.removeWhere(
        (fav) => fav.type == 'celebrity' && fav.name == name && fav.url == url,
      );
    } else {
      favorites.insert(
        0,
        FavoriteItem(
          type: 'celebrity',
          name: name,
          url: url,
          thumbnailUrl: thumbnailUrl,
          celebrityName: name,
          date: DateFormat('MMM dd, yyyy').format(DateTime.now()),
        ),
      );
    }

    await _saveFavorites(favorites);
    return !isFavorite;
  }

  Future<Set<String>> getFavoriteGalleryUrls(String celebrityName) async {
    final favorites = await _getFavorites();
    return favorites
        .where(
          (item) =>
              item.type == 'gallery' && item.celebrityName == celebrityName,
        )
        .map((item) => item.url)
        .toSet();
  }

  Future<bool> isGalleryFavorite(String url, String celebrityName) async {
    final favorites = await _getFavorites();
    return favorites.any(
      (item) =>
          item.type == 'gallery' &&
          item.url == url &&
          item.celebrityName == celebrityName,
    );
  }

  Future<void> toggleGalleryFavorite(
    GalleryItem item,
    String celebrityName,
  ) async {
    final favorites = await _getFavorites();
    final isFavorite = favorites.any(
      (fav) =>
          fav.type == 'gallery' &&
          fav.url == item.url &&
          fav.celebrityName == celebrityName,
    );

    if (isFavorite) {
      favorites.removeWhere(
        (fav) =>
            fav.type == 'gallery' &&
            fav.url == item.url &&
            fav.celebrityName == celebrityName,
      );
    } else {
      favorites.add(
        FavoriteItem(
          type: 'gallery',
          name: item.title,
          url: item.url,
          thumbnailUrl: item.thumbnailUrl,
          celebrityName: celebrityName,
          date: DateFormat('MMM dd, yyyy').format(item.date),
        ),
      );
    }

    await _saveFavorites(favorites);
  }
}
