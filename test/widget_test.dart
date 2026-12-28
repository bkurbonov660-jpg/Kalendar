import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ritm/data/repositories/ritm_repository.dart';
import 'package:ritm/data/services/currency_api_service.dart';
import 'package:ritm/data/services/encryption_service.dart';
import 'package:ritm/data/services/local_database_service.dart';
import 'package:ritm/data/services/notification_service.dart';
import 'package:ritm/domain/models/app_currency.dart';
import 'package:ritm/domain/models/app_settings.dart';
import 'package:ritm/domain/models/expense_item.dart';
import 'package:ritm/domain/models/financial_goal.dart';
import 'package:ritm/domain/models/shift.dart';
import 'package:ritm/domain/models/shift_template.dart';
import 'package:ritm/domain/models/tax_regime.dart';
import 'package:ritm/main.dart';
import 'package:ritm/ui/core/app_controller.dart';

class _InMemoryRepository extends RitmRepository {
  _InMemoryRepository({
    bool onboardingDone = true,
    ThemeMode themeMode = ThemeMode.dark,
  }) : _settings = AppSettings(
         onboardingDone: onboardingDone,
         themeMode: themeMode,
       ),
       super(
         databaseService: LocalDatabaseService(
           inMemory: true,
           encryptionService: EncryptionService(
             inMemoryKeyBytes: EncryptionService.generateTestKey(),
           ),
         ),
         currencyApiService: CurrencyApiService(),
         notificationService: NotificationService(),
       );

  final Map<String, Shift> _shifts = {};
  final List<FinancialGoal> _goals = [];
  final List<ExpenseItem> _expenses = [];
  final List<ShiftTemplate> _templates = ShiftTemplate.defaults();
  AppSettings _settings;
  ExchangeRateSnapshot _rates = ExchangeRateSnapshot.fallback();

  @override
  void resetDecryptionErrors() {}

  @override
  int get decryptionErrorCount => 0;

  @override
  Future<void> applyAtomicBatch({
    List<Shift> upsertShifts = const [],
    List<String> deleteShiftKeys = const [],
    List<FinancialGoal> upsertGoals = const [],
    List<String> deleteGoalIds = const [],
    List<ShiftTemplate> upsertTemplates = const [],
    AppSettings? settings,
  }) async {
    for (final k in deleteShiftKeys) {
      _shifts.remove(k);
    }
    for (final s in upsertShifts) {
      _shifts[s.dateKey] = s;
    }
    for (final id in deleteGoalIds) {
      _goals.removeWhere((g) => g.id == id);
    }
    for (final g in upsertGoals) {
      _goals.removeWhere((x) => x.id == g.id);
      _goals.add(g);
    }
    for (final t in upsertTemplates) {
      _templates.removeWhere((x) => x.id == t.id);
      _templates.add(t);
    }
    if (settings != null) {
      _settings = settings;
    }
  }

  @override
  Future<Map<String, Shift>> loadShifts() async => Map.of(_shifts);
  @override
  Future<void> saveShift(Shift shift) async => _shifts[shift.dateKey] = shift;
  @override
  Future<void> saveShiftsBatch(List<Shift> shifts) async {
    for (final s in shifts) {
      _shifts[s.dateKey] = s;
    }
  }

  @override
  Future<void> deleteShift(String dateKey) async => _shifts.remove(dateKey);
  @override
  Future<void> deleteShiftsBatch(List<String> keys) async {
    for (final k in keys) {
      _shifts.remove(k);
    }
  }

  @override
  Future<List<FinancialGoal>> loadGoals() async => List.of(_goals);
  @override
  Future<void> saveGoal(FinancialGoal goal) async {
    _goals.removeWhere((g) => g.id == goal.id);
    _goals.add(goal);
  }

  @override
  Future<void> deleteGoal(String id) async =>
      _goals.removeWhere((g) => g.id == id);

  @override
  Future<List<ExpenseItem>> loadExpenses() async => List.of(_expenses);
  @override
  Future<void> saveExpense(ExpenseItem expense) async {
    _expenses.removeWhere((e) => e.id == expense.id);
    _expenses.add(expense);
  }

  @override
  Future<void> deleteExpense(String id) async =>
      _expenses.removeWhere((e) => e.id == id);

