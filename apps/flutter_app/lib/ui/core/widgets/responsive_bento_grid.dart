import 'package:flutter/material.dart';

/// Responsive multi-column grid whose rows automatically expand to match
/// the tallest item, preventing clipping when users scale system font sizes.
class ResponsiveBentoGrid extends StatelessWidget {
  const ResponsiveBentoGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.maxItemWidth = 360,
    this.spacing = 12,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final double maxItemWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (itemCount == 0) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width <= 0
            ? 1
            : (width / maxItemWidth).ceil().clamp(1, 3);
        final rows = <Widget>[];

        for (var start = 0; start < itemCount; start += columns) {
          final rowChildren = <Widget>[];
          for (var col = 0; col < columns; col++) {
            final idx = start + col;
            if (col > 0) rowChildren.add(SizedBox(width: spacing));
            rowChildren.add(
              Expanded(
                child: idx < itemCount
                    ? itemBuilder(context, idx)
                    : const SizedBox.shrink(),
              ),
            );
          }

          if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rowChildren,
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}
