import 'package:flutter/widgets.dart';

import 'discovery_feature_config.dart';
import 'discovery_host_bridge.dart';
import 'discovery_nav_tab.dart';

/// Entry-point contract implemented by `discovery_noop` and `discovery_impl`.
abstract class DiscoveryFeatureEntry {
  bool get isEnabled;

  DiscoveryFeatureConfig get config;

  Future<void> initialize();

  List<DiscoveryNavTab> buildNavigationTabs(DiscoveryHostBridge host);

  List<Widget> buildSettingsTiles(
    BuildContext context,
    DiscoveryHostBridge host,
  );

  void dispose();
}
