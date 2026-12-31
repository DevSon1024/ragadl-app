// Modified settings_page.dart
import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/discovery/discovery_feature_scope.dart';
import '../../../core/discovery/host_gallery_parser.dart';
import '../../downloader/ui/pages/ragadl_page.dart';
import '../../history/ui/history_page.dart';
import 'display_settings_page.dart';
import 'storage_settings.dart';
import 'notification_settings_page.dart';
import 'privacy_policy_page.dart';
import 'contact_us_page.dart';
import 'version_page.dart';
import 'technical_settings_page.dart';
import 'ui_settings_page.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discoveryFeature = DiscoveryFeatureScope.maybeOf(context);
    final hostBridge =
        DiscoveryHostBridgeScope.maybeOf(context) ??
        const _FallbackDiscoveryHostBridge();
    final discoveryTiles =
        (discoveryFeature != null &&
                discoveryFeature.isEnabled &&
                discoveryFeature.config.hasAnyEnabled)
            ? discoveryFeature.buildSettingsTiles(context, hostBridge)
            : const <Widget>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        children: [
          if (discoveryTiles.isNotEmpty)
            _buildSettingsSection(
              context,
              title: 'Discovery',
              children: discoveryTiles,
            ),
          _buildSettingsSection(
            context,
            title: 'General',
            children: [
              _buildSettingsItem(
                context,
                icon: Icons.display_settings,
                title: 'Display',
                subtitle: 'Theme, AMOLED black, accent color, grid columns',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DisplaySettingsPage(),
                    ),
                  );
                },
              ),
              _buildSettingsItem(
                context,
                icon: Icons.tune,
                title: 'Technical & Scraping',
                subtitle: 'User-Agent, threads, retries',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const TechnicalSettingsPage(),
                    ),
                  );
                },
              ),
              _buildSettingsItem(
                context,
                icon: Icons.palette,
                title: 'UI & Customization',
                subtitle: 'Preferences & history auto-clear',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const UiSettingsPage(),
                    ),
                  );
                },
              ),
              _buildSettingsItem(
                context,
                icon: Icons.storage,
                title: 'Storage',
                subtitle: 'Manage downloads and cache',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const StoragePage()),
                  );
                },
              ),
              _buildSettingsItem(
                context,
                icon: Icons.notifications,
                title: 'Notifications',
                subtitle: 'Notification preferences',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationSettingsPage(),
                    ),
                  );
                },
              ),
            ],
          ),
          _buildSettingsSection(
            context,
            title: 'About',
            children: [
              _buildSettingsItem(
                context,
                icon: Icons.privacy_tip,
                title: 'Privacy Policy',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PrivacyPolicyPage(),
                    ),
                  );
                },
              ),
              _buildSettingsItem(
                context,
                icon: Icons.contact_mail,
                title: 'Contact Us',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ContactUsPage()),
                  );
                },
              ),
              _buildSettingsItem(
                context,
                icon: Icons.info_outline,
                title: 'Version',
                subtitle: 'Latest updates and changelog',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const VersionPage()),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            surfaceTintColor: theme.colorScheme.surfaceTint,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(title),
      subtitle:
          subtitle != null
              ? Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
              : null,
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

class _FallbackDiscoveryHostBridge implements DiscoveryHostBridge {
  const _FallbackDiscoveryHostBridge();

  @override
  DiscoveryGalleryParser get galleryParser => const HostGalleryParser();

  @override
  void openUrlInDownloader(
    BuildContext context,
    String url, {
    String? title,
    String? folder,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RagaDLPage(
          initialUrl: url,
          initialFolder: folder,
          galleryTitle: title,
        ),
      ),
    );
  }

  @override
  void openSettings(BuildContext context) {}

  @override
  void openHistory(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryPage()),
    );
  }
}
