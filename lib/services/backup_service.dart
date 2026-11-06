import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../database/database_helper.dart';
import '../database/delivery_repository.dart';
import '../models/delivery.dart';
import '../utils/date_formatter.dart';

const dailyBackupTask = 'deliverytrack-daily-backup';

/// Entry point for the WorkManager background isolate (best-effort daily
/// backup; Android may delay it for battery reasons).
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final repository = DeliveryRepository(DatabaseHelper.instance);
      await BackupService(repository, prefs).ensureDailyBackup();
      return true;
    } catch (_) {
      return false;
    }
  });
}

enum BackupKind { latest, daily, manual, safety }

extension BackupKindLabel on BackupKind {
  String get label => switch (this) {
        BackupKind.latest => 'Latest (automatic)',
        BackupKind.daily => 'Daily',
        BackupKind.manual => 'Manual',
        BackupKind.safety => 'Before restore',
      };
}

class BackupInfo {
  const BackupInfo(
      {required this.file, required this.kind, required this.modified});

  final File file;
  final BackupKind kind;
  final DateTime modified;

  String get name => p.basename(file.path);
}

class BackupData {
  const BackupData({required this.createdAt, required this.deliveries});

  final DateTime createdAt;
  final List<Delivery> deliveries;

  DeliveryTotals get totals => DeliveryTotals.fromList(deliveries);
}

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// JSON backups:
/// * `DeliveryTrack_latest.json` - rewritten after every add/edit/delete.
/// * `DeliveryTrack_daily_YYYY-MM-DD.json` - first snapshot of each day.
/// * `DeliveryTrack_manual_*.json` - "Back up now".
/// * `DeliveryTrack_before-restore_*.json` - safety copy taken before restore.
///
/// Files live in the app's private storage and, optionally, are copied to a
/// user-chosen folder so they can survive uninstalling the app.
class BackupService {
  BackupService(this._repository, this._prefs);

  final DeliveryRepository _repository;
  final SharedPreferences _prefs;

  static const formatId = 'deliverytrack-backup';
  static const formatVersion = 1;
  static const keepDaily = 30;
  static const keepManual = 20;
  static const keepSafety = 10;
  static const _mirrorKey = 'backup_mirror_directory';

  /// Last problem writing the private backup, if any.
  String? lastError;

  /// Last problem copying to the chosen backup folder, if any.
  String? mirrorError;

  /// Increments whenever backup state changes (for the Settings screen).
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  // ------------------------------------------------------------- location

