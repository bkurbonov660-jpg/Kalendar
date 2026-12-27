import 'package:flutter_test/flutter_test.dart';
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

  test('SQLite CRUD and JSON backup round-trip preserve all data', () async {
    final db = LocalDatabaseService(inMemory: true);
    await db.upsertShift(
      const Shift(
        dateKey: '2026-12-15',
        type: ShiftType.day,
        income: 5200,
        bonus: 800,
        note: 'Тестовая смена',
      ),
    );
    await db.upsertGoal(
      FinancialGoal(
        id: 'g1',
        title: 'Ноутбук',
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
        title: 'Интернет',
        amount: 700,
        currency: AppCurrency.rub,
        category: ExpenseCategory.utilities,
        isRecurring: true,
        date: DateTime(2026, 12, 1),
      ),
    );

    final backupJson = await db.exportBackupJson();
    await db.clearAllData();
    expect(await db.loadShifts(), isEmpty);

    final restored = await db.importBackupJson(backupJson);
    expect(restored.shifts, 1);
    expect(restored.goals, 1);
    expect(restored.expenses, 1);

    final shifts = await db.loadShifts();
    expect(shifts['2026-12-15']?.totalIncome, 6000);
    await db.close();
  });
}
