import 'dart:io';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:discovery_api/discovery_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ragadl_shared/ragadl_shared.dart';
import 'package:window_manager/window_manager.dart';

import 'core/discovery/discovery_feature_scope.dart';
import 'core/discovery/host_gallery_parser.dart';
import 'core/permissions.dart';
import 'core/services/notification_controller.dart';
import 'features/download_manager/download_manager_page.dart';
import 'features/downloader/ui/pages/ragadl_page.dart';
import 'features/downloader/ui/utils/download_fly_animation.dart';
import 'features/history/ui/history_page.dart';
import 'features/settings/logic/settings_service.dart';
import 'features/settings/logic/terms_acceptance_provider.dart';
import 'features/settings/ui/settings_page.dart';
import 'features/settings/ui/terms_of_use_dialog.dart';

final themeNotifierProvider = ChangeNotifierProvider<ThemeNotifier>((ref) {
  return ThemeNotifier();
});

Future<void> bootstrapRagaDlApp({
  required DiscoveryFeatureEntry discoveryFeature,
}) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Increase ImageCache size
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      500 * 1024 * 1024; // 500 MB
  PaintingBinding.instance.imageCache.maximumSize = 2000; // 2000 images

  await AwesomeNotifications().initialize(null, [
    NotificationChannel(
      channelKey: 'download_channel',
      channelName: 'Download Notifications',
      channelDescription: 'Notifications for download status',
      defaultColor: Colors.green,
      ledColor: Colors.white,
      importance: NotificationImportance.High,
      channelShowBadge: true,
    ),
  ], debug: true);

  AwesomeNotifications().setListeners(
    onActionReceivedMethod: NotificationController.onActionReceivedMethod,
  );

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    WindowManager.instance.setMinimumSize(const Size(800, 600));
    WindowManager.instance.setTitle('RagaDL');
  }

  await discoveryFeature.initialize();

  runApp(
    ProviderScope(
      child: discoveryFeature.wrapApp(
        DiscoveryFeatureScope(
          entry: discoveryFeature,
          child: const MyApp(),
        ),
      ),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeNotifier = ref.watch(themeNotifierProvider);
    final settings = ref.watch(settingsServiceProvider);
    return MaterialApp(
      title: 'RagaDL',
      theme: themeNotifier.getThemeData(),
      darkTheme: themeNotifier.getThemeData(
        isDark: true,
        amoledBlack: settings.amoledBlack,
      ),
      themeMode: themeNotifier.themeMode,
      home: const MainScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with TickerProviderStateMixin
    implements DiscoveryHostBridge {
  bool _termsDialogShowing = false;
  int _selectedIndex = 0;
  late PageController _pageController;
  late AnimationController _navAnimationController;
  late Animation<double> _navSlideAnimation;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final termsState = ref.read(termsAcceptanceProvider);
      termsState.whenOrNull(
        data: (accepted) {
          if (accepted) {
            PermissionHandler.requestFirstRunPermissions(context);
          } else {
            _showTermsDialog();
          }
        },
      );
    });
  }

  void _showTermsDialog() {
    if (_termsDialogShowing) return;
    _termsDialogShowing = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return PopScope(
          canPop: false,
          child: TermsOfUseDialog(
            onAccept: () async {
              await ref.read(termsAcceptanceProvider.notifier).acceptTerms();
              if (context.mounted) {
                Navigator.of(context).pop();
              }
              _termsDialogShowing = false;
            },
          ),
        );
      },
    );
  }

  void _initializeControllers() {
    _pageController = PageController();

    _navAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _navSlideAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _navAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Start navigation animation
    _navAnimationController.forward();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _navAnimationController.dispose();
    super.dispose();
  }

  List<_ShellTab> _buildTabs(DiscoveryFeatureEntry discoveryFeature) {
    final discoveryTabs = discoveryFeature.isEnabled
        ? discoveryFeature
            .buildNavigationTabs(this)
            .map(
              (tab) => _ShellTab(
                id: tab.id,
                icon: tab.icon,
                activeIcon: tab.selectedIcon,
                label: tab.label,
                page: Builder(builder: tab.builder),
              ),
            )
            .toList()
        : const <_ShellTab>[];

    final coreTabs = <_ShellTab>[
      const _ShellTab(
        id: 'downloader',
        icon: Icons.download_for_offline_outlined,
        activeIcon: Icons.download_for_offline_rounded,
        label: 'Downloader',
        page: RagaDLPage(),
      ),
      const _ShellTab(
        id: 'downloads',
        icon: Icons.download_outlined,
        activeIcon: Icons.download_rounded,
        label: 'Downloads',
        page: DownloadManagerPage(),
        isDownloadsTab: true,
      ),
      const _ShellTab(
        id: 'history',
        icon: Icons.history_outlined,
        activeIcon: Icons.history_rounded,
        label: 'History',
        page: HistoryPage(),
      ),
      const _ShellTab(
        id: 'settings',
        icon: Icons.settings_outlined,
        activeIcon: Icons.settings_rounded,
        label: 'Settings',
        page: SettingsPage(),
      ),
    ];

    return [...discoveryTabs, ...coreTabs];
  }

  void _selectTabById(String id, List<_ShellTab> tabs) {
    final index = tabs.indexWhere((t) => t.id == id);
    if (index != -1) {
      _onNavItemTapped(index);
    }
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
    final discoveryFeature = DiscoveryFeatureScope.of(this.context);
    final tabs = _buildTabs(discoveryFeature);
    _selectTabById('downloader', tabs);

    if (url.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RagaDLPage(
            initialUrl: url,
            initialFolder: folder,
            galleryTitle: title,
          ),
        ),
      );
    }
  }

  @override
  void openSettings(BuildContext context) {
    final discoveryFeature = DiscoveryFeatureScope.of(this.context);
    final tabs = _buildTabs(discoveryFeature);
    _selectTabById('settings', tabs);
  }

  @override
  void openHistory(BuildContext context) {
    final discoveryFeature = DiscoveryFeatureScope.of(this.context);
    final tabs = _buildTabs(discoveryFeature);
    _selectTabById('history', tabs);
  }

  void _onNavItemTapped(int index) {
    if (_selectedIndex == index) return;

    // Haptic feedback for better UX
    HapticFeedback.lightImpact();

    setState(() {
      _selectedIndex = index;
    });

    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }

    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<bool>>(termsAcceptanceProvider, (previous, next) {
      next.whenOrNull(
        data: (accepted) {
          if (!accepted) {
            _showTermsDialog();
          } else {
            PermissionHandler.requestFirstRunPermissions(context);
          }
        },
      );
    });

    final discoveryFeature = DiscoveryFeatureScope.of(context);
    final tabs = _buildTabs(discoveryFeature);
    final clampedIndex = _selectedIndex.clamp(0, tabs.length - 1);
    if (clampedIndex != _selectedIndex) {
      _selectedIndex = clampedIndex;
    }

    final theme = Theme.of(context);

    return DiscoveryHostBridgeScope(
      bridge: this,
      child: Scaffold(
        extendBody: true,
        body: PageView(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          children: tabs.map((tab) => tab.page).toList(growable: false),
        ),
        bottomNavigationBar: AnimatedBuilder(
          animation: _navSlideAnimation,
          builder: (context, child) {
            final isCompact = tabs.length > 4;
            return Transform.translate(
              offset: Offset(0, (1 - _navSlideAnimation.value) * 100),
              child: Container(
                margin: EdgeInsets.symmetric(
                  horizontal: isCompact ? 10 : 16,
                  vertical: isCompact ? 12 : 16,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 1),
                  borderRadius: BorderRadius.circular(isCompact ? 22 : 24),
                  boxShadow: [
                    BoxShadow(
                      color: theme.shadowColor.withValues(alpha: 0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                  border: Border.all(
                    color: theme.colorScheme.outline.withValues(alpha: 0.1),
                    width: 1,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(isCompact ? 22 : 24),
                  child: SizedBox(
                    height: isCompact ? 68 : 80,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 4 : 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          for (int i = 0; i < tabs.length; i++)
                            _buildModernNavItem(
                              i,
                              tabs[i],
                              clampedIndex,
                              isCompact: isCompact,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildModernNavItem(
    int index,
    _ShellTab item,
    int selectedIndex, {
    bool isCompact = false,
  }) {
    final isSelected = selectedIndex == index;
    final theme = Theme.of(context);
    final iconSize = isCompact
        ? (isSelected ? 22.0 : 20.0)
        : (isSelected ? 26.0 : 24.0);

    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _onNavItemTapped(index),
            borderRadius: BorderRadius.circular(16),
            splashColor: theme.colorScheme.primary.withValues(alpha: 0.1),
            highlightColor: theme.colorScheme.primary.withValues(alpha: 0.05),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: isCompact ? 6 : 8,
                horizontal: isCompact ? 2 : 0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    key: item.isDownloadsTab
                        ? DownloadFlyAnimation.downloadsTabKey
                        : null,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    padding: isCompact
                        ? EdgeInsets.symmetric(
                            horizontal: isSelected ? 10 : 6,
                            vertical: 4,
                          )
                        : EdgeInsets.all(isSelected ? 8 : 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? theme.colorScheme.primary.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: item.isDownloadsTab
                        ? ListenableBuilder(
                            listenable: DownloadManager(),
                            builder: (context, _) {
                              final activeCount = DownloadManager()
                                  .activeDownloads
                                  .values
                                  .where(
                                    (t) =>
                                        t.status ==
                                            DownloadStatus.downloading ||
                                        t.status == DownloadStatus.queued ||
                                        t.status == DownloadStatus.scraping,
                                  )
                                  .length;
                              final icon = Icon(
                                isSelected ? item.activeIcon : item.icon,
                                size: iconSize,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface
                                        .withValues(alpha: 0.6),
                              );
                              if (activeCount == 0) return icon;
                              return Badge.count(
                                count: activeCount,
                                backgroundColor: theme.colorScheme.primary,
                                textColor: theme.colorScheme.onPrimary,
                                child: icon,
                              );
                            },
                          )
                        : Icon(
                            isSelected ? item.activeIcon : item.icon,
                            size: iconSize,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface
                                    .withValues(alpha: 0.6),
                          ),
                  ),
                  SizedBox(height: isCompact ? 2 : 4),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontSize: isCompact
                          ? (isSelected ? 10.5 : 10.0)
                          : (isSelected ? 12 : 11),
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface
                              .withValues(alpha: 0.6),
                    ),
                    child: isCompact
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              item.label,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          )
                        : Text(item.label),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShellTab {
  final String id;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final Widget page;
  final bool isDownloadsTab;

  const _ShellTab({
    required this.id,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.page,
    this.isDownloadsTab = false,
  });
}
