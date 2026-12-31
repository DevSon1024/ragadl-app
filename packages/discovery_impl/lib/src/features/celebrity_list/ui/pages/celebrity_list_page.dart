import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ragadl_shared/ragadl_shared.dart';

import '../../../../discovery_runtime.dart';
import '../../../gallery_links/ui/pages/gallery_links_page.dart';
import '../../logic/celebrity_controller.dart';
import '../../logic/search_controller.dart';
import '../../../../shared/services/favorites_service.dart';
import '../animations/list_animations.dart';
import '../widgets/celebrity_list_view.dart';
import '../widgets/sort_menu.dart';
import '../widgets/loading_view.dart';
import '../widgets/empty_view.dart';

// Note: We avoid importing from downloader to keep dependencies clean, but if DownloadSelectedCallback is needed,
// make sure its typedef is imported where needed. Assuming it's defined elsewhere.
typedef DownloadSelectedCallback = void Function(String, String, dynamic);

class CelebrityListPage extends ConsumerStatefulWidget {
  final DownloadSelectedCallback? onDownloadSelected;

  const CelebrityListPage({super.key, this.onDownloadSelected});

  @override
  ConsumerState<CelebrityListPage> createState() => _CelebrityListPageState();
}

class _CelebrityListPageState extends ConsumerState<CelebrityListPage> {
  late final TextEditingController _searchController;
  late final StateController<String> _searchQueryNotifier;

  @override
  void initState() {
    super.initState();
    _searchQueryNotifier = ref.read(searchQueryProvider.notifier);
    _searchController = TextEditingController(
      text: ref.read(searchQueryProvider),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchQueryNotifier.state = '';
    });
    super.dispose();
  }

  void _showSnackBar(BuildContext context, String message, bool isPositive) {
    final color = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isPositive ? Icons.star_rounded : Icons.star_border_rounded,
              color: isPositive ? Colors.amber : color.onSurface,
              size: 20,
            ),
            const SizedBox(width: 12),
            Text(message, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor:
            isPositive
                ? Colors.amber.withValues(alpha: 0.9)
                : color.inverseSurface,
        duration: const Duration(milliseconds: 2000),
      ),
    );
  }

  PageRoute _createPageRoute(Widget page) {
    return PageRouteBuilder(
      pageBuilder: (context, anim, _) => page,
      transitionDuration: const Duration(milliseconds: 300),
      transitionsBuilder: (context, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        final offset = Tween(
          begin: const Offset(0.0, 0.05),
          end: Offset.zero,
        ).animate(curved);
        final fade = Tween(begin: 0.0, end: 1.0).animate(curved);
        return SlideTransition(
          position: offset,
          child: FadeTransition(opacity: fade, child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: color.primaryContainer.withValues(alpha: 0.25),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Celebrity Profiles',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
        ),
        actions: const [SortMenu()],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: CommonSearchBar(
            controller: _searchController,
            hintText: 'Search Celebrities...',
            isAppBarStyle: true,
            onChanged: (val) {
              ref.read(searchQueryProvider.notifier).state = val;
            },
          ),
        ),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.primaryContainer.withValues(alpha: 0.25),
              color.surface,
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: _buildContent(context, ref),
      ),
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref) {
    final celebrityState = ref.watch(celebrityListProvider);
    final searchResults = ref.watch(searchProvider);
    final query = ref.watch(searchQueryProvider);

    return celebrityState.when(
      loading: () => const LoadingView(message: 'Loading celebrities...'),
      error: (err, stack) => CommonErrorView(
        error: 'Failed to load celebrities. Please try again.',
        onRetry: () => ref.read(celebrityListProvider.notifier).retry(),
      ),
      data: (listState) {
        if (query.isNotEmpty) {
          return searchResults.when(
            loading: () => const LoadingView(message: 'Searching...'),
            error: (err, stack) => const EmptyView(
              title: 'No results found',
              message: 'Try a different name.',
            ),
            data: (results) {
              if (results.isEmpty) {
                return const EmptyView(
                  title: 'No results found',
                  message: 'Try a different name.',
                );
              }
              return FadeSlideWrapper(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: results.length,
                  physics: const BouncingScrollPhysics(),
                  separatorBuilder:
                      (context, index) => Divider(
                        color: Theme.of(
                          context,
                        ).colorScheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                  itemBuilder: (context, index) {
                    final celeb = results[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primaryContainer.withValues(alpha: 0.3),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.search_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        celeb.name,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      trailing: Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onTap: () {
                        if (DiscoveryRuntime.config.enableGalleryBrowser) {
                          Navigator.push(
                            context,
                            _createPageRoute(
                              GalleryLinksPage(
                                celebrityName: celeb.name,
                                profileUrl: celeb.url,
                                onDownloadSelected: widget.onDownloadSelected,
                              ),
                            ),
                          );
                        } else {
                          DiscoveryRuntime.openUrlInDownloader(
                            context,
                            celeb.url,
                            title: celeb.name,
                            folder: celeb.name,
                          );
                        }
                      },
                    );
                  },
                ),
              );
            },
          );
        }

        if (listState.items.isEmpty) {
          return const EmptyView(
            title: 'No celebrities found',
            message: 'Try adjusting your search or filter options.',
          );
        }

        final favorites = ref.watch(favoritesProvider);

        return FadeSlideWrapper(
          child: CelebrityListView(
            items: listState.items,
            hasMore: listState.hasMore,
            isFetching: listState.isFetchingNextPage,
            onLoadMore: () => ref.read(celebrityListProvider.notifier).fetchNextPage(),
            isFavorite:
                DiscoveryRuntime.config.enableFavorites
                    ? (url) => favorites.contains(url)
                    : (_) => false,
            onFavoriteToggle:
                DiscoveryRuntime.config.enableFavorites
                    ? (name, url) async {
                      HapticFeedback.mediumImpact();
                      final isPositive = await ref
                          .read(favoritesProvider.notifier)
                          .toggleFavorite(name, url);
                      if (context.mounted) {
                        _showSnackBar(
                          context,
                          isPositive
                              ? '$name added to favorites'
                              : '$name removed from favorites',
                          isPositive,
                        );
                      }
                    }
                    : (_, _) {},
            onTap: (celeb) {
              if (DiscoveryRuntime.config.enableGalleryBrowser) {
                Navigator.push(
                  context,
                  _createPageRoute(
                    GalleryLinksPage(
                      celebrityName: celeb.name,
                      profileUrl: celeb.url,
                      onDownloadSelected: widget.onDownloadSelected,
                    ),
                  ),
                );
              } else {
                DiscoveryRuntime.openUrlInDownloader(
                  context,
                  celeb.url,
                  title: celeb.name,
                  folder: celeb.name,
                );
              }
            },
          ),
        );
      },
    );
  }
}
