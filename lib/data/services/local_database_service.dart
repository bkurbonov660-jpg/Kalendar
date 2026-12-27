import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/app_currency.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/expense_item.dart';
import '../../domain/models/financial_goal.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/shift_template.dart';

/// Fast, local-only SQLite database storing shifts, goals, expenses, templates,
/// settings, and cached exchange rates.
class LocalDatabaseService {
  LocalDatabaseService({this.inMemory = false, this.customPath});

  final bool inMemory;
  final String? customPath;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = inMemory
        ? inMemoryDatabasePath
        : (customPath ?? p.join(await getDatabasesPath(), 'ritm_v1.db'));
    return openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE shifts (
            date_key TEXT PRIMARY KEY,
            type TEXT NOT NULL,
            income REAL NOT NULL DEFAULT 0,
            bonus REAL NOT NULL DEFAULT 0,
            overtime REAL NOT NULL DEFAULT 0,
            penalty REAL NOT NULL DEFAULT 0,
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            mood TEXT,
            is_confirmed INTEGER NOT NULL DEFAULT 0,
            confirmed_at TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE goals (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            target_amount REAL NOT NULL,
            saved_amount REAL NOT NULL DEFAULT 0,
            currency TEXT NOT NULL,
            deadline TEXT NOT NULL,
            is_primary INTEGER NOT NULL DEFAULT 0,
            is_emergency_fund INTEGER NOT NULL DEFAULT 0,
            share_percent INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE expenses (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            amount REAL NOT NULL,
            currency TEXT NOT NULL,
            category TEXT NOT NULL,
            is_recurring INTEGER NOT NULL DEFAULT 1,
            date TEXT NOT NULL,
            is_paid INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE templates (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            default_income REAL NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE exchange_rates (
            code TEXT PRIMARY KEY,
            rub_per_unit REAL NOT NULL,
            updated_at TEXT NOT NULL,
            source TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute(
              'ALTER TABLE shifts ADD COLUMN is_confirmed INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
          try {
            await db.execute(
              'ALTER TABLE shifts ADD COLUMN confirmed_at TEXT',
            );
          } catch (_) {}
        }
      },
    );
  }

  // ---- Shifts ----

  Future<Map<String, Shift>> loadShifts() async {
    final db = await database;
    final rows = await db.query('shifts');
    final map = <String, Shift>{};
    for (final row in rows) {
      final s = Shift.fromMap(row);
      if (s.dateKey.isNotEmpty) map[s.dateKey] = s;
    }
    return map;
  }

  Future<void> upsertShift(Shift shift) async {
    final db = await database;
    await db.insert(
      'shifts',
      shift.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertShiftsBatch(List<Shift> shifts) async {
    if (shifts.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final s in shifts) {
      batch.insert(
        'shifts',
        s.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteShift(String dateKey) async {
    final db = await database;
    await db.delete('shifts', where: 'date_key = ?', whereArgs: [dateKey]);
  }

  Future<void> deleteShiftsBatch(List<String> dateKeys) async {
    if (dateKeys.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final k in dateKeys) {
      batch.delete('shifts', where: 'date_key = ?', whereArgs: [k]);
    }
    await batch.commit(noResult: true);
  }

  // ---- Goals ----

  Future<List<FinancialGoal>> loadGoals() async {
    final db = await database;
    final rows = await db.query('goals', orderBy: 'created_at ASC');
    return rows.map(FinancialGoal.fromMap).toList();
  }

  Future<void> upsertGoal(FinancialGoal goal) async {
    final db = await database;
    await db.insert(
      'goals',
      goal.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteGoal(String id) async {
    final db = await database;
    await db.delete('goals', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Expenses ----

  Future<List<ExpenseItem>> loadExpenses() async {
    final db = await database;
    final rows = await db.query('expenses', orderBy: 'date DESC');
    return rows.map(ExpenseItem.fromMap).toList();
  }

  Future<void> upsertExpense(ExpenseItem expense) async {
    final db = await database;
    await db.insert(
      'expenses',
      expense.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteExpense(String id) async {
    final db = await database;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Templates ----

  Future<List<ShiftTemplate>> loadTemplates() async {
    final db = await database;
    final rows = await db.query('templates');
    if (rows.isEmpty) return ShiftTemplate.defaults();
    return rows.map(ShiftTemplate.fromMap).toList();
  }

  Future<void> upsertTemplate(ShiftTemplate tpl) async {
    final db = await database;
    await db.insert(
      'templates',
      tpl.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTemplate(String id) async {
    final db = await database;
    await db.delete('templates', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Settings ----

  Future<AppSettings> loadSettings() async {
    final db = await database;
    final rows = await db.query('settings');
    final map = <String, String>{};
    for (final row in rows) {
      map[row['key'].toString()] = row['value'].toString();
    }
    return AppSettings.fromKeyValueMap(map);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    final batch = db.batch();
    settings.toKeyValueMap().forEach((k, v) {
      batch.insert(
        'settings',
        {'key': k, 'value': v},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await batch.commit(noResult: true);
  }

  // ---- Exchange rates ----

  Future<ExchangeRateSnapshot> loadExchangeRates() async {
    final db = await database;
    final rows = await db.query('exchange_rates');
    if (rows.isEmpty) return ExchangeRateSnapshot.fallback();

    final map = AppCurrency.defaultRates();
    DateTime updatedAt = DateTime(2026, 12, 26);
    String source = 'Кэш SQLite';

    for (final row in rows) {
      final cur = AppCurrency.fromCode(row['code']?.toString());
      final rate = (row['rub_per_unit'] as num?)?.toDouble();
      if (rate != null && rate > 0) map[cur] = rate;
      final dt = DateTime.tryParse(row['updated_at']?.toString() ?? '');
      if (dt != null) updatedAt = dt;
      final src = row['source']?.toString();
      if (src != null && src.isNotEmpty) source = src;
    }

    return ExchangeRateSnapshot(
      rubPerUnit: map,
      updatedAt: updatedAt,
      source: source,
      isFallback: false,
    );
  }

  Future<void> saveExchangeRates(ExchangeRateSnapshot snapshot) async {
    final db = await database;
    final batch = db.batch();
    final updatedIso = snapshot.updatedAt.toIso8601String();
    snapshot.rubPerUnit.forEach((cur, rate) {
      batch.insert(
        'exchange_rates',
        {
          'code': cur.code,
          'rub_per_unit': rate,
          'updated_at': updatedIso,
          'source': snapshot.source,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await batch.commit(noResult: true);
  }

  // ---- Backup JSON Export / Import ----

  Future<String> exportBackupJson() async {
    final shifts = await loadShifts();
    final goals = await loadGoals();
    final expenses = await loadExpenses();
    final templates = await loadTemplates();
    final settings = await loadSettings();
    final payload = {
      'app': 'ritm',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'settings': settings.toKeyValueMap(),
      'shifts': shifts.values.map((s) => s.toMap()).toList(),
      'goals': goals.map((g) => g.toMap()).toList(),
      'expenses': expenses.map((e) => e.toMap()).toList(),
      'templates': templates.map((t) => t.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<({int shifts, int goals, int expenses})> importBackupJson(
    String rawJson,
  ) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Неверный формат резервной копии JSON.');
    }

    final db = await database;
    var sCount = 0;
    var gCount = 0;
    var eCount = 0;

    await db.transaction((txn) async {
      final shiftsRaw = decoded['shifts'];
      if (shiftsRaw is List) {
        await txn.delete('shifts');
        for (final item in shiftsRaw) {
          if (item is Map) {
            final shift = Shift.fromMap(Map<String, dynamic>.from(item));
            if (shift.dateKey.isNotEmpty) {
              await txn.insert(
                'shifts',
                shift.toMap(),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              sCount++;
            }
          }
        }
      }

      final goalsRaw = decoded['goals'];
      if (goalsRaw is List) {
        await txn.delete('goals');
        for (final item in goalsRaw) {
          if (item is Map) {
            final goal = FinancialGoal.fromMap(Map<String, dynamic>.from(item));
            await txn.insert(
              'goals',
              goal.toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            gCount++;
          }
        }
      }

      final expensesRaw = decoded['expenses'];
      if (expensesRaw is List) {
        await txn.delete('expenses');
        for (final item in expensesRaw) {
          if (item is Map) {
            final exp = ExpenseItem.fromMap(Map<String, dynamic>.from(item));
            await txn.insert(
              'expenses',
              exp.toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            eCount++;
          }
        }
      }

      final tplRaw = decoded['templates'];
      if (tplRaw is List) {
        await txn.delete('templates');
        for (final item in tplRaw) {
          if (item is Map) {
            final tpl = ShiftTemplate.fromMap(Map<String, dynamic>.from(item));
            await txn.insert(
              'templates',
              tpl.toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      final settingsRaw = decoded['settings'];
      if (settingsRaw is Map) {
        await txn.delete('settings');
        settingsRaw.forEach((k, v) {
          txn.insert(
            'settings',
            {'key': k.toString(), 'value': v.toString()},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        });
      }
    });

    return (shifts: sCount, goals: gCount, expenses: eCount);
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('shifts');
      await txn.delete('goals');
      await txn.delete('expenses');
      await txn.delete('templates');
      await txn.delete('settings');
    });
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
