import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/widgets.dart';

/// Holds the active [DiscoveryFeatureConfig] and [DiscoveryHostBridge] for
/// internal discovery pages and services without coupling them to root `lib/`.
class DiscoveryRuntime {
  static DiscoveryFeatureConfig _config =
      const DiscoveryFeatureConfig.allEnabled();
  static DiscoveryHostBridge? _host;

  static DiscoveryFeatureConfig get config => _config;
  static DiscoveryHostBridge? get host => _host;

  static void configure({
    required DiscoveryFeatureConfig config,
    DiscoveryHostBridge? host,
  }) {
    _config = config;
    if (host != null) {
      _host = host;
    }
  }

  static void setHost(DiscoveryHostBridge host) {
    _host = host;
  }

  static void openUrlInDownloader(
    BuildContext context,
    String url, {
    String? title,
    String? folder,
  }) {
    _host?.openUrlInDownloader(context, url, title: title, folder: folder);
  }
}
