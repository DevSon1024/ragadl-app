import 'dart:async';

import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/material.dart';

import 'src/core/services/github_data_sync_service.dart';
import 'src/discovery_runtime.dart';
import 'src/features/celebrity_list/ui/pages/celebrity_list_page.dart';
import 'src/features/gallery_links/logic/gallery_cache_service.dart';
import 'src/features/latest/core/services/latest_scraper_service.dart';
import 'src/features/latest/ui/pages/actor_page.dart';
import 'src/features/latest/ui/pages/actress_page.dart';
import 'src/features/latest/ui/pages/celebrity_page.dart';
import 'src/features/latest/ui/pages/events_page.dart';
import 'src/features/settings/ui/favourite_page.dart';
import 'src/features/settings/ui/update_database_page.dart';

export 'src/features/celebrity_list/ui/pages/celebrity_list_page.dart';
export 'src/features/gallery_links/ui/pages/gallery_links_page.dart';
export 'src/features/latest/ui/pages/actor_page.dart';
export 'src/features/latest/ui/pages/actress_page.dart';
export 'src/features/latest/ui/pages/celebrity_page.dart';
export 'src/features/latest/ui/pages/events_page.dart';
export 'src/features/latest/ui/pages/latest_page.dart';
export 'src/features/settings/ui/favourite_page.dart';
export 'src/features/settings/ui/update_database_page.dart';

/// Full discovery implementation of [DiscoveryFeatureEntry] with granular
/// feature-flag support via [DiscoveryFeatureConfig].
class RealDiscoveryFeatureEntry implements DiscoveryFeatureEntry {
  @override
  final DiscoveryFeatureConfig config;

  const RealDiscoveryFeatureEntry({
    this.config = const DiscoveryFeatureConfig.allEnabled(),
  });

  @override
  bool get isEnabled => config.hasAnyEnabled;

  @override
  Future<void> initialize() async {
    DiscoveryRuntime.configure(config: config);
    if (config.enableDatabaseSync) {
      unawaited(
        GithubDataSyncService.instance
            .checkForUpdatesAndSync()
            .catchError((_) => false),
      );
    }
  }

  @override
  Widget wrapApp(Widget child) => child;

  @override
  List<DiscoveryNavTab> buildNavigationTabs(DiscoveryHostBridge host) {
    DiscoveryRuntime.configure(config: config, host: host);
    final tabs = <DiscoveryNavTab>[];

    if (config.enableCelebrities) {
      tabs.add(
        DiscoveryNavTab(
          id: 'celebrities',
          label: 'Celebrity',
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
          builder: (_) => const CelebrityListPage(),
        ),
      );
    }

    if (config.enableLatestFeed) {
      tabs.add(
        DiscoveryNavTab(
          id: 'latest',
          label: 'Latest',
          icon: Icons.auto_awesome_outlined,
          selectedIcon: Icons.auto_awesome_rounded,
          builder: (_) => const _LatestHubPage(),
        ),
      );
    }

    return tabs;
  }

  @override
  List<Widget> buildSettingsTiles(
    BuildContext context,
    DiscoveryHostBridge host,
  ) {
    DiscoveryRuntime.configure(config: config, host: host);
    final theme = Theme.of(context);
    final tiles = <Widget>[];

    if (config.enableFavorites) {
      tiles.add(
        ListTile(
          leading: Icon(
            Icons.favorite_rounded,
            color: theme.colorScheme.primary,
          ),
          title: const Text('Favorites'),
          subtitle: Text(
            'Saved celebrity profiles and galleries',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FavouritePage()),
            );
          },
        ),
      );
    }

    if (config.enableDatabaseSync) {
      tiles.add(
        ListTile(
          leading: Icon(
            Icons.update_rounded,
            color: theme.colorScheme.primary,
          ),
          title: const Text('Update Database'),
          subtitle: Text(
            'Fetch latest celebrity dataset from GitHub',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const UpdateDatabasePage()),
            );
          },
        ),
      );
    }

    return tiles;
  }

  @override
  Future<void> clearCaches() async {
    LatestScraperService.clearCache();
    await GalleryCacheService.instance.clearCaches();
  }

  @override
  Future<int> getCacheSizeBytes() async {
    return GalleryCacheService.instance.getCacheSizeBytes();
  }

  @override
  void dispose() {}
}

class _LatestHubPage extends StatelessWidget {
  const _LatestHubPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: color.primaryContainer.withValues(alpha: 0.25),
          surfaceTintColor: Colors.transparent,
          title: Text(
            'Latest Updates',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            labelStyle: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            tabs: const [
              Tab(text: 'Celebrities'),
              Tab(text: 'Actresses'),
              Tab(text: 'Actors'),
              Tab(text: 'Events'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            LatestCelebrityPage(showAppBar: false),
            ActressPage(showAppBar: false),
            ActorPage(showAppBar: false),
            LatestEventsPage(showAppBar: false),
          ],
        ),
      ),
    );
  }
}
