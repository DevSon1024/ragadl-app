import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:html/parser.dart' show parse;
import 'package:ragadl/core/permissions.dart';
import 'package:ragadl/core/services/notification_controller.dart';
import 'package:ragadl_shared/ragadl_shared.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../download_manager/logic/download_manager.dart';
import '../../gallery_links/logic/parsers/site_parser.dart';
import '../ui/pages/link_history_page.dart';
import 'parsed_gallery_cache.dart';

// User agents for rotation
const List<String> userAgents = [
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
  'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
];

/// Metadata for a direct image URL
class DirectImageMetadata {
  final String url;
  final String fileName;
  final String formattedSize;
  final String format;

  const DirectImageMetadata({
    required this.url,
    required this.fileName,
    required this.formattedSize,
    required this.format,
  });
}

/// Data model for image information
class ImageData {
  final String thumbnailUrl;
  final String originalUrl;

  ImageData({required this.thumbnailUrl, required this.originalUrl});

  Map<String, dynamic> toJson() => {
    'thumbnailUrl': thumbnailUrl,
    'originalUrl': originalUrl,
  };

  factory ImageData.fromJson(Map<String, dynamic> json) => ImageData(
    thumbnailUrl: json['thumbnailUrl'],
    originalUrl: json['originalUrl'],
  );
}

class _ParsedPagePayload {
  final int totalPages;
  final String? title;
  final List<ImageData> images;

  const _ParsedPagePayload({
    required this.totalPages,
    this.title,
    required this.images,
  });
}

// Main service class for downloader logic
class DownloaderService {
  final Dio _dio;
  final SmartRequestPool _requestPool;
  final ParsedGalleryCache _cache;
  final bool _useIsolateForParsing;

  CancelToken? _activeCancelToken;
  int _activeGeneration = 0;

  DownloaderService({
    Dio? dio,
    SmartRequestPool? requestPool,
    ParsedGalleryCache? cache,
    bool useIsolateForParsing = true,
  }) : _dio = dio ?? DioClient().dio,
       _requestPool =
           requestPool ??
           SmartRequestPool(
             maxConcurrency: 4,
             itemTimeout: const Duration(seconds: 10),
           ),
       _cache = cache ?? ParsedGalleryCache.instance,
       _useIsolateForParsing = useIsolateForParsing;

  /// Extract gallery ID from URL
  String extractGalleryId(String url) {
    final parser = ParserFactory.getParser(url);
    return parser.extractGalleryId(url);
  }

  /// Construct page URL for pagination
  String constructPageUrl(String baseUrl, String galleryId, int index) {
    final parser = ParserFactory.getParser(baseUrl);
    return parser.constructPageUrl(baseUrl, galleryId, index);
  }

