import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shimmer/shimmer.dart';

import '../../logic/downloader_service.dart';
import '../controllers/downloader_controller.dart';
import '../utils/download_fly_animation.dart';
import '../utils/navigation_helper.dart';
import '../utils/snackbar_helper.dart';
import 'image_grid.dart';

class DirectImageCard extends StatefulWidget {
  final DownloaderController controller;
  final String? galleryTitle;

  const DirectImageCard({
    super.key,
    required this.controller,
    this.galleryTitle,
  });

  @override
  State<DirectImageCard> createState() => _DirectImageCardState();
}

class _DirectImageCardState extends State<DirectImageCard> {
  ImageStream? _imageStream;
  ImageStreamListener? _streamListener;
  String? _resolution;
  String? _resolvedUrl;

  @override
  void initState() {
    super.initState();
    _resolveDimensions();
  }

  @override
  void didUpdateWidget(covariant DirectImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentUrl = widget.controller.imageUrls.isNotEmpty
        ? widget.controller.imageUrls.first.originalUrl
        : null;
    if (currentUrl != _resolvedUrl) {
      _resolution = null;
      _resolveDimensions();
    }
  }

  @override
  void dispose() {
    _removeStreamListener();
    super.dispose();
  }

  void _removeStreamListener() {
    if (_imageStream != null && _streamListener != null) {
      _imageStream!.removeListener(_streamListener!);
    }
    _imageStream = null;
    _streamListener = null;
  }

  void _resolveDimensions() {
    _removeStreamListener();
    if (widget.controller.imageUrls.isEmpty) return;

    final imageUrl = widget.controller.imageUrls.first.originalUrl;
    _resolvedUrl = imageUrl;

    final provider = CachedNetworkImageProvider(imageUrl);
    final stream = provider.resolve(const ImageConfiguration());
    final listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        if (!mounted) return;
        final width = info.image.width;
        final height = info.image.height;
        if (width > 0 && height > 0) {
          setState(() {
            _resolution = '$width × $height';
          });
        }
      },
      onError: (_, _) {},
    );

    _imageStream = stream;
    _streamListener = listener;
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (controller.imageUrls.isEmpty) return const SizedBox.shrink();

    final imageData = controller.imageUrls.first;
    final meta = controller.directImageMetadata;
    final theme = Theme.of(context);
    final color = theme.colorScheme;

    final fileName = meta?.fileName ??
        controller.downloaderService.deriveDirectImageTitle(imageData.originalUrl);
    final fileSize = meta?.formattedSize ?? 'Unknown';
    final format = meta?.format ?? 'IMAGE';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Card(
        elevation: 0,
        color: color.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: color.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: () {
                FocusManager.instance.primaryFocus?.unfocus();
                Navigator.push(
                  context,
                  NavigationHelper.createModernPageRoute(
                    FullImagePage(
                      imageUrls: controller.imageUrls,
                      initialIndex: 0,
                      downloaderService: controller.downloaderService,
                    ),
                  ),
                );
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: 200,
                  maxHeight: 340,
                ),
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    Hero(
                      tag: imageData.originalUrl,
                      child: CachedNetworkImage(
                        imageUrl: imageData.thumbnailUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 800,
                        fadeInDuration: const Duration(milliseconds: 150),
                        placeholder: (context, url) => Shimmer.fromColors(
                          baseColor: color.surfaceContainerHighest.withValues(
                            alpha: 0.3,
                          ),
                          highlightColor: color.surface,
                          child: Container(
                            height: 240,
                            color: color.surfaceContainerHighest,
                          ),
                        ),
                        errorWidget: (context, url, error) => Container(
                          height: 200,
                          color: color.errorContainer.withValues(alpha: 0.15),
                          child: Icon(
                            Icons.broken_image_rounded,
                            size: 40,
                            color: color.error,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.fullscreen_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Tap to Preview',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _MetadataChip(
                        icon: Icons.image_outlined,
                        label: format,
                      ),
                      _MetadataChip(
                        icon: Icons.storage_rounded,
                        label: fileSize,
                      ),
                      if (_resolution != null)
                        _MetadataChip(
                          icon: Icons.aspect_ratio_rounded,
                          label: _resolution!,
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: controller.isDownloading
                              ? null
                              : () {
                                  HapticFeedback.mediumImpact();
                                  controller.downloadAllImages(
                                    galleryTitle: widget.galleryTitle,
                                    onResult: (success, message) {
                                      if (success && context.mounted) {
                                        DownloadFlyAnimation.play(
                                          context,
                                          count: 1,
                                        );
                                      }
                                      SnackbarHelper.showModernSnackBar(
                                        context: context,
                                        message: message,
                                        icon: success
                                            ? Icons.download_for_offline_rounded
                                            : Icons.error_rounded,
                                        isError: !success,
                                      );
                                    },
                                  );
                                },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: Text(
                            controller.isDownloading
                                ? 'Downloading...'
                                : 'Download Image',
                          ),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: imageData.originalUrl),
                          );
                          SnackbarHelper.showModernSnackBar(
                            context: context,
                            message: 'Image link copied to clipboard',
                            icon: Icons.content_copy_rounded,
                          );
                        },
                        icon: const Icon(Icons.content_copy_rounded, size: 18),
                        label: const Text('Copy Link'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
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
}

class _MetadataChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetadataChip({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: color.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
