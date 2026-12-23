import 'package:flutter_test/flutter_test.dart';
import 'package:sweet_whisk/core/app_exception.dart';
import 'package:sweet_whisk/core/dates.dart';
import 'package:sweet_whisk/core/money.dart';
import 'package:sweet_whisk/core/units.dart';
import 'package:sweet_whisk/data/backup_codec.dart';
import 'package:sweet_whisk/data/csv_exporter.dart';
import 'package:sweet_whisk/l10n/app_localizations.dart';
import 'package:sweet_whisk/l10n/strings_en.dart';
import 'package:sweet_whisk/l10n/strings_pt.dart';
import 'package:sweet_whisk/reminders/order_reminder_service.dart';

Matcher throwsBackupError() => throwsA(
  isA<AppException>().having((e) => e.code, 'code', 'invalid_backup'),
);

void main() {
  group('money and quantity helpers', () {
    test('rounding is half-up and pool consumption always reconciles', () {
      expect(roundDiv(5, 2), 3);
      expect(roundDiv(4, 2), 2);
      expect(roundDiv(1, 3), 0);
      expect(roundDiv(2, 3), 1);
      expect(lineAmountCents(250, 12000), 3000);
      expect(lineAmountCents(800, 750), 600);
      expect(lineAmountCents(333, 500), 167);
      expect(
        poolCostCents(valueCents: 1000, takeMilli: 250, totalMilli: 2000),
        125,
      );
      expect(
        poolCostCents(valueCents: 1000, takeMilli: 1999, totalMilli: 2000),
        1000,
      );
      expect(
        poolCostCents(valueCents: 1000, takeMilli: 2000, totalMilli: 2000),
        1000,
      );
      expect(
        poolCostCents(valueCents: 0, takeMilli: 1000, totalMilli: 1000),
        0,
      );
      expect(
        estimateCostCents(
          qtyMilli: 250,
          stockQtyMilli: 1250,
          stockValueCents: 625,
        ),
        125,
      );
      expect(
        estimateCostCents(qtyMilli: 250, stockQtyMilli: 0, stockValueCents: 0),
        isNull,
      );
      expect(
        estimateCostCents(qtyMilli: 0, stockQtyMilli: 0, stockValueCents: 0),
        0,
      );
    });

    test('money parser accepts comma or dot and rejects loose input', () {
      expect(parseMoneyToCents('12'), 1200);
      expect(parseMoneyToCents('12,5'), 1250);
      expect(parseMoneyToCents('12.50'), 1250);
      expect(parseMoneyToCents(' 0,99 '), 99);
      expect(parseMoneyToCents('€3.20'), 320);
      expect(parseMoneyToCents('1 000,50'), 100050);
      expect(parseMoneyToCents('12.'), isNull);
      expect(parseMoneyToCents('.50'), isNull);
      expect(parseMoneyToCents(''), isNull);
      expect(parseMoneyToCents('abc'), isNull);
      expect(parseMoneyToCents('-1'), isNull);
      expect(parseMoneyToCents('12.345'), isNull);
      expect(parseMoneyToCents('1.234,56'), isNull);
      expect(moneyToInput(1250), '12.50');
    });

    test('quantity parser respects whole-unit items', () {
      expect(parseQuantityToMilli('2', allowsFraction: false), 2000);
      expect(parseQuantityToMilli('2,0', allowsFraction: false), 2000);
      expect(parseQuantityToMilli('0.5', allowsFraction: true), 500);
      expect(parseQuantityToMilli('1,25', allowsFraction: true), 1250);
      expect(parseQuantityToMilli('1.234', allowsFraction: true), 1234);
      expect(parseQuantityToMilli('0,5', allowsFraction: false), isNull);
      expect(parseQuantityToMilli('1.5', allowsFraction: false), isNull);
      expect(parseQuantityToMilli('1.2345', allowsFraction: true), isNull);
      expect(parseQuantityToMilli('', allowsFraction: true), isNull);
      expect(parseQuantityToMilli('-1', allowsFraction: true), isNull);
      expect(parseQuantityToMilli('abc', allowsFraction: true), isNull);
    });

    test('formatters use locale conventions and plain forms for CSV', () {
      expect(formatMoneyPlain(0), '0.00');
      expect(formatMoneyPlain(1250), '12.50');
      expect(formatMoneyPlain(-1250), '-12.50');
      expect(formatMoneyPlain(5), '0.05');
      expect(formatMoney(1250, 'en_GB'), contains('12.50'));
      expect(formatMoney(1250, 'pt_PT'), contains('12,50'));
      expect(formatQuantityPlain(1500), '1.5');
      expect(formatQuantityPlain(1234), '1.234');
      expect(formatQuantityPlain(-2500), '-2.5');
      expect(formatQuantity(1500, 'pt_PT', allowsFraction: true), '1,5');
      expect(formatQuantity(1500, 'en_GB', allowsFraction: true), '1.5');
      expect(formatQuantity(2000, 'pt_PT', allowsFraction: false), '2');
      expect(formatQuantity(2000, 'en_GB', allowsFraction: true), '2');
      expect(formatQuantity(-500, 'en_GB', allowsFraction: true), '-0.5');
      expect(formatAverageUnitCostPlain(1000, 3000), '3.3333');
      expect(formatAverageUnitCostPlain(1000, 0), '0.00');
      expect(formatAverageUnitCostPlain(1000, 1000), '10.00');
      expect(quantityToInput(1500, allowsFraction: true), '1.5');
      expect(quantityToInput(2000, allowsFraction: false), '2');
    });

    test('locale prefills use comma in Portuguese and accept both', () {
      expect(decimalSeparatorForLocale('pt_PT'), ',');
      expect(decimalSeparatorForLocale('en_GB'), '.');
      expect(moneyToInput(1250, decimalSeparator: ','), '12,50');
      expect(moneyToInput(5, decimalSeparator: ','), '0,05');
      expect(
        quantityToInput(1500, allowsFraction: true, decimalSeparator: ','),
        '1,5',
      );
      expect(quantityToInput(1500, allowsFraction: true), '1.5');
      expect(parseMoneyToCents('12,50'), 1250);
      expect(parseMoneyToCents('12.50'), 1250);
      expect(parseQuantityToMilli('0,5', allowsFraction: true), 500);
      expect(parseQuantityToMilli('0.5', allowsFraction: true), 500);
    });

    test('unit labels pick singular only for exactly one unit', () {
      expect(
        unitLabelForQuantity(
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          quantityMilli: 1000,
        ),
        'cookie',
      );
      expect(
        unitLabelForQuantity(
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          quantityMilli: 2000,
        ),
        'cookies',
      );
      expect(
        unitLabelForQuantity(
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          quantityMilli: 0,
        ),
        'cookies',
      );
      expect(
        unitLabelForQuantity(
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          quantityMilli: 500,
        ),
        'cookies',
      );
      expect(
        unitLabelForQuantity(
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          quantityMilli: -1000,
        ),
        'cookie',
      );
      expect(
        unitLabelForQuantity(
          unitLabel: 'dozen',
          unitPluralLabel: '  ',
          quantityMilli: 3000,
        ),
        'dozen',
      );
      expect(
        formatQuantityWithUnit(
          1000,
          'en_GB',
          allowsFraction: false,
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
        ),
        '1 cookie',
      );
      expect(
        formatQuantityWithUnit(
          2000,
          'en_GB',
          allowsFraction: false,
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
        ),
        '2 cookies',
      );
      expect(
        formatQuantityWithUnit(
          1500,
          'pt_PT',
          allowsFraction: true,
          unitLabel: 'litro',
          unitPluralLabel: 'litros',
        ),
        '1,5 litros',
      );
      expect(
        formatQuantityWithUnit(
          -2000,
          'en_GB',
          allowsFraction: false,
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          signed: true,
        ),
        '−2 cookies',
      );
      expect(
        formatQuantityWithUnit(
          2000,
          'en_GB',
          allowsFraction: false,
          unitLabel: 'cookie',
          unitPluralLabel: 'cookies',
          signed: true,
        ),
        '+2 cookies',
      );
    });
  });

  group('order reminder identifiers', () {
    test('ids and payloads round-trip and reject invalid payloads', () {
      expect(reminderNotificationId(1, ReminderKind.dayBefore), 2);
      expect(reminderNotificationId(1, ReminderKind.dueDay), 3);
      expect(reminderNotificationId(42, ReminderKind.dayBefore), 84);
      expect(parseReminderPayload(reminderPayload(42)), 42);
      expect(parseReminderPayload(null), isNull);
      expect(parseReminderPayload(''), isNull);
      expect(parseReminderPayload('order:'), isNull);
      expect(parseReminderPayload('order:0'), isNull);
      expect(parseReminderPayload('order:-3'), isNull);
      expect(parseReminderPayload('order:abc'), isNull);
      expect(parseReminderPayload('other:3'), isNull);
    });
  });

  group('date helpers', () {
    test('date-only strings round-trip without time zone shifts', () {
      final date = DateTime(2026, 12, 21, 23, 59);
      expect(toIsoDate(date), '2026-12-21');
      expect(tryParseIsoDate('2026-12-21'), DateTime(2026, 12, 21));
      expect(tryParseIsoDate('2026-02-30'), isNull);
      expect(tryParseIsoDate('2026-2-1'), isNull);
      expect(tryParseIsoDate(null), isNull);
      expect(tryParseMonthKey('2026-12'), DateTime(2026, 12, 1));
      expect(tryParseMonthKey('2026-13'), isNull);
      expect(toMonthKey(DateTime(2026, 3, 5)), '2026-03');
      expect(addMonths(DateTime(2026, 12, 1), 1), DateTime(2027, 1, 1));
      expect(addMonths(DateTime(2026, 1, 1), -1), DateTime(2025, 12, 1));
      expect(daysInMonth(2026, 2), 28);
      expect(daysInMonth(2028, 2), 29);
      expect(
        isSameDate(DateTime(2026, 1, 1, 10), DateTime(2026, 1, 1, 22)),
        isTrue,
      );
      expect(isSameMonth(DateTime(2026, 1, 31), DateTime(2026, 1, 1)), isTrue);
    });
  });

  group('CSV escaping', () {
    test('quotes fields containing separators, quotes and newlines', () {
      expect(CsvExporter.escapeField('plain'), 'plain');
      expect(CsvExporter.escapeField('a,b'), '"a,b"');
      expect(CsvExporter.escapeField('a "quoted" word'), '"a ""quoted"" word"');
      expect(CsvExporter.escapeField('line1\nline2'), '"line1\nline2"');
      expect(CsvExporter.escapeField('a\rb'), '"a\rb"');
    });
  });

  group('localization catalogues', () {
    test('English and Portuguese share the same keys and placeholders', () {
      expect(stringsEn.keys.toSet(), stringsPt.keys.toSet());
      final placeholder = RegExp(r'\{(\w+)\}');
      for (final key in stringsEn.keys) {
        final en = placeholder
            .allMatches(stringsEn[key]!)
            .map((m) => m.group(1))
            .toSet();
        final pt = placeholder
            .allMatches(stringsPt[key]!)
            .map((m) => m.group(1))
            .toSet();
        expect(pt, en, reason: 'Placeholders differ for $key');
      }
    });

    test('lookup, interpolation and plurals work', () {
      const en = AppLocalizations('en');
      const pt = AppLocalizations('pt');
      expect(en.tr('nav.orders'), 'Orders');
      expect(pt.tr('nav.orders'), 'Encomendas');
      expect(en.intlLocale, 'en_GB');
      expect(pt.intlLocale, 'pt_PT');
      expect(en.trn('count.items', 1), '1 item');
      expect(en.trn('count.items', 3), '3 items');
      expect(pt.trn('count.items', 1), '1 artigo');
      expect(pt.trn('count.items', 3), '3 artigos');
      expect(en.tr('order.created_snack'), 'Order created.');
      expect(
        pt.tr('settings.last_backup', {'date': '21/12'}),
        contains('21/12'),
      );
      expect(en.tr('nonexistent.key'), 'nonexistent.key');
      expect(pt.tr('nonexistent.key'), 'nonexistent.key'); // falls back to key
    });
  });

  group('backup codec envelope', () {
    test('rejects malformed envelopes before touching the database', () {
      expect(
        () => BackupCodec.decodeAndValidate('not json'),
        throwsBackupError(),
      );
      expect(() => BackupCodec.decodeAndValidate('{}'), throwsBackupError());
      expect(
        () => BackupCodec.decodeAndValidate(
          '{"format":"other","schemaVersion":1,"exportedAt":"2026-12-21T10:00:00.000Z","data":{}}',
        ),
        throwsBackupError(),
      );
    });
  });
}
