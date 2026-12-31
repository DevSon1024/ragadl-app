import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/scraping_models.dart';
import 'gallery_cache_service.dart';
import 'gallery_scraper.dart';

final galleryRepositoryProvider = Provider<GalleryRepository>((ref) {
  final cacheService = ref.watch(galleryCacheServiceProvider);
  return GalleryRepository(GalleryScraper(cacheService: cacheService));
});

class GalleryRepository {
  final GalleryScraper _scraper;

  GalleryRepository(this._scraper);

  Future<ProfileListingResult> fetchProfileListings(
    String profileUrl, {
    CancelToken? cancelToken,
    bool forceRefresh = false,
  }) {
    return _scraper.fetchProfileListings(
      profileUrl,
      cancelToken: cancelToken,
      forceRefresh: forceRefresh,
    );
  }

  Stream<GalleryPageStreamEvent> streamPageItems({
    required List<String> pageUrls,
    required CancelToken cancelToken,
    int maxConcurrency = 4,
    bool forceRescrapeMissing = false,
  }) {
    return _scraper.streamPageItems(
      pageUrls: pageUrls,
      cancelToken: cancelToken,
      maxConcurrency: maxConcurrency,
      forceRescrapeMissing: forceRescrapeMissing,
    );
  }

  Future<GalleryScrapingResult> fetchGalleryUrls(String profileUrl) {
    return _scraper.fetchGalleryUrls(profileUrl);
  }

  Future<GalleryScrapingResult> loadBatchItems(List<String> urls) {
    return _scraper.loadBatchItems(urls);
  }

  Future<bool> checkGalleryAvailability(String galleryUrl) {
    return _scraper.checkGalleryAvailability(galleryUrl);
  }
}
