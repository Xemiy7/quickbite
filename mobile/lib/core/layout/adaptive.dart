import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Window size classes, following Material 3's breakpoints: phones are compact, tablets and small
/// desktop windows are medium, large tablets and desktop windows are expanded.
enum WindowClass { compact, medium, expanded }

abstract final class QbLayout {
  static const mediumMin = 600.0;
  static const expandedMin = 1000.0;

  /// Forms, carts, order details: one comfortable column.
  static const readable = 680.0;

  /// Browsing surfaces (feeds, menus, search) that switch to a grid on wide screens.
  static const browse = 1180.0;

  /// Target width of one card column in a grid.
  static const gridColumn = 340.0;
}

extension AdaptiveContext on BuildContext {
  double get windowWidth => MediaQuery.sizeOf(this).width;

  WindowClass get windowClass {
    final w = windowWidth;
    if (w >= QbLayout.expandedMin) return WindowClass.expanded;
    if (w >= QbLayout.mediumMin) return WindowClass.medium;
    return WindowClass.compact;
  }

  /// [base] plus enough horizontal padding to centre content no wider than [maxWidth].
  ///
  /// Padding (rather than a narrower scroll view) keeps the whole window scrollable with a mouse
  /// wheel or trackpad, and keeps the scrollbar at the window edge.
  EdgeInsets centered(EdgeInsets base, {double maxWidth = QbLayout.readable}) {
    final side = math.max(0.0, (windowWidth - maxWidth) / 2);
    return base.copyWith(left: base.left + side, right: base.right + side);
  }

  /// How many card columns fit in a browsing surface (1 on phones).
  int get gridColumns {
    final usable = math.min(windowWidth, QbLayout.browse);
    return math.max(1, (usable / QbLayout.gridColumn).floor());
  }
}

/// Centres [child] and caps its width. Used for bottom action bars and dialogs on wide screens.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child, this.maxWidth = QbLayout.readable});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Lays [children] out in rows of [columns], each cell sharing the row's width. Cells keep their
/// natural height, so cards of different heights never get clipped or stretched.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.columns,
    required this.children,
    this.spacing = 16,
    this.runSpacing = 16,
  });

  final int columns;
  final List<Widget> children;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    if (columns <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) SizedBox(height: runSpacing),
            child,
          ],
        ],
      );
    }
    final rows = <Widget>[];
    for (var start = 0; start < children.length; start += columns) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: runSpacing));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) SizedBox(width: spacing),
              Expanded(
                child: start + c < children.length ? children[start + c] : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// Centres a group of slivers at [maxWidth] inside a full-width [CustomScrollView], so the whole
/// window stays scrollable while the content keeps a comfortable measure.
class SliverCentered extends StatelessWidget {
  const SliverCentered({super.key, required this.slivers, this.maxWidth = QbLayout.readable});

  final List<Widget> slivers;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final side = math.max(0.0, (context.windowWidth - maxWidth) / 2);
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: side),
      sliver: SliverMainAxisGroup(slivers: slivers),
    );
  }
}
