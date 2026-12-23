import 'package:intl/intl.dart';

/// Quantities are stored as thousandths of a unit ("milli-units") and money as
/// whole euro cents. All business arithmetic uses integers.
const int kMilli = 1000;

/// Half-up integer division for non-negative values.
int roundDiv(int numerator, int denominator) {
  assert(numerator >= 0 && denominator > 0);
  return (numerator + denominator ~/ 2) ~/ denominator;
}

/// Value in cents of [qtyMilli] units at [unitPriceCents] per unit.
int lineAmountCents(int unitPriceCents, int qtyMilli) {
  assert(unitPriceCents >= 0 && qtyMilli >= 0);
  return roundDiv(unitPriceCents * qtyMilli, kMilli);
}

/// Cost in cents removed from a stock pool when consuming [takeMilli] out of
/// [totalMilli] units. Consuming the whole pool always removes its entire
/// value, so rounding never leaves stray cents behind.
int poolCostCents({
  required int valueCents,
  required int takeMilli,
  required int totalMilli,
}) {
  assert(valueCents >= 0 && takeMilli >= 0 && totalMilli >= 0);
  if (takeMilli == 0 || valueCents == 0) return 0;
  if (totalMilli <= 0) return 0;
  if (takeMilli >= totalMilli) return valueCents;
  return roundDiv(valueCents * takeMilli, totalMilli);
}

/// Rounded value in cents of [qtyMilli] units at the current weighted-average
/// cost of the stock pool. Returns null when no cost basis exists yet.
int? estimateCostCents({
  required int qtyMilli,
  required int stockQtyMilli,
  required int stockValueCents,
}) {
  if (qtyMilli == 0) return 0;
  if (stockQtyMilli <= 0) return null;
  return roundDiv(stockValueCents * qtyMilli, stockQtyMilli);
}

/// Parses user-entered money into cents. Accepts both comma and dot as the
/// decimal separator and up to two decimal places. Returns null when invalid.
int? parseMoneyToCents(String input) {
  var s = input.trim();
  if (s.isEmpty) return null;
  s = s.replaceAll('€', '').replaceAll(' ', '').replaceAll('\u00A0', '');
  s = s.replaceAll(',', '.');
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(s);
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  if (whole == null) return null;
  final fracText = match.group(2) ?? '';
  final frac = fracText.isEmpty ? 0 : int.parse(fracText.padRight(2, '0'));
  final cents = whole * 100 + frac;
  if (cents > 99999999999) return null; // €999,999,999.99
  return cents;
}

/// Returns the decimal separator used by prefilled numeric inputs for
/// [locale]. Both English and Portuguese parsing accepts either separator.
String decimalSeparatorForLocale(String locale) =>
    locale.toLowerCase().startsWith('pt') ? ',' : '.';

/// Formats cents for an editable field: `12.50` in English, `12,50` in
/// Portuguese (no currency symbol).
String moneyToInput(int cents, {String decimalSeparator = '.'}) {
  final text = (cents / 100).toStringAsFixed(2);
  return decimalSeparator == '.'
      ? text
      : text.replaceFirst('.', decimalSeparator);
}

String formatMoney(int cents, String locale) {
  final formatter = NumberFormat.currency(locale: locale, symbol: '€');
  return formatter.format(cents / 100);
}

/// Currency without grouping, using a dot decimal, for CSV cells.
String formatMoneyPlain(int cents) {
  final sign = cents < 0 ? '-' : '';
  final abs = cents.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

String formatQuantityPlain(int milli) {
  final sign = milli < 0 ? '-' : '';
  final abs = milli.abs();
  final whole = abs ~/ kMilli;
  final frac = abs % kMilli;
  if (frac == 0) return '$sign$whole';
  return '$sign$whole.${frac.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}';
}

/// Formats a quantity with locale-aware grouping and decimal separator.
String formatQuantity(
  int milli,
  String locale, {
  required bool allowsFraction,
}) {
  final sign = milli < 0 ? '-' : '';
  final abs = milli.abs();
  final whole = abs ~/ kMilli;
  final frac = abs % kMilli;
  final symbols = NumberFormat.decimalPattern(locale).symbols;
  final wholeText = NumberFormat.decimalPattern(locale).format(whole);
  if (!allowsFraction || frac == 0) return '$sign$wholeText';
  final fracText = frac
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return '$sign$wholeText${symbols.DECIMAL_SEP}$fracText';
}

/// Parses user-entered quantities into milli-units. Accepts comma or dot and
/// up to three decimal places.
int? parseQuantityToMilli(String input, {required bool allowsFraction}) {
  var s = input.trim().replaceAll(' ', '').replaceAll('\u00A0', '');
  if (s.isEmpty) return null;
  s = s.replaceAll(',', '.');
  final match = RegExp(r'^(\d+)(?:\.(\d{1,3}))?$').firstMatch(s);
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  if (whole == null) return null;
  final fracText = match.group(2) ?? '';
  final frac = fracText.isEmpty ? 0 : int.parse(fracText.padRight(3, '0'));
  if (!allowsFraction && frac != 0) return null;
  final milli = whole * kMilli + frac;
  if (milli > 999999999999) return null;
  return milli;
}

/// True when the input parses as a quantity but has a non-zero fractional
/// part, for showing a "whole units only" validation message.
bool hasFractionalPart(String input) {
  final milli = parseQuantityToMilli(input, allowsFraction: true);
  return milli != null && milli % kMilli != 0;
}

String quantityToInput(
  int milli, {
  required bool allowsFraction,
  String decimalSeparator = '.',
}) {
  if (!allowsFraction) return (milli ~/ kMilli).toString();
  final text = formatQuantityPlain(milli);
  return decimalSeparator == '.'
      ? text
      : text.replaceFirst('.', decimalSeparator);
}

/// Average unit cost as a currency amount, for display only.
String formatAverageUnitCost(
  int stockValueCents,
  int stockQtyMilli,
  String locale,
) {
  if (stockQtyMilli <= 0) {
    return NumberFormat.currency(locale: locale, symbol: '€').format(0);
  }
  final units = stockQtyMilli / kMilli;
  return NumberFormat.currency(
    locale: locale,
    symbol: '€',
  ).format((stockValueCents / 100) / units);
}

/// Average unit cost using a dot decimal and up to 4 decimals, for CSV.
String formatAverageUnitCostPlain(int stockValueCents, int stockQtyMilli) {
  if (stockQtyMilli <= 0) return '0.00';
  final value = (stockValueCents / 100) / (stockQtyMilli / kMilli);
  var text = value.toStringAsFixed(4);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  if (text.endsWith('.')) text = '${text}00';
  return text;
}

String formatPercent(double value, String locale) {
  final formatter = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: 1,
  );
  return '${formatter.format(value)}%';
}
