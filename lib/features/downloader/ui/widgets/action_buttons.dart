import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/downloader_controller.dart';
import '../utils/download_fly_animation.dart';
import '../utils/snackbar_helper.dart';

class ActionButtons extends StatelessWidget {
  final DownloaderController controller;
  final String? galleryTitle;

  const ActionButtons({
    super.key,
    required this.controller,
    this.galleryTitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed:
                    (controller.isLoading || controller.isDownloading || controller.mainFolderName.isEmpty)
                        ? null
                        : () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          final url = controller.urlController.text.trim();
                          if (url.isEmpty) {
                            SnackbarHelper.showModernSnackBar(
                              context: context,
                              message: 'Please enter a URL',
                              icon: Icons.warning_rounded,
                              isError: true,
                            );
                            return;
                          }
                          if (!controller.downloaderService.isValidUrl(url)) {
                            SnackbarHelper.showModernSnackBar(
                              context: context,
                              message: 'Invalid URL: Must be a valid http or https URL',
                              icon: Icons.error_rounded,
                              isError: true,
                            );
                            return;
                          }
                          HapticFeedback.mediumImpact();
                          controller.processGallery(
                            baseUrl: url,
                            galleryTitle: galleryTitle,
                            context: context,
                            showSnackBar: (msg, icon, {isError = false}) {
                              SnackbarHelper.showModernSnackBar(
                                context: context,
                                message: msg,
                                icon: icon,
                                isError: isError,
                              );
                            },
                          );
                        },
                icon: const Icon(Icons.search_rounded, size: 18),
                label: const Text('Fetch Images'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed:
                    (controller.isLoading ||
                            controller.isDownloading ||
                            (controller.filteredImages.isEmpty &&
                                controller.selectedUrls.isEmpty) ||
                            controller.mainFolderName.isEmpty)
                        ? null
                        : () {
                          HapticFeedback.mediumImpact();
                          final countToDownload =
                              controller.selectedUrls.isNotEmpty
                                  ? controller.selectedUrls.length
                                  : controller.filteredImages.length;
                          controller.downloadAllImages(
                            galleryTitle: galleryTitle,
                            onResult: (success, message) {
                              if (success && context.mounted) {
                                DownloadFlyAnimation.play(
                                  context,
                                  count: countToDownload,
                                );
                              }
                              SnackbarHelper.showModernSnackBar(
                                context: context,
                                message: message,
                                icon: success ? Icons.download_for_offline_rounded : Icons.error_rounded,
                                isError: !success,
                              );
                            },
                          );
                        },
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  controller.selectedUrls.isNotEmpty
                      ? 'Download Selected (${controller.selectedUrls.length})'
                      : 'Download All (${controller.filteredImages.length})',
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: color.secondary,
                  foregroundColor: color.onSecondary,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => controller.clearAll(
              onClearCompleted: () {
                SnackbarHelper.showModernSnackBar(
                  context: context,
                  message: 'All fields and images cleared',
                  icon: Icons.delete_sweep_rounded,
                );
              },
            ),
            icon: const Icon(Icons.delete_sweep_rounded, size: 18),
            label: const Text('Clear All'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
