import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:ragadl_shared/ragadl_shared.dart';

import '../../../../shared/utils/celebrity_utils.dart';
import '../models/latest_item.dart';
import '../utils/latest_parser.dart';

class _CachedLatestFeed {
  final List<LatestItem> items;
  final DateTime fetchedAt;

  const _CachedLatestFeed({
    required this.items,
    required this.fetchedAt,
  });
}

class LatestScraperService {
  static const Duration cacheTtl = Duration(minutes: 15);
  static final Map<String, _CachedLatestFeed> _memoryCache = {};

  final Dio _dio;
  final bool _useIsolateForParsing;

  LatestScraperService({
    Dio? dio,
    bool useIsolateForParsing = true,
  }) : _dio = dio ?? DioClient().dio,
       _useIsolateForParsing = useIsolateForParsing;

  static List<LatestItem>? getCached(String targetUrl) {
    final key = canonicalizeScrapeUrl(targetUrl);
    final entry = _memoryCache[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.fetchedAt) > cacheTtl) {
      _memoryCache.remove(key);
      return null;
    }
    return List<LatestItem>.from(entry.items);
  }

  static void clearCache() {
    _memoryCache.clear();
  }

  Future<List<LatestItem>> fetchStarzoneLinks(
    String targetUrl, {
    CancelToken? cancelToken,
    bool forceRefresh = false,
  }) async {
    final key = canonicalizeScrapeUrl(targetUrl);
    if (!forceRefresh) {
      final cached = getCached(targetUrl);
      if (cached != null) {
        return cached;
      }
    }

    final response = await _dio.get<String>(
      targetUrl,
      cancelToken: cancelToken,
      options: Options(
        headers: headers,
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
      ),
    );
    if (response.statusCode == 200 && response.data != null) {
      final html = response.data!;
      final parsed = _useIsolateForParsing
          ? await _parseInIsolate(html)
          : LatestParser.parseHtml(html);
      _memoryCache[key] = _CachedLatestFeed(
        items: List<LatestItem>.unmodifiable(parsed),
        fetchedAt: DateTime.now(),
      );
      return parsed;
    }
    throw Exception('Failed to load data (${response.statusCode})');
  }

  static Future<List<LatestItem>> _parseInIsolate(String html) {
    return Isolate.run(() => LatestParser.parseHtml(html));
  }
}
