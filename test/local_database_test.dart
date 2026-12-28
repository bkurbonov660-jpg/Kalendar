import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:ritm/data/services/encryption_service.dart';
import 'package:ritm/data/services/local_database_service.dart';
import 'package:ritm/domain/models/app_currency.dart';
import 'package:ritm/domain/models/app_settings.dart';
import 'package:ritm/domain/models/expense_item.dart';
import 'package:ritm/domain/models/financial_goal.dart';
import 'package:ritm/domain/models/shift.dart';
import 'package:ritm/domain/models/shift_template.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  _FakeSecureStorage({this.initialValue});
  String? initialValue;
  int writes = 0;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => initialValue;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    writes++;
    initialValue = value;
  }
}

void main() {
  late Directory tmpRoot;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tmpRoot = await Directory.systemTemp.createTemp('ritm_db_test_');
  });

  tearDown(() async {
    if (await tmpRoot.exists()) {
      await tmpRoot.delete(recursive: true);
    }
  });

  String dbFile(String name) => p.join(tmpRoot.path, name);

  test('SQLite stores ENC2 AES-256-GCM ciphertext with AAD binding and zero leaks', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(
      customPath: dbFile('enc2.db'),
      encryptionService: enc,
    );

    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-15',
        type: ShiftType.day,
        income: 5281,
        bonus: 819,
        note: 'Секретная смена',
      ),
    );
    await db.upsertGoal(
      FinancialGoal(
        id: 'goal_secret_id',
        title: 'Ноутбук Pro',
        targetAmount: 84931,
        savedAmount: 21743,
        currency: AppCurrency.rub,
        deadline: DateTime(2027, 6, 1),
        isPrimary: true,
        createdAt: DateTime(2026, 12, 1),
      ),
    );
    await db.upsertExpense(
      ExpenseItem(
        id: 'exp_secret_id',
        title: 'Интернет дома',
        amount: 7391,
        currency: AppCurrency.rub,
        category: ExpenseCategory.utilities,
        isRecurring: true,
        date: DateTime(2026, 12, 1),
      ),
    );
    await db.upsertTemplate(
      const ShiftTemplate(
        id: 'tpl_secret',
        name: 'Тайный объект',
        type: ShiftType.night,
        startTime: '21:00',
        endTime: '09:00',
        defaultIncome: 9377,
      ),
    );
    await db.saveSettings(
      const AppSettings(monthlySalary: 123456, onboardingDone: true),
    );

    final rawDb = await db.database;
    final rawRows = await rawDb.query('encrypted_store');
    expect(rawRows.length, 5);
    final dump = rawRows.toString();
    for (final secret in [
      'Секретная смена',
      'Ноутбук Pro',
      'Интернет дома',
      'Тайный объект',
      '2026-12-15',
      '5281',
      '84931',
      '7391',
      '9377',
      '123456',
      'goal_secret_id',
      'exp_secret_id',
      'tpl_secret',
    ]) {
      expect(dump, isNot(contains(secret)));
    }
    expect(dump, contains('ENC2:'));

    // Cross-row ciphertext swap must be rejected by AAD verification.
    final shiftRow = rawRows.firstWhere((r) => r['bucket'] == 's');
    final goalRow = rawRows.firstWhere((r) => r['bucket'] == 'g');
    await rawDb.update(
      'encrypted_store',
      {'payload': goalRow['payload']},
      where: 'bucket = ? AND id = ?',
      whereArgs: ['s', shiftRow['id']],
    );
    db.resetDecryptionErrors();
    final afterSwap = await db.loadShifts();
    expect(afterSwap, isEmpty);
    expect(db.lastDecryptionErrors, greaterThan(0));

    // Export must refuse creating an incomplete backup while errors exist.
    await expectLater(
      () => db.exportBackupJson(password: 'MyStr0ng!Pass'),
      throwsA(isA<StateError>()),
    );

    // Restore valid shift row for backup round-trip test.
    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-15',
        type: ShiftType.day,
        income: 5281,
        bonus: 819,
        note: 'Секретная смена',
      ),
    );

    // Export without password refuses unless allowPlaintext: true.
    await expectLater(
      () => db.exportBackupJson(),
      throwsA(isA<ArgumentError>()),
    );

    // Whitespace-only password must be rejected.
    await expectLater(
      () => db.exportBackupJson(password: '      '),
      throwsA(isA<FormatException>()),
    );

    // Password-encrypted backup round-trip
    final encBackup = await db.exportBackupJson(password: 'MyStr0ng!Pass');
    expect(db.isEncryptedBackup(encBackup), isTrue);
    expect(encBackup, isNot(contains('Секретная смена')));
    expect(encBackup, isNot(contains('Ноутбук Pro')));

    // Wrong password must fail cleanly
    await expectLater(
      () => db.importBackupJson(encBackup, password: 'wrong'),
      throwsA(isA<FormatException>()),
    );

    // Tampered envelope metadata (iter) must fail AAD authentication
    final env = jsonDecode(encBackup) as Map<String, dynamic>;
    env['iter'] = (env['iter'] as int) + 1;
    await expectLater(
      () => db.importBackupJson(jsonEncode(env), password: 'MyStr0ng!Pass'),
      throwsA(isA<FormatException>()),
    );

    // Clear and restore with right password
    await db.clearAllData();
    expect(await db.loadShifts(), isEmpty);

    final restored = await db.importBackupJson(
      encBackup,
      password: 'MyStr0ng!Pass',
    );
    expect(restored.shifts, 1);
    expect(restored.goals, 1);
    expect(restored.expenses, 1);

    final shifts = await db.loadShifts();
    expect(shifts['2026-12-15']?.totalIncome, 6100);
    expect(shifts['2026-12-15']?.note, 'Секретная смена');
    expect((await db.loadTemplates()).first.name, 'Тайный объект');
    expect((await db.loadSettings()).monthlySalary, 123456);
    await db.close();
  });

  test('Partial backup import preserves absent sections; empty JSON is rejected', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(
      customPath: dbFile('partial.db'),
      encryptionService: enc,
    );
    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-20',
        type: ShiftType.night,
        income: 7000,
      ),
    );
    await db.upsertGoal(
      FinancialGoal(
        id: 'keep_goal',
        title: 'Сохранить',
        targetAmount: 50000,
        savedAmount: 5000,
        currency: AppCurrency.rub,
        deadline: DateTime(2027, 6, 1),
        createdAt: DateTime(2026, 12, 1),
      ),
    );

    await expectLater(
      () => db.importBackupJson('{}'),
      throwsA(isA<FormatException>()),
    );

    // Import settings-only backup -> shifts and goals MUST remain intact!
    await db.importBackupJson(
      jsonEncode({
        'app': 'ritm',
        'version': 1,
        'settings': {'theme_mode': 'light'},
      }),
    );
    expect((await db.loadShifts()).length, 1);
    expect((await db.loadGoals()).length, 1);
    expect((await db.loadSettings()).themeMode.name, 'light');

    final plainBackup = await db.exportBackupJson(allowPlaintext: true);
    expect(db.isEncryptedBackup(plainBackup), isFalse);
    await db.clearAllData();
    final res = await db.importBackupJson(plainBackup);
    expect(res.shifts, 1);
    expect(res.goals, 1);
    await db.close();
  });

  test('loadSettings decryption error is NOT wiped by subsequent loadShifts()', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(
      customPath: dbFile('settings_err.db'),
      encryptionService: enc,
    );
    await db.saveSettings(const AppSettings(monthlySalary: 99000));
    final rawDb = await db.database;
    await rawDb.update(
      'encrypted_store',
      {'payload': 'ENC2:corrupted-payload'},
      where: 'bucket = ?',
      whereArgs: ['k'],
    );

    db.resetDecryptionErrors();
    await db.loadSettings();
    await db.loadShifts();
    expect(db.lastDecryptionErrors, 1);
    await db.close();
  });

  test('EncryptionService refuses key regeneration when encrypted rows exist & rejects empty key', () async {
    final path = dbFile('keyloss.db');
    final initialEnc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final seedDb = LocalDatabaseService(
      customPath: path,
      encryptionService: initialEnc,
    );
    await seedDb.upsertShift(
      const Shift(dateKey: '2026-12-01', type: ShiftType.day, income: 4000),
    );
    await seedDb.close();

    // Missing key in storage when encrypted_store already has rows -> StateError!
    final missingStorage = _FakeSecureStorage(initialValue: null);
    final reopened = LocalDatabaseService(
      customPath: path,
      encryptionService: EncryptionService(secureStorage: missingStorage),
    );
    await expectLater(() => reopened.loadShifts(), throwsA(isA<StateError>()));
    expect(missingStorage.writes, 0);

    // Empty string key in storage -> FormatException (must NOT overwrite).
    final emptyStorage = _FakeSecureStorage(initialValue: '');
    final emptyKeyEnc = EncryptionService(secureStorage: emptyStorage);
    await expectLater(
      () => emptyKeyEnc.initialize(),
      throwsA(isA<FormatException>()),
    );
    expect(emptyStorage.writes, 0);
  });

  test('v2 upgrade refuses key regen if encrypted_store already has rows', () async {
    final path = dbFile('v2_with_enc.db');
    final pre = await openDatabase(
      path,
      version: 2,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE encrypted_store (
            bucket TEXT NOT NULL,
            id TEXT NOT NULL,
            payload TEXT NOT NULL,
            PRIMARY KEY (bucket, id)
          )
        ''');
        await db.insert('encrypted_store', {
          'bucket': 's',
          'id': 'deadbeef',
          'payload': 'ENC2:fake',
        });
      },
    );
    await pre.close();

    final storage = _FakeSecureStorage(initialValue: null);
    final db = LocalDatabaseService(
      customPath: path,
      encryptionService: EncryptionService(secureStorage: storage),
    );
    await expectLater(() => db.loadShifts(), throwsA(isA<StateError>()));
    expect(storage.writes, 0);
  });

  test('Exchange rates round-trip manual flags, ignore invalid manual rows, and clearAllData wipes them', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(
      customPath: dbFile('rates.db'),
      encryptionService: enc,
    );

    final snap = ExchangeRateSnapshot(
      rubPerUnit: {
        ...AppCurrency.defaultRates(),
        AppCurrency.usd: 91.5,
        AppCurrency.rub: 9.0, // must be forced back to 1.0
      },
      updatedAt: DateTime(2026, 12, 28, 12, 0),
      source: 'ЦБ РФ',
      manualCurrencies: const {AppCurrency.usd},
    );
    await db.saveExchangeRates(snap);

    final rawDb = await db.database;
    await rawDb.insert('exchange_rates', {
      'code': 'ZZZ',
      'rub_per_unit': 50.0,
      'updated_at': DateTime(2026, 12, 28, 12, 0).toIso8601String(),
      'source': 'Bad',
      'is_manual': 0,
    });
    await rawDb.insert('exchange_rates', {
      'code': 'EUR',
      'rub_per_unit': -5.0,
      'updated_at': DateTime(2026, 12, 28, 12, 0).toIso8601String(),
      'source': 'Bad',
      'is_manual': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    final loaded = await db.loadExchangeRates();
    expect(loaded.rateFor(AppCurrency.rub), 1.0);
    expect(loaded.rateFor(AppCurrency.usd), 91.5);
    expect(loaded.isManual(AppCurrency.usd), isTrue);
    // Invalid EUR rate must NOT remain marked manual!
    expect(loaded.isManual(AppCurrency.eur), isFalse);

    await db.clearAllData();
    final afterClear = await db.loadExchangeRates();
    expect(afterClear.isFallback, isTrue);
    await db.close();
  });

  test('Legacy v2 plaintext DB migrates to ENC2, drops old tables, and vacuums plaintext bytes away', () async {
    final dbPath = dbFile('legacy.db');
    final legacyDb = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE shifts (
            date_key TEXT PRIMARY KEY,
            type TEXT NOT NULL,
            income REAL NOT NULL,
            bonus REAL NOT NULL,
            overtime REAL NOT NULL,
            penalty REAL NOT NULL,
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            note TEXT NOT NULL,
            mood TEXT,
            is_confirmed INTEGER NOT NULL,
            confirmed_at TEXT
          )
        ''');
        await db.insert('shifts', {
          'date_key': '2026-11-11',
          'type': 'day',
          'income': 6420.0,
          'bonus': 0.0,
          'overtime': 0.0,
          'penalty': 0.0,
          'start_time': '08:00',
          'end_time': '20:00',
          'note': 'LegacySecretNote',
          'mood': null,
          'is_confirmed': 1,
          'confirmed_at': '2026-11-11T21:00:00.000',
        });
      },
    );
    await legacyDb.close();

    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final migrated = LocalDatabaseService(
      customPath: dbPath,
      encryptionService: enc,
    );
    final shifts = await migrated.loadShifts();
    expect(shifts['2026-11-11']?.income, 6420.0);
    expect(shifts['2026-11-11']?.note, 'LegacySecretNote');
    final tables = await (await migrated.database).rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    expect(tables.map((r) => r['name']).contains('shifts'), isFalse);
    await migrated.close();

    final rawBytes = utf8.decode(
      await File(dbPath).readAsBytes(),
      allowMalformed: true,
    );
    expect(rawBytes, isNot(contains('LegacySecretNote')));
    expect(rawBytes, isNot(contains('2026-11-11')));
    expect(rawBytes, contains('ENC2:'));
  });
}
