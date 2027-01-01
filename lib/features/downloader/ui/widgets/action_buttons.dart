import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/downloader_controller.dart';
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
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            onPressed:
                (controller.isLoading ||
                        controller.isDownloading ||
                        controller.mainFolderName.isEmpty)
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
                            message:
                                'Invalid URL: Must be a valid http or https URL',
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
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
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
              padding: const EdgeInsets.symmetric(vertical: 12),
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