  Future<Directory> backupDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'backups'));
    await dir.create(recursive: true);
    return dir;
  }

  String? get mirrorDirectory => _prefs.getString(_mirrorKey);

  /// Sets (or clears) the extra folder backups are copied to, and writes a
  /// backup there straight away. Returns an error message if it failed.
  Future<String?> setMirrorDirectory(String? path) async {
    if (path == null) {
      await _prefs.remove(_mirrorKey);
      mirrorError = null;
      changes.value++;
      return null;
    }
    await _prefs.setString(_mirrorKey, path);
    mirrorError = null;
    try {
      await _write(BackupKind.latest);
    } catch (e) {
      lastError = 'Backup failed: $e';
    }
    changes.value++;
    return mirrorError ?? lastError;
  }

  // ---------------------------------------------------------------- writing

  /// Immediate backup after every successful change. Never throws.
  Future<void> onDataChanged() async {
    try {
      await _write(BackupKind.latest);
      lastError = null;
    } catch (e) {
      lastError = 'Automatic backup failed: $e';
      changes.value++;
    }
    await ensureDailyBackup();
  }

  /// Creates today's dated backup if it doesn't exist yet. Never throws.
  Future<bool> ensureDailyBackup() async {
    try {
      final dir = await backupDirectory();
      final name = fileNameFor(BackupKind.daily, DateTime.now());
      if (await File(p.join(dir.path, name)).exists()) return false;
      await _write(BackupKind.daily);
      return true;
    } catch (e) {
      lastError = 'Daily backup failed: $e';
      changes.value++;
      return false;
    }
  }

  Future<File> createManualBackup() => _write(BackupKind.manual);

  Future<File> _write(BackupKind kind) async {
    final deliveries = await _repository.getAll(newestFirst: false);
    final now = DateTime.now();
    final content = encode(deliveries, now);
    decode(content); // Integrity self-check before anything touches disk.

    final dir = await backupDirectory();
    final name = fileNameFor(kind, now);
    final file = File(p.join(dir.path, name));
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(content, flush: true);
    await temp.rename(file.path);

    await _mirror(name, content);
    await _prune(dir);
    changes.value++;
    return file;
  }

  Future<void> _mirror(String name, String content) async {
    final folder = mirrorDirectory;
    if (folder == null) return;
    try {
      final dir = Directory(folder);
      await dir.create(recursive: true);
      await File(p.join(dir.path, name)).writeAsString(content, flush: true);
      mirrorError = null;
    } catch (e) {
      mirrorError = 'Could not copy backup to $folder. '
          'Choose the folder again or pick a different one. ($e)';
    }
  }

  Future<void> _prune(Directory dir) async {
    final files = await _backupFiles(dir);
    const limits = {
      BackupKind.daily: keepDaily,
      BackupKind.manual: keepManual,
      BackupKind.safety: keepSafety,
    };
    for (final entry in limits.entries) {
      final ofKind =
          files.where((f) => kindOf(p.basename(f.path)) == entry.key).toList()
            // Names embed sortable timestamps, so newest sorts first.
            ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
      for (final old in ofKind.skip(entry.value)) {
        try {
          await old.delete();
        } catch (_) {}
      }
    }
  }

  // ---------------------------------------------------------------- reading

  Future<List<BackupInfo>> listBackups() async {
    final dir = await backupDirectory();
    final infos = <BackupInfo>[];
    for (final file in await _backupFiles(dir)) {
      final kind = kindOf(p.basename(file.path));
      if (kind == null) continue;
      final stat = await file.stat();
      infos.add(BackupInfo(file: file, kind: kind, modified: stat.modified));
    }
    infos.sort((a, b) => b.modified.compareTo(a.modified));
    return infos;
  }

  Future<DateTime?> lastBackupTime() async {
    final backups = await listBackups();
    return backups.isEmpty ? null : backups.first.modified;
  }

  /// Reads and fully verifies a backup. Throws [BackupFormatException].
  Future<BackupData> readBackup(File file) async {
    final String content;
    try {
      content = await file.readAsString();
    } catch (e) {
      throw BackupFormatException('The file could not be read ($e).');
    }
    return decode(content);
  }

  /// Replaces all records with [data] after saving a safety backup of the
  /// current records.
  Future<void> restore(BackupData data) async {
    await _write(BackupKind.safety);
    await _repository.replaceAll(data.deliveries);
  }

  static Future<List<File>> _backupFiles(Directory dir) async {
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && kindOf(p.basename(entity.path)) != null) {
        files.add(entity);
      }
    }
    return files;
  }

  // ----------------------------------------------------------- file format

  static String fileNameFor(BackupKind kind, DateTime time) => switch (kind) {
        BackupKind.latest => 'DeliveryTrack_latest.json',
        BackupKind.daily =>
          'DeliveryTrack_daily_${DateFormatter.dayKey(time)}.json',
        BackupKind.manual =>
          'DeliveryTrack_manual_${DateFormatter.fileStamp(time)}.json',
        BackupKind.safety =>
          'DeliveryTrack_before-restore_${DateFormatter.fileStamp(time)}.json',
      };

  static BackupKind? kindOf(String name) {
    if (!name.startsWith('DeliveryTrack_') || !name.endsWith('.json')) {
      return null;
    }
    if (name == 'DeliveryTrack_latest.json') return BackupKind.latest;
    if (name.startsWith('DeliveryTrack_daily_')) return BackupKind.daily;
    if (name.startsWith('DeliveryTrack_manual_')) return BackupKind.manual;
    if (name.startsWith('DeliveryTrack_before-restore_')) {
      return BackupKind.safety;
    }
    return null;
  }

  static String encode(List<Delivery> deliveries, DateTime createdAt) {
    final totals = DeliveryTotals.fromList(deliveries);
    final data = <String, Object?>{
      'format': formatId,
      'version': formatVersion,
      'app': 'DeliveryTrack',
      'created_at': createdAt.toIso8601String(),
      'count': deliveries.length,
      'checksum': {
        'delivery_amount_sum': totals.amount,
        'delivery_fee_sum': totals.fee,
      },
      'deliveries': [for (final d in deliveries) d.toMap()],
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Parses and verifies a backup: format, version, every record, record
  /// count and amount/fee checksums. Throws [BackupFormatException].
  static BackupData decode(String source) {
    final Object? root;
    try {
      root = jsonDecode(source);
    } on FormatException {
      throw const BackupFormatException('The file is not valid JSON.');
    }
    if (root is! Map<String, dynamic>) {
      throw const BackupFormatException('Unexpected backup file structure.');
    }
    if (root['format'] != formatId) {
      throw const BackupFormatException(
          'This is not a DeliveryTrack backup file.');
    }
    final version = root['version'];
    if (version is! int || version < 1 || version > formatVersion) {
      throw BackupFormatException('Unsupported backup version: $version.');
    }
    final createdAt = DateTime.tryParse('${root['created_at']}');
    if (createdAt == null) {
      throw const BackupFormatException('The backup date is missing.');
    }
    final list = root['deliveries'];
    if (list is! List) {
      throw const BackupFormatException('The backup has no delivery list.');
    }

    final deliveries = <Delivery>[];
    final ids = <int>{};
    for (var i = 0; i < list.length; i++) {
      final delivery = _parseRecord(list[i], i + 1);
      if (!ids.add(delivery.id!)) {
        throw BackupFormatException(
            'Record ${i + 1} repeats id ${delivery.id}.');
      }
      deliveries.add(delivery);
    }

    final expectedCount = root['count'];
    if (expectedCount != deliveries.length) {
      throw BackupFormatException(
          'Record count does not match (expected $expectedCount, found '
          '${deliveries.length}). The file may be incomplete.');
    }
    final checksum = root['checksum'];
    final totals = DeliveryTotals.fromList(deliveries);
    if (checksum is! Map ||
        checksum['delivery_amount_sum'] != totals.amount ||
        checksum['delivery_fee_sum'] != totals.fee) {
      throw const BackupFormatException(
          'Checksum mismatch: the totals in this file have been altered or '
          'the file is damaged.');
    }
    return BackupData(createdAt: createdAt, deliveries: deliveries);
  }

  static Delivery _parseRecord(Object? item, int n) {
    if (item is! Map) {
      throw BackupFormatException('Record $n is malformed.');
    }
    final id = item['id'];
    final location = item['location'];
    final amount = item['delivery_amount'];
    final fee = item['delivery_fee'];
    final date = item['delivery_date'];
    final createdAt = item['created_at'];
    final updatedAt = item['updated_at'];
    final notes = item['notes'];

    if (id is! int || id <= 0) {
      throw BackupFormatException('Record $n has an invalid id.');
    }
    if (location is! String || location.trim().isEmpty) {
      throw BackupFormatException('Record $n has no location.');
    }
    if (amount is! int || amount < 0) {
      throw BackupFormatException('Record $n has an invalid delivery amount.');
    }
    if (fee is! int || fee < 0) {
      throw BackupFormatException('Record $n has an invalid delivery fee.');
    }
    if (date is! String || DateTime.tryParse(date) == null) {
      throw BackupFormatException('Record $n has an invalid delivery date.');
    }
    if (createdAt is! int || updatedAt is! int) {
      throw BackupFormatException('Record $n has invalid timestamps.');
    }
    if (notes != null && notes is! String) {
      throw BackupFormatException('Record $n has invalid notes.');
    }
    return Delivery(
      id: id,
      location: location,
      deliveryAmount: amount,
      deliveryFee: fee,
      deliveryDate: date,
      createdAt: createdAt,
      updatedAt: updatedAt,
      notes: notes as String?,
    );
  }
}
