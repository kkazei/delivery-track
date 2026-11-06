import 'package:delivery_track/models/delivery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final saved = DateTime(2026, 11, 6, 12, 7, 29);

  Delivery make(String location, int amount, int fee) => Delivery.create(
      location: location, deliveryAmount: amount, deliveryFee: fee, now: saved);

  test('total is amount plus fee, both kept separately', () {
    final d = make('Olongapo', 50000, 5000);
    expect(d.deliveryAmount, 50000);
    expect(d.deliveryFee, 5000);
    expect(d.total, 55000);
    expect(d.toMap().containsKey('total'), isFalse);
  });

  test('spec example grand totals', () {
    final totals = DeliveryTotals.fromList([
      make('Olongapo', 50000, 5000),
      make('Subic', 35000, 4000),
      make('Barretto', 20000, 3000),
    ]);
    expect(totals.count, 3);
    expect(totals.amount, 105000); // ₱1,050
    expect(totals.fee, 12000); // ₱120
    expect(totals.total, 117000); // ₱1,170
  });

  test('date is captured once and survives edits', () {
    final d = make(' Subic ', 35000, 4000);
    expect(d.location, 'Subic');
    expect(d.deliveryDate, saved.toIso8601String());

    final edited = d.copyWith(
        location: 'Subic Bay', deliveryAmount: 40000, updatedAt: 999);
    expect(edited.deliveryDate, d.deliveryDate);
    expect(edited.createdAt, d.createdAt);
    expect(edited.deliveryAmount, 40000);
    expect(edited.deliveryFee, 4000);
  });

  test('notes can be cleared on edit', () {
    final d = Delivery.create(
        location: 'A', deliveryAmount: 1, deliveryFee: 1, notes: ' gate 2 ');
    expect(d.notes, 'gate 2');
    expect(d.copyWith(clearNotes: true).notes, isNull);
    expect(d.copyWith().notes, 'gate 2');
  });

  test('map round trip', () {
    final d = make('Barretto', 20000, 3000).copyWith(id: 7, notes: 'x');
    expect(Delivery.fromMap(d.toMap()), d);
  });
}
