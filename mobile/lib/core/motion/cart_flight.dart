import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'motion.dart';

/// Tracks the cart button currently on screen (the flight's destination) and how many items are
/// mid-flight, so the badge can increment exactly when the thumbnail lands.
class CartFlight {
  CartFlight._();

  static final _anchors = <GlobalKey>[];

  /// Quantity currently travelling toward the cart; the badge shows `count - inFlight`.
  static final inFlight = ValueNotifier<int>(0);

  static void register(GlobalKey key) => _anchors.add(key);
  static void unregister(GlobalKey key) => _anchors.remove(key);

  static Rect? _targetRect() {
    for (final key in _anchors.reversed) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.attached && box.hasSize) return box.localToGlobal(Offset.zero) & box.size;
    }
    return null;
  }

  /// Sends [thumbnail] from [from] (global coordinates) to the visible cart button.
  /// Completes when it lands. With reduced motion, or with no cart button on screen, it completes
  /// immediately. Never blocks input: the overlay ignores pointers.
  static Future<void> fly({
    required BuildContext context,
    required Rect from,
    required Widget thumbnail,
    required int quantity,
  }) async {
    final target = _targetRect();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (target == null || overlay == null || context.reduceMotion) return;

    final done = Completer<void>();
    inFlight.value += quantity;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        from: from,
        to: target,
        thumbnail: thumbnail,
        onDone: () {
          entry.remove();
          inFlight.value = (inFlight.value - quantity).clamp(0, 1 << 20);
          done.complete();
        },
      ),
    );
    overlay.insert(entry);
    return done.future;
  }
}

/// Registers its child as the flight destination while mounted.
class CartFlightAnchor extends StatefulWidget {
  const CartFlightAnchor({super.key, required this.child});

  final Widget child;

  @override
  State<CartFlightAnchor> createState() => _CartFlightAnchorState();
}

class _CartFlightAnchorState extends State<CartFlightAnchor> {
  final _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    CartFlight.register(_key);
  }

  @override
  void dispose() {
    CartFlight.unregister(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _key, child: widget.child);
}

class _Flight extends StatefulWidget {
  const _Flight({
    required this.from,
    required this.to,
    required this.thumbnail,
    required this.onDone,
  });

  final Rect from;
  final Rect to;
  final Widget thumbnail;
  final VoidCallback onDone;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: QbDurations.flight)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const startSize = 76.0;
    const endSize = 20.0;
    final start = widget.from.center;
    final end = widget.to.center;
    // Quadratic Bezier with the control point lifted above both ends: a short, natural arc.
    final control = Offset(
      (start.dx + end.dx) / 2,
      start.dy < end.dy ? start.dy - 90 : end.dy - 90,
    );

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = QbCurves.emphasized.transform(_controller.value);
          final u = 1 - t;
          final point = start * (u * u) + control * (2 * u * t) + end * (t * t);
          final size = lerpDouble(
            startSize,
            endSize,
            Curves.easeIn.transform(_controller.value),
          )!;
          final opacity = _controller.value > 0.85 ? (1 - _controller.value) / 0.15 : 1.0;
          return Stack(
            children: [
              Positioned(
                left: point.dx - size / 2,
                top: point.dy - size / 2,
                width: size,
                height: size,
                child: Opacity(
                  opacity: opacity.clamp(0, 1),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: QbColors.surface, width: 2),
                      boxShadow: QbShadow.floating,
                    ),
                    child: ClipOval(child: widget.thumbnail),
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
