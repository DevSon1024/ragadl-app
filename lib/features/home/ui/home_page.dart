import 'dart:io';

import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../../../core/discovery/discovery_feature_scope.dart';
import '../../../core/discovery/host_gallery_parser.dart';
import '../../downloader/ui/pages/link_history_page.dart';
import '../../history/ui/history_page.dart';

class HomePage extends StatefulWidget {
  final Function({String? url, String? folder, String? title})
  onDownloadSelected;
  final VoidCallback openSettings;

  const HomePage({
    super.key,
    required this.onDownloadSelected,
    required this.openSettings,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> implements DiscoveryHostBridge {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  DiscoveryGalleryParser get galleryParser => const HostGalleryParser();

  @override
  void openUrlInDownloader(
    BuildContext context,
    String url, {
    String? title,
    String? folder,
  }) {
    widget.onDownloadSelected(url: url, folder: folder, title: title);
  }

  @override
  void openSettings(BuildContext context) {
    widget.openSettings();
  }

  @override
  void openHistory(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryPage()),
    );
  }

  Future<void> _launchUrl(String urlString) async {
    try {
      final uri = Uri.parse(urlString);
      if (!await launchUrl(
        uri,
        mode: LaunchMode.externalApplication, // Force external browser
      )) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Could not launch URL')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final systemUiStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemUiStyle,
      child: Scaffold(
        backgroundColor: color.surface,
        extendBodyBehindAppBar: false,
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverAppBar(
                elevation: 0,
                scrolledUnderElevation: 0,
                backgroundColor: color.primaryContainer.withValues(alpha: 0.25),
                surfaceTintColor: Colors.transparent,
                title: const Text(
                  'RagaDL',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                floating: true,
                snap: true,
                actions: [
                  IconButton(
                    tooltip: 'Link History',
                    icon: Icon(Icons.history_rounded, color: color.onSurface),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LinkHistoryPage(),
                        ),
                      );
                      FocusScope.of(context).unfocus();
                    },
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    icon: Icon(Icons.settings_rounded, color: color.onSurface),
                    onPressed: widget.openSettings,
                  ),
                ],
              ),
            ];
          },
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color.primaryContainer.withValues(alpha: 0.25), color.surface],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              top: false, // Don't apply safe area to top
              bottom: false,
              child: Builder(
                builder: (context) {
                  final discovery = DiscoveryFeatureScope.maybeOf(context);
                  final discoveryTiles =
                      (discovery != null && discovery.isEnabled)
                          ? discovery.buildSettingsTiles(context, this)
                          : const <Widget>[];
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 100),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _buildHeroHeader(context),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildQuickActions(context),
                      ),
                      if (discoveryTiles.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(children: discoveryTiles),
                        ),
                      ],
                      const SizedBox(height: 16),
                      // Social Links Section
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildSocialLinks(context),
                      ),
                      const SizedBox(height: 24),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.primary.withValues(alpha: 0.90),
              color.primary.withValues(alpha: 0.75),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: color.primary.withValues(alpha: 0.25),
              blurRadius: 18,
              spreadRadius: 2,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Subtle decorative overlay dots
            Positioned(
              right: -24,
              top: -24,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.onPrimary.withValues(alpha: 0.06),
                ),
              ),
            ),
            Positioned(
              left: -16,
              bottom: -16,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.onPrimary.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (Platform.isWindows)
                    GestureDetector(
                      onPanStart: (_) => windowManager.startDragging(),
                      child: Container(
                        height: 32,
                        color: Colors.transparent,
                        alignment: Alignment.center,
                        child: Text(
                          'Drag here to move window',
                          style: TextStyle(
                            color: color.onPrimary.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ),
                  Text(
                    'Welcome to RagaDL',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: color.onPrimary,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Fast paste-link gallery downloader and history utility.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: color.onPrimary.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _HeroChip(
                        icon: Icons.history_rounded,
                        label: 'Download History',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const HistoryPage(),
                            ),
                          );
                        },
                        foreground: color.onPrimary,
                        background: color.onPrimary.withValues(alpha: 0.10),
                      ),
                      _HeroChip(
                        icon: Icons.settings_rounded,
                        label: 'Settings',
                        onTap: widget.openSettings,
                        foreground: color.onPrimary,
                        background: color.onPrimary.withValues(alpha: 0.10),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return _Glass(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.lightbulb_rounded, color: color.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tip: Forgot last downloaded gallery, click Here for Link History.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LinkHistoryPage()),
                );
              },
              icon: const Icon(Icons.history_rounded),
              label: const Text('Open'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSocialLinks(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return _Glass(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.link_rounded, color: color.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Connect With Us',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SocialButton(
              icon: Icons.code_rounded,
              label: 'GitHub Repository',
              color: Colors.black87,
              onTap:
                  () => _launchUrl('https://github.com/DevSon1024/ragadl-app'),
            ),
            const SizedBox(height: 8),
            _SocialButton(
              icon: Icons.new_releases_rounded,
              label: 'Latest Release',
              color: Colors.green,
              onTap:
                  () => _launchUrl(
                    'https://github.com/DevSon1024/ragadl-app/releases/latest',
                  ),
            ),
            const SizedBox(height: 8),
            _SocialButton(
              icon: Icons.telegram_rounded,
              label: 'Telegram Channel',
              color: Colors.blue,
              onTap: () => _launchUrl('https://t.me/raga_downloader'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color foreground;
  final Color background;

  const _HeroChip({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.foreground,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      elevation: 0,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: foreground, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SocialButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            Icon(
              Icons.open_in_new_rounded,
              color: scheme.onSurfaceVariant,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  final Widget child;

  const _Glass({required this.child});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: color.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.outline.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: color.shadow.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}
