import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// The QuickBite mark: a warm tile with a bite taken out of its corner and a bowl-and-steam glyph.
/// Drawn in code so it stays crisp at every size and needs no image assets.
class QbLogoMark extends StatelessWidget {
  const QbLogoMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'QuickBite',
      image: true,
      child: CustomPaint(size: Size.square(size), painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final tile = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(s * 0.28),
    );
    final bite = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(s * 0.96, s * 0.04), radius: s * 0.22),
      );
    final shape = Path.combine(
      PathOperation.difference,
      Path()..addRRect(tile),
      bite,
    );
    canvas.drawPath(
      shape,
      Paint()..shader = QbColors.brandGradient.createShader(Offset.zero & size),
    );

    final ink = Paint()
      ..color = QbColors.charcoal
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Bowl
    final bowl = Path()
      ..moveTo(s * 0.22, s * 0.52)
      ..lineTo(s * 0.78, s * 0.52)
      ..arcToPoint(
        Offset(s * 0.22, s * 0.52),
        radius: Radius.circular(s * 0.28),
      );
    canvas.drawPath(bowl, ink);
    // Steam
    for (final x in [0.38, 0.54]) {
      final steam = Path()
        ..moveTo(s * x, s * 0.42)
        ..cubicTo(
          s * (x - 0.06),
          s * 0.36,
          s * (x + 0.06),
          s * 0.3,
          s * x,
          s * 0.24,
        );
      canvas.drawPath(steam, ink..strokeWidth = s * 0.06);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Mark plus the "QuickBite" wordmark.
class QbWordmark extends StatelessWidget {
  const QbWordmark({super.key, this.markSize = 36, this.fontSize = 24});

  final double markSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        QbLogoMark(size: markSize),
        SizedBox(width: markSize * 0.28),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Quick',
                style: style.copyWith(color: QbColors.charcoal),
              ),
              TextSpan(
                text: 'Bite',
                style: style.copyWith(color: QbColors.tangerineDeep),
              ),
            ],
          ),
          semanticsLabel: 'QuickBite',
        ),
      ],
    );
  }
}
