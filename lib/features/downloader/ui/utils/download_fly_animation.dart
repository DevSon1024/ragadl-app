import 'package:flutter/material.dart';

/// Plays a short parabolic fly-to-Downloads-tab animation when downloads start.
class DownloadFlyAnimation {
  static final GlobalKey downloadsTabKey = GlobalKey();

  static void play(
    BuildContext context, {
    required int count,
    GlobalKey? sourceKey,
  }) {
    if (count <= 0) return;

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    final targetBox =
        downloadsTabKey.currentContext?.findRenderObject() as RenderBox?;
    if (targetBox == null || !targetBox.hasSize) return;

    final targetCenter = targetBox.localToGlobal(
      targetBox.size.center(Offset.zero),
    );

    final sourceBox =
        sourceKey?.currentContext?.findRenderObject() as RenderBox?;
    final screenSize = MediaQuery.sizeOf(context);
    final startCenter =
        (sourceBox != null && sourceBox.hasSize)
            ? sourceBox.localToGlobal(sourceBox.size.center(Offset.zero))
            : Offset(screenSize.width * 0.5, screenSize.height * 0.55);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        return _FlyBadgeOverlay(
          start: startCenter,
          end: targetCenter,
          count: count,
          onComplete: () => entry.remove(),
        );
      },
    );

    overlay.insert(entry);
  }
}

class _FlyBadgeOverlay extends StatefulWidget {
  final Offset start;
  final Offset end;
  final int count;
  final VoidCallback onComplete;

  const _FlyBadgeOverlay({
    required this.start,
    required this.end,
    required this.count,
    required this.onComplete,
  });

  @override
  State<_FlyBadgeOverlay> createState() => _FlyBadgeOverlayState();
}

class _FlyBadgeOverlayState extends State<_FlyBadgeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
    _controller.forward().whenComplete(() {
      if (mounted) {
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _progress,
        builder: (context, child) {
          final t = _progress.value;
          final dx = widget.start.dx + (widget.end.dx - widget.start.dx) * t;
          // Parabolic arc upward before landing on the Downloads tab
          final arc = -70.0 * (4 * t * (1 - t));
          final dy =
              widget.start.dy + (widget.end.dy - widget.start.dy) * t + arc;
          final scale = t < 0.7 ? 1.0 + 0.12 * (1 - t) : 1.0 - (t - 0.7) * 1.4;
          final opacity = t < 0.8 ? 1.0 : (1.0 - (t - 0.8) / 0.2).clamp(0.0, 1.0);

          return Stack(
            children: [
              Positioned(
                left: dx - 28,
                top: dy - 16,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: Material(
                      color: color.primary,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.download_rounded,
                              size: 16,
                              color: color.onPrimary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '+${widget.count}',
                              style: TextStyle(
                                color: color.onPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