  static const List<String> directImageExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.avif',
    '.bmp',
  ];

  bool isValidUrl(String url) {
    try {
      final uri = Uri.tryParse(url.trim());
      if (uri == null || !uri.hasScheme) return false;
      final scheme = uri.scheme.toLowerCase();
      return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Checks whether the URL path ends with a common image extension
  /// (case-insensitive, ignoring query strings).
  bool isDirectImageUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final pathLower = uri.path.toLowerCase();
    return directImageExtensions.any(pathLower.endsWith);
  }

  /// Fallback check via HTTP HEAD to see if the URL serves an image Content-Type.
  Future<bool> checkDirectImageContentType(String url) async {
    try {
      final response = await _dio.head<void>(
        url.trim(),
        options: Options(
          followRedirects: true,
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          headers: {
            'User-Agent': userAgents[Random().nextInt(userAgents.length)],
          },
        ),
      );
      final contentType =
          response.headers.value('content-type')?.toLowerCase() ?? '';
      return contentType.startsWith('image/') &&
          !contentType.contains('svg');
    } on DioException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Derives a clean album/folder title for a direct image URL.
  String deriveDirectImageTitle(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return 'Direct Image';
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty) {
      final fileName = Uri.decodeComponent(segments.last);
      final dotIndex = fileName.lastIndexOf('.');
      final baseName =
          dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
      final cleaned =
          baseName.replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_').trim();
      if (cleaned.isNotEmpty) return cleaned;
    }
    final host = uri.host.replaceFirst(
      RegExp(r'^www\.', caseSensitive: false),
      '',
    );
    return host.isNotEmpty ? host : 'Direct Image';
  }

  /// Fetches lightweight metadata (filename, size, format) for a direct image URL via HEAD.
  Future<DirectImageMetadata> fetchDirectImageMetadata(String url) async {
    final trimmed = url.trim();
    String fileName = _extractFileNameFromUrl(trimmed);
    String formattedSize = 'Unknown';
    String format = _extractFormatFromUrl(trimmed);

    try {
      final response = await _dio.head<void>(
        trimmed,
        options: Options(
          followRedirects: true,
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          headers: {
            'User-Agent': userAgents[Random().nextInt(userAgents.length)],
          },
        ),
      );

      final contentDisposition = response.headers.value('content-disposition');
      final headerFileName = _extractFileNameFromContentDisposition(
        contentDisposition,
      );
      if (headerFileName != null && headerFileName.isNotEmpty) {
        fileName = headerFileName;
      }

      final contentLengthRaw = response.headers.value('content-length');
      final bytes = int.tryParse(contentLengthRaw ?? '');
      if (bytes != null && bytes > 0) {
        formattedSize = _formatBytes(bytes);
      }

      final contentType = response.headers.value('content-type')?.toLowerCase();
      final mimeFormat = _formatFromMimeType(contentType);
      if (mimeFormat != null) {
        format = mimeFormat;
      }
    } on DioException {
      // Gracefully fall back to URL-derived metadata
    } catch (_) {
      // Gracefully fall back to URL-derived metadata
    }

    return DirectImageMetadata(
      url: trimmed,
      fileName: fileName,
      formattedSize: formattedSize,
      format: format,
    );
  }

  static String _extractFileNameFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.isNotEmpty) {
        final decoded = Uri.decodeComponent(segments.last).trim();
        if (decoded.isNotEmpty) return decoded;
      }
    }
    return 'image';
  }

  static String? _extractFileNameFromContentDisposition(String? header) {
    if (header == null || header.isEmpty) return null;
    final utf8Match = RegExp(
      r"filename\*\s*=\s*(?:UTF-8''|utf-8'')([^;\r\n]+)",
    ).firstMatch(header);
    if (utf8Match != null) {
      final raw = utf8Match.group(1)?.trim();
      if (raw != null && raw.isNotEmpty) {
        return Uri.decodeComponent(raw);
      }
    }
    final plainMatch = RegExp(
      r'filename\s*=\s*"?([^";\r\n]+)"?',
      caseSensitive: false,
    ).firstMatch(header);
    return plainMatch?.group(1)?.trim();
  }

  static String _extractFormatFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final path = (uri?.path ?? url).toLowerCase();
    for (final ext in directImageExtensions) {
      if (path.endsWith(ext)) {
        final clean = ext.substring(1).toUpperCase();
        return clean == 'JPG' ? 'JPEG' : clean;
      }
    }
    return 'IMAGE';
  }

  static String? _formatFromMimeType(String? mime) {
    if (mime == null || !mime.startsWith('image/')) return null;
    final subtype = mime.split('/').last.split(';').first.trim().toUpperCase();
    if (subtype.isEmpty) return null;
    if (subtype == 'JPG') return 'JPEG';
    return subtype;
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Check and request storage permissions
  Future<bool> checkAndRequestPermissions() async {
    bool permissionsGranted = await PermissionHandler.checkStoragePermissions();
    if (!permissionsGranted) {
      return false;
    }
    return permissionsGranted;
  }

  /// Save URL to history
  Future<void> saveToHistory({
    required String url,
    required String celebrityName,
    String? galleryTitle,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    const historyKey = 'link_history';
    List<String> historyJson = prefs.getStringList(historyKey) ?? [];
    List<LinkHistoryItem> history =
        historyJson
            .map((json) => LinkHistoryItem.fromJson(jsonDecode(json)))
            .toList();

    final historyItem = LinkHistoryItem(
      url: url,
      celebrityName: celebrityName,
      galleryTitle: galleryTitle,
      timestamp: DateTime.now(),
    );

    if (!history.any(
      (item) => item.url == url && item.celebrityName == celebrityName,
    )) {
      history.add(historyItem);
      await prefs.setStringList(
        historyKey,
        history.map((h) => jsonEncode(h.toJson())).toList(),
      );
    }
  }

  /// Set base download path in SharedPreferences
  Future<void> setBaseDownloadPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('base_download_path', path);
  }

  /// Process gallery and extract images with Page-0 single fetch,
  /// [SmartRequestPool] streaming for pages 1..N-1, cooperative [CancelToken],
  /// and [ParsedGalleryCache] instant re-open caching.
  Future<void> processGallery({
    required String baseUrl,
    required Function(Map<String, dynamic>) onMessage,
    CancelToken? cancelToken,
    bool forceRefresh = false,
  }) async {
    stopProcessing();

    final generation = _activeGeneration;
    final token = _activeCancelToken = cancelToken ?? CancelToken();
    bool isSuperseded() => token.isCancelled || generation != _activeGeneration;

    if (!forceRefresh) {
      final cached = _cache.get(baseUrl);
      if (cached != null) {
        if (cached.galleryTitle != null && cached.galleryTitle!.isNotEmpty) {
          onMessage({'type': 'title', 'title': cached.galleryTitle});
        }
        onMessage({
          'type': 'progress',
          'currentPage': cached.totalPages,
          'totalPages': cached.totalPages,
        });
        onMessage({'type': 'images', 'images': cached.images});
        onMessage({
          'type': 'result',
          'images': cached.images,
          'fromCache': true,
        });
        return;
      }
    }

    try {
      final page0Response = await _dio.get<String>(
        baseUrl,
        cancelToken: token,
        options: Options(
          headers: {
            'User-Agent': userAgents[Random().nextInt(userAgents.length)],
          },
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
        ),
      );

      if (isSuperseded()) return;

      if (page0Response.statusCode != 200 || page0Response.data == null) {
        onMessage({
          'type': 'page_error',
          'page': 0,
          'status': page0Response.statusCode,
        });
        onMessage({'type': 'result', 'images': const <ImageData>[]});
        return;
      }

      final page0Html = page0Response.data!;
      final page0Payload =
          _useIsolateForParsing
              ? await _parseInIsolate(page0Html, baseUrl, true)
              : _parsePageHtml(
                html: page0Html,
                pageUrl: baseUrl,
                isPage0: true,
              );

      if (isSuperseded()) return;

      final totalPages = max(1, page0Payload.totalPages);
      final extractedTitle = page0Payload.title;
      if (extractedTitle != null && extractedTitle.isNotEmpty) {
        onMessage({'type': 'title', 'title': extractedTitle});
      }

      final seenUrls = <String>{};
      final collectedImages = <ImageData>[];
      final page0Images = _dedupeNewImages(page0Payload.images, seenUrls);
      collectedImages.addAll(page0Images);

      onMessage({
        'type': 'progress',
        'currentPage': 1,
        'totalPages': totalPages,
      });
      if (page0Images.isNotEmpty) {
        onMessage({'type': 'images', 'images': page0Images});
      }

      if (totalPages > 1 && !isSuperseded()) {
        final galleryId = extractGalleryId(baseUrl);
        final remainingUrls = [
          for (var i = 1; i < totalPages; i++)
            constructPageUrl(baseUrl, galleryId, i),
        ];

        var completedPages = 1;
        await for (final poolResult in _requestPool.runStream<List<ImageData>>(
          keys: remainingUrls,
          cancelToken: token,
          maxConcurrency: 4,
          itemTimeout: const Duration(seconds: 10),
          task: (pageUrl, pageToken) async {
            final response = await _dio.get<String>(
              pageUrl,
              cancelToken: pageToken,
              options: Options(
                headers: {
                  'User-Agent': userAgents[Random().nextInt(userAgents.length)],
                },
                receiveTimeout: const Duration(seconds: 10),
                sendTimeout: const Duration(seconds: 10),
              ),
            );
            if (response.statusCode != 200 || response.data == null) {
              throw Exception('HTTP ${response.statusCode}');
            }
            final html = response.data!;
            final parsed =
                _useIsolateForParsing
                    ? await _parseInIsolate(html, pageUrl, false)
                    : _parsePageHtml(
                      html: html,
                      pageUrl: pageUrl,
                      isPage0: false,
                    );
            return parsed.images;
          },
        )) {
          if (isSuperseded()) break;
          completedPages++;

          if (poolResult.isSuccess) {
            final fresh = _dedupeNewImages(poolResult.value!, seenUrls);
            if (fresh.isNotEmpty) {
              collectedImages.addAll(fresh);
              onMessage({'type': 'images', 'images': fresh});
            }
          }

          onMessage({
            'type': 'progress',
            'currentPage': completedPages,
            'totalPages': totalPages,
          });
        }
      }

      if (isSuperseded()) return;

      if (collectedImages.isNotEmpty) {
        _cache.put(
          baseUrl,
          CachedParsedGallery(
            canonicalUrl: canonicalizeScrapeUrl(baseUrl),
            images: collectedImages,
            totalPages: totalPages,
            galleryTitle: extractedTitle,
          ),
        );
      }

      onMessage({'type': 'result', 'images': collectedImages});
    } on DioException catch (e) {
      if (CancelToken.isCancel(e) || isSuperseded()) return;
      onMessage({
        'type': 'dio_error',
        'page': 0,
        'error': e.message,
        'statusCode': e.response?.statusCode,
      });
    } catch (e) {
      if (isSuperseded()) return;
      onMessage({'type': 'error', 'error': e.toString()});
    }
  }

  List<ImageData> _dedupeNewImages(
    List<ImageData> incoming,
    Set<String> seenUrls,
  ) {
    final fresh = <ImageData>[];
    for (final img in incoming) {
      if (seenUrls.add(img.originalUrl)) {
        fresh.add(img);
      }
    }
    return fresh;
  }

  /// Cooperatively cancel active processing via [CancelToken].
  void stopProcessing() {
    _activeGeneration++;
    if (_activeCancelToken != null && !_activeCancelToken!.isCancelled) {
      _activeCancelToken!.cancel('Processing stopped');
    }
    _activeCancelToken = null;
  }

  /// Download all images
  Future<Map<String, dynamic>> downloadAllImages({
    required List<ImageData> imageUrls,
    required String mainFolderName,
    required String subFolderName,
    String? galleryTitle,
  }) async {
    try {
      final downloadManager = DownloadManager();
      final batchId = DateTime.now().millisecondsSinceEpoch.toString();
      final galleryName = galleryTitle ?? mainFolderName;
      final total = imageUrls.length;

      int successCount = 0;
      int failureCount = 0;

      await NotificationController.showBatchProgress(
        completed: 0,
        total: total,
        galleryName: galleryName,
      );

      final targetDirectoryPath =
          imageUrls.isNotEmpty
              ? await downloadManager.getResolvedTargetDirectory(
                url: imageUrls.first.originalUrl,
                galleryName: galleryName,
                albumName: galleryName,
              )
              : '';

      for (int i = 0; i < imageUrls.length; i++) {
        final imageUrl = imageUrls[i].originalUrl;
        downloadManager.addDownload(
          url: imageUrl,
          folder: mainFolderName,
          subFolder: subFolderName,
          galleryName: galleryName,
          targetDirectoryPath: targetDirectoryPath,
          batchId: batchId,
          albumName: galleryName,
          onProgress: (progress) {},
          onComplete: (success) {
            if (success) {
              successCount++;
            } else {
              failureCount++;
            }
          },
        );
      }

      return {
        'success': true,
        'totalAdded': total,
        'successCount': successCount,
        'failureCount': failureCount,
        'message': 'Added to download manager',
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Download selected images
  Future<Map<String, dynamic>> downloadSelectedImages({
    required List<ImageData> imageUrls,
    required Set<int> selectedIndices,
    required String mainFolderName,
    required String subFolderName,
    String? galleryTitle,
  }) async {
    if (selectedIndices.isEmpty) {
      return {'success': false, 'error': 'No images selected'};
    }

    try {
      final downloadManager = DownloadManager();
      final batchId = DateTime.now().millisecondsSinceEpoch.toString();
      final galleryName = galleryTitle ?? mainFolderName;
      final total = selectedIndices.length;

      int successCount = 0;
      int failureCount = 0;

      await NotificationController.showBatchProgress(
        completed: 0,
        total: total,
        galleryName: galleryName,
      );

      final targetDirectoryPath =
          selectedIndices.isNotEmpty
              ? await downloadManager.getResolvedTargetDirectory(
                url: imageUrls[selectedIndices.first].originalUrl,
                galleryName: galleryName,
                albumName: galleryName,
              )
              : '';

      for (int index in selectedIndices) {
        final imageUrl = imageUrls[index].originalUrl;
        downloadManager.addDownload(
          url: imageUrl,
          folder: mainFolderName,
          subFolder: subFolderName,
          galleryName: galleryName,
          targetDirectoryPath: targetDirectoryPath,
          batchId: batchId,
          albumName: galleryName,
          onProgress: (progress) {},
          onComplete: (success) {
            if (success) {
              successCount++;
            } else {
              failureCount++;
            }
          },
        );
      }

      return {
        'success': true,
        'totalAdded': total,
        'successCount': successCount,
        'failureCount': failureCount,
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Download single image
  Future<Map<String, dynamic>> downloadSingleImage({
    required String imageUrl,
    String? folder,
    String? galleryTitle,
  }) async {
    try {
      final downloadManager = DownloadManager();
      final folderName = folder ?? 'SingleImages';
      final subFolder = DateTime.now().toString().split(' ')[0];

      final targetDirectoryPath = await downloadManager
          .getResolvedTargetDirectory(
            url: imageUrl,
            galleryName: galleryTitle ?? 'Single Image',
            albumName: galleryTitle ?? 'Single Image',
          );

      downloadManager.addDownload(
        url: imageUrl,
        folder: folderName,
        subFolder: subFolder,
        galleryName: galleryTitle ?? 'Single Image',
        targetDirectoryPath: targetDirectoryPath,
        albumName: galleryTitle ?? 'Single Image',
        onProgress: (progress) {},
        onComplete: (success) {},
      );

      return {'success': true, 'message': 'Added to download manager'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Dispose resources
  void dispose() {
    stopProcessing();
  }

  static Future<_ParsedPagePayload> _parseInIsolate(
    String html,
    String pageUrl,
    bool isPage0,
  ) {
    return Isolate.run(
      () => _parsePageHtml(html: html, pageUrl: pageUrl, isPage0: isPage0),
    );
  }
}

_ParsedPagePayload _parsePageHtml({
  required String html,
  required String pageUrl,
  required bool isPage0,
}) {
  final document = parse(html);
  final parser = ParserFactory.getParser(pageUrl);
  final totalPages = isPage0 ? parser.getPages(document) : 1;
  String? title;
  if (isPage0 && parser is UniversalParser) {
    final extracted = parser.extractTitle(document, pageUrl).trim();
    if (extracted.isNotEmpty) {
      title = extracted;
    }
  }
  final images = parser.extractImageUrls(document, pageUrl);
  return _ParsedPagePayload(
    totalPages: totalPages,
    title: title,
    images: images,
  );
}
