import 'package:flutter_test/flutter_test.dart';
import 'package:ritm/data/services/encryption_service.dart';
import 'package:ritm/data/services/local_database_service.dart';
import 'package:ritm/domain/models/app_currency.dart';
import 'package:ritm/domain/models/expense_item.dart';
import 'package:ritm/domain/models/financial_goal.dart';
import 'package:ritm/domain/models/shift.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('SQLite stores AES-256-GCM ciphertext with zero plaintext leaks', () async {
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
        id: 'g1',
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
        id: 'e1',
        title: 'Интернет дома',
        amount: 700,
        currency: AppCurrency.rub,
        category: ExpenseCategory.utilities,
        isRecurring: true,
        date: DateTime(2026, 12, 1),
      ),
    );

    // Inspect raw SQLite table — NO plaintext notes, titles, amounts, or dates!
    final rawDb = await db.database;
    final rawRows = await rawDb.query('encrypted_store');
    expect(rawRows.length, 3);
    final dump = rawRows.toString();
    expect(dump, isNot(contains('Секретная смена')));
    expect(dump, isNot(contains('Ноутбук Pro')));
    expect(dump, isNot(contains('Интернет дома')));
    expect(dump, isNot(contains('2026-12-15')));
    expect(dump, contains('ENC1:'));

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
    await db.close();
  });

  test('Legacy plaintext JSON backup still imports cleanly', () async {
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
    final plainBackup = await db.exportBackupJson();
    expect(db.isEncryptedBackup(plainBackup), isFalse);

    await db.clearAllData();
    final res = await db.importBackupJson(plainBackup);
    expect(res.shifts, 1);
    expect((await db.loadShifts())['2026-12-20']?.totalIncome, 7000);
    await db.close();
  });
}
