import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/expense_transaction.dart';

class TransactionDatabase {
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final root = await getDatabasesPath();
    _database = await openDatabase(
      path.join(root, 'expenditure_tracker.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE expenses (
            code TEXT PRIMARY KEY,
            amount REAL NOT NULL,
            category TEXT NOT NULL,
            merchant TEXT NOT NULL,
            occurred_at INTEGER NOT NULL,
            raw_message TEXT NOT NULL,
            source TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX expenses_occurred_at ON expenses(occurred_at)',
        );
      },
      onOpen: (db) async {
        await db.delete('expenses', where: "source = 'sample'");
      },
    );
    return _database!;
  }

  Future<List<ExpenseTransaction>> getAll() async {
    final rows = await (await database).query(
      'expenses',
      orderBy: 'occurred_at DESC',
    );
    return rows.map(ExpenseTransaction.fromMap).toList(growable: false);
  }

  Future<bool> insert(ExpenseTransaction transaction) async {
    final id = await (await database).insert(
      'expenses',
      transaction.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id != 0;
  }
}
