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

  Future<void> seedIfEmpty() async {
    final db = await database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM expenses'),
    );
    if (count != 0) return;
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final samples = <ExpenseTransaction>[
      _sample(
        'QAB12CD3EF',
        1450,
        ExpenseCategory.buyGoods,
        'Naivas Supermarket',
        day.add(const Duration(hours: 14, minutes: 22)),
      ),
      _sample(
        'QAC23DE4FG',
        2200,
        ExpenseCategory.paybill,
        'Kenya Power',
        day.add(const Duration(hours: 9, minutes: 15)),
      ),
      _sample(
        'QAD34EF5GH',
        1500,
        ExpenseCategory.sendMoney,
        'John Kamau',
        day
            .subtract(const Duration(days: 1))
            .add(const Duration(hours: 18, minutes: 40)),
      ),
      _sample(
        'QAE45FG6HJ',
        250,
        ExpenseCategory.airtime,
        'Safaricom Airtime',
        day
            .subtract(const Duration(days: 1))
            .add(const Duration(hours: 11, minutes: 5)),
      ),
      _sample(
        'QAF56GH7JK',
        1850,
        ExpenseCategory.buyGoods,
        'Java House',
        day
            .subtract(const Duration(days: 2))
            .add(const Duration(hours: 13, minutes: 18)),
      ),
      _sample(
        'QAG67HJ8KL',
        1200,
        ExpenseCategory.paybill,
        'Nairobi Water',
        day
            .subtract(const Duration(days: 3))
            .add(const Duration(hours: 16, minutes: 50)),
      ),
      _sample(
        'QAH78JK9LM',
        1850,
        ExpenseCategory.buyGoods,
        'Quickmart',
        day.subtract(const Duration(days: 8)).add(const Duration(hours: 12)),
      ),
      _sample(
        'QAJ89KL0MN',
        950,
        ExpenseCategory.airtime,
        'Safaricom Airtime',
        day.subtract(const Duration(days: 9)).add(const Duration(hours: 10)),
      ),
      _sample(
        'QAK90LM1NP',
        1600,
        ExpenseCategory.sendMoney,
        'Mary Wanjiku',
        day.subtract(const Duration(days: 10)).add(const Duration(hours: 14)),
      ),
      _sample(
        'QAL01MN2PQ',
        700,
        ExpenseCategory.paybill,
        'Nairobi Water',
        day.subtract(const Duration(days: 11)).add(const Duration(hours: 9)),
      ),
      _sample(
        'QAM12NP3QR',
        2200,
        ExpenseCategory.paybill,
        'Kenya Power',
        day.subtract(const Duration(days: 12)).add(const Duration(hours: 16)),
      ),
      _sample(
        'QAN23PQ4RS',
        1200,
        ExpenseCategory.buyGoods,
        'Local Market',
        day.subtract(const Duration(days: 13)).add(const Duration(hours: 11)),
      ),
      _sample(
        'QAP34QR5ST',
        1100,
        ExpenseCategory.sendMoney,
        'Peter Mwangi',
        day.subtract(const Duration(days: 14)).add(const Duration(hours: 15)),
      ),
    ];
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final item in samples) {
        batch.insert(
          'expenses',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> removeSamples() async {
    await (await database).delete('expenses', where: "source = 'sample'");
  }

  ExpenseTransaction _sample(
    String code,
    double amount,
    ExpenseCategory category,
    String merchant,
    DateTime date,
  ) {
    return ExpenseTransaction(
      code: code,
      amount: amount,
      category: category,
      merchant: merchant,
      occurredAt: date,
      rawMessage: 'Local sample transaction',
      source: 'sample',
    );
  }
}
