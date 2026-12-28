import 'package:intl/intl.dart';

import 'money.dart';

/// Largest cake diameter accepted from input, in millimetres (10 m).
const int kMaxDiameterMm = 10000;

/// Parses a cake diameter entered in centimetres (comma or dot separator, at
/// most one decimal place) into millimetres. Returns null when invalid.
int? parseDiameterMm(String input) {
  final cmMilli = parseQuantityToMilli(input, allowsFraction: true);
  if (cmMilli == null || cmMilli <= 0 || cmMilli % 100 != 0) return null;
  final mm = cmMilli ~/ 100;
  if (mm <= 0 || mm > kMaxDiameterMm) return null;
  return mm;
}

/// Formats a diameter in millimetres for an editable centimetre field, for
/// example `20` or `20,5` in Portuguese.
String diameterMmToCmInput(int mm, {String decimalSeparator = '.'}) {
  return quantityToInput(
    mm * 100,
    allowsFraction: true,
    decimalSeparator: decimalSeparator,
  );
}

/// Formats a diameter stored in millimetres as a localised centimetre label.
String formatDiameterCm(int mm, String locale) {
  return '${formatQuantity(mm * 100, locale, allowsFraction: true)} cm';
}

/// Exact scaling ratio for a recipe. Quantities are multiplied by [numerator]
/// and divided by [denominator], then rounded half-up once to milli-units.
class RecipeScaleFactor {
  RecipeScaleFactor(this.numerator, this.denominator)
    : assert(numerator > BigInt.zero),
      assert(denominator > BigInt.zero);

  final BigInt numerator;
  final BigInt denominator;

  double get asDouble => numerator.toDouble() / denominator.toDouble();

  int scaleQuantityMilli(int baseQuantityMilli) {
    assert(baseQuantityMilli >= 0);
    final product = BigInt.from(baseQuantityMilli) * numerator;
    final twiceDenominator = denominator * BigInt.from(2);
    return ((product * BigInt.from(2) + denominator) ~/ twiceDenominator)
        .toInt();
  }
}

RecipeScaleFactor unitsScaleFactor({
  required int baseYieldMilli,
  required int targetYieldMilli,
}) {
  if (baseYieldMilli <= 0 || targetYieldMilli <= 0) {
    throw ArgumentError('Yields must be positive.');
  }
  return RecipeScaleFactor(
    BigInt.from(targetYieldMilli),
    BigInt.from(baseYieldMilli),
  );
}

RecipeScaleFactor roundCakeScaleFactor({
  required int baseCountMilli,
  required int baseDiameterMm,
  required int targetCountMilli,
  required int targetDiameterMm,
}) {
  if (baseCountMilli <= 0 ||
      targetCountMilli <= 0 ||
      baseDiameterMm <= 0 ||
      targetDiameterMm <= 0) {
    throw ArgumentError('Cake counts and diameters must be positive.');
  }
  final baseDia = BigInt.from(baseDiameterMm);
  final targetDia = BigInt.from(targetDiameterMm);
  return RecipeScaleFactor(
    BigInt.from(targetCountMilli) * targetDia * targetDia,
    BigInt.from(baseCountMilli) * baseDia * baseDia,
  );
}

/// Formats a scaling factor with up to three decimals for display.
String formatRecipeFactor(double factor, String locale) {
  if (!factor.isFinite || factor < 0) {
    return NumberFormat.decimalPattern(locale).format(0);
  }
  return formatQuantity(
    (factor * kMilli).round(),
    locale,
    allowsFraction: true,
  );
}
