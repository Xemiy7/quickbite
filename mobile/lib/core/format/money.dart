import 'package:intl/intl.dart';

/// Money is carried as integer minor units (kobo) everywhere in the app. The API sends decimal
/// strings ("4500.00"); they are parsed exactly, never through double arithmetic.
typedef Kobo = int;

final _amountPattern = RegExp(r'^(-)?(\d+)(?:\.(\d{1,2}))?$');

Kobo parseMoney(Object? value) {
  final text = '$value';
  final match = _amountPattern.firstMatch(text);
  if (match == null) throw FormatException('Not a money amount: $text');
  final whole = int.parse(match.group(2)!);
  final fraction = int.parse((match.group(3) ?? '').padRight(2, '0'));
  final kobo = whole * 100 + fraction;
  return match.group(1) == null ? kobo : -kobo;
}

/// Kobo -> "1234.50", the API's wire format.
String toWireMoney(Kobo kobo) {
  final sign = kobo < 0 ? '-' : '';
  final abs = kobo.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

final _grouping = NumberFormat.decimalPattern('en_NG');

/// Kobo -> "₦4,500" (whole naira) or "₦4,500.50" when there are kobo.
String formatNaira(Kobo kobo) {
  final sign = kobo < 0 ? '−' : '';
  final abs = kobo.abs();
  final naira = _grouping.format(abs ~/ 100);
  final rest = abs % 100;
  return rest == 0 ? '$sign₦$naira' : '$sign₦$naira.${rest.toString().padLeft(2, '0')}';
}

String formatCurrency(Kobo kobo, String currency) =>
    currency == 'NGN' ? formatNaira(kobo) : '$currency ${toWireMoney(kobo)}';
