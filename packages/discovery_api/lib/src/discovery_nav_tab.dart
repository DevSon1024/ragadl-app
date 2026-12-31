import 'package:flutter/widgets.dart';

/// Descriptor for a discovery navigation destination contributed to the host shell.
class DiscoveryNavTab {
  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;

  const DiscoveryNavTab({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });
}
