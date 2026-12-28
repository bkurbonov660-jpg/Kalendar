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
import 'package:ritm/main.dart';
import 'package:ritm/ui/core/app_controller.dart';

class _InMemoryRepository extends RitmRepository {
  _InMemoryRepository({bool onboardingDone = true})
    : _settings = AppSettings(onboardingDone: onboardingDone),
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
}
