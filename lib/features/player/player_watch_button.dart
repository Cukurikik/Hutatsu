// God-file ronde 4: diekstrak jadi library terpisah, tanpa
// perubahan perilaku.
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/theme/app_text.dart';
import 'seek_preview.dart';

/// Shared portrait control so resolving and playing use the same chrome.
class WatchPlayerButton extends StatelessWidget {
  const WatchPlayerButton({
    super.key,
    required this.icon,
    required this.label,
    required this.size,
    required this.iconSize,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final double size;
  final double iconSize;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: !busy,
      enabled: onTap != null && !busy,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: AbsorbPointer(
          absorbing: busy,
          child: InkWell(
            onTap: busy ? null : onTap,
            child: SizedBox.square(
              dimension: size < 48 ? 48 : size,
              child: Center(
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Center(
                    child: busy
                        ? const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Icon(
                            icon,
                            size: iconSize,
                            color: onTap != null
                                ? Colors.white
                                : Colors.white30,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
/// Thumbnail + time shown above the thumb while scrubbing in portrait.
class ScrubBubble extends StatelessWidget {
  const ScrubBubble({super.key, required this.preview, required this.time});
  final SeekPreview? preview;
  final String time;

  @override
  Widget build(BuildContext context) {
    final p = preview;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (p != null)
          ValueListenableBuilder<Uint8List?>(
            valueListenable: p.frame,
            builder: (context, bytes, _) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 168,
                  height: 94,
                  color: Colors.black,
                  child: bytes == null
                      ? const SizedBox.shrink()
                      : Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                ),
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              time,
              style: AppText.caption.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
