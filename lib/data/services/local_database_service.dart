import 'dart:convert';

import 'package:flutter/foundation.dart';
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
/// bound via AAD to opaque HMAC-SHA256 keys (zero plaintext personal data in the .db file).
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

  static const _maxShiftsImport = 20000;
  static const _maxItemsImport = 2000;
  static const _maxSettingValueLength = 100000;

  final bool inMemory;
  final String? customPath;
  final EncryptionService encryption;

  Database? _db;
  Future<Database>? _openFuture;
  Future<void>? _closeFuture;
  int lastDecryptionErrors = 0;

  void resetDecryptionErrors() => lastDecryptionErrors = 0;

  Future<Database> get database async {
    while (_closeFuture != null) {
      await _closeFuture;
    }
    if (_db != null) return _db!;
    final existing = _openFuture;
    if (existing != null) return existing;

    late final Future<Database> future;
    future = _open().then((db) {
      _db = db;
      return db;
    }).whenComplete(() {
      if (identical(_openFuture, future)) {
        _openFuture = null;
      }
    });
    _openFuture = future;
    return future;
  }

  Future<Database> _open() async {
    final dbPath = inMemory
        ? inMemoryDatabasePath
        : (customPath ?? p.join(await getDatabasesPath(), 'ritm_v1.db'));
    var openedEncryptedCount = 0;
    final db = await openDatabase(
      dbPath,
      version: 4,
      onConfigure: (db) async {
        // Ensure freed SQLite pages are overwritten with zeroes immediately.
        await db.execute('PRAGMA secure_delete = ON');
      },
      onCreate: (db, _) async {
        await _createEncryptedSchema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Keep DDL only inside onUpgrade; data migration runs post-open
        // after encryption key verification succeeds.
        await _createEncryptedSchema(db);
        await _ensureExchangeRatesColumns(db);
      },
      onOpen: (db) async {
        await _createEncryptedSchema(db);
        await _ensureExchangeRatesColumns(db);
        final rows = await db.rawQuery(
          'SELECT COUNT(*) AS cnt FROM encrypted_store',
        );
        openedEncryptedCount = (rows.first['cnt'] as num?)?.toInt() ?? 0;
      },
    );

    try {
      // Refuse silently generating a brand-new key if encrypted rows already exist.
      await encryption.initialize(
        refuseKeyRegenIfMissing: openedEncryptedCount > 0,
      );

      // Run legacy plaintext migration and ENC1->ENC2 upgrade in one transaction.
      final migrationResult = await db.transaction((txn) async {
        final migratedPlaintext = await _migrateLegacyPlaintextTables(txn);
        final migratedV1 = await _reencryptLegacyV1Rows(txn);
        return migratedPlaintext || migratedV1;
      });

      if (!inMemory) {
        var needsVacuum = migrationResult;
        if (!needsVacuum) {
          final freelistRows = await db.rawQuery('PRAGMA freelist_count');
          final freelistCount =
              (freelistRows.firstOrNull?['freelist_count'] as num?)?.toInt() ??
              0;
          needsVacuum = freelistCount > 0;
        }
        if (needsVacuum) {
          await _vacuumAndCheckpoint(db);
        }
      }
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<bool> _vacuumAndCheckpoint(Database db) async {
    await db.execute('VACUUM');
    try {
      final rows = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      if (rows.isNotEmpty) {
        final busy = (rows.first['busy'] as num?)?.toInt() ?? 0;
        if (busy != 0) {
          debugPrint('WAL checkpoint incomplete (busy=$busy).');
          return false;
        }
      }
      return true;
    } catch (e) {
      // Journal mode may be DELETE rather than WAL.
      debugPrint('WAL checkpoint skipped: $e');
      return false;
    }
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
        source TEXT NOT NULL,
        is_manual INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  Future<void> _ensureExchangeRatesColumns(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(exchange_rates)');
    final names = cols.map((r) => r['name'].toString()).toSet();
    if (!names.contains('is_manual')) {
      await db.execute(
        'ALTER TABLE exchange_rates ADD COLUMN is_manual INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  /// Encrypts legacy v1/v2 plaintext rows into `encrypted_store` and drops the old tables
  /// only when every row in a table migrated cleanly.
  /// Returns `true` if any legacy table was found and removed (caller must VACUUM outside txn).
  Future<bool> _migrateLegacyPlaintextTables(DatabaseExecutor executor) async {
    final tables = await executor.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final existing = tables.map((r) => r['name'].toString()).toSet();
    var migratedAny = false;

    if (existing.contains('shifts')) {
      final rows = await executor.query('shifts');
      var failed = 0;
      for (final row in rows) {
        try {
          final s = Shift.fromMap(row);
          await _putEncrypted(executor, _bucketShifts, s.dateKey, s.toMap());
        } catch (_) {
          failed++;
          lastDecryptionErrors++;
        }
      }
      if (failed == 0) {
        await executor.delete('shifts');
        await executor.execute('DROP TABLE IF EXISTS shifts');
        migratedAny = true;
      }
    }

    if (existing.contains('goals')) {
      final rows = await executor.query('goals');
      var failed = 0;
      for (final row in rows) {
        try {
          final g = FinancialGoal.fromMap(row);
          await _putEncrypted(executor, _bucketGoals, g.id, g.toMap());
        } catch (_) {
          failed++;
          lastDecryptionErrors++;
        }
      }
      if (failed == 0) {
        await executor.delete('goals');
        await executor.execute('DROP TABLE IF EXISTS goals');
        migratedAny = true;
      }
    }

    if (existing.contains('expenses')) {
      final rows = await executor.query('expenses');
      var failed = 0;
      for (final row in rows) {
        try {
          final e = ExpenseItem.fromMap(row);
          await _putEncrypted(executor, _bucketExpenses, e.id, e.toMap());
        } catch (_) {
          failed++;
          lastDecryptionErrors++;
        }
      }
      if (failed == 0) {
        await executor.delete('expenses');
        await executor.execute('DROP TABLE IF EXISTS expenses');
        migratedAny = true;
      }
    }

    if (existing.contains('templates')) {
      final rows = await executor.query('templates');
      var failed = 0;
      for (final row in rows) {
        try {
          final t = ShiftTemplate.fromMap(row);
          await _putEncrypted(executor, _bucketTemplates, t.id, t.toMap());
        } catch (_) {
          failed++;
          lastDecryptionErrors++;
        }
      }
      if (failed == 0) {
        await executor.delete('templates');
        await executor.execute('DROP TABLE IF EXISTS templates');
        migratedAny = true;
      }
    }

    if (existing.contains('settings')) {
      final rows = await executor.query('settings');
      var failed = 0;
      if (rows.isNotEmpty) {
        try {
          final kv = <String, String>{};
          for (final row in rows) {
            final k = row['key']?.toString() ?? '';
            final v = row['value'];
            if (AppSettings.knownKeys.contains(k) && v != null) {
              kv[k] = v.toString();
            }
          }
          await _putEncrypted(executor, _bucketSettings, _settingsDocId, kv);
        } catch (_) {
          failed++;
          lastDecryptionErrors++;
        }
      }
      if (failed == 0) {
        await executor.delete('settings');
        await executor.execute('DROP TABLE IF EXISTS settings');
        migratedAny = true;
      }
    }

    return migratedAny;
  }

  /// Opportunistically upgrades legacy `ENC1:` rows to AAD-bound `ENC2:`.
  /// Rows that fail decryption are kept intact and counted once when loaded
  /// with `allowLegacyV1: false`.
  Future<bool> _reencryptLegacyV1Rows(DatabaseExecutor executor) async {
    final rows = await executor.query(
      'encrypted_store',
      columns: ['bucket', 'id', 'payload'],
      where: 'payload LIKE ?',
      whereArgs: ['ENC1:%'],
    );
    var migratedAny = false;
    for (final row in rows) {
      final bucket = row['bucket']?.toString() ?? '';
      final id = row['id']?.toString() ?? '';
      final payload = row['payload']?.toString() ?? '';
      try {
        final decrypted = await encryption.decryptJson(
          payload,
          aad: '$bucket:$id',
          allowLegacyV1: true,
        );
        final reencrypted = await encryption.encryptJson(
          decrypted,
          aad: '$bucket:$id',
        );
        await executor.update(
          'encrypted_store',
          {'payload': reencrypted},
          where: 'bucket = ? AND id = ?',
          whereArgs: [bucket, id],
        );
        migratedAny = true;
      } catch (e) {
        // Leave row intact; _loadBucket / loadSettings will count it once
        // when reading with allowLegacyV1: false.
        debugPrint('Legacy ENC1 re-encryption skipped: ${e.runtimeType}');
      }
    }
    return migratedAny;
  }

  Future<void> _putEncrypted(
    DatabaseExecutor executor,
    String bucket,
    String logicalId,
    Map<String, dynamic> map,
  ) async {
    final key = await encryption.opaqueKey(bucket, logicalId);
    final payload = await encryption.encryptJson(map, aad: '$bucket:$key');
    await executor.insert(
      'encrypted_store',
      {'bucket': bucket, 'id': key, 'payload': payload},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> _loadBucket(
    DatabaseExecutor executor,
    String bucket, {
    void Function()? onError,
  }) async {
    final rows = await executor.query(
      'encrypted_store',
      columns: ['id', 'payload'],
      where: 'bucket = ?',
      whereArgs: [bucket],
    );
    final out = <Map<String, dynamic>>[];
    for (final row in rows) {
      final opaqueId = row['id'].toString();
      try {
        final decrypted = await encryption.decryptJson(
          row['payload'].toString(),
          aad: '$bucket:$opaqueId',
          allowLegacyV1: false,
        );
        out.add(decrypted);
      } catch (_) {
        if (onError != null) {
          onError();
        } else {
          lastDecryptionErrors++;
        }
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
      try {
        final s = Shift.fromMap(m);
        out[s.dateKey] = s;
      } catch (_) {
        lastDecryptionErrors++;
      }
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
      final key = await encryption.opaqueKey(_bucketShifts, s.dateKey);
      items.add((
        key,
        await encryption.encryptJson(
          s.toMap(),
          aad: '$_bucketShifts:$key',
        ),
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

  /// Atomically applies mixed shift, goal, template, and settings updates in a single transaction.
  /// All opaque keys and AES-256-GCM `ENC2:` payloads are prepared before opening the transaction.
  Future<void> applyAtomicBatch({
    List<Shift> upsertShifts = const [],
    List<String> deleteShiftKeys = const [],
    List<FinancialGoal> upsertGoals = const [],
    List<String> deleteGoalIds = const [],
    List<ShiftTemplate> upsertTemplates = const [],
    AppSettings? settings,
  }) async {
    if (upsertShifts.isEmpty &&
        deleteShiftKeys.isEmpty &&
        upsertGoals.isEmpty &&
        deleteGoalIds.isEmpty &&
        upsertTemplates.isEmpty &&
        settings == null) {
      return;
    }

    final db = await database;

    final shiftUpserts = <(String, String)>[];
    for (final s in upsertShifts) {
      final key = await encryption.opaqueKey(_bucketShifts, s.dateKey);
      shiftUpserts.add((
        key,
        await encryption.encryptJson(s.toMap(), aad: '$_bucketShifts:$key'),
      ));
    }
    final shiftDeletes = [
      for (final dateKey in deleteShiftKeys)
        await encryption.opaqueKey(_bucketShifts, dateKey),
    ];

    final goalUpserts = <(String, String)>[];
    for (final g in upsertGoals) {
      final key = await encryption.opaqueKey(_bucketGoals, g.id);
      goalUpserts.add((
        key,
        await encryption.encryptJson(g.toMap(), aad: '$_bucketGoals:$key'),
      ));
    }
    final goalDeletes = [
      for (final id in deleteGoalIds)
        await encryption.opaqueKey(_bucketGoals, id),
    ];

    final tplUpserts = <(String, String)>[];
    for (final t in upsertTemplates) {
      final key = await encryption.opaqueKey(_bucketTemplates, t.id);
      tplUpserts.add((
        key,
        await encryption.encryptJson(t.toMap(), aad: '$_bucketTemplates:$key'),
      ));
    }

    String? settingsId;
    String? settingsPayload;
    if (settings != null) {
      settingsId = await encryption.opaqueKey(_bucketSettings, _settingsDocId);
      settingsPayload = await encryption.encryptJson(
        settings.toKeyValueMap(),
        aad: '$_bucketSettings:$settingsId',
      );
    }

    await db.transaction((txn) async {
      for (final key in shiftDeletes) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ? AND id = ?',
          whereArgs: [_bucketShifts, key],
        );
      }
      for (final entry in shiftUpserts) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketShifts, 'id': entry.$1, 'payload': entry.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final key in goalDeletes) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ? AND id = ?',
          whereArgs: [_bucketGoals, key],
        );
      }
      for (final entry in goalUpserts) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketGoals, 'id': entry.$1, 'payload': entry.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final entry in tplUpserts) {
        await txn.insert(
          'encrypted_store',
          {'bucket': _bucketTemplates, 'id': entry.$1, 'payload': entry.$2},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (settingsId != null && settingsPayload != null) {
        await txn.insert(
          'encrypted_store',
          {
            'bucket': _bucketSettings,
            'id': settingsId,
            'payload': settingsPayload,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // ---- Goals ----

  Future<List<FinancialGoal>> loadGoals() async {
    final db = await database;
    final maps = await _loadBucket(db, _bucketGoals);
    final list = <FinancialGoal>[];
    for (final m in maps) {
      try {
        list.add(FinancialGoal.fromMap(m));
      } catch (_) {
        lastDecryptionErrors++;
      }
    }
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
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
    final list = <ExpenseItem>[];
    for (final m in maps) {
      try {
        list.add(ExpenseItem.fromMap(m));
      } catch (_) {
        lastDecryptionErrors++;
      }
    }
    list.sort((a, b) => b.date.compareTo(a.date));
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
    final list = <ShiftTemplate>[];
    for (final m in maps) {
      try {
        list.add(ShiftTemplate.fromMap(m));
      } catch (_) {
        lastDecryptionErrors++;
      }
    }
    if (list.isEmpty) return ShiftTemplate.defaults();
    list.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    return list;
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
      final map = await encryption.decryptJson(
        rows.first['payload'].toString(),
        aad: '$_bucketSettings:$key',
        allowLegacyV1: false,
      );
      final normalized = <String, String>{};
      map.forEach((k, v) {
        if (AppSettings.knownKeys.contains(k) && v != null) {
          normalized[k] = v.toString();
        }
      });
      return AppSettings.fromKeyValueMap(normalized);
    } catch (_) {
      lastDecryptionErrors++;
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
    final rows = await db.query('exchange_rates', orderBy: 'code ASC');
    if (rows.isEmpty) return ExchangeRateSnapshot.fallback();

    final map = AppCurrency.defaultRates();
    final manual = <AppCurrency>{};
    DateTime? latestUpdated;
    String source = 'Кэш SQLite';
    var validCount = 0;

    for (final row in rows) {
      final cur = AppCurrency.tryFromCode(row['code']?.toString());
      if (cur == null) continue;
      if (cur == AppCurrency.rub) {
        map[AppCurrency.rub] = 1.0;
        continue;
      }
      final rate = (row['rub_per_unit'] as num?)?.toDouble();
      if (rate != null && rate.isFinite && rate > 0) {
        map[cur] = rate;
        validCount++;
        if ((row['is_manual'] as num?)?.toInt() == 1) {
          manual.add(cur);
        }
        final dt = DateTime.tryParse(row['updated_at']?.toString() ?? '');
        if (dt != null &&
            (latestUpdated == null || dt.isAfter(latestUpdated))) {
          latestUpdated = dt;
        }
        final src = row['source']?.toString();
        if (src != null && src.isNotEmpty) source = src;
      }
    }

    if (validCount == 0 || latestUpdated == null) {
      return ExchangeRateSnapshot.fallback();
    }

    map[AppCurrency.rub] = 1.0;
    return ExchangeRateSnapshot(
      rubPerUnit: map,
      updatedAt: latestUpdated,
      source: source,
      isFallback: false,
      manualCurrencies: manual,
    );
  }

  Future<void> saveExchangeRates(ExchangeRateSnapshot snapshot) async {
    final db = await database;
    final batch = db.batch();
    final updatedIso = snapshot.updatedAt.toIso8601String();
    snapshot.rubPerUnit.forEach((cur, rate) {
      final isValid = cur == AppCurrency.rub || (rate.isFinite && rate > 0);
      final safeRate = cur == AppCurrency.rub
          ? 1.0
          : (isValid ? rate : cur.defaultRubPerUnit);
      batch.insert(
        'exchange_rates',
        {
          'code': cur.code,
          'rub_per_unit': safeRate,
          'updated_at': updatedIso,
          'source': snapshot.source,
          'is_manual': (cur != AppCurrency.rub &&
                  isValid &&
                  snapshot.manualCurrencies.contains(cur))
              ? 1
              : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await batch.commit(noResult: true);
  }

  // ---- Backup Export / Import (AES-256-GCM password encryption) ----

  Future<String> exportBackupJson({
    String? password,
    bool allowPlaintext = false,
    bool allowPartial = false,
  }) async {
    if (!allowPlaintext && (password == null || password.isEmpty)) {
      throw ArgumentError(
        'Для экспорта резервной копии необходимо задать пароль.',
      );
    }
    final db = await database;
    final settingsKey = await encryption.opaqueKey(
      _bucketSettings,
      _settingsDocId,
    );
    var errors = 0;
    void recordError() => errors++;

    final snapshot = await db.transaction((txn) async {
      final shiftMaps = await _loadBucket(
        txn,
        _bucketShifts,
        onError: recordError,
      );
      final shifts = <String, Shift>{};
      for (final m in shiftMaps) {
        try {
          final s = Shift.fromMap(m);
          shifts[s.dateKey] = s;
        } catch (_) {
          errors++;
        }
      }

      final goalMaps = await _loadBucket(
        txn,
        _bucketGoals,
        onError: recordError,
      );
      final goals = <FinancialGoal>[];
      for (final m in goalMaps) {
        try {
          goals.add(FinancialGoal.fromMap(m));
        } catch (_) {
          errors++;
        }
      }
      goals.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final expenseMaps = await _loadBucket(
        txn,
        _bucketExpenses,
        onError: recordError,
      );
      final expenses = <ExpenseItem>[];
      for (final m in expenseMaps) {
        try {
          expenses.add(ExpenseItem.fromMap(m));
        } catch (_) {
          errors++;
        }
      }
      expenses.sort((a, b) => b.date.compareTo(a.date));

      final tplMaps = await _loadBucket(
        txn,
        _bucketTemplates,
        onError: recordError,
      );
      final List<ShiftTemplate> templates;
      if (tplMaps.isEmpty) {
        templates = ShiftTemplate.defaults();
      } else {
        final list = <ShiftTemplate>[];
        for (final m in tplMaps) {
          try {
            list.add(ShiftTemplate.fromMap(m));
          } catch (_) {
            errors++;
          }
        }
        if (list.isEmpty) {
          templates = ShiftTemplate.defaults();
        } else {
          list.sort((a, b) {
            final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            return byName != 0 ? byName : a.id.compareTo(b.id);
          });
          templates = list;
        }
      }

      final settingsRows = await txn.query(
        'encrypted_store',
        columns: ['payload'],
        where: 'bucket = ? AND id = ?',
        whereArgs: [_bucketSettings, settingsKey],
        limit: 1,
      );
      var settings = const AppSettings();
      if (settingsRows.isNotEmpty) {
        try {
          final map = await encryption.decryptJson(
            settingsRows.first['payload'].toString(),
            aad: '$_bucketSettings:$settingsKey',
            allowLegacyV1: false,
          );
          final normalized = <String, String>{};
          map.forEach((k, v) {
            if (AppSettings.knownKeys.contains(k) && v != null) {
              normalized[k] = v.toString();
            }
          });
          settings = AppSettings.fromKeyValueMap(normalized);
        } catch (_) {
          errors++;
        }
      }

      return (
        shifts: shifts,
        goals: goals,
        expenses: expenses,
        templates: templates,
        settings: settings,
      );
    });

    if (errors > 0 && !allowPartial) {
      throw StateError(
        'Часть записей не удалось расшифровать ($errors). Экспорт остановлен, чтобы не создать неполную копию.',
      );
    }
    final payload = {
      'app': 'ritm',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'settings': snapshot.settings.toKeyValueMap(),
      'shifts': snapshot.shifts.values.map((s) => s.toMap()).toList(),
      'goals': snapshot.goals.map((g) => g.toMap()).toList(),
      'expenses': snapshot.expenses.map((e) => e.toMap()).toList(),
      'templates': snapshot.templates.map((t) => t.toMap()).toList(),
    };
    final plain = const JsonEncoder.withIndent('  ').convert(payload);
    if (password != null && password.isNotEmpty) {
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
      allowPlaintext: true,
    );
    final decoded = jsonDecode(plainJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Неверный формат резервной копии JSON.');
    }

    // Strict schema check before any destructive write.
    if (decoded['app'] != 'ritm') {
      throw const FormatException(
        'Этот файл не является резервной копией Ritm (отсутствует app: "ritm").',
      );
    }
    final version = decoded['version'];
    if (version is! int || version != 1) {
      throw const FormatException(
        'Неподдерживаемая версия резервной копии.',
      );
    }

    final hasShifts = decoded['shifts'] != null;
    final hasGoals = decoded['goals'] != null;
    final hasExpenses = decoded['expenses'] != null;
    final hasTemplates = decoded['templates'] != null;
    final hasSettings = decoded['settings'] != null;

    if (!hasShifts && !hasGoals && !hasExpenses && !hasTemplates && !hasSettings) {
      throw const FormatException('Резервная копия не содержит разделов данных.');
    }

    final db = await database;

    // Pre-validate & deduplicate everything before replacing present buckets.
    final shiftMap = <String, Shift>{};
    if (hasShifts) {
      if (decoded['shifts'] is! List) {
        throw const FormatException('Некорректный раздел shifts.');
      }
      final list = decoded['shifts'] as List;
      if (list.length > _maxShiftsImport) {
        throw const FormatException('Слишком много смен в резервной копии.');
      }
      for (final item in list) {
        if (item is! Map) {
          throw const FormatException('Некорректная запись смены.');
        }
        final s = Shift.fromMap(Map<String, dynamic>.from(item));
        shiftMap[s.dateKey] = s;
      }
    }

    final goalMap = <String, FinancialGoal>{};
    if (hasGoals) {
      if (decoded['goals'] is! List) {
        throw const FormatException('Некорректный раздел goals.');
      }
      final list = decoded['goals'] as List;
      if (list.length > _maxItemsImport) {
        throw const FormatException('Слишком много целей в резервной копии.');
      }
      for (final item in list) {
        if (item is! Map) {
          throw const FormatException('Некорректная запись цели.');
        }
        final g = FinancialGoal.fromMap(Map<String, dynamic>.from(item));
        goalMap[g.id] = g;
      }
    }

    final expenseMap = <String, ExpenseItem>{};
    if (hasExpenses) {
      if (decoded['expenses'] is! List) {
        throw const FormatException('Некорректный раздел expenses.');
      }
      final list = decoded['expenses'] as List;
      if (list.length > _maxItemsImport) {
        throw const FormatException('Слишком много расходов в резервной копии.');
      }
      for (final item in list) {
        if (item is! Map) {
          throw const FormatException('Некорректная запись расхода.');
        }
        final e = ExpenseItem.fromMap(Map<String, dynamic>.from(item));
        expenseMap[e.id] = e;
      }
    }

    final tplMap = <String, ShiftTemplate>{};
    if (hasTemplates) {
      if (decoded['templates'] is! List) {
        throw const FormatException('Некорректный раздел templates.');
      }
      final list = decoded['templates'] as List;
      if (list.length > _maxItemsImport) {
        throw const FormatException('Слишком много шаблонов в резервной копии.');
      }
      for (final item in list) {
        if (item is! Map) {
          throw const FormatException('Некорректная запись шаблона.');
        }
        final t = ShiftTemplate.fromMap(Map<String, dynamic>.from(item));
        tplMap[t.id] = t;
      }
    }

    String? settingsId;
    String? settingsPayload;
    if (hasSettings) {
      if (decoded['settings'] is! Map) {
        throw const FormatException('Некорректный раздел settings.');
      }
      final rawSettings = Map<String, dynamic>.from(decoded['settings'] as Map);
      final normalized = <String, String>{};
      rawSettings.forEach((k, v) {
        if (AppSettings.knownKeys.contains(k) && v != null) {
          final str = v.toString();
          if (str.length > _maxSettingValueLength) {
            throw FormatException('Слишком длинное значение настройки «$k».');
          }
          normalized[k] = str;
        }
      });
      settingsId = await encryption.opaqueKey(_bucketSettings, _settingsDocId);
      settingsPayload = await encryption.encryptJson(
        normalized,
        aad: '$_bucketSettings:$settingsId',
      );
    }

    // Pre-encrypt all records before modifying SQLite.
    final shiftEntries = <(String, String)>[];
    for (final s in shiftMap.values) {
      final key = await encryption.opaqueKey(_bucketShifts, s.dateKey);
      shiftEntries.add((
        key,
        await encryption.encryptJson(s.toMap(), aad: '$_bucketShifts:$key'),
      ));
    }
    final goalEntries = <(String, String)>[];
    for (final g in goalMap.values) {
      final key = await encryption.opaqueKey(_bucketGoals, g.id);
      goalEntries.add((
        key,
        await encryption.encryptJson(g.toMap(), aad: '$_bucketGoals:$key'),
      ));
    }
    final expenseEntries = <(String, String)>[];
    for (final e in expenseMap.values) {
      final key = await encryption.opaqueKey(_bucketExpenses, e.id);
      expenseEntries.add((
        key,
        await encryption.encryptJson(e.toMap(), aad: '$_bucketExpenses:$key'),
      ));
    }
    final tplEntries = <(String, String)>[];
    for (final t in tplMap.values) {
      final key = await encryption.opaqueKey(_bucketTemplates, t.id);
      tplEntries.add((
        key,
        await encryption.encryptJson(t.toMap(), aad: '$_bucketTemplates:$key'),
      ));
    }

    await db.transaction((txn) async {
      if (hasShifts) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ?',
          whereArgs: [_bucketShifts],
        );
        for (final e in shiftEntries) {
          await txn.insert(
            'encrypted_store',
            {'bucket': _bucketShifts, 'id': e.$1, 'payload': e.$2},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      if (hasGoals) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ?',
          whereArgs: [_bucketGoals],
        );
        for (final e in goalEntries) {
          await txn.insert(
            'encrypted_store',
            {'bucket': _bucketGoals, 'id': e.$1, 'payload': e.$2},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      if (hasExpenses) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ?',
          whereArgs: [_bucketExpenses],
        );
        for (final e in expenseEntries) {
          await txn.insert(
            'encrypted_store',
            {'bucket': _bucketExpenses, 'id': e.$1, 'payload': e.$2},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      if (hasTemplates) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ?',
          whereArgs: [_bucketTemplates],
        );
        for (final e in tplEntries) {
          await txn.insert(
            'encrypted_store',
            {'bucket': _bucketTemplates, 'id': e.$1, 'payload': e.$2},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      if (hasSettings && settingsId != null && settingsPayload != null) {
        await txn.delete(
          'encrypted_store',
          where: 'bucket = ?',
          whereArgs: [_bucketSettings],
        );
        await txn.insert(
          'encrypted_store',
          {
            'bucket': _bucketSettings,
            'id': settingsId,
            'payload': settingsPayload,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    resetDecryptionErrors();

    if (!inMemory) {
      await _vacuumAndCheckpoint(db);
    }

    return (
      shifts: shiftMap.length,
      goals: goalMap.length,
      expenses: expenseMap.length,
    );
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('encrypted_store');
      await txn.delete('exchange_rates');
    });
    if (!inMemory) {
      try {
        await _vacuumAndCheckpoint(db);
      } catch (e) {
        debugPrint('clearAllData vacuum/checkpoint skipped: ${e.runtimeType}');
      }
    }
    try {
      await encryption.rotateMasterKey();
    } catch (e) {
      debugPrint('clearAllData key rotation skipped: ${e.runtimeType}');
    }
    resetDecryptionErrors();
  }

  Future<void> close() async {
    final existingClose = _closeFuture;
    if (existingClose != null) {
      return existingClose;
    }
    final closeOp = _doClose();
    _closeFuture = closeOp;
    try {
      await closeOp;
    } finally {
      if (identical(_closeFuture, closeOp)) {
        _closeFuture = null;
      }
    }
  }

  Future<void> _doClose() async {
    final pending = _openFuture;
    _openFuture = null;
    Database? dbToClose = _db;
    if (pending != null) {
      try {
        dbToClose = await pending;
      } catch (_) {
        dbToClose = null;
      }
    }
    try {
      await dbToClose?.close();
    } finally {
      _db = null;
    }
  }
}