  @override
  Future<List<ShiftTemplate>> loadTemplates() async => List.of(_templates);
  @override
  Future<void> saveTemplate(ShiftTemplate tpl) async {
    _templates.removeWhere((t) => t.id == tpl.id);
    _templates.add(tpl);
  }

  @override
  Future<void> deleteTemplate(String id) async =>
      _templates.removeWhere((t) => t.id == id);

  @override
  Future<AppSettings> loadSettings() async => _settings;
  @override
  Future<void> saveSettings(AppSettings settings) async => _settings = settings;

  @override
  Future<ExchangeRateSnapshot> loadExchangeRates() async => _rates;
  @override
  Future<void> saveExchangeRates(ExchangeRateSnapshot snapshot) async =>
      _rates = snapshot;

  @override
  Future<ExchangeRateSnapshot> clearManualRate(AppCurrency currency) async {
    _rates = _rates.withoutManualRate(currency);
    return _rates;
  }

  @override
  Future<void> clearAllData() async {
    _shifts.clear();
    _goals.clear();
    _expenses.clear();
    _templates
      ..clear()
      ..addAll(ShiftTemplate.defaults());
    _settings = const AppSettings();
    _rates = ExchangeRateSnapshot.fallback();
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ru_RU');
  });

  testWidgets('Ritm renders welcome view, all 4 dock tabs, and legal docs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final controller = AppController(repository: _InMemoryRepository());
    await controller.initialize(autoRefreshRates: false);

    await tester.pumpWidget(RitmApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Ritm'), findsOneWidget);
    expect(find.text('Заполнить график смен'), findsOneWidget);
    expect(find.text('Сегодня'), findsOneWidget);
    expect(find.text('Календарь'), findsOneWidget);
    expect(find.text('Деньги'), findsOneWidget);
    expect(find.text('Ещё'), findsOneWidget);

    await tester.tap(find.text('Календарь'));
    await tester.pumpAndSettle();
    expect(find.text('ПН'), findsOneWidget);

    await tester.tap(find.text('Деньги'));
    await tester.pumpAndSettle();
    expect(find.text('Обзор'), findsOneWidget);
    expect(find.text('Цели'), findsOneWidget);
    expect(find.text('Траты и налог'), findsOneWidget);

    await tester.tap(find.text('Ещё'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Политика конфиденциальности'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Политика конфиденциальности'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Политика конфиденциальности'));
    await tester.pumpAndSettle();
    expect(find.text('1. Общие положения'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Пользовательское соглашение'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пользовательское соглашение'));
    await tester.pumpAndSettle();
    expect(find.text('1. Принятие условий'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final ex = tester.takeException();
    expect(ex, isNull, reason: ex?.toString());
  });

  testWidgets('Onboarding and all 4 tabs fit cleanly at 320dp in light theme with 1.5x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0; // 320 x 640 logical dp
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    final repo = _InMemoryRepository(
      onboardingDone: false,
      themeMode: ThemeMode.light,
    );
    final controller = AppController(repository: repo);
    await controller.initialize(autoRefreshRates: false);

    await tester.pumpWidget(RitmApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Шаг 1 из 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Дальше'));
    await tester.pumpAndSettle();
    expect(find.text('Шаг 2 из 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Дальше'));
    await tester.pumpAndSettle();
    expect(find.text('Шаг 3 из 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Начать работу'));
    await tester.pumpAndSettle();

    expect(controller.settings.onboardingDone, isTrue);

    for (final label in ['Календарь', 'Деньги', 'Ещё', 'Сегодня']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      final ex = tester.takeException();
      expect(ex, isNull, reason: 'Exception on tab $label: $ex');
    }
  });

  test('confirmAndCloseShift, reopen, and turning confirmed shift to off reverse splits cleanly', () async {
    final repo = _InMemoryRepository();
    final controller = AppController(repository: repo);
    await controller.initialize(autoRefreshRates: false);

    await controller.saveGoal(
      FinancialGoal(
        id: 'goal_laptop',
        title: 'Ноутбук',
        targetAmount: 100000,
        savedAmount: 10000,
        currency: AppCurrency.rub,
        deadline: DateTime(2027, 6, 1),
        isPrimary: true,
        createdAt: DateTime(2026, 12, 1),
      ),
    );
    const shift = Shift(
      dateKey: '2026-12-10',
      type: ShiftType.day,
      income: 5000,
    );
    await controller.saveShift(shift);

    // Default split: 50% main goal (2500), 20% emergency (1000), 30% expenses.
    await controller.confirmAndCloseShift(shift);
    expect(controller.primaryGoal?.savedAmount, closeTo(12500, 0.01));
    expect(controller.emergencyGoal?.savedAmount, closeTo(1000, 0.01));
    expect(controller.shifts['2026-12-10']?.isConfirmed, isTrue);

    // Duplicate close attempt must not double-credit.
    await controller.confirmAndCloseShift(controller.shifts['2026-12-10']!);
    expect(controller.primaryGoal?.savedAmount, closeTo(12500, 0.01));

    // Replacing a confirmed shift with ShiftType.off MUST reverse applied split!
    await controller.saveShift(
      const Shift(dateKey: '2026-12-10', type: ShiftType.off),
      reverseReplacedSplit: true,
    );
    expect(controller.primaryGoal?.savedAmount, closeTo(10000, 0.01));
    expect(controller.emergencyGoal?.savedAmount, closeTo(0, 0.01));
    expect(controller.shifts['2026-12-10']?.isConfirmed, isFalse);

    // Close again, then reopen -> reverses cleanly.
    await controller.confirmAndCloseShift(shift);
    expect(controller.primaryGoal?.savedAmount, closeTo(12500, 0.01));
    await controller.reopenShift(controller.shifts['2026-12-10']!);
    expect(controller.primaryGoal?.savedAmount, closeTo(10000, 0.01));
    expect(controller.emergencyGoal?.savedAmount, closeTo(0, 0.01));
    expect(controller.shifts['2026-12-10']?.hasAppliedSplit, isFalse);
  });

  test('saveShiftsBatch reverses overwritten confirmed splits atomically', () async {
    final repo = _InMemoryRepository();
    final controller = AppController(repository: repo);
    await controller.initialize(autoRefreshRates: false);
    await controller.saveGoal(
      FinancialGoal(
        id: 'goal_trip',
        title: 'Поездка',
        targetAmount: 100000,
        savedAmount: 0,
        currency: AppCurrency.rub,
        deadline: DateTime(2027, 8, 1),
        isPrimary: true,
        createdAt: DateTime(2026, 12, 1),
      ),
    );
    const s = Shift(dateKey: '2026-12-05', type: ShiftType.day, income: 6000);
    await controller.confirmAndCloseShift(s);
    expect(controller.primaryGoal?.savedAmount, closeTo(3000, 0.01));

    await controller.saveShiftsBatch(
      [const Shift(dateKey: '2026-12-05', type: ShiftType.day, income: 4000)],
      reverseOverwrittenSplits: true,
    );
    expect(controller.primaryGoal?.savedAmount, closeTo(0, 0.01));
    expect(controller.emergencyGoal?.savedAmount, closeTo(0, 0.01));
    expect(controller.shifts['2026-12-05']?.isConfirmed, isFalse);
  });

  test('closeMonthlySalary & tax period use closedSalaryMonths actual amounts', () async {
    final repo = _InMemoryRepository();
    final controller = AppController(repository: repo);
    await controller.initialize(autoRefreshRates: false);
    await controller.setPayMode(PayMode.monthly, monthlySalary: 80000);
    await controller.closeMonthlySalary(
      DateTime(2026, 12, 1),
      amountInPrimary: 120000,
    );

    final monthTax = controller.incomeForTaxPeriodDetailed(
      TaxPeriod.month,
      now: DateTime(2026, 12, 15),
    );
    expect(monthTax.amount, closeTo(120000, 0.01));
    expect(monthTax.isConfirmedBasis, isTrue);

    final yearTax = controller.incomeForTaxPeriodDetailed(
      TaxPeriod.year,
      now: DateTime(2026, 12, 15),
    );
    // 11 unclosed months * 80,000 + 1 closed month * 120,000 = 1,000,000
    expect(yearTax.amount, closeTo(1000000, 0.01));
    expect(yearTax.isConfirmedBasis, isFalse);
  });
}
