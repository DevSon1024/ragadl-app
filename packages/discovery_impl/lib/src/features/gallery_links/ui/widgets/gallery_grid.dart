import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ragadl_shared/ragadl_shared.dart';
import '../viewmodel/gallery_links_view_model.dart';
import 'gallery_card.dart';

class GalleryGrid extends ConsumerWidget {
  final GalleryLinksState state;
  final GalleryLinksParam param;
  final Function(String url, String title) onTapCard;
  final void Function(int index) onRetrySlot;

  const GalleryGrid({
    super.key,
    required this.state,
    required this.param,
    required this.onTapCard,
    required this.onRetrySlot,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = state.pageSlots;

    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: calculateGridColumns(context),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.75,
      ),
      itemCount: slots.length,
      itemBuilder: (context, index) {
        final slot = slots[index];
        final item = slot.item;

        return _buildAnimatedItem(
          keyId: slot.url,
          index: index,
          child: GalleryCard(
            url: slot.url,
            item: item,
            status: slot.status,
            errorMessage: slot.errorMessage,
            isFavorite: state.favoriteUrls.contains(slot.url),
            onTap: item != null ? () => onTapCard(item.url, item.title) : () {},
            onLongPress: item != null
                ? () => ref
                    .read(galleryLinksViewModelProvider(param).notifier)
                    .toggleGalleryFavorite(item)
                : () {},
            onToggleFavorite: item != null
                ? () => ref
                    .read(galleryLinksViewModelProvider(param).notifier)
                    .toggleGalleryFavorite(item)
                : () {},
            onRetry: slot.status == GallerySlotStatus.failed
                ? () => onRetrySlot(index)
                : null,
            onOpenDirect: slot.status == GallerySlotStatus.failed
                ? () => onTapCard(slot.url, param.celebrityName)
                : null,
          ),
        );
      },
    );
  }

  Widget _buildAnimatedItem({
    required Widget child,
    required String keyId,
    required int index,
  }) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(keyId),
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 220 + (index * 30).clamp(0, 300)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: Opacity(opacity: value, child: child),
        );
      },
      child: child,
    );
  }
}
