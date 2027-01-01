import 'package:discovery_api/discovery_api.dart';
import 'package:html/dom.dart' as dom;
import 'package:intl/intl.dart';
import 'package:ragadl_shared/ragadl_shared.dart';
import 'site_parser.dart';
import '../../../downloader/logic/downloader_service.dart';

class RagalahariParser implements SiteParser {
  static const Set<String> _genericTitlePlaceholders = {
    'image',
    'photo',
    'thumbnail',
    'thumb',
    'gallery',
    'ragalahari',
  };

  List<DiscoveryGalleryPreview> extractProfileGalleryPreviews(
    dom.Document document,
    String profileUrl,
  ) {
    final galleriesPanel = document.getElementById('galleries_panel');
    if (galleriesPanel == null) return const <DiscoveryGalleryPreview>[];

    final baseUri = Uri.parse(profileUrl);
    final seenCanonicalUrls = <String>{};
    final previews = <DiscoveryGalleryPreview>[];

    for (final dom.Element element in galleriesPanel.getElementsByClassName('galimg')) {
      final rawHref = element.attributes['href']?.trim() ?? '';
      if (rawHref.isEmpty) continue;

      final resolvedUrl = baseUri.resolve(rawHref).toString();
      final canonical = canonicalizeScrapeUrl(resolvedUrl);
      if (!seenCanonicalUrls.add(canonical)) continue;

      final container = element.parent;
      final img = element.querySelector('img') ?? container?.querySelector('img');

      String? thumbnailUrl;
      if (img != null) {
        final candidates = [
          img.attributes['data-src'],
          img.attributes['data-original'],
          img.attributes['src'],
        ];
        for (final candidate in candidates) {
          final rawSrc = candidate?.trim() ?? '';
          final lowerSrc = rawSrc.toLowerCase();
          if (rawSrc.isEmpty ||
              lowerSrc.startsWith('data:') ||
              lowerSrc.contains('blank.') ||
              lowerSrc.contains('spacer.') ||
              lowerSrc.contains('loading.') ||
              lowerSrc.contains('placeholder')) {
            continue;
          }
          thumbnailUrl = baseUri.resolve(rawSrc).toString();
          break;
        }
      }

      String? title = _cleanPreviewTitle(element.attributes['title']) ??
          _cleanPreviewTitle(img?.attributes['alt']) ??
          _cleanPreviewTitle(img?.attributes['title']) ??
          _cleanPreviewTitle(element.querySelector('.galtitle, .title, span')?.text) ??
          _cleanPreviewTitle(element.text) ??
          _cleanPreviewTitle(
            container?.querySelector('.galtitle, .title, figcaption')?.text,
          );

      final dateText = container
          ?.querySelector('.gallerydate, time, .date')
          ?.text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      previews.add(
        DiscoveryGalleryPreview(
          url: resolvedUrl,
          title: title,
          thumbnailUrl: thumbnailUrl,
          date: (dateText != null && dateText.isNotEmpty) ? dateText : null,
        ),
      );
    }

    return previews;
  }

  String? _cleanPreviewTitle(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return null;
    if (_genericTitlePlaceholders.contains(cleaned.toLowerCase())) {
      return null;
    }
    return cleaned;
  }
  @override
  List<String> extractGalleryLinks(dom.Document document, String profileUrl) {
    final galleriesPanel = document.getElementById('galleries_panel');
    if (galleriesPanel == null) return <String>[];

    return galleriesPanel.getElementsByClassName('galimg')
        .map((dom.Element element) => element.attributes['href'] ?? '')
        .where((String href) => href.isNotEmpty)
        .map((String href) => Uri.parse(profileUrl).resolve(href).toString())
        .toList();
  }

  @override
  String extractTitle(dom.Document document, String link) {
    final titleElement = document.querySelector('h1.gallerytitle') ??
        document.querySelector('.gallerytitle') ??
        document.querySelector('h1');
    if (titleElement != null && titleElement.text.trim().isNotEmpty) {
      return titleElement.text.trim();
    }
    final pathSegments = Uri.parse(link).pathSegments.where((String s) => s.isNotEmpty).toList();
    if (pathSegments.length > 2) {
      return '${pathSegments[pathSegments.length - 2]}-${pathSegments.last.replaceAll(".aspx", "")}';
    }
    return link.split('/').last.replaceAll(".aspx", "");
  }

