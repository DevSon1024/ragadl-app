import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/widgets.dart';

/// No-op implementation of [DiscoveryFeatureEntry] for the core downloader edition.
class NoOpDiscoveryFeatureEntry implements DiscoveryFeatureEntry {
  const NoOpDiscoveryFeatureEntry();

  @override
  bool get isEnabled => false;

  @override
  DiscoveryFeatureConfig get config => const DiscoveryFeatureConfig.allDisabled();

  @override
  Future<void> initialize() async {}

  @override
  Widget wrapApp(Widget child) => child;

  @override
  List<DiscoveryNavTab> buildNavigationTabs(DiscoveryHostBridge host) =>
      const [];

  @override
  List<Widget> buildSettingsTiles(
    BuildContext context,
    DiscoveryHostBridge host,
  ) =>
      const [];

  @override
  Future<void> clearCaches() async {}

  @override
  Future<int> getCacheSizeBytes() async => 0;

  @override
  void dispose() {}
}
