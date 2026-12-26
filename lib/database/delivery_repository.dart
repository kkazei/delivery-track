import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/delivery.dart';
import 'database_helper.dart';

/// All delivery reads and writes go through here.
///
/// Date filtering uses the stored local ISO-8601 `delivery_date` string,
/// which sorts chronologically, with half-open ranges `[start, end)`.
class DeliveryRepository {
  DeliveryRepository(this._helper);

  final DatabaseHelper _helper;
  static const _table = DatabaseHelper.table;

  /// Increments after every successful write so screens can refresh.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Called after every successful write (used for the immediate backup).
  Future<void> Function()? afterChange;

  Future<Database> get _db => _helper.database;

  // ---------------------------------------------------------------- writes

  Future<Delivery> add(Delivery delivery) async {
    final db = await _db;
    final values = delivery.toMap()..remove('id');
    final id = await db.insert(_table, values);
    await _changed();
    return delivery.copyWith(id: id);
  }

  /// Updates location, amounts and notes. The original delivery date is
  /// preserved because [Delivery.copyWith] cannot change it.
  Future<Delivery> update(Delivery delivery) async {
    final id = delivery.id;
    if (id == null) throw ArgumentError('Cannot update an unsaved delivery.');
    final updated =
        delivery.copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch);
    final db = await _db;
    final values = updated.toMap()..remove('id');
    await db.update(_table, values, where: 'id = ?', whereArgs: [id]);
    await _changed();
    return updated;
  }

  Future<void> delete(int id) async {
    final db = await _db;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
    await _changed();
  }

  /// Puts a deleted delivery back exactly as it was (same id and original
  /// delivery date). Used by "Undo" after a delete.
  Future<void> restore(Delivery delivery) async {
    if (delivery.id == null) {
      throw ArgumentError('Cannot restore an unsaved delivery.');
    }
    final db = await _db;
    await db.insert(_table, delivery.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort);
    await _changed();
  }

  /// Replaces every record (used by backup restore), keeping original ids.
  Future<void> replaceAll(List<Delivery> deliveries) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(_table);
      final batch = txn.batch();
      for (final d in deliveries) {
        batch.insert(_table, d.toMap());
      }
      await batch.commit(noResult: true);
    });
    await _changed();
  }

  Future<void> _changed() async {
    revision.value++;
    final hook = afterChange;
    if (hook != null) await hook();
  }

  // ----------------------------------------------------------------- reads

  Future<List<Delivery>> getAll({bool newestFirst = true}) =>
      getInRange(null, null, newestFirst: newestFirst);

  Future<List<Delivery>> getByDay(DateTime day, {int? limit}) => getInRange(
      DateTime(day.year, day.month, day.day),
      DateTime(day.year, day.month, day.day + 1),
      limit: limit);

  Future<List<Delivery>> getByMonth(int year, int month) =>
      getInRange(DateTime(year, month), DateTime(year, month + 1));

  Future<List<Delivery>> getInRange(DateTime? start, DateTime? end,
      {bool newestFirst = true, int? limit}) async {
    final db = await _db;
    final (where, args) = _rangeWhere(start, end);
    final rows = await db.query(
      _table,
      where: where,
      whereArgs: args,
      orderBy: 'delivery_date ${newestFirst ? 'DESC' : 'ASC'}, id '
          '${newestFirst ? 'DESC' : 'ASC'}',
      limit: limit,
    );
    return rows.map(Delivery.fromMap).toList();
  }

  Future<List<Delivery>> recent({int limit = 10}) =>
      getInRange(null, null, limit: limit);

  Future<DeliveryTotals> totalsInRange(DateTime? start, DateTime? end) async {
    final db = await _db;
    final (where, args) = _rangeWhere(start, end);
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c, '
      'COALESCE(SUM(delivery_amount), 0) AS a, '
      'COALESCE(SUM(delivery_fee), 0) AS f '
      'FROM $_table${where == null ? '' : ' WHERE $where'}',
      args,
    );
    final row = rows.first;
    return DeliveryTotals(
      count: _int(row['c']),
      amount: _int(row['a']),
      fee: _int(row['f']),
    );
  }

  Future<DeliveryTotals> totalsForDay(DateTime day) => totalsInRange(
      DateTime(day.year, day.month, day.day),
      DateTime(day.year, day.month, day.day + 1));

  Future<DeliveryTotals> totalsForMonth(int year, int month) =>
      totalsInRange(DateTime(year, month), DateTime(year, month + 1));

  Future<DeliveryTotals> totalsAll() => totalsInRange(null, null);

  /// Delivery fees only, independent of delivery amounts.
  Future<int> feesInRange(DateTime? start, DateTime? end) async =>
      (await totalsInRange(start, end)).fee;

  /// One row per calendar day, newest first.
  Future<List<DailyTotals>> dailyTotals(DateTime? start, DateTime? end) async {
    final db = await _db;
    final (where, args) = _rangeWhere(start, end);
    final rows = await db.rawQuery(
      'SELECT substr(delivery_date, 1, 10) AS day, COUNT(*) AS c, '
      'SUM(delivery_amount) AS a, SUM(delivery_fee) AS f '
      'FROM $_table${where == null ? '' : ' WHERE $where'} '
      'GROUP BY day ORDER BY day DESC',
      args,
    );
    return rows
        .map((row) => DailyTotals(
              day: DateTime.parse(row['day'] as String),
              totals: DeliveryTotals(
                count: _int(row['c']),
                amount: _int(row['a']),
                fee: _int(row['f']),
              ),
            ))
        .toList();
  }

  /// Months that contain at least one delivery, newest first.
  Future<List<DateTime>> availableMonths() async {
    final db = await _db;
    final rows = await db.rawQuery(
        'SELECT DISTINCT substr(delivery_date, 1, 7) AS m FROM $_table '
        'ORDER BY m DESC');
    return rows.map((row) {
      final m = row['m'] as String;
      return DateTime(
          int.parse(m.substring(0, 4)), int.parse(m.substring(5, 7)));
    }).toList();
  }

  /// Previously used locations, most frequent first (for autocomplete).
  Future<List<String>> distinctLocations({int limit = 100}) async {
    final db = await _db;
    final rows = await db.rawQuery(
        'SELECT location, COUNT(*) AS n FROM $_table '
        'GROUP BY location COLLATE NOCASE ORDER BY n DESC LIMIT ?',
        [limit]);
    return rows.map((row) => row['location'] as String).toList();
  }

  Future<int> count() async => (await totalsAll()).count;

  // --------------------------------------------------------------- helpers

  static (String?, List<Object?>) _rangeWhere(DateTime? start, DateTime? end) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (start != null) {
      clauses.add('delivery_date >= ?');
      args.add(start.toIso8601String());
    }
    if (end != null) {
      clauses.add('delivery_date < ?');
      args.add(end.toIso8601String());
    }
    return (clauses.isEmpty ? null : clauses.join(' AND '), args);
  }

  static int _int(Object? value) => value == null ? 0 : (value as num).toInt();
}
