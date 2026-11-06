import 'package:delivery_track/models/delivery.dart';
import 'package:delivery_track/models/report_period.dart';
import 'package:delivery_track/services/export_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final deliveries = [
    Delivery.create(
        location: 'Olongapo',
        deliveryAmount: 50000,
        deliveryFee: 5000,
        now: DateTime(2026, 11, 6, 9, 5)),
    Delivery.create(
        location: 'Subic, Zone "B"',
        deliveryAmount: 35000,
        deliveryFee: 4000,
        notes: 'Call first',
        now: DateTime(2026, 11, 6, 10, 30)),
    Delivery.create(
        location: 'Barretto',
        deliveryAmount: 20000,
        deliveryFee: 3000,
        now: DateTime(2026, 11, 6, 14)),
  ];

  test('CSV has headers, escaped rows and a grand total', () {
    final lines = ExportService.buildCsv(deliveries).split('\r\n');
    expect(lines[0],
        'Date,Time,Location,Delivery Amount (PHP),Delivery Fee (PHP),Total Collected (PHP),Notes');
    expect(lines[1], '2026-11-06,09:05,Olongapo,500.00,50.00,550.00,');
    expect(lines[2],
        '2026-11-06,10:30,"Subic, Zone ""B""",350.00,40.00,390.00,Call first');
    expect(lines[4], '');
    expect(lines[5], 'Grand Total,,3 deliveries,1050.00,120.00,1170.00,');
  });

  test('CSV bytes start with a UTF-8 BOM', () {
    expect(ExportService.buildCsvBytes(deliveries).take(3), [0xEF, 0xBB, 0xBF]);
  });

  test('Excel workbook is a valid zip (xlsx)', () {
    final bytes =
        ExportService.buildExcel(deliveries, ReportPeriod.month(2026, 11));
    expect(bytes.take(2), [0x50, 0x4B]); // "PK"
  });

  test('PDF is generated', () async {
    final bytes = await ExportService.buildPdf(
        deliveries, ReportPeriod.allTime, DateTime(2026, 11, 6));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('report file names', () {
    expect(
        ExportService.fileName(
            ReportPeriod.month(2026, 11), ExportFormat.excel),
        'DeliveryTrack_Report_2026-11.xlsx');
    expect(ExportService.fileName(ReportPeriod.allTime, ExportFormat.csv),
        'DeliveryTrack_Report_All-time.csv');
  });
}
