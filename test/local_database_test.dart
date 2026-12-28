import 'dart:convert';
import 'dart:io';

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

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('SQLite stores ENC2 AES-256-GCM ciphertext with AAD binding and zero leaks', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(inMemory: true, encryptionService: enc);

    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-15',
        type: ShiftType.day,
        income: 5200,
        bonus: 800,
        note: 'Секретная смена',
      ),
    );
    await db.upsertGoal(
      FinancialGoal(
        id: 'goal_secret_id',
        title: 'Ноутбук Pro',
        targetAmount: 80000,
        savedAmount: 20000,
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
        amount: 700,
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
        defaultIncome: 9300,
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
      '5200',
      '80000',
      '700',
      '9300',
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
    final afterSwap = await db.loadShifts();
    expect(afterSwap, isEmpty);
    expect(db.lastDecryptionErrors, greaterThan(0));

    // Restore valid shift row for backup round-trip test.
    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-15',
        type: ShiftType.day,
        income: 5200,
        bonus: 800,
        note: 'Секретная смена',
      ),
    );

    // Export without password refuses unless allowPlaintext: true.
    expect(
      () => db.exportBackupJson(),
      throwsA(isA<ArgumentError>()),
    );

    // Password-encrypted backup round-trip
    final encBackup = await db.exportBackupJson(password: 'MyStr0ng!Pass');
    expect(db.isEncryptedBackup(encBackup), isTrue);
    expect(encBackup, isNot(contains('Секретная смена')));
    expect(encBackup, isNot(contains('Ноутбук Pro')));

    // Wrong password must fail cleanly
    expect(
      () => db.importBackupJson(encBackup, password: 'wrong'),
      throwsA(isA<FormatException>()),
    );

    // Tampered envelope metadata (iter) must fail AAD authentication
    final env = jsonDecode(encBackup) as Map<String, dynamic>;
    env['iter'] = (env['iter'] as int) + 1;
    expect(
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
    expect(shifts['2026-12-15']?.totalIncome, 6000);
    expect(shifts['2026-12-15']?.note, 'Секретная смена');
    expect((await db.loadTemplates()).first.name, 'Тайный объект');
    expect((await db.loadSettings()).monthlySalary, 123456);
    await db.close();
  });

  test('Legacy plaintext backup imports when allowPlaintext is used; empty JSON is rejected', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(inMemory: true, encryptionService: enc);
    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-20',
        type: ShiftType.night,
        income: 7000,
      ),
    );

    // Empty JSON must be rejected WITHOUT wiping existing shift.
    await expectLater(
      () => db.importBackupJson('{}'),
      throwsA(isA<FormatException>()),
    );
    expect((await db.loadShifts()).length, 1);

    final plainBackup = await db.exportBackupJson(allowPlaintext: true);
    expect(db.isEncryptedBackup(plainBackup), isFalse);

    await db.clearAllData();
    final res = await db.importBackupJson(plainBackup);
    expect(res.shifts, 1);
    expect((await db.loadShifts())['2026-12-20']?.totalIncome, 7000);
    await db.close();
  });

  test('Exchange rates round-trip manual flags, ignore unknown codes, and clearAllData wipes them', () async {
    final enc = EncryptionService(
      inMemoryKeyBytes: EncryptionService.generateTestKey(),
    );
    final db = LocalDatabaseService(inMemory: true, encryptionService: enc);

    final snap = ExchangeRateSnapshot(
      rubPerUnit: {
        ...AppCurrency.defaultRates(),
        AppCurrency.usd: 91.5,
        AppCurrency.rub: 9.0, // must be forced back to 1.0
      },
      updatedAt: DateTime(2026, 12, 28, 12, 0),
      source: 'ЦБ РФ',
      manualCurrencies: {AppCurrency.usd},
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

    final loaded = await db.loadExchangeRates();
    expect(loaded.rateFor(AppCurrency.rub), 1.0);
    expect(loaded.rateFor(AppCurrency.usd), 91.5);
    expect(loaded.isManual(AppCurrency.usd), isTrue);

    await db.clearAllData();
    final afterClear = await db.loadExchangeRates();
    expect(afterClear.isFallback, isTrue);
    await db.close();
  });

  test('Legacy v2 plaintext DB migrates to ENC2, drops old tables, and vacuums plaintext bytes away', () async {
    final tmpDir = await Directory.systemTemp.createTemp('ritm_db_mig_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    final dbPath = p.join(tmpDir.path, 'legacy.db');

    // Seed a legacy v2 plaintext SQLite database.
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
