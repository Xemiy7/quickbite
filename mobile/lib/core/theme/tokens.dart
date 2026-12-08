import 'package:material_ui/material_ui.dart';

/// QuickBite colour tokens. Every colour used in the app comes from here.
///
/// Contrast notes (WCAG): charcoal text on tangerine fills is 5.9:1, so primary buttons use dark
/// text; tangerine itself is never used for body text (only [tangerineDeep], which passes on cream).
abstract final class QbColors {
  static const tangerine = Color(0xFFFF6B35);
  static const tangerineDeep = Color(0xFFB5400E);
  static const tangerineSoft = Color(0xFFFFE7DB);
  static const coral = Color(0xFFFF8F70);

  static const charcoal = Color(0xFF221C18);
  static const charcoalSoft = Color(0xFF3A322D);
  static const cream = Color(0xFFFFF8F1);
  static const surface = Color(0xFFFFFFFF);
  static const muted = Color(0xFF6B625C);
  static const border = Color(0xFFEFE3D8);
  static const skeleton = Color(0xFFF3E9DF);

  static const green = Color(0xFF1F7A4D);
  static const greenSoft = Color(0xFFE3F4EA);
  static const amber = Color(0xFF8A5A00);
  static const amberSoft = Color(0xFFFFF1D1);
  static const error = Color(0xFFB3261E);
  static const errorSoft = Color(0xFFFDECEA);

  /// The one gradient in the system: used on the offer banner and the brand mark only.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [tangerine, coral],
  );
}

abstract final class QbSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;

  /// Horizontal padding for screen content.
  static const page = 20.0;
}

abstract final class QbRadius {
  static const sm = 10.0;
  static const md = 16.0;
  static const lg = 22.0;

  static const card = BorderRadius.all(Radius.circular(md));
  static const sheet = BorderRadius.vertical(top: Radius.circular(lg));
}

abstract final class QbShadow {
  /// Soft, warm shadow for raised cards. Deliberately subtle.
  static const card = [
    BoxShadow(color: Color(0x14221C18), blurRadius: 18, offset: Offset(0, 6)),
  ];
  static const floating = [
    BoxShadow(color: Color(0x26221C18), blurRadius: 24, offset: Offset(0, 10)),
  ];
}

/// Minimum comfortable touch target.
const double kMinTouchTarget = 48;
