import 'package:flutter/widgets.dart';

import 'discovery_gallery_parser.dart';

/// Host callbacks exposed to discovery implementations without importing root `lib/`.
abstract class DiscoveryHostBridge {
  /// Isolate-safe gallery parser provided by the host app.
  DiscoveryGalleryParser get galleryParser;

  /// Hands a gallery or profile URL directly to the core Downloader flow.
  void openUrlInDownloader(
    BuildContext context,
    String url, {
    String? title,
    String? folder,
  });

  /// Navigates to the host app's Settings screen or tab.
  void openSettings(BuildContext context);

  /// Navigates to the host app's Download History screen or tab.
  void openHistory(BuildContext context);
}
