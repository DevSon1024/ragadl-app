import 'dart:isolate';
import 'package:dio/dio.dart';
import 'package:discovery_api/discovery_api.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:html/dom.dart' as dom;
import 'package:ragadl_shared/ragadl_shared.dart';
import '../../../discovery_runtime.dart';
import '../../../shared/utils/celebrity_utils.dart';
import '../models/scraping_models.dart';

class GalleryScraper {
  final Map<String, String> _headers = headers;
  final List<String> _thumbnailDomains = thumbnailDomains;

  DiscoveryGalleryParser _requireParser() {
    final parser = DiscoveryRuntime.host?.galleryParser;
    if (parser == null) {
      throw StateError(
        'DiscoveryHostBridge is not configured; cannot parse gallery links.',
      );
    }
    return parser;
  }

  Future<GalleryScrapingResult> fetchGalleryUrls(String profileUrl) async {
    final scrapingData = GalleryScrapingData(
      profileUrl: profileUrl,
      headers: _headers,
      thumbnailDomains: _thumbnailDomains,
      galleryParser: _requireParser(),
    );

    final result = await Isolate.run(() => _fetchUrlsIsolate(scrapingData));
    if (result.error != null) {
      throw Exception(result.error);
    }
    return result;
  }

  Future<GalleryScrapingResult> loadBatchItems(List<String> urls) async {
    final batchData = BatchScrapingData(
      urls: urls,
      headers: _headers,
      thumbnailDomains: _thumbnailDomains,
      galleryParser: _requireParser(),
    );

    return await Isolate.run(() => _loadBatchIsolate(batchData));
  }

  Future<bool> checkGalleryAvailability(String galleryUrl) async {
    try {
      final response = await DioClient().dio.get<String>(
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

  static Future<GalleryScrapingResult> _fetchUrlsIsolate(GalleryScrapingData data) async {
    try {
      final response = await DioClient().dio.get<String>(
        data.profileUrl,
        options: Options(
          headers: data.headers,
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
        ),
      );

      if (response.statusCode != 200 || response.data == null) {
        return GalleryScrapingResult(error: 'Failed to load page: ${response.statusCode}');
      }

      final urls = data.galleryParser.extractGalleryLinks(
        response.data!,
        data.profileUrl,
      );
      return GalleryScrapingResult(urls: urls);
    } on DioException catch (de) {
      if (de.type == DioExceptionType.connectionTimeout ||
          de.type == DioExceptionType.receiveTimeout ||
          de.type == DioExceptionType.sendTimeout ||
          de.type == DioExceptionType.connectionError) {
        return GalleryScrapingResult(error: 'Slow internet connection. Please try again.');
      } else {
        return GalleryScrapingResult(error: 'Network error: ${de.message}');
      }
    } catch (e) {
      return GalleryScrapingResult(error: 'Failed to fetch URLs: $e');
    }
  }

  static Future<GalleryScrapingResult> _loadBatchIsolate(BatchScrapingData data) async {
    try {
      final List<GalleryItem> items = <GalleryItem>[];
      const int chunkSize = 5;
      for (int i = 0; i < data.urls.length; i += chunkSize) {
        final int end = (i + chunkSize < data.urls.length) ? i + chunkSize : data.urls.length;
        final List<String> chunk = data.urls.sublist(i, end);
        final List<Future<GalleryItem?>> futures = chunk.map((String url) =>
            _processSingleLinkIsolate(
              url,
              data.headers,
              data.thumbnailDomains,
              data.galleryParser,
            )).toList();
        final List<GalleryItem?> results = await Future.wait(futures);
        items.addAll(results.whereType<GalleryItem>());
      }
      return GalleryScrapingResult(items: items);
    } catch (e) {
      return GalleryScrapingResult(error: 'Failed to load batch: $e');
    }
  }

  static Future<GalleryItem?> _processSingleLinkIsolate(
    String link,
    Map<String, String> headers,
    List<String> thumbnailDomains,
    DiscoveryGalleryParser galleryParser,
  ) async {
    try {
      final response = await DioClient().dio.get<String>(
        link,
        options: Options(
          headers: headers,
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
        ),
      );
      if (response.statusCode != 200 || response.data == null) return null;

      final metadata = galleryParser.extractGalleryMetadata(
        response.data!,
        link,
      );

      return GalleryItem(
        url: link,
        title: metadata.title,
        thumbnailUrl: metadata.thumbnailUrl,
        pages: metadata.pages,
        date: metadata.date,
      );
    } on DioException catch (_) {
      return null;
    } catch (e) {
      return null;
    }
  }
}
