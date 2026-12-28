import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/app_currency.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/expense_item.dart';
import '../../domain/models/financial_goal.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/shift_template.dart';
import 'encryption_service.dart';

/// Encrypted local-only SQLite database storing shifts, goals, expenses,
/// templates, and settings inside `encrypted_store` with AES-256-GCM payloads
/// and HMAC-SHA256 opaque keys (zero plaintext personal data in the .db file).
class LocalDatabaseService {
  LocalDatabaseService({
    this.inMemory = false,
    this.customPath,
    EncryptionService? encryptionService,
  }) : encryption = encryptionService ?? EncryptionService();

  static const _bucketShifts = 's';
  static const _bucketGoals = 'g';
  static const _bucketExpenses = 'e';
  static const _bucketTemplates = 't';
  static const _bucketSettings = 'k';
  static const _settingsDocId = 'app_settings_v1';

  final bool inMemory;
  final String? customPath;
  final EncryptionService encryption;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    await encryption.initialize();
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = inMemory
        ? inMemoryDatabasePath
        : (customPath ?? p.join(await getDatabasesPath(), 'ritm_v1.db'));
    return openDatabase(
      dbPath,
      version: 3,
      onCreate: (db, _) async {
        await _createEncryptedSchema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await _createEncryptedSchema(db);
        if (oldVersion < 3) {
          await _migrateLegacyPlaintextTables(db);
        }
      },
      onOpen: (db) async {
        await _createEncryptedSchema(db);
        await _migrateLegacyPlaintextTables(db);
      },
    );
  }

  Future<void> _createEncryptedSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS encrypted_store (
        bucket TEXT NOT NULL,
        id TEXT NOT NULL,
        payload TEXT NOT NULL,
        PRIMARY KEY (bucket, id)
      )
    ''');
    // Public CBR exchange rates contain zero personal data.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS exchange_rates (
        code TEXT PRIMARY KEY,
        rub_per_unit REAL NOT NULL,
        updated_at TEXT NOT NULL,
        source TEXT NOT NULL
      )
    ''');
  }

  /// Automatically encrypts any legacy v1/v2 plaintext rows into `encrypted_store`
  /// and wipes the old plaintext tables so zero readable user data remains on disk.
  Future<void> _migrateLegacyPlaintextTables(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final existing = tables.map((r) => r['name'].toString()).toSet();
    var migratedAny = false;

    if (existing.contains('shifts')) {
      final rows = await db.query('shifts');
      if (rows.isNotEmpty) {
        for (final row in rows) {
          final s = Shift.fromMap(row);
          if (s.dateKey.isNotEmpty) {
            await _putEncrypted(db, _bucketShifts, s.dateKey, s.toMap());
            migratedAny = true;
          }
        }
        await db.delete('shifts');
      }
      await db.execute('DROP TABLE IF EXISTS shifts');
      migratedAny = true;
    }

    if (existing.contains('goals')) {
      final rows = await db.query('goals');
      if (rows.isNotEmpty) {
        for (final row in rows) {
          final g = FinancialGoal.fromMap(row);
          await _putEncrypted(db, _bucketGoals, g.id, g.toMap());
          migratedAny = true;
        }
        await db.delete('goals');
      }
      await db.execute('DROP TABLE IF EXISTS goals');
      migratedAny = true;
    }

    if (existing.contains('expenses')) {
      final rows = await db.query('expenses');
      if (rows.isNotEmpty) {
        for (final row in rows) {
          final e = ExpenseItem.fromMap(row);
          await _putEncrypted(db, _bucketExpenses, e.id, e.toMap());
          migratedAny = true;
        }
        await db.delete('expenses');
      }
      await db.execute('DROP TABLE IF EXISTS expenses');
      migratedAny = true;
    }

    if (existing.contains('templates')) {
      final rows = await db.query('templates');
      if (rows.isNotEmpty) {
        for (final row in rows) {
          final t = ShiftTemplate.fromMap(row);
          await _putEncrypted(db, _bucketTemplates, t.id, t.toMap());
          migratedAny = true;
        }
        await db.delete('templates');
      }
      await db.execute('DROP TABLE IF EXISTS templates');
      migratedAny = true;
    }

    if (existing.contains('settings')) {
      final rows = await db.query('settings');
      if (rows.isNotEmpty) {
        final kv = <String, String>{};
        for (final row in rows) {
          kv[row['key'].toString()] = row['value'].toString();
        }
        await _putEncrypted(db, _bucketSettings, _settingsDocId, kv);
        await db.delete('settings');
        migratedAny = true;
      }
      await db.execute('DROP TABLE IF EXISTS settings');
      migratedAny = true;
    }

    if (migratedAny && !inMemory) {
      // Rewrite database pages so deleted plaintext remnants are purged.
      try {
        await db.execute('VACUUM');
      } catch (_) {}
    }
  }

  Future<void> _putEncrypted(
    DatabaseExecutor executor,
    String bucket,
    String logicalId,
    Map<String, dynamic> map,
  ) async {
    final key = await encryption.opaqueKey(bucket, logicalId);
    final payload = await encryption.encryptJson(map);
    await executor.insert(
      'encrypted_store',
      {'bucket': bucket, 'id': key, 'payload': payload},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> _loadBucket(
    DatabaseExecutor executor,
    String bucket,
  ) async {
    final rows = await executor.query(
      'encrypted_store',
      columns: ['payload'],
      where: 'bucket = ?',
      whereArgs: [bucket],
    );
    final out = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        final decrypted = await encryption.decryptJson(
          row['payload'].toString(),
        );
        out.add(decrypted);
      } catch (_) {
        // Ignore tampered/corrupt rows instead of crashing startup.
      }
    }
    return out;
  }

  Future<void> _deleteEncrypted(
    DatabaseExecutor executor,
    String bucket,
    String logicalId,
  ) async {
    final key = await encryption.opaqueKey(bucket, logicalId);
    await executor.delete(
      'encrypted_store',
      where: 'bucket = ? AND id = ?',
      whereArgs: [bucket, key],
    );
  }

  // ---- Shifts ----

  Future<Map<String, Shift>> loadShifts() async {
    final db = await database;
    final maps = await _loadBucket(db, _bucketShifts);
    final out = <String, Shift>{};
    for (final m in maps) {
      final s = Shift.fromMap(m);
      if (s.dateKey.isNotEmpty) out[s.dateKey] = s;
    }
    return out;
  }

  Future<void> upsertShift(Shift shift) async {
    final db = await database;
    await _putEncrypted(db, _bucketShifts, shift.dateKey, shift.toMap());
  }

  Future<void> upsertShiftsBatch(List<Shift> shifts) async {
    if (shifts.isEmpty) return;
    final db = await database;
    final items = <(String, String)>[];
    for (final s in shifts) {
      items.add((
        await encryption.opaqueKey(_bucketShifts, s.dateKey),
        await encryption.encryptJson(s.toMap()),
      ));
    }
    final batch = db.batch();
    for (final item in items) {
      batch.insert(
        'encrypted_store',
        {'bucket': _bucketShifts, 'id': item.$1, 'payload': item.$2},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteShift(String dateKey) async {
    final db = await database;
    await _deleteEncrypted(db, _bucketShifts, dateKey);
  }

  Future<void> deleteShiftsBatch(List<String> dateKeys) async {
    if (dateKeys.isEmpty) return;
    final db = await database;
    final keys = [
      for (final k in dateKeys) await encryption.opaqueKey(_bucketShifts, k),
    ];
    final batch = db.batch();
    for (final key in keys) {
      batch.delete(
        'encrypted_store',
        where: 'bucket = ? AND id = ?',
        whereArgs: [_bucketShifts, key],
      );
    }
    await batch.commit(noResult: true);
  }

  // ---- Goals ----

  Future<List<FinancialGoal>> loadGoals() async {
    final db = await database;
    final maps = await _loadBucket(db, _bucketGoals);
    final list = maps.map(FinancialGoal.fromMap).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  Future<void> upsertGoal(FinancialGoal goal) async {
    final db = await database;
    await _putEncrypted(db, _bucketGoals, goal.id, goal.toMap());
  }

  Future<void> deleteGoal(String id) async {
    final db = await database;
    await _deleteEncrypted(db, _bucketGoals, id);
  }

  // ---- Expenses ----

  Future<List<ExpenseItem>> loadExpenses() async {
    final db = await database;
    final maps = await _loadBucket(db, _bucketExpenses);
    final list = maps.map(ExpenseItem.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> upsertExpense(ExpenseItem expense) async {
    final db = await database;
    await _putEncrypted(db, _bucketExpenses, expense.id, expense.toMap());
  }

  Future<void> deleteExpense(String id) async {
    final db = await database;
    await _deleteEncrypted(db, _bucketExpenses, id);
  }

  // ---- Templates ----

  Future<List<ShiftTemplate>> loadTemplates() async {
    final db = await database;
    final maps = await _loadBucket(db, _bucketTemplates);
    if (maps.isEmpty) return ShiftTemplate.defaults();
    return maps.map(ShiftTemplate.fromMap).toList();
  }

  Future<void> upsertTemplate(ShiftTemplate tpl) async {
    final db = await database;
    await _putEncrypted(db, _bucketTemplates, tpl.id, tpl.toMap());
  }

  Future<void> deleteTemplate(String id) async {
    final db = await database;
    await _deleteEncrypted(db, _bucketTemplates, id);
  }

  // ---- Settings ----

  Future<AppSettings> loadSettings() async {
    final db = await database;
    final key = await encryption.opaqueKey(_bucketSettings, _settingsDocId);
    final rows = await db.query(
      'encrypted_store',
      columns: ['payload'],
      where: 'bucket = ? AND id = ?',
      whereArgs: [_bucketSettings, key],
      limit: 1,
    );
    if (rows.isEmpty) return const AppSettings();
    try {
      final map = await encryption.decryptJson(rows.first['payload'].toString());
      return AppSettings.fromKeyValueMap(
        map.map((k, v) => MapEntry(k, v.toString())),
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    await _putEncrypted(
      db,
      _bucketSettings,
      _settingsDocId,
      settings.toKeyValueMap(),
    );
  }

  // ---- Exchange rates (public CBR data) ----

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

  // ---- Backup Export / Import (supports AES-256-GCM password encryption) ----

  Future<String> exportBackupJson({String? password}) async {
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
    final plain = const JsonEncoder.withIndent('  ').convert(payload);
    if (password != null && password.trim().isNotEmpty) {
      return encryption.encryptBackup(plain, password);
    }
    return plain;
  }

  bool isEncryptedBackup(String rawPayload) =>
      encryption.isEncryptedBackup(rawPayload);

  Future<({int shifts, int goals, int expenses})> importBackupJson(
    String rawPayload, {
    String? password,
  }) async {
    final plainJson = await encryption.decryptBackup(
      rawPayload,
      password: password,
    );
    final decoded = jsonDecode(plainJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Неверный формат резервной копии JSON.');
    }

    final db = await database;
    var sCount = 0;
    var gCount = 0;
    var eCount = 0;

    // Pre-encrypt everything before replacing DB inside a single transaction.
    final shiftEntries = <(String, String)>[];
    if (decoded['shifts'] is List) {
      for (final item in decoded['shifts'] as List) {
        if (item is Map) {
          final shift = Shift.fromMap(Map<String, dynamic>.from(item));
          if (shift.dateKey.isNotEmpty) {
            shiftEntries.add((
              await encryption.opaqueKey(_bucketShifts, shift.dateKey),
              await encryption.encryptJson(shift.toMap()),
            ));
            sCount++;
          }
        }
      }
    }

    final goalEntries = <(String, String)>[];
    if (decoded['goals'] is List) {
      for (final item in decoded['goals'] as List) {
        if (item is Map) {
          final goal = FinancialGoal.fromMap(Map<String, dynamic>.from(item));
          goalEntries.add((
            await encryption.opaqueKey(_bucketGoals, goal.id),
            await encryption.encryptJson(goal.toMap()),
          ));
          gCount++;
        }
      }
    }

    final expenseEntries = <(String, String)>[];
    if (decoded['expenses'] is List) {
      for (final item in decoded['expenses'] as List) {
        if (item is Map) {
          final exp = ExpenseItem.fromMap(Map<String, dynamic>.from(item));
          expenseEntries.add((
            await encryption.opaqueKey(_bucketExpenses, exp.id),
            await encryption.encryptJson(exp.toMap()),
          ));
          eCount++;
        }
      }
    }

    final tplEntries = <(String, String)>[];
    if (decoded['templates'] is List) {
      for (final item in decoded['templates'] as List) {
        if (item is Map) {
          final tpl = ShiftTemplate.fromMap(Map<String, dynamic>.from(item));
          tplEntries.add((
            await encryption.opaqueKey(_bucketTemplates, tpl.id),
            await encryption.encryptJson(tpl.toMap()),
          ));
        }
      }
    }

    String? settingsId;
    String? settingsPayload;
    if (decoded['settings'] is Map) {
      final rawSettings = Map<String, dynamic>.from(decoded['settings'] as Map);
      final normalized = rawSettings.map((k, v) => MapEntry(k, v.toString()));
      settingsId = await encryption.opaqueKey(_bucketSettings, _settingsDocId);
      settingsPayload = await encryption.encryptJson(normalized);
    }

    await db.transaction((txn) async {
      await txn.delete('encrypted_store');
      for (final e in shiftEntries) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketShifts, 'id': e.$1, 'payload': e.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final e in goalEntries) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketGoals, 'id': e.$1, 'payload': e.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final e in expenseEntries) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketExpenses, 'id': e.$1, 'payload': e.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final e in tplEntries) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketTemplates, 'id': e.$1, 'payload': e.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (settingsId != null && settingsPayload != null) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketSettings, 'id': settingsId, 'payload': settingsPayload},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    return (shifts: sCount, goals: gCount, expenses: eCount);
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.delete('encrypted_store');
    if (!inMemory) {
      try {
        await db.execute('VACUUM');
      } catch (_) {}
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
