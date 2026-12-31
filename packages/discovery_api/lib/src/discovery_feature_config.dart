/// Granular feature switches for discovery capabilities in the full edition.
class DiscoveryFeatureConfig {
  final bool enableCelebrities;
  final bool enableLatestFeed;
  final bool enableGalleryBrowser;
  final bool enableFavorites;
  final bool enableDatabaseSync;

  const DiscoveryFeatureConfig({
    this.enableCelebrities = true,
    this.enableLatestFeed = true,
    this.enableGalleryBrowser = true,
    this.enableFavorites = true,
    this.enableDatabaseSync = true,
  });

  const DiscoveryFeatureConfig.allDisabled()
      : enableCelebrities = false,
        enableLatestFeed = false,
        enableGalleryBrowser = false,
        enableFavorites = false,
        enableDatabaseSync = false;

  const DiscoveryFeatureConfig.allEnabled()
      : enableCelebrities = true,
        enableLatestFeed = true,
        enableGalleryBrowser = true,
        enableFavorites = true,
        enableDatabaseSync = true;

  bool get hasAnyEnabled =>
      enableCelebrities ||
      enableLatestFeed ||
      enableGalleryBrowser ||
      enableFavorites ||
      enableDatabaseSync;
}
