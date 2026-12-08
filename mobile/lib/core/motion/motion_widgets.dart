import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'motion.dart';

/// Fades and lifts its child into place once, optionally after [delay]. Used for entrances.
/// With reduced motion the child simply appears.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 14,
  });

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: QbDurations.emphasized,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: QbCurves.emphasized,
  );
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (context.reduceMotion) {
      _controller.value = 1;
    } else if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(
          offset: Offset(0, (1 - _curve.value) * widget.offset),
          child: child,
        ),
      ),
    );
  }
}

/// [FadeSlideIn] whose delay comes from its position in a list.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.baseDelay = Duration.zero,
  });

  final int index;
  final Widget child;
  final Duration baseDelay;

  @override
  Widget build(BuildContext context) {
    final step = index.clamp(0, QbDurations.maxStaggeredItems);
    return FadeSlideIn(
      delay: baseDelay + QbDurations.staggerStep * step,
      child: child,
    );
  }
}

/// Gives a tappable surface a slight press-in. Never delays the tap itself.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.97,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final BorderRadius? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.reduceMotion;
    return Listener(
      onPointerDown: widget.onTap == null ? null : (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down && !reduced ? widget.scale : 1,
        duration: QbDurations.quick,
        curve: QbCurves.standard,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: widget.borderRadius ?? QbRadius.card,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Text that counts smoothly between integer values (used for prices in minor units).
class AnimatedNumberText extends StatelessWidget {
  const AnimatedNumberText({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });

  final int value;
  final String Function(int value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = (this.style ?? DefaultTextStyle.of(context).style).copyWith(
      fontFeatures: tabularFigures,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: context.motion(QbDurations.standard),
      curve: QbCurves.standard,
      builder: (context, v, _) => Text(format(v.round()), style: style),
    );
  }
}

/// A small number that rolls up or down when it changes (quantity steppers).
class RollingCount extends StatelessWidget {
  const RollingCount({super.key, required this.value, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = (this.style ?? DefaultTextStyle.of(context).style).copyWith(
      fontFeatures: tabularFigures,
    );
    return AnimatedSwitcher(
      duration: context.motion(QbDurations.quick),
      switchInCurve: QbCurves.standard,
      switchOutCurve: QbCurves.exit,
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(value);
        final begin = Offset(0, incoming ? 0.6 : -0.6);
        return ClipRect(
          child: SlideTransition(
            position: Tween(begin: begin, end: Offset.zero).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
        );
      },
      child: Text('$value', key: ValueKey(value), style: style),
    );
  }
}

/// A count badge that pops with a spring whenever the count goes up.
class SpringBadge extends StatefulWidget {
  const SpringBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  State<SpringBadge> createState() => _SpringBadgeState();
}

class _SpringBadgeState extends State<SpringBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );

  @override
  void didUpdateWidget(SpringBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count > oldWidget.count && !context.reduceMotion) {
      _controller
        ..value = 1.35
        ..animateWith(SpringSimulation(QbSprings.badge, 1.35, 1, 0));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (widget.count > 0)
          Positioned(
            right: -2,
            top: -2,
            child: ScaleTransition(
              scale: _controller,
              child: Container(
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: QbColors.charcoal,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: QbColors.cream, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  widget.count > 99 ? '99+' : '${widget.count}',
                  style: const TextStyle(
                    color: QbColors.cream,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Restrained loading shimmer: one soft highlight sweeping across skeleton shapes.
/// Stops when off-screen (TickerMode) and becomes a static placeholder with reduced motion.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.5 + 3 * t, -0.3),
            end: Alignment(-0.5 + 3 * t, 0.3),
            colors: const [
              Color(0x00FFFFFF),
              Color(0x99FFFFFF),
              Color(0x00FFFFFF),
            ],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

/// A plain skeleton block for loading layouts.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: QbColors.skeleton,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
