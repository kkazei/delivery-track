import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/delivery.dart';
import '../models/report_period.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';

enum ExportFormat { excel, pdf, csv }

extension ExportFormatInfo on ExportFormat {
  String get label => switch (this) {
        ExportFormat.excel => 'Excel',
        ExportFormat.pdf => 'PDF',
        ExportFormat.csv => 'CSV',
      };

  String get extension => switch (this) {
        ExportFormat.excel => 'xlsx',
        ExportFormat.pdf => 'pdf',
        ExportFormat.csv => 'csv',
      };
}

/// Generates Excel / PDF / CSV reports from delivery records. Every report
/// has date, location, delivery amount, delivery fee and total collected,
/// plus summary totals at the bottom.
class ExportService {
  static const _headers = [
    'Date',
    'Time',
    'Location',
    'Delivery Amount (PHP)',
    'Delivery Fee (PHP)',
    'Total Collected (PHP)',
    'Notes',
  ];

  static String fileName(ReportPeriod period, ExportFormat format) =>
      'DeliveryTrack_Report_${period.slug}.${format.extension}';

  /// Builds a report, saves it under the app's `exports` folder and returns it.
  /// [deliveries] should be oldest first.
  Future<File> export(ExportFormat format, List<Delivery> deliveries,
      ReportPeriod period) async {
    final List<int> bytes = switch (format) {
      ExportFormat.csv => buildCsvBytes(deliveries),
      ExportFormat.excel => buildExcel(deliveries, period),
      ExportFormat.pdf => await buildPdf(deliveries, period, DateTime.now()),
    };
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'exports'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, fileName(period, format)));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> shareFile(File file, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: subject),
    );
  }

  // ------------------------------------------------------------------- CSV

  static String buildCsv(List<Delivery> deliveries) {
    final totals = DeliveryTotals.fromList(deliveries);
    final rows = <List<String>>[
      _headers,
      for (final d in deliveries)
        [
          DateFormatter.dayKey(d.date),
          DateFormatter.time24(d.date),
          d.location,
          CurrencyFormatter.plain(d.deliveryAmount),
          CurrencyFormatter.plain(d.deliveryFee),
          CurrencyFormatter.plain(d.total),
          d.notes ?? '',
        ],
      [],
      [
        'Grand Total',
        '',
        '${totals.count} deliveries',
        CurrencyFormatter.plain(totals.amount),
        CurrencyFormatter.plain(totals.fee),
        CurrencyFormatter.plain(totals.total),
        '',
      ],
    ];
    final buffer = StringBuffer();
    for (final row in rows) {
      buffer
        ..write(row.map(_csvField).join(','))
        ..write('\r\n');
    }
    return buffer.toString();
  }

  /// UTF-8 with BOM so Excel shows accented location names correctly.
  static List<int> buildCsvBytes(List<Delivery> deliveries) =>
      [0xEF, 0xBB, 0xBF, ...utf8.encode(buildCsv(deliveries))];

  static String _csvField(String value) {
    if (value.contains(RegExp(r'[",\r\n]')) ||
        value.trim().length != value.length) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  // ----------------------------------------------------------------- Excel

  static List<int> buildExcel(List<Delivery> deliveries, ReportPeriod period) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, 'Deliveries');
    final sheet = excel['Deliveries'];
    final bold = CellStyle(bold: true);

    void appendStyled(List<CellValue?> row, {CellStyle? style}) {
      sheet.appendRow(row);
      if (style == null) return;
      final rowIndex = sheet.maxRows - 1;
      for (var c = 0; c < row.length; c++) {
        sheet
            .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex))
            .cellStyle = style;
      }
    }

    appendStyled([TextCellValue('DeliveryTrack Report')], style: bold);
    sheet.appendRow([TextCellValue('Period: ${period.label}')]);
    sheet.appendRow([
      TextCellValue('Generated: ${DateFormatter.dateTime(DateTime.now())}')
    ]);
    sheet.appendRow([TextCellValue('')]);
    appendStyled([for (final h in _headers) TextCellValue(h)], style: bold);

    for (final d in deliveries) {
      sheet.appendRow([
        TextCellValue(DateFormatter.dayKey(d.date)),
        TextCellValue(DateFormatter.time24(d.date)),
        TextCellValue(d.location),
        DoubleCellValue(d.deliveryAmount / 100),
        DoubleCellValue(d.deliveryFee / 100),
        DoubleCellValue(d.total / 100),
        TextCellValue(d.notes ?? ''),
      ]);
    }

    final totals = DeliveryTotals.fromList(deliveries);
    sheet.appendRow([TextCellValue('')]);
    appendStyled([
      TextCellValue('Grand Total'),
      TextCellValue(''),
      TextCellValue('${totals.count} deliveries'),
      DoubleCellValue(totals.amount / 100),
      DoubleCellValue(totals.fee / 100),
      DoubleCellValue(totals.total / 100),
    ], style: bold);

    final bytes = excel.encode();
    if (bytes == null) throw StateError('Excel file could not be generated.');
    return bytes;
  }

  // ------------------------------------------------------------------- PDF

  static Future<List<int>> buildPdf(List<Delivery> deliveries,
      ReportPeriod period, DateTime generatedAt) async {
    final totals = DeliveryTotals.fromList(deliveries);
    final doc =
        pw.Document(title: 'DeliveryTrack Report', creator: 'DeliveryTrack');
    final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold);

    pw.Widget summaryRow(String label, String value, {bool strong = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label, style: strong ? boldStyle : null),
              pw.Text(value, style: strong ? boldStyle : null),
            ],
          ),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
        ),
        build: (context) => [
          pw.Text('DeliveryTrack Report',
              style:
                  pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Period: ${_pdfSafe(period.label)}'),
          pw.Text('Generated: ${DateFormatter.dateTime(generatedAt)}',
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 16),
          if (deliveries.isEmpty)
            pw.Text('No deliveries in this period.')
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Date', 'Location', 'Amount', 'Fee', 'Total'],
              data: [
                for (final d in deliveries)
                  [
                    '${DateFormatter.dayKey(d.date)} ${DateFormatter.time24(d.date)}',
                    _pdfSafe(d.location),
                    CurrencyFormatter.pdf(d.deliveryAmount),
                    CurrencyFormatter.pdf(d.deliveryFee),
                    CurrencyFormatter.pdf(d.total),
                  ],
              ],
              headerStyle:
                  pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.grey300),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellAlignments: const {
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
                4: pw.Alignment.centerRight,
              },
            ),
          pw.SizedBox(height: 20),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 260,
              child: pw.Column(
                children: [
                  summaryRow('Deliveries', '${totals.count}'),
                  summaryRow('Total delivery amount',
                      CurrencyFormatter.pdf(totals.amount)),
                  summaryRow(
                      'Total delivery fees', CurrencyFormatter.pdf(totals.fee)),
                  pw.Divider(),
                  summaryRow('Grand total collected',
                      CurrencyFormatter.pdf(totals.total),
                      strong: true),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  /// The PDF's built-in Helvetica font only covers Latin-1.
  static String _pdfSafe(String value) =>
      value.replaceAll(RegExp(r'[^\x20-\x7E\xA0-\xFF]'), '?');
}
