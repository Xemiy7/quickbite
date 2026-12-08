import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion.dart';
import '../theme/tokens.dart';

/// A horizontal row of choice chips whose selected background glides from one chip to the next
/// instead of blinking. With reduced motion the indicator jumps.
class GlidingChips extends StatefulWidget {
  const GlidingChips({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.semanticsLabel,
    this.padding = const EdgeInsets.symmetric(horizontal: QbSpace.page),
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final String? semanticsLabel;
  final EdgeInsets padding;

  @override
  State<GlidingChips> createState() => _GlidingChipsState();
}

class _GlidingChipsState extends State<GlidingChips> {
  final _rowKey = GlobalKey();
  final _scroll = ScrollController();
  List<GlobalKey> _keys = [];
  Rect? _indicator;

  @override
  void initState() {
    super.initState();
    _syncKeys();
    _measureAfterLayout();
  }

  @override
  void didUpdateWidget(GlidingChips old) {
    super.didUpdateWidget(old);
    if (old.labels.length != widget.labels.length) _syncKeys();
    if (old.selected != widget.selected || old.labels.length != widget.labels.length) _measureAfterLayout();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls only this row (never the page around it) so the selected chip sits near the centre.
  void _centre(Rect chip) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target = (widget.padding.left + chip.center.dx - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 1) return;
    final duration = context.motion(QbDurations.standard);
    if (duration == Duration.zero) {
      _scroll.jumpTo(target);
    } else {
      unawaited(_scroll.animateTo(target, duration: duration, curve: QbCurves.standard));
    }
  }

  void _syncKeys() => _keys = List.generate(widget.labels.length, (_) => GlobalKey());

  void _measureAfterLayout() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.selected < 0 || widget.selected >= _keys.length) return;
      final row = _rowKey.currentContext?.findRenderObject() as RenderBox?;
      final chip = _keys[widget.selected].currentContext?.findRenderObject() as RenderBox?;
      if (row == null || chip == null || !row.hasSize || !chip.hasSize) return;
      final offset = chip.localToGlobal(Offset.zero, ancestor: row);
      final rect = offset & chip.size;
      if (rect != _indicator) setState(() => _indicator = rect);
      _centre(rect);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.labelLarge!;
    final indicator = _indicator;
    return Semantics(
      label: widget.semanticsLabel,
      container: true,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: widget.padding,
        child: Stack(
          key: _rowKey,
          children: [
            if (indicator != null)
              AnimatedPositioned(
                duration: context.motion(QbDurations.standard),
                curve: QbCurves.emphasized,
                left: indicator.left,
                top: indicator.top,
                width: indicator.width,
                height: indicator.height,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: QbColors.charcoal,
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                  ),
                ),
              ),
            Row(
              children: [
                for (var i = 0; i < widget.labels.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      right: i == widget.labels.length - 1 ? 0 : QbSpace.sm,
                    ),
                    child: _Chip(
                      key: _keys[i],
                      label: widget.labels[i],
                      selected: i == widget.selected,
                      // Before the first measurement, paint the selected chip itself so nothing flashes.
                      paintOwnBackground: indicator == null && i == widget.selected,
                      style: text,
                      onTap: () => widget.onSelected(i),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.selected,
    required this.paintOwnBackground,
    required this.style,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool paintOwnBackground;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: QbSpace.lg),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: paintOwnBackground ? QbColors.charcoal : null,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? Colors.transparent : QbColors.border,
              ),
            ),
            child: AnimatedDefaultTextStyle(
              duration: context.motion(QbDurations.quick),
              style: style.copyWith(
                color: selected ? QbColors.cream : QbColors.charcoal,
              ),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}
