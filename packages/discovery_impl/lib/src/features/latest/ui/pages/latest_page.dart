import 'package:flutter/material.dart';
import '../../core/controllers/latest_controller.dart';
import '../widgets/latest_carousel.dart';
import '../widgets/latest_grid.dart';
import '../widgets/shimmer_view.dart';

class LatestPage extends StatefulWidget {
  final String title;
  final String endpointUrl;
  final String sectionTitle;
  final String actionLabel;
  final bool showActionButton;
  final bool showAppBar;

  const LatestPage({
    super.key,
    required this.title,
    required this.endpointUrl,
    required this.sectionTitle,
    this.actionLabel = 'Show Galleries',
    this.showActionButton = true,
    this.showAppBar = true,
  });

  @override
  State<LatestPage> createState() => _LatestPageState();
}

class _LatestPageState extends State<LatestPage>
    with AutomaticKeepAliveClientMixin {
  final LatestController _controller = LatestController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _controller.initialize(widget.endpointUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final color = theme.colorScheme;

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final Widget bodyWidget;
        if (_controller.isLoading && _controller.items.isEmpty) {
          bodyWidget = ShimmerView(
            title: widget.title,
            showAppBar: widget.showAppBar,
          );
        } else if (_controller.errorMessage != null &&
            _controller.items.isEmpty) {
          bodyWidget = Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 48,
                    color: color.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Unable to load ${widget.title.toLowerCase()}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _controller.refresh(widget.endpointUrl),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        } else {
          bodyWidget = RefreshIndicator(
            onRefresh: () => _controller.refresh(widget.endpointUrl),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                if (widget.showAppBar)
                  SliverAppBar(
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    backgroundColor:
                        color.primaryContainer.withValues(alpha: 0.25),
                    surfaceTintColor: Colors.transparent,
                    title: Text(
                      widget.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    floating: true,
                    snap: true,
                  ),
                if (_controller.items.isNotEmpty)
                  SliverToBoxAdapter(
                    child: LatestCarousel(
                      items: _controller.items,
                      onTap: (index) =>
                          _controller.fetchCelebrityName(context, index),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Row(
                      children: [
                        Text(
                          widget.sectionTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        if (_controller.items.isNotEmpty)
                          Text(
                            '${_controller.items.length} items',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: color.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                LatestGrid(
                  items: _controller.items,
                  loadingProfileLinks: _controller.loadingProfileLinks,
                  favoriteUrls: _controller.favoriteUrls,
                  onTap: (index) =>
                      _controller.fetchCelebrityName(context, index),
                  onActionPressed: (index) =>
                      _controller.fetchAndNavigateToProfile(context, index),
                  onFavoriteTap: (index) =>
                      _controller.toggleFavorite(context, index),
                  actionLabel: widget.actionLabel,
                  showActionButton: widget.showActionButton,
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 110)),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: Colors.transparent,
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
            child: bodyWidget,
          ),
        );
      },
    );
  }
}
