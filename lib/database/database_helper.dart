import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Opens the local SQLite database. All data lives on the device.
class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const databaseName = 'delivery_track.db';
  static const databaseVersion = 1;
  static const table = 'deliveries';

  static const createTableSql = '''
CREATE TABLE deliveries (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    location TEXT NOT NULL,
    delivery_amount INTEGER NOT NULL,
    delivery_fee INTEGER NOT NULL,
    delivery_date TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    notes TEXT
)''';

  Future<Database>? _database;

  Future<Database> get database => _database ??= _open();

  Future<Database> _open() async {
    final directory = await getDatabasesPath();
    return openDatabase(
      p.join(directory, databaseName),
      version: databaseVersion,
      onCreate: (db, version) async {
        await db.execute(createTableSql);
        await db.execute(
            'CREATE INDEX idx_deliveries_date ON deliveries(delivery_date)');
      },
    );
  }
}
