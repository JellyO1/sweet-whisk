import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/models.dart';
import '../l10n/app_localizations.dart';
import 'order_summary_content.dart';

final _cocoa = PdfColor.fromHex('#2C1200');
final _cocoaSoft = PdfColor.fromHex('#4B2E19');
final _muted = PdfColor.fromHex('#6F5843');
final _sageDark = PdfColor.fromHex('#3B4934');
final _honey = PdfColor.fromHex('#85550F');
final _terracotta = PdfColor.fromHex('#97412A');
final _cream = PdfColor.fromHex('#FEF0D6');
final _ivory = PdfColor.fromHex('#FFFBF2');
final _line = PdfColor.fromHex('#E2CFAF');

/// Builds the branded, customer-facing A4 PDF for an order summary. No stock
/// cost, profit, reservations or internal notes are included.
Future<Uint8List> buildOrderSummaryPdf({
  required OrderDetail detail,
  required AppLocalizations l10n,
  required bool includeNotes,
}) async {
  final content = OrderSummaryContent.build(
    detail: detail,
    l10n: l10n,
    includeNotes: includeNotes,
  );
  final logoBytes = (await rootBundle.load(
    'assets/brand/logo.png',
  )).buffer.asUint8List();
  final body = pw.Font.ttf(
    await rootBundle.load('assets/fonts/DMSans-400.ttf'),
  );
  final medium = pw.Font.ttf(
    await rootBundle.load('assets/fonts/DMSans-500.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/DMSans-600.ttf'),
  );
  final display = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Fraunces-600.ttf'),
  );
  final logo = pw.MemoryImage(logoBytes);

  final doc = pw.Document();
  final theme = pw.ThemeData.withFont(base: body, bold: bold);

  pw.Widget sectionLabel(String text) => pw.Text(
    text.toUpperCase(),
    style: pw.TextStyle(
      font: medium,
      fontSize: 8.5,
      letterSpacing: 1.2,
      color: _sageDark,
    ),
  );

  pw.Widget amountRow(String label, String value, {bool strong = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Text(
                label,
                style: pw.TextStyle(
                  font: medium,
                  fontSize: strong ? 10.5 : 9.5,
                  color: strong ? _cocoa : _cocoaSoft,
                ),
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Text(
              value,
              style: pw.TextStyle(
                font: strong ? bold : medium,
                fontSize: strong ? 11 : 9.5,
                color: _cocoa,
              ),
            ),
          ],
        ),
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 34, 36, 36),
      theme: theme,
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Image(logo, width: 58, height: 58),
              pw.SizedBox(width: 14),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      content.title,
                      style: pw.TextStyle(
                        font: display,
                        fontSize: 21,
                        color: _cocoa,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      '${content.orderNumber}  ·  ${content.dueLabel}: ${content.dueDate}',
                      style: pw.TextStyle(
                        font: medium,
                        fontSize: 10,
                        color: _cocoaSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(height: 1.2, color: _cocoa),
          pw.Container(height: 0.8, color: _cocoa),
          pw.SizedBox(height: 14),
        ],
      ),
      footer: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.SizedBox(height: 8),
          pw.Container(height: 0.8, color: _line),
          pw.SizedBox(height: 6),
          pw.Text(
            content.thankYou,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(font: display, fontSize: 12.5, color: _cocoa),
          ),
          pw.SizedBox(height: 1),
          pw.Text(
            content.brandTagline.toUpperCase(),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: medium,
              fontSize: 7.5,
              letterSpacing: 1.2,
              color: _sageDark,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            '${context.pageNumber} / ${context.pagesCount}',
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(font: body, fontSize: 7.5, color: _muted),
          ),
        ],
      ),
      build: (context) => [
        if (content.hasCustomer) ...[
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: pw.BoxDecoration(
              color: _ivory,
              border: pw.Border.all(color: _line, width: 0.8),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                sectionLabel(content.customerLabel),
                if (content.customer != null) ...[
                  pw.SizedBox(height: 3),
                  pw.Text(
                    content.customer!,
                    style: pw.TextStyle(
                      font: bold,
                      fontSize: 13,
                      color: _cocoa,
                    ),
                  ),
                ],
                if (content.instagram != null) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    content.instagram!,
                    style: pw.TextStyle(
                      font: medium,
                      fontSize: 10,
                      color: _sageDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 12),
        ],
        if (content.hasNotes) ...[
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: pw.BoxDecoration(
              color: _cream,
              border: pw.Border.all(color: _line, width: 0.8),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                sectionLabel(content.notesLabel),
                pw.SizedBox(height: 3),
                pw.Text(
                  content.notes!,
                  style: pw.TextStyle(
                    font: body,
                    fontSize: 10,
                    lineSpacing: 2.5,
                    color: _cocoaSoft,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
        ],
        sectionLabel(content.itemsLabel),
        pw.SizedBox(height: 4),
        for (var i = 0; i < content.lines.length; i++) ...[
          if (i > 0) pw.Divider(color: _line, height: 1, thickness: 0.7),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 8),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        content.lines[i].name,
                        style: pw.TextStyle(
                          font: bold,
                          fontSize: 11,
                          color: _cocoa,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        content.lines[i].detail,
                        style: pw.TextStyle(
                          font: body,
                          fontSize: 9.2,
                          color: _muted,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        content.lines[i].status,
                        style: pw.TextStyle(
                          font: medium,
                          fontSize: 9.2,
                          color: content.lines[i].done
                              ? _sageDark
                              : content.lines[i].partial
                              ? _honey
                              : _terracotta,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Text(
                  content.lines[i].lineTotal,
                  style: pw.TextStyle(font: bold, fontSize: 11, color: _cocoa),
                ),
              ],
            ),
          ),
        ],
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: pw.BoxDecoration(
            color: _cream,
            border: pw.Border.all(color: _cocoa, width: 1),
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      content.totalLabel,
                      style: pw.TextStyle(
                        font: bold,
                        fontSize: 12,
                        color: _cocoa,
                      ),
                    ),
                  ),
                  pw.Text(
                    content.totalValue,
                    style: pw.TextStyle(
                      font: display,
                      fontSize: 20,
                      color: _cocoa,
                    ),
                  ),
                ],
              ),
              if (content.deliveredLabel != null) ...[
                pw.SizedBox(height: 6),
                pw.Container(height: 0.8, color: _line),
                amountRow(content.deliveredLabel!, content.deliveredValue!),
              ],
              if (content.remainingLabel != null)
                amountRow(content.remainingLabel!, content.remainingValue!),
              if (content.totalNote != null) ...[
                pw.SizedBox(height: 6),
                pw.Text(
                  content.totalNote!,
                  style: pw.TextStyle(font: body, fontSize: 8.8, color: _muted),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  return doc.save();
}
