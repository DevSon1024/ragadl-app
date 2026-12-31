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

  DiscoveryGalleryMetadata extractGalleryMetadata(String html, String link);
}
