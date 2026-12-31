import 'package:discovery_api/discovery_api.dart';
import 'package:discovery_impl/discovery_impl.dart';

import 'app_bootstrap.dart';

export 'app_bootstrap.dart' show themeNotifierProvider;

const _discoveryConfig = DiscoveryFeatureConfig(
  enableCelebrities: bool.fromEnvironment(
    'ENABLE_CELEBRITIES',
    defaultValue: true,
  ),
  enableLatestFeed: bool.fromEnvironment(
    'ENABLE_LATEST_FEED',
    defaultValue: true,
  ),
  enableGalleryBrowser: bool.fromEnvironment(
    'ENABLE_GALLERY_BROWSER',
    defaultValue: true,
  ),
  enableFavorites: bool.fromEnvironment(
    'ENABLE_FAVORITES',
    defaultValue: true,
  ),
  enableDatabaseSync: bool.fromEnvironment(
    'ENABLE_DATABASE_SYNC',
    defaultValue: true,
  ),
);

Future<void> main() async {
  await bootstrapRagaDlApp(
    discoveryFeature: const RealDiscoveryFeatureEntry(
      config: _discoveryConfig,
    ),
  );
}
