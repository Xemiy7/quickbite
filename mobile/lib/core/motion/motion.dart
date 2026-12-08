import 'package:material_ui/material_ui.dart';

/// Shared motion tokens. Every duration, curve and spring in the app comes from here so the whole
/// product moves with one personality: quick, warm, and never in the way.
abstract final class QbDurations {
  /// Taps, toggles, small colour changes.
  static const quick = Duration(milliseconds: 140);

  /// Default for most transitions (switchers, chips, number changes).
  static const standard = Duration(milliseconds: 240);

  /// Entrances and page-level choreography.
  static const emphasized = Duration(milliseconds: 420);

  /// Add-to-cart flight; long enough to follow, short enough not to wait for.
  static const flight = Duration(milliseconds: 620);

  /// Checkout success mark.
  static const celebration = Duration(milliseconds: 900);

  /// Launch brand reveal. Runs while the session is restored, so it never adds waiting time.
  static const launch = Duration(milliseconds: 750);

  /// Delay between consecutive items in a staggered entrance.
  static const staggerStep = Duration(milliseconds: 45);

  /// Items beyond this index enter together, so long lists never feel slow.
  static const maxStaggeredItems = 8;
}

abstract final class QbCurves {
  /// Default: fast start, soft landing.
  static const standard = Curves.easeOutCubic;

  /// Expressive entrances and hero moments.
  static const emphasized = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Elements leaving the screen.
  static const exit = Curves.easeInCubic;

  /// Progress fills read best with a gentle ease rather than linear movement.
  static const progress = Curves.easeInOutCubic;
}

abstract final class QbSprings {
  /// Cart badge pop: one small overshoot, settles quickly.
  static const badge = SpringDescription(mass: 1, stiffness: 520, damping: 16);
}

/// Whether motion should be reduced, combining the OS accessibility setting with the user's
/// in-app preference (Profile > Reduce motion). Placed above the whole app.
class MotionScope extends InheritedWidget {
  const MotionScope({
    super.key,
    required this.userPrefersReduced,
    required super.child,
  });

  final bool userPrefersReduced;

  static bool reducedOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MotionScope>();
    final system = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return system || (scope?.userPrefersReduced ?? false);
  }

  @override
  bool updateShouldNotify(MotionScope oldWidget) => oldWidget.userPrefersReduced != userPrefersReduced;
}

extension MotionContext on BuildContext {
  bool get reduceMotion => MotionScope.reducedOf(this);

  /// [base] normally, or zero when motion is reduced (state changes then happen instantly).
  Duration motion(Duration base) => reduceMotion ? Duration.zero : base;
}
