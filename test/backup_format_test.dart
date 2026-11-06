import 'dart:convert';

import 'package:delivery_track/models/delivery.dart';
import 'package:delivery_track/services/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final created = DateTime(2026, 11, 6, 18);
  final deliveries = [
    Delivery.create(
            location: 'Olongapo',
            deliveryAmount: 50000,
            deliveryFee: 5000,
            now: DateTime(2026, 11, 6, 9))
        .copyWith(id: 1),
    Delivery.create(
            location: 'Subic',
            deliveryAmount: 35000,
            deliveryFee: 4000,
            notes: 'Gate 3',
            now: DateTime(2026, 11, 6, 10))
        .copyWith(id: 2),
  ];

  Map<String, dynamic> encoded() =>
      jsonDecode(BackupService.encode(deliveries, created))
          as Map<String, dynamic>;

  BackupData decodeMap(Map<String, dynamic> map) =>
      BackupService.decode(jsonEncode(map));

  test('round trip keeps every record exactly', () {
    final data =
        BackupService.decode(BackupService.encode(deliveries, created));
    expect(data.createdAt, created);
    expect(data.deliveries, deliveries);
    expect(data.totals.total, 94000);
  });

  test('empty backup is valid', () {
    final data = BackupService.decode(BackupService.encode(const [], created));
    expect(data.deliveries, isEmpty);
  });

  test('rejects non-JSON and foreign files', () {
    expect(() => BackupService.decode('not json'),
        throwsA(isA<BackupFormatException>()));
    expect(() => BackupService.decode('{"format":"other"}'),
        throwsA(isA<BackupFormatException>()));
  });

  test('rejects altered amounts (checksum)', () {
    final map = encoded();
    (map['deliveries'] as List).first['delivery_amount'] = 99900;
    expect(() => decodeMap(map), throwsA(isA<BackupFormatException>()));
  });

  test('rejects missing records (count)', () {
    final map = encoded();
    (map['deliveries'] as List).removeLast();
    expect(() => decodeMap(map), throwsA(isA<BackupFormatException>()));
  });

  test('rejects duplicate ids and invalid fields', () {
    final dup = encoded();
    (dup['deliveries'] as List)[1]['id'] = 1;
    expect(() => decodeMap(dup), throwsA(isA<BackupFormatException>()));

    final badDate = encoded();
    (badDate['deliveries'] as List)[0]['delivery_date'] = 'yesterday';
    expect(() => decodeMap(badDate), throwsA(isA<BackupFormatException>()));

    final negative = encoded();
    (negative['deliveries'] as List)[0]['delivery_fee'] = -1;
    expect(() => decodeMap(negative), throwsA(isA<BackupFormatException>()));
  });

  test('rejects newer backup versions', () {
    final map = encoded()..['version'] = BackupService.formatVersion + 1;
    expect(() => decodeMap(map), throwsA(isA<BackupFormatException>()));
  });

  test('file names map back to their kind', () {
    final t = DateTime(2026, 11, 6, 12, 7, 29);
    for (final kind in BackupKind.values) {
      expect(BackupService.kindOf(BackupService.fileNameFor(kind, t)), kind);
    }
    expect(BackupService.fileNameFor(BackupKind.daily, t),
        'DeliveryTrack_daily_2026-11-06.json');
    expect(BackupService.kindOf('random.json'), isNull);
  });
}
