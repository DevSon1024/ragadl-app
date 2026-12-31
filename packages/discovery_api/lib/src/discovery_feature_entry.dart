import 'package:flutter/widgets.dart';

import 'discovery_feature_config.dart';
import 'discovery_host_bridge.dart';
import 'discovery_nav_tab.dart';

/// Entry-point contract implemented by `discovery_noop` and `discovery_impl`.
abstract class DiscoveryFeatureEntry {
  bool get isEnabled;

  DiscoveryFeatureConfig get config;

  Future<void> initialize();

  /// Wraps the root app widget (e.g. for discovery-scoped providers).
  Widget wrapApp(Widget child) => child;

  List<DiscoveryNavTab> buildNavigationTabs(DiscoveryHostBridge host);

  List<Widget> buildSettingsTiles(
    BuildContext context,
    DiscoveryHostBridge host,
  );

  /// Clears discovery-owned caches (e.g. profile/gallery metadata caches).
  Future<void> clearCaches() async {}

  /// Returns total bytes used by discovery-owned caches.
  Future<int> getCacheSizeBytes() async => 0;

  void dispose();
}
