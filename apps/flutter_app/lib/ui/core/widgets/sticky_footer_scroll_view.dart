import 'package:flutter/material.dart';

import 'package:lpu_notes/ui/core/widgets/app_footer.dart';

/// Scroll container that centers constrained page content and keeps [AppFooter]
/// full-bleed at the bottom edge of the viewport even on short pages.
class StickyFooterScrollView extends StatelessWidget {
  const StickyFooterScrollView({
    super.key,
    required this.children,
    this.maxWidth = 1080,
    this.topPadding = 18,
    this.bottomGap,
    this.onRefresh,
  });

  final List<Widget> children;
  final double maxWidth;
  final double topPadding;
  final double? bottomGap;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final horizontalPadding = availableWidth < 600 ? 16.0 : 24.0;
        final resolvedBottomGap =
            bottomGap ?? (availableWidth >= 760 ? 84.0 : 52.0);

        final scrollView = CustomScrollView(
          physics:
              onRefresh != null ? const AlwaysScrollableScrollPhysics() : null,
          slivers: [
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      topPadding,
                      horizontalPadding,
                      resolvedBottomGap,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AppFooter(availableWidth: availableWidth),
              ),
            ),
          ],
        );

        if (onRefresh != null) {
          return RefreshIndicator(
            onRefresh: onRefresh!,
            child: scrollView,
          );
        }
        return scrollView;
      },
    );
  }
}
