import 'dart:async';
import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:discovery_api/discovery_api.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:intl/intl.dart';
import 'package:ragadl_shared/ragadl_shared.dart';

import '../../../discovery_runtime.dart';
import '../../../shared/utils/celebrity_utils.dart';
import '../models/scraping_models.dart';
import 'gallery_cache_service.dart';

/// Result of fetching a profile's gallery URL listing (and any listing-seeded cards).
class ProfileListingResult {
  final List<String> urls;
  final Map<String, GalleryItem> seededItemsByUrl;
  final bool fromCache;
  final String? error;

  const ProfileListingResult({
    required this.urls,
    this.seededItemsByUrl = const {},
    this.fromCache = false,
    this.error,
  });
}

/// Progressive event emitted by [GalleryScraper.streamPageItems].
class GalleryPageStreamEvent {
  final Map<int, GalleryItem>? hydratedSlots;
  final int? index;
  final String? url;
  final GalleryItem? item;
  final Object? error;

  const GalleryPageStreamEvent._({
    this.hydratedSlots,
    this.index,
    this.url,
    this.item,
    this.error,
  });

  const GalleryPageStreamEvent.hydrated(Map<int, GalleryItem> slots)
      : this._(hydratedSlots: slots);

  const GalleryPageStreamEvent.slotSuccess({
    required int index,
    required String url,
    required GalleryItem item,
  }) : this._(index: index, url: url, item: item);

  const GalleryPageStreamEvent.slotError({
    required int index,
    required String url,
    required Object error,
  }) : this._(index: index, url: url, error: error);

  bool get isHydration => hydratedSlots != null;
  bool get isSlotSuccess => item != null && error == null;
  bool get isSlotError => error != null;
}

class GalleryScraper {
  final Map<String, String> _headers = headers;
  final List<String> _thumbnailDomains = thumbnailDomains;

  final Dio _dio;
  final GalleryCacheService _cacheService;
  final SmartRequestPool _requestPool;
  final DiscoveryGalleryParser? _injectedParser;

  GalleryScraper({
    Dio? dio,
    GalleryCacheService? cacheService,
    SmartRequestPool? requestPool,
    DiscoveryGalleryParser? galleryParser,
  })  : _dio = dio ?? DioClient().dio,
        _cacheService = cacheService ?? GalleryCacheService.instance,
        _requestPool =
            requestPool ??
            SmartRequestPool(
              maxConcurrency: 4,
              itemTimeout: const Duration(seconds: 8),
            ),
        _injectedParser = galleryParser;

  DiscoveryGalleryParser _requireParser() {
    final parser = _injectedParser ?? DiscoveryRuntime.host?.galleryParser;
    if (parser == null) {
      throw StateError(
        'DiscoveryHostBridge is not configured; cannot parse gallery links.',
      );
    }
    return parser;
  }

  /// Fetches the profile's gallery URLs, checking Layer 2 TTL cache first and
  /// seeding Layer 1 whenever listing HTML already contains complete card metadata.
  Future<ProfileListingResult> fetchProfileListings(
    String profileUrl, {
    CancelToken? cancelToken,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cachedUrls = await _cacheService.getFreshProfileUrls(profileUrl);
      if (cachedUrls != null) {
        return ProfileListingResult(urls: cachedUrls, fromCache: true);
      }
    }

    final parser = _requireParser();
    final response = await _dio.get<String>(
      profileUrl,
      cancelToken: cancelToken,
      options: Options(
        headers: _headers,
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
      ),
    );

    if (response.statusCode != 200 || response.data == null) {
      throw Exception('Failed to load page: ${response.statusCode}');
    }

    final html = response.data!;
    final previews = _injectedParser != null
        ? parser.extractProfileGalleryPreviews(html, profileUrl)
        : await Isolate.run(
            () => parser.extractProfileGalleryPreviews(html, profileUrl),
          );

    final urls = previews.map((p) => p.url).toList(growable: false);
    await _cacheService.cacheUrls(profileUrl, urls);

    final seededItems = <GalleryItem>[];
    final seededByUrl = <String, GalleryItem>{};
    for (final preview in previews) {
      if (!preview.hasCompleteCardMetadata) continue;
      final item = GalleryItem(
        url: preview.url,
        title: preview.title!.trim(),
        thumbnailUrl: preview.thumbnailUrl!.trim(),
        pages: preview.imageCount ?? 1,
        date: _tryParsePreviewDate(preview.date) ?? DateTime.now(),
      );
      seededItems.add(item);
      seededByUrl[preview.url] = item;
    }

    if (seededItems.isNotEmpty) {
      await _cacheService.putItems(seededItems);
    }

    return ProfileListingResult(
      urls: urls,
      seededItemsByUrl: seededByUrl,
      fromCache: false,
    );
  }

