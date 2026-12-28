import '../../domain/models/app_currency.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/expense_item.dart';
import '../../domain/models/financial_goal.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/shift_template.dart';
import '../services/currency_api_service.dart';
import '../services/local_database_service.dart';
import '../services/notification_service.dart';

/// Repository coordinating local SQLite storage, live exchange rates, and reminders.
class RitmRepository {
  RitmRepository({
    required this.databaseService,
    required this.currencyApiService,
    required this.notificationService,
  });

  final LocalDatabaseService databaseService;
  final CurrencyApiService currencyApiService;
  final NotificationService notificationService;

  int get decryptionErrorCount => databaseService.lastDecryptionErrors;
  void resetDecryptionErrors() => databaseService.resetDecryptionErrors();

  Future<Map<String, Shift>> loadShifts() => databaseService.loadShifts();
  Future<void> saveShift(Shift shift) => databaseService.upsertShift(shift);
  Future<void> saveShiftsBatch(List<Shift> shifts) =>
      databaseService.upsertShiftsBatch(shifts);
  Future<void> deleteShift(String dateKey) =>
      databaseService.deleteShift(dateKey);
  Future<void> deleteShiftsBatch(List<String> keys) =>
      databaseService.deleteShiftsBatch(keys);

  Future<void> applyAtomicBatch({
    List<Shift> upsertShifts = const [],
    List<String> deleteShiftKeys = const [],
    List<FinancialGoal> upsertGoals = const [],
    List<String> deleteGoalIds = const [],
    List<ShiftTemplate> upsertTemplates = const [],
    AppSettings? settings,
  }) => databaseService.applyAtomicBatch(
    upsertShifts: upsertShifts,
    deleteShiftKeys: deleteShiftKeys,
    upsertGoals: upsertGoals,
    deleteGoalIds: deleteGoalIds,
    upsertTemplates: upsertTemplates,
    settings: settings,
  );

  Future<List<FinancialGoal>> loadGoals() => databaseService.loadGoals();
  Future<void> saveGoal(FinancialGoal goal) => databaseService.upsertGoal(goal);
  Future<void> deleteGoal(String id) => databaseService.deleteGoal(id);

  Future<List<ExpenseItem>> loadExpenses() => databaseService.loadExpenses();
  Future<void> saveExpense(ExpenseItem expense) =>
      databaseService.upsertExpense(expense);
  Future<void> deleteExpense(String id) => databaseService.deleteExpense(id);

  Future<List<ShiftTemplate>> loadTemplates() =>
      databaseService.loadTemplates();
  Future<void> saveTemplate(ShiftTemplate tpl) =>
      databaseService.upsertTemplate(tpl);
  Future<void> deleteTemplate(String id) => databaseService.deleteTemplate(id);

  Future<AppSettings> loadSettings() => databaseService.loadSettings();
  Future<void> saveSettings(AppSettings settings) =>
      databaseService.saveSettings(settings);

  Future<ExchangeRateSnapshot> loadExchangeRates() =>
      databaseService.loadExchangeRates();
  Future<void> saveExchangeRates(ExchangeRateSnapshot snapshot) =>
      databaseService.saveExchangeRates(snapshot);

  Future<ExchangeRateSnapshot> clearManualRate(AppCurrency currency) async {
    final current = await databaseService.loadExchangeRates();
    final updated = current.withoutManualRate(currency);
    await databaseService.saveExchangeRates(updated);
    return updated;
  }

  Future<ExchangeRateSnapshot> refreshRates() async {
    final fresh = await currencyApiService.fetchLatestRates();
    final current = await databaseService.loadExchangeRates();
    final merged = current.mergedWithApiRates(fresh);
    await databaseService.saveExchangeRates(merged);
    return merged;
  }

  Future<String> exportBackupJson({
    String? password,
    bool allowPlaintext = false,
    bool allowPartial = false,
  }) => databaseService.exportBackupJson(
    password: password,
    allowPlaintext: allowPlaintext,
    allowPartial: allowPartial,
  );
  bool isEncryptedBackup(String rawPayload) =>
      databaseService.isEncryptedBackup(rawPayload);
  Future<({int shifts, int goals, int expenses})> importBackupJson(
    String rawJson, {
    String? password,
  }) => databaseService.importBackupJson(rawJson, password: password);

  Future<void> clearAllData() async {
    await databaseService.clearAllData();
    try {
      await notificationService.cancelDailyReminder();
    } catch (_) {
      // Non-fatal: DB wipe has already committed.
    }
  }

  Future<void> dispose() async {
    currencyApiService.dispose();
    await databaseService.close();
  }
}