  @override
  String? extractThumbnail(dom.Document document, String link) {
    final List<String> thumbnailDomains = <String>[
      "media.ragalahari.com",
      "img.ragalahari.com",
      "szcdn.ragalahari.com",
      "starzone.ragalahari.com",
      "imgcdn.ragalahari.com",
    ];
    for (final dom.Element img in document.getElementsByTagName('img')) {
      final src = img.attributes['src'] ?? img.attributes['data-src'] ?? '';
      if (thumbnailDomains.any((String domain) => src.contains(domain))) return src;
    }
    return null;
  }

  @override
  int getPages(dom.Document document) {
    final pageLinks = document.getElementsByClassName('otherPage');
    if (pageLinks.isEmpty) return 1;
    int maxPage = 1;
    for (final dom.Element element in pageLinks) {
      final val = int.tryParse(element.text.trim()) ?? 1;
      if (val > maxPage) maxPage = val;
    }
    return maxPage;
  }

  @override
  DateTime getDate(dom.Document document) {
    try {
      final timeEl = document.querySelector('.gallerydate time');
      final isoAttr = timeEl?.attributes['datetime']?.trim();
      if (isoAttr != null && isoAttr.isNotEmpty) {
        final parsedIso = DateTime.tryParse(isoAttr);
        if (parsedIso != null) return parsedIso;
      }

      final rawText = (timeEl?.text ?? document.querySelector('.gallerydate')?.text ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (rawText.isNotEmpty) {
        final cleaned = rawText
            .replaceFirst(RegExp(r'^Updated on\s+', caseSensitive: false), '')
            .trim();
        final iso = DateTime.tryParse(cleaned);
        if (iso != null) return iso;

        for (final pattern in const ['MMMM d, yyyy', 'MMMM dd, yyyy', 'MMM d, yyyy']) {
          try {
            return DateFormat(pattern, 'en_US').parse(cleaned);
          } catch (_) {}
        }
      }
    } catch (_) {}
    return DateTime.now();
  }

  @override
  List<ImageData> extractImageUrls(dom.Document document, String baseUrl) {
    _removeUnwantedDivs(document);
    final Set<ImageData> imageDataSet = <ImageData>{};
    for (final dom.Element img in document.querySelectorAll("img")) {
      final src = img.attributes['src'];
      if (src == null ||
          !src.toLowerCase().endsWith(".jpg") ||
          (!src.startsWith("http") && !src.startsWith("../"))) {
        continue;
      }

      String thumbnailUrl =
          src.startsWith("http")
              ? src
              : "https://www.ragalahari.com/${src.replaceAll("../", "")}";

      String originalUrl = thumbnailUrl.replaceAll(
        RegExp(r't(?=\.jpg)', caseSensitive: false),
        '',
      );

      final parentA = img.parent?.querySelector('a');
      if (parentA != null && parentA.attributes['href'] != null) {
        final href = parentA.attributes['href']!;
        if (href.toLowerCase().endsWith('.jpg')) {
          originalUrl =
              href.startsWith('http') ? href : "https://www.ragalahari.com/$href";
        }
      }

      imageDataSet.add(
        ImageData(thumbnailUrl: thumbnailUrl, originalUrl: originalUrl),
      );
    }
    return imageDataSet.toList();
  }

  @override
  String extractGalleryId(String url) {
    final RegExp regex = RegExp(r"/(\d+)/");
    final match = regex.firstMatch(url);
    return match?.group(1) ?? url.hashCode.abs().toString();
  }

  @override
  String constructPageUrl(String baseUrl, String galleryId, int index) {
    if (index == 0) return baseUrl;
    return baseUrl.replaceAll(RegExp("$galleryId/?"), "$galleryId/$index/");
  }

  @override
  String get defaultMainFolderName => 'Ragalahari';

  @override
  String? suggestFolderName(String url) {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.isNotEmpty) {
        final last = segments.last.replaceAll('.aspx', '').replaceAll('-', ' ').trim();
        if (RegExp(r'^\d+$').hasMatch(last) && segments.length > 1) {
          return segments[segments.length - 2].replaceAll('-', ' ').trim();
        }
        return last;
      }
    } catch (_) {}
    return 'Ragalahari';
  }

  @override
  String getSubFolderName(String mainFolderName, String galleryId) {
    return '$mainFolderName-$galleryId';
  }

  void _removeUnwantedDivs(dom.Document document) {
    final unwantedHeadings = <String>{
      "Latest Local Events",
      "Latest Movie Events",
      "Latest Starzone",
    };

    for (final dom.Element div in document.querySelectorAll("div#btmlatest")) {
      final h4 = div.querySelector("h4");
      if (h4 != null && unwantedHeadings.contains(h4.text.trim())) {
        div.remove();
      }
    }

    for (final String badId in <String>["taboolaandnews", "news_panel"]) {
      final div = document.querySelector("div#$badId");
      div?.remove();
    }
  }
}
