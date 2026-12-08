import 'package:material_ui/material_ui.dart';

import '../format/money.dart';
import '../motion/motion.dart';
import '../motion/motion_widgets.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // No horizontal padding: the screen's own page padding lines the header up with its content.
    return Padding(
      padding: const EdgeInsets.only(top: QbSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: text.titleLarge),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: text.bodySmall?.copyWith(color: QbColors.muted),
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Small rounded label, e.g. "Busy", "Sold out", "Demo".
class Tag extends StatelessWidget {
  const Tag({
    super.key,
    required this.label,
    this.icon,
    this.background = QbColors.tangerineSoft,
    this.foreground = QbColors.charcoal,
  });

  const Tag.warning({super.key, required this.label, this.icon})
    : background = QbColors.amberSoft,
      foreground = QbColors.amber;

  const Tag.positive({super.key, required this.label, this.icon})
    : background = QbColors.greenSoft,
      foreground = QbColors.green;

  const Tag.neutral({super.key, required this.label, this.icon})
    : background = QbColors.skeleton,
      foreground = QbColors.charcoalSoft;

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          // Long labels wrap instead of overflowing; short ones keep the pill compact.
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Minus / count / plus. Taps update instantly; the number rolls.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 20,
    this.compact = false,
    this.itemName,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final bool compact;

  /// For screen readers: "Decrease quantity of Jollof".
  final String? itemName;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 36.0 : 44.0;
    final of = itemName == null ? '' : ' of $itemName';
    // With min 0, the last decrement removes the line, so the button says so.
    final removes = min == 0 && value == 1;
    return Container(
      decoration: BoxDecoration(
        color: QbColors.surface,
        borderRadius: BorderRadius.circular(QbRadius.md),
        border: Border.all(color: QbColors.border, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: removes ? Icons.delete_outline_rounded : Icons.remove_rounded,
            tooltip: removes ? 'Remove${itemName == null ? '' : ' $itemName'}' : 'Decrease quantity$of',
            size: size,
            onPressed: value > min ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: compact ? 26 : 32,
            // heightFactor keeps the stepper as tall as its buttons when the parent allows more.
            child: Center(
              heightFactor: 1,
              child: Semantics(
                label: 'Quantity $value',
                excludeSemantics: true,
                child: RollingCount(
                  value: value,
                  style: TextStyle(
                    fontSize: compact ? 15 : 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          _StepButton(
            icon: Icons.add_rounded,
            tooltip: 'Increase quantity$of',
            size: size,
            onPressed: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      color: QbColors.charcoal,
      disabledColor: QbColors.border,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded),
    );
  }
}

/// A label / amount row for order summaries. Amounts animate when they change.
class PriceRow extends StatelessWidget {
  const PriceRow({
    super.key,
    required this.label,
    required this.amount,
    this.emphasize = false,
    this.negative = false,
    this.note,
  });

  final String label;
  final Kobo amount;
  final bool emphasize;
  final bool negative;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = emphasize
        ? text.titleMedium?.copyWith(fontWeight: FontWeight.w800)
        : text.bodyMedium?.copyWith(
            color: negative ? QbColors.green : QbColors.charcoalSoft,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: label,
                children: [
                  if (note != null)
                    TextSpan(
                      text: '  $note',
                      style: text.bodySmall?.copyWith(color: QbColors.muted),
                    ),
                ],
              ),
              style: style,
            ),
          ),
          AnimatedNumberText(
            value: negative ? -amount : amount,
            format: formatNaira,
            style: style?.copyWith(fontFeatures: tabularFigures),
          ),
        ],
      ),
    );
  }
}

/// Primary action with a built-in busy state that blocks repeated taps.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.trailing,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        child: AnimatedSwitcher(
          duration: context.motion(QbDurations.quick),
          child: busy
              ? const SizedBox(
                  key: ValueKey('busy'),
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: QbColors.charcoal,
                  ),
                )
              : Row(
                  key: const ValueKey('label'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 20),
                      const SizedBox(width: QbSpace.sm),
                    ],
                    Flexible(
                      child: Text(label, overflow: TextOverflow.ellipsis),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: QbSpace.md),
                      trailing!,
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}
