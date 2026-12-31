import 'dart:isolate';
import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:html/parser.dart' show parse;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ragadl/core/permissions.dart';
import 'package:ragadl/core/services/notification_controller.dart';
import 'package:ragadl/core/services/dio_client.dart';
import '../../download_manager/logic/download_manager.dart';
import '../ui/pages/link_history_page.dart';
import '../../gallery_links/logic/parsers/site_parser.dart';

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

// Main service class for downloader logic
class DownloaderService {
  Isolate? _isolate;
  ReceivePort? _receivePort;
  SendPort? _sendPort;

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
      final response = await DioClient().dio.head<void>(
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
      final cleaned = baseName.replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_').trim();
      if (cleaned.isNotEmpty) return cleaned;
    }
    final host = uri.host.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
    return host.isNotEmpty ? host : 'Direct Image';
  }

  /// Fetches lightweight metadata (filename, size, format) for a direct image URL via HEAD.
  Future<DirectImageMetadata> fetchDirectImageMetadata(String url) async {
    final trimmed = url.trim();
    String fileName = _extractFileNameFromUrl(trimmed);
    String formattedSize = 'Unknown';
    String format = _extractFormatFromUrl(trimmed);

    try {
      final response = await DioClient().dio.head<void>(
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
      // Note: context is needed here, will be passed from UI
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

  /// Process gallery and extract images
  Future<void> processGallery({
    required String baseUrl,
    required Function(Map<String, dynamic>) onMessage,
  }) async {
    // Kill existing isolate if any
    _isolate?.kill(priority: Isolate.immediate);
    _receivePort?.close();

    // Create new isolate
    _receivePort = ReceivePort();
    _isolate = await Isolate.spawn(
      _processGalleryIsolate,
      _receivePort!.sendPort,
    );

    _receivePort!.listen((data) {
      if (data is SendPort) {
        _sendPort = data;
        _sendPort?.send({
          'baseUrl': baseUrl,
          'replyPort': _receivePort!.sendPort,
        });
      } else {
        onMessage(data);
      }
    });
  }

  /// Stop the current processing
  void stopProcessing() {
    _isolate?.kill(priority: Isolate.immediate);
    _receivePort?.close();
    _isolate = null;
    _receivePort = null;
    _sendPort = null;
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
}

// ISOLATE FUNCTIONS (Background Processing)

/// Isolate entry point for gallery processing
void _processGalleryIsolate(SendPort sendPort) {
  final receivePort = ReceivePort();
  sendPort.send(receivePort.sendPort);

  receivePort.listen((message) async {
    final String baseUrl = message['baseUrl'];
    final SendPort replyPort = message['replyPort'];

    try {
      final dio = DioClient().dio;
      final galleryId = _extractGalleryIdIsolate(baseUrl);

      // Get total pages
      final totalPages = await _getTotalPages(dio, baseUrl);
      final Set<ImageData> allImageUrls = {};

      const int batchSize = 5;
      for (int i = 0; i < totalPages; i += batchSize) {
        final end = min(i + batchSize, totalPages);
        final batchFutures = <Future>[];

        for (int j = i; j < end; j++) {
          batchFutures.add(_processPage(dio, baseUrl, galleryId, j, replyPort));
        }

        await Future.wait(batchFutures);
        replyPort.send({
          'type': 'progress',
          'currentPage': end,
          'totalPages': totalPages,
        });
      }

      replyPort.send({'type': 'result', 'images': allImageUrls.toList()});
    } catch (e) {
      replyPort.send({'type': 'error', 'error': e.toString()});
    }
  });
}

/// Get total number of pages in gallery
Future<int> _getTotalPages(Dio dio, String url) async {
  try {
    final parser = ParserFactory.getParser(url);
    final headers = <String, String>{
      'User-Agent': userAgents[Random().nextInt(userAgents.length)],
    };
    final response = await dio.get<String>(
      url,
      options: Options(headers: headers),
    );

    if (response.statusCode == 200 && response.data != null) {
      final document = parse(response.data!);
      return parser.getPages(document);
    }
    return 1;
  } catch (e) {
    return 1;
  }
}

/// Process a single page
Future<void> _processPage(
  Dio dio,
  String baseUrl,
  String galleryId,
  int index,
  SendPort replyPort,
) async {
  try {
    final pageUrl = _constructPageUrlIsolate(baseUrl, galleryId, index);
    final headers = <String, String>{
      'User-Agent': userAgents[Random().nextInt(userAgents.length)],
    };
    final response = await dio.get<String>(
      pageUrl,
      options: Options(headers: headers),
    );

    if (response.statusCode == 200 && response.data != null) {
      final document = parse(response.data!);
      final parser = ParserFactory.getParser(pageUrl);
      if (index == 0 && parser is UniversalParser) {
        final pageTitle = parser.extractTitle(document, pageUrl);
        replyPort.send({'type': 'title', 'title': pageTitle});
      }
      final pageImages = parser.extractImageUrls(document, pageUrl);
      replyPort.send({'type': 'images', 'images': pageImages});
    } else {
      replyPort.send({
        'type': 'page_error',
        'page': index,
        'status': response.statusCode,
      });
    }
  } catch (e) {
    if (e is DioException) {
      replyPort.send({
        'type': 'dio_error',
        'page': index,
        'error': e.message,
        'statusCode': e.response?.statusCode,
      });
    } else {
      replyPort.send({'type': 'error', 'page': index, 'error': e.toString()});
    }
  }
}

// HELPER FUNCTIONS (HTML Parsing & URL Processing)

/// Extract gallery ID from URL (isolate version)
String _extractGalleryIdIsolate(String url) {
  final parser = ParserFactory.getParser(url);
  return parser.extractGalleryId(url);
}

/// Construct page URL for pagination (isolate version)
String _constructPageUrlIsolate(String baseUrl, String galleryId, int index) {
  final parser = ParserFactory.getParser(baseUrl);
  return parser.constructPageUrl(baseUrl, galleryId, index);
}
