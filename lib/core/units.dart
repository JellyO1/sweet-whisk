import 'money.dart';

/// Picks the singular or plural unit label for [quantityMilli]. Exactly one
/// unit uses singular; everything else (0, decimals, more than one, and
/// negative deltas) uses the plural when one is configured.
String unitLabelForQuantity({
  required String unitLabel,
  String? unitPluralLabel,
  required int quantityMilli,
}) {
  if (quantityMilli.abs() == kMilli) return unitLabel;
  final plural = (unitPluralLabel ?? '').trim();
  return plural.isEmpty ? unitLabel : plural;
}

/// Formats a quantity with its localized number and singular/plural unit,
/// for example `12 cookies`, `1 cookie` or `−0,5 litro`.
String formatQuantityWithUnit(
  int quantityMilli,
  String locale, {
  required bool allowsFraction,
  required String unitLabel,
  String? unitPluralLabel,
  bool signed = false,
}) {
  final quantity = formatQuantity(
    quantityMilli.abs(),
    locale,
    allowsFraction: allowsFraction,
  );
  final unit = unitLabelForQuantity(
    unitLabel: unitLabel,
    unitPluralLabel: unitPluralLabel,
    quantityMilli: quantityMilli,
  );
  final sign = quantityMilli < 0
      ? '−'
      : (signed && quantityMilli > 0 ? '+' : '');
  return '$sign$quantity $unit';
}
