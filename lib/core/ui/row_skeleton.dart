import 'package:flutter/material.dart';

import 'skeleton.dart';

/// Loading placeholder shaped like a ContentRow (T5: shared skeleton
/// material from skeleton.dart — one pulse, reduced-motion aware,
/// localised loading semantics). The item row is clipped so it never
/// overflows its container.
class RowSkeleton extends StatelessWidget {
  const RowSkeleton({super.key, this.itemWidth = 124, this.itemHeight = 210});

  final double itemWidth;
  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      builder: (context, shimmerColor) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header strip — mimics the title/overline area. Padding matches
          // ContentRow's own header so real rows don't jump when a skeleton
          // is replaced by loaded content.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
            child: SkeletonBox(
              color: shimmerColor,
              width: 120,
              height: 16,
              radius: 6,
            ),
          ),
          // Horizontal non-scrolling list of skeleton cells — lays out off
          // the right edge without a RenderFlex overflow assertion.
          SizedBox(
            height: itemHeight,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsetsDirectional.only(start: 16),
              itemCount: 5,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: SkeletonBox(
                  color: shimmerColor,
                  width: itemWidth,
                  height: itemHeight,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
