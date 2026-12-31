import 'package:html/dom.dart' as dom;
import '../../../downloader/logic/downloader_service.dart';
import 'site_parser.dart';

class UniversalParser implements SiteParser {
  static const List<String> _imageExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.avif',
    '.bmp',
  ];

  static const List<String> _noiseKeywords = [
    'spacer',
    'pixel',
    'analytics',
    'favicon',
    'apple-touch-icon',
    'doubleclick',
    '1x1',
    'beacon',
    'tracking',
  ];

  static final RegExp _cssUrlRegex = RegExp(
    r'''url\(\s*['"]?([^'")]+)['"]?\s*\)''',
    caseSensitive: false,
  );

  @override
  List<String> extractGalleryLinks(dom.Document document, String profileUrl) {
    return [];
  }

  @override
  String extractTitle(dom.Document document, String link) {
    final titleText = document.querySelector('title')?.text ?? '';
    final cleaned = titleText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isNotEmpty) {
      return cleaned;
    }
    return suggestFolderName(link) ?? 'Web Images';
  }

  @override
  String? extractThumbnail(dom.Document document, String link) {
    final images = extractImageUrls(document, link);
    return images.isNotEmpty ? images.first.thumbnailUrl : null;
  }

  @override
  int getPages(dom.Document document) => 1;

  @override
  DateTime getDate(dom.Document document) => DateTime.now();

  @override
  String extractGalleryId(String url) {
    final domain = suggestFolderName(url);
    if (domain != null && domain.isNotEmpty) {
      return domain.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    }
    return 'web';
  }

  @override
  String constructPageUrl(String baseUrl, String galleryId, int index) {
    return baseUrl;
  }

  @override
  String get defaultMainFolderName => 'WebDownloads';

  @override
  String? suggestFolderName(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final host = uri.host.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
    return host.isEmpty ? null : host;
  }

  @override
  String getSubFolderName(String mainFolderName, String galleryId) {
    if (galleryId.isEmpty) return mainFolderName;
    return '$mainFolderName-$galleryId';
  }

  @override
  List<ImageData> extractImageUrls(dom.Document document, String baseUrl) {
    final baseUri = Uri.tryParse(baseUrl);
    if (baseUri == null) return [];

    final Set<String> seenUrls = {};

    void addCandidate(String? rawUrl) {
      final resolved = _normalizeAndValidate(rawUrl, baseUri);
      if (resolved != null) {
        seenUrls.add(resolved);
      }
    }

    // 1. OpenGraph and Twitter meta image tags
    for (final meta in document.querySelectorAll('meta')) {
      final property = meta.attributes['property']?.toLowerCase().trim();
      final name = meta.attributes['name']?.toLowerCase().trim();
      if (property == 'og:image' ||
          property == 'og:image:secure_url' ||
          name == 'twitter:image' ||
          name == 'twitter:image:src') {
        addCandidate(meta.attributes['content']);
      }
    }

    // 2. <picture><source srcset / data-srcset>
    for (final source in document.querySelectorAll('picture source')) {
      final srcset =
          source.attributes['srcset'] ?? source.attributes['data-srcset'];
      addCandidate(_pickHighestResolutionFromSrcset(srcset));
    }

    // 3. <img> tags: src, data-src, data-original, data-lazy-src, srcset, data-srcset
    for (final img in document.querySelectorAll('img')) {
      if (_isTinyPixelImg(img)) continue;

      final srcset = img.attributes['srcset'] ?? img.attributes['data-srcset'];
      final bestSrcset = _pickHighestResolutionFromSrcset(srcset);
      if (bestSrcset != null) {
        addCandidate(bestSrcset);
      }

      for (final attr in const [
        'data-original',
        'data-lazy-src',
        'data-src',
        'src',
      ]) {
        addCandidate(img.attributes[attr]);
      }
    }

    // 4. <a href> pointing directly to image files
    for (final anchor in document.querySelectorAll('a[href]')) {
      final href = anchor.attributes['href'];
      if (href == null || href.trim().isEmpty) continue;
      final resolved = _normalizeAndValidate(href, baseUri);
      if (resolved != null && _hasImageExtension(resolved)) {
        seenUrls.add(resolved);
      }
    }

    // 5. Inline CSS background-image: url(...)
    for (final el in document.querySelectorAll('[style]')) {
      final style = el.attributes['style'];
      if (style == null || !style.toLowerCase().contains('background')) continue;
      for (final match in _cssUrlRegex.allMatches(style)) {
        addCandidate(match.group(1));
      }
    }

    return seenUrls
        .map((url) => ImageData(thumbnailUrl: url, originalUrl: url))
        .toList();
  }

  static bool _isTinyPixelImg(dom.Element img) {
    final width = int.tryParse(img.attributes['width']?.trim() ?? '');
    final height = int.tryParse(img.attributes['height']?.trim() ?? '');
    return width == 1 && height == 1;
  }

  static String? _pickHighestResolutionFromSrcset(String? srcset) {
    if (srcset == null || srcset.trim().isEmpty) return null;

    String? bestUrl;
    double bestScore = -1;

    for (final entry in srcset.split(',')) {
      final parts = entry.trim().split(RegExp(r'\s+'));
      if (parts.isEmpty || parts.first.isEmpty) continue;

      final candidateUrl = parts.first;
      double score = 1.0;

      if (parts.length > 1) {
        final descriptor = parts[1].toLowerCase();
        if (descriptor.endsWith('w')) {
          score = double.tryParse(descriptor.substring(0, descriptor.length - 1)) ?? 1.0;
        } else if (descriptor.endsWith('x')) {
          final multiplier = double.tryParse(descriptor.substring(0, descriptor.length - 1)) ?? 1.0;
          score = multiplier * 1000.0;
        }
      }

      if (score >= bestScore) {
        bestScore = score;
        bestUrl = candidateUrl;
      }
    }

    return bestUrl;
  }

  static String? _normalizeAndValidate(String? rawUrl, Uri baseUri) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;

    final lower = trimmed.toLowerCase();
    if (lower.startsWith('data:') ||
        lower.startsWith('blob:') ||
        lower.startsWith('javascript:') ||
        lower.startsWith('mailto:') ||
        lower.startsWith('#')) {
      return null;
    }

    Uri? resolved;
    try {
      resolved = baseUri.resolve(trimmed);
    } catch (_) {
      return null;
    }

    if (resolved.scheme != 'http' && resolved.scheme != 'https') {
      return null;
    }

    final resolvedStr = resolved.toString();
    final pathLower = resolved.path.toLowerCase();

    if (pathLower.endsWith('.svg') || pathLower.endsWith('.ico')) {
      return null;
    }

    final fullLower = resolvedStr.toLowerCase();
    if (_noiseKeywords.any((kw) => fullLower.contains(kw))) {
      return null;
    }

    return resolvedStr;
  }

  static bool _hasImageExtension(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final pathLower = uri.path.toLowerCase();
    return _imageExtensions.any(pathLower.endsWith);
  }
}
