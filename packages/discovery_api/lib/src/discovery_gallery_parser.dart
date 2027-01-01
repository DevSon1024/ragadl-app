/// Lightweight preview metadata extracted from a profile/listing HTML page.
class DiscoveryGalleryPreview {
  final String url;
  final String? title;
  final String? thumbnailUrl;
  final String? date;
  final int? imageCount;

  const DiscoveryGalleryPreview({
    required this.url,
    this.title,
    this.thumbnailUrl,
    this.date,
    this.imageCount,
  });

  bool get hasCompleteCardMetadata =>
      title != null &&
      title!.trim().isNotEmpty &&
      thumbnailUrl != null &&
      thumbnailUrl!.trim().isNotEmpty;
}

/// Metadata extracted from a gallery page HTML document.
class DiscoveryGalleryMetadata {
  final String title;
  final String? thumbnailUrl;
  final int pages;
  final DateTime date;

  const DiscoveryGalleryMetadata({
    required this.title,
    this.thumbnailUrl,
    required this.pages,
    required this.date,
  });
}

/// Stateless HTML parser bridge provided by the host app.
/// Implementations must be `const` and isolate-safe.
abstract class DiscoveryGalleryParser {
  const DiscoveryGalleryParser();

  List<String> extractGalleryLinks(String html, String profileUrl);

  /// Extracts listing card previews directly from profile HTML when available.
  /// Defaults to wrapping [extractGalleryLinks] as URL-only previews.
  List<DiscoveryGalleryPreview> extractProfileGalleryPreviews(
    String html,
    String profileUrl,
  ) {
    return extractGalleryLinks(
      html,
      profileUrl,
    ).map((url) => DiscoveryGalleryPreview(url: url)).toList();
  }

  DiscoveryGalleryMetadata extractGalleryMetadata(String html, String link);
}
