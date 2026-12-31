import 'package:discovery_api/discovery_api.dart';

import '../../../shared/utils/celebrity_utils.dart';

// Data class for passing data to isolate
class GalleryScrapingData {
  final String profileUrl;
  final Map<String, String> headers;
  final List<String> thumbnailDomains;
  final DiscoveryGalleryParser galleryParser;

  GalleryScrapingData({
    required this.profileUrl,
    required this.headers,
    required this.thumbnailDomains,
    required this.galleryParser,
  });
}

// Data class for batch scraping
class BatchScrapingData {
  final List<String> urls;
  final Map<String, String> headers;
  final List<String> thumbnailDomains;
  final DiscoveryGalleryParser galleryParser;

  BatchScrapingData({
    required this.urls,
    required this.headers,
    required this.thumbnailDomains,
    required this.galleryParser,
  });
}

// Data class for isolate results
class GalleryScrapingResult {
  final List<String>? urls;
  final List<GalleryItem>?
  items; // This now safely uses the imported GalleryItem
  final String? error;

  GalleryScrapingResult({this.urls, this.items, this.error});
}
