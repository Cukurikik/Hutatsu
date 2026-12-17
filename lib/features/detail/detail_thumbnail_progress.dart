// Thumbnail resume/progress bar shared by detail rows and TV cards.
// Extracted from detail_sheets.dart (god-file split round 2); behaviour unchanged.

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class ThumbnailProgressBar extends StatelessWidget {
  const ThumbnailProgressBar({super.key, required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 4,
      child: Stack(
        children: [
          const ColoredBox(color: Color(0x80000000), child: SizedBox.expand()),
          FractionallySizedBox(
            widthFactor: fraction,
            alignment: AlignmentDirectional.centerStart,
            child: ColoredBox(color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}
