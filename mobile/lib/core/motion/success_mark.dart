import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'motion.dart';

/// Checkout success: the circle draws, the check strokes in, and a few dots burst outward once.
/// Short and quiet; the order reference beside it is readable from the first frame.
class SuccessMark extends StatefulWidget {
  const SuccessMark({super.key, this.size = 112, this.color = QbColors.green});

  final double size;
  final Color color;

  @override
  State<SuccessMark> createState() => _SuccessMarkState();
}

class _SuccessMarkState extends State<SuccessMark> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: QbDurations.celebration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _controller.value = 1;
    } else if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Success',
      image: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: _SuccessPainter(
            _controller.value,
            widget.color,
            burst: !context.reduceMotion,
          ),
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.t, this.color, {required this.burst});

  final double t;
  final Color color;
  final bool burst;

  double _segment(double start, double end) => ((t - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width * 0.34;

    // 1) Filled disc scales in with a slight overshoot.
    final disc = Curves.easeOutBack.transform(_segment(0.0, 0.35));
    canvas.drawCircle(
      center,
      radius * disc,
      Paint()..color = color.withValues(alpha: 0.12),
    );

    // 2) Ring draws around.
    final ring = QbCurves.emphasized.transform(_segment(0.05, 0.5));
    final ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * ring,
      false,
      ringPaint,
    );

    // 3) Check strokes in.
    final check = QbCurves.standard.transform(_segment(0.4, 0.75));
    if (check > 0) {
      final path = Path()
        ..moveTo(center.dx - radius * 0.42, center.dy + radius * 0.02)
        ..lineTo(center.dx - radius * 0.1, center.dy + radius * 0.34)
        ..lineTo(center.dx + radius * 0.46, center.dy - radius * 0.3);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * check),
        ringPaint..strokeWidth = size.width * 0.06,
      );
    }

    // 4) Eight dots burst out once and fade.
    if (burst) {
      final b = _segment(0.5, 1.0);
      if (b > 0 && b < 1) {
        final dotPaint = Paint()
          ..color = (b < 0.5 ? QbColors.tangerine : color).withValues(
            alpha: 1 - b,
          );
        for (var i = 0; i < 8; i++) {
          final angle = i * math.pi / 4 + math.pi / 8;
          final d = radius * (1.15 + 0.35 * Curves.easeOut.transform(b));
          canvas.drawCircle(
            center + Offset(math.cos(angle), math.sin(angle)) * d,
            size.width * 0.022,
            dotPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t || old.color != color || old.burst != burst;
}