  /// Hydrates [pageUrls] from Layer 1 cache immediately and streams only
  /// missing/incomplete slots through [SmartRequestPool].
  Stream<GalleryPageStreamEvent> streamPageItems({
    required List<String> pageUrls,
    required CancelToken cancelToken,
    int maxConcurrency = 4,
    bool forceRescrapeMissing = false,
  }) async* {
    if (pageUrls.isEmpty || cancelToken.isCancelled) return;

    final hydration = await _cacheService.hydrateUrls(pageUrls);
    final hydratedSlots = <int, GalleryItem>{};
    final missingUrls = <String>[];
    final missingPageIndices = <int>[];

    for (var i = 0; i < pageUrls.length; i++) {
      final url = pageUrls[i];
      final cached = hydration.cachedByUrl[url];
      if (cached != null) {
        hydratedSlots[i] = cached;
      } else {
        missingUrls.add(url);
        missingPageIndices.add(i);
      }
    }

    if (hydratedSlots.isNotEmpty) {
      yield GalleryPageStreamEvent.hydrated(hydratedSlots);
    }

    if (missingUrls.isEmpty || cancelToken.isCancelled) {
      return;
    }

    final parser = _requireParser();

    await for (final result in _requestPool.runStream<GalleryItem>(
      keys: missingUrls,
      cancelToken: cancelToken,
      maxConcurrency: maxConcurrency,
      task: (url, token) async {
        final response = await _dio.get<String>(
          url,
          cancelToken: token,
          options: Options(
            headers: _headers,
            receiveTimeout: const Duration(seconds: 8),
            sendTimeout: const Duration(seconds: 8),
          ),
        );
        if (response.statusCode != 200 || response.data == null) {
          throw Exception('HTTP ${response.statusCode}');
        }

        final html = response.data!;
        final metadata = _injectedParser != null
            ? parser.extractGalleryMetadata(html, url)
            : await Isolate.run(
                () => parser.extractGalleryMetadata(html, url),
              );

        final item = GalleryItem(
          url: url,
          title: metadata.title,
          thumbnailUrl: metadata.thumbnailUrl,
          pages: metadata.pages,
          date: metadata.date,
        );
        unawaited(_cacheService.putItem(item));
        return item;
      },
    )) {
      if (cancelToken.isCancelled) break;
      final pageIndex = missingPageIndices[result.index];
      if (result.isSuccess) {
        yield GalleryPageStreamEvent.slotSuccess(
          index: pageIndex,
          url: result.key,
          item: result.value!,
        );
      } else if (!result.isCancelled && result.error != null) {
        yield GalleryPageStreamEvent.slotError(
          index: pageIndex,
          url: result.key,
          error: result.error!,
        );
      }
    }

    if (!cancelToken.isCancelled) {
      await _cacheService.flush();
    }
  }

  DateTime? _tryParsePreviewDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final cleaned = raw.replaceFirst(RegExp(r'^Updated on\s+', caseSensitive: false), '').trim();
    return DateTime.tryParse(cleaned) ??
        (() {
          try {
            return DateFormat('MMMM dd, yyyy').parse(cleaned);
          } catch (_) {
            return null;
          }
        })();
  }

  // --- Compatibility Wrappers (replaced by Phase 3 UI streaming) ---

  Future<GalleryScrapingResult> fetchGalleryUrls(String profileUrl) async {
    try {
      final result = await fetchProfileListings(
        profileUrl,
        forceRefresh: true,
      );
      return GalleryScrapingResult(urls: result.urls);
    } on DioException catch (de) {
      if (de.type == DioExceptionType.connectionTimeout ||
          de.type == DioExceptionType.receiveTimeout ||
          de.type == DioExceptionType.sendTimeout ||
          de.type == DioExceptionType.connectionError) {
        throw Exception('Slow internet connection. Please try again.');
      }
      throw Exception('Network error: ${de.message}');
    }
  }

  Future<GalleryScrapingResult> loadBatchItems(List<String> urls) async {
    final token = CancelToken();
    final itemsByIndex = <int, GalleryItem>{};
    await for (final event in streamPageItems(
      pageUrls: urls,
      cancelToken: token,
    )) {
      if (event.isHydration) {
        itemsByIndex.addAll(event.hydratedSlots!);
      } else if (event.isSlotSuccess) {
        itemsByIndex[event.index!] = event.item!;
      }
    }
    final ordered = [
      for (var i = 0; i < urls.length; i++)
        if (itemsByIndex.containsKey(i)) itemsByIndex[i]!,
    ];
    return GalleryScrapingResult(items: ordered);
  }

  Future<bool> checkGalleryAvailability(String galleryUrl) async {
    try {
      final response = await _dio.get<String>(
        galleryUrl,
        options: Options(
          headers: _headers,
          receiveTimeout: const Duration(seconds: 5),
          sendTimeout: const Duration(seconds: 5),
        ),
      );
      if (response.statusCode != 200 || response.data == null) return false;

      final document = html_parser.parse(response.data!);
      final images = document.getElementsByTagName('img');
      for (final dom.Element img in images) {
        final src = img.attributes['src'] ?? img.attributes['data-src'] ?? '';
        if (_thumbnailDomains.any((String domain) => src.contains(domain))) {
          return true;
        }
      }
      return false;
    } catch (e) {
      return false;
    }
  }
}
