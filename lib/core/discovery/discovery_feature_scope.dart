import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/widgets.dart';

/// Provides the active [DiscoveryFeatureEntry] to the widget tree.
class DiscoveryFeatureScope extends InheritedWidget {
  final DiscoveryFeatureEntry entry;

  const DiscoveryFeatureScope({
    super.key,
    required this.entry,
    required super.child,
  });

  static DiscoveryFeatureEntry? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<DiscoveryFeatureScope>()
        ?.entry;
  }

  static DiscoveryFeatureEntry of(BuildContext context) {
    final entry = maybeOf(context);
    assert(entry != null, 'No DiscoveryFeatureScope found in context.');
    return entry!;
  }

  @override
  bool updateShouldNotify(DiscoveryFeatureScope oldWidget) =>
      entry != oldWidget.entry;
}

/// Provides the active [DiscoveryHostBridge] to descendant widgets.
class DiscoveryHostBridgeScope extends InheritedWidget {
  final DiscoveryHostBridge bridge;

  const DiscoveryHostBridgeScope({
    super.key,
    required this.bridge,
    required super.child,
  });

  static DiscoveryHostBridge? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<DiscoveryHostBridgeScope>()
        ?.bridge;
  }

  @override
  bool updateShouldNotify(DiscoveryHostBridgeScope oldWidget) =>
      bridge != oldWidget.bridge;
}
