import 'package:material_ui/material_ui.dart';

import '../../data/repositories/ritm_repository.dart';
import '../../domain/calculators/finance_calculator.dart';
import '../../domain/calculators/shift_calculator.dart';
import '../../domain/models/app_currency.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/expense_item.dart';
import '../../domain/models/financial_goal.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/shift_template.dart';
import '../../domain/models/tax_regime.dart';

/// Central state controller with cached computed summaries so UI scrolling stays 60/120fps.
class AppController extends ChangeNotifier {
  AppController({required this.repository});

  final RitmRepository repository;

  bool isLoading = true;
  bool isRefreshingRates = false;

  Map<String, Shift> _shifts = {};
  List<FinancialGoal> _goals = [];
  List<ExpenseItem> _expenses = [];
  List<ShiftTemplate> _templates = ShiftTemplate.defaults();
  AppSettings _settings = const AppSettings();
  ExchangeRateSnapshot _rates = ExchangeRateSnapshot.fallback();

  // Cached aggregates invalidated on mutations.
  FinancialPlanSummary? _cachedPlan;
  List<MonthlyBucket>? _cachedMonthlyBuckets;
  ({Map<int, double> avgIncome, Map<int, int> offCounts})? _cachedWeekdayStats;

  String _pendingStatus = '';
  String? _pendingCelebration;

  Map<String, Shift> get shifts => _shifts;
  List<FinancialGoal> get goals => _goals;
  List<ExpenseItem> get expenses => _expenses;
  List<ShiftTemplate> get templates => _templates;
  AppSettings get settings => _settings;
  ExchangeRateSnapshot get rates => _rates;

  AppCurrency get activeCurrency => _settings.displayCurrency;

  List<FinancialGoal> get regularGoals =>
      _goals.where((g) => !g.isEmergencyFund).toList();

  FinancialGoal? get primaryGoal =>
      regularGoals.where((g) => g.isPrimary).firstOrNull ??
      regularGoals.firstOrNull;

  FinancialGoal? get emergencyGoal =>
      _goals.where((g) => g.isEmergencyFund).firstOrNull;

  List<ExpenseItem> get recurringExpenses =>
      _expenses.where((e) => e.isRecurring).toList();

  List<ExpenseItem> get oneTimeExpenses =>
      _expenses.where((e) => !e.isRecurring).toList();

  bool get hasAnyData =>
      _shifts.isNotEmpty || _goals.isNotEmpty || _expenses.isNotEmpty;

  FinancialPlanSummary get plan => _cachedPlan ??= FinanceCalculator.calculatePlan(
    goals: _goals,
    expenses: _expenses,
    settings: _settings,
    displayCurrency: activeCurrency,
    rates: _rates,
  );

  List<MonthlyBucket> get monthlyBuckets =>
      _cachedMonthlyBuckets ??= ShiftCalculator.monthlyBuckets(_shifts);

  ({Map<int, double> avgIncome, Map<int, int> offCounts}) get weekdayStats =>
      _cachedWeekdayStats ??= ShiftCalculator.weekdayStats(_shifts);

  double convertToActive(double amount, AppCurrency from) =>
      _rates.convert(amount, from: from, to: activeCurrency);

  double convertFromPrimary(double amountInPrimary) =>
      _rates.convert(amountInPrimary, from: _settings.primaryCurrency, to: activeCurrency);

  String consumeStatusMessage() {
    final msg = _pendingStatus;
    _pendingStatus = '';
    return msg;
  }

  String? consumeCelebration() {
    final msg = _pendingCelebration;
    _pendingCelebration = null;
    return msg;
  }

  void _invalidateCaches() {
    _cachedPlan = null;
    _cachedMonthlyBuckets = null;
    _cachedWeekdayStats = null;
  }

  void _notify({String? status}) {
    if (status != null) _pendingStatus = status;
    _invalidateCaches();
    notifyListeners();
  }

  Future<void> initialize({bool autoRefreshRates = true}) async {
    isLoading = true;
    notifyListeners();

    _settings = await repository.loadSettings();
    _shifts = await repository.loadShifts();
    _goals = await repository.loadGoals();
    _expenses = await repository.loadExpenses();
    _templates = await repository.loadTemplates();
    _rates = await repository.loadExchangeRates();

    isLoading = false;
    _invalidateCaches();
    notifyListeners();

    if (autoRefreshRates && _rates.isStale) {
      refreshRates(userInitiated: false);
    }
  }

  Future<void> refreshRates({bool userInitiated = true}) async {
    if (isRefreshingRates) return;
    isRefreshingRates = true;
    notifyListeners();
    try {
      _rates = await repository.refreshRates();
      _notify(status: userInitiated ? 'Курсы валют обновлены' : null);
    } catch (_) {
      if (userInitiated) {
        _pendingStatus = 'Не удалось обновить курсы — используются кэш-значения';
        notifyListeners();
      }
    } finally {
      isRefreshingRates = false;
      notifyListeners();
    }
  }

  Future<void> setManualRate(AppCurrency currency, double rubPerUnit) async {
    if (currency == AppCurrency.rub || rubPerUnit <= 0) return;
    _rates = _rates.withManualRate(currency, rubPerUnit);
    await repository.saveExchangeRates(_rates);
    _notify(status: 'Курс ${currency.code} обновлён');
  }

  // ---- Shifts ----

  Future<void> saveShift(Shift shift) async {
    _shifts = {..._shifts, shift.dateKey: shift};
    await repository.saveShift(shift);
    await _bumpStreak();
    _notify();
  }

  Future<void> saveShiftsBatch(List<Shift> batch, {String? status}) async {
    if (batch.isEmpty) return;
    final next = Map<String, Shift>.from(_shifts);
    for (final s in batch) {
      next[s.dateKey] = s;
    }
    _shifts = next;
    await repository.saveShiftsBatch(batch);
    await _bumpStreak();
    _notify(status: status ?? 'Сохранено смен: ${batch.length}');
  }

  Future<void> deleteShift(String dateKey) async {
    final next = Map<String, Shift>.from(_shifts)..remove(dateKey);
    _shifts = next;
    await repository.deleteShift(dateKey);
    _notify(status: 'Смена удалена');
  }

  Future<void> deleteShiftsBatch(List<String> keys) async {
    if (keys.isEmpty) return;
    final next = Map<String, Shift>.from(_shifts);
    for (final k in keys) {
      next.remove(k);
    }
    _shifts = next;
    await repository.deleteShiftsBatch(keys);
    _notify(status: 'Удалено дней: ${keys.length}');
  }

  /// Confirms a shift as finished, saves actual earned pay, and optionally
  /// splits the amount across the primary goal, emergency cushion, and expenses.
  Future<void> confirmAndCloseShift(
    Shift shift, {
    double? actualIncome,
    double? actualBonus,
    double? actualOvertime,
    double? actualPenalty,
    bool splitIncome = true,
  }) async {
    final closed = shift.copyWith(
      income: actualIncome ?? shift.income,
      bonus: actualBonus ?? shift.bonus,
      overtime: actualOvertime ?? shift.overtime,
      penalty: actualPenalty ?? shift.penalty,
      isConfirmed: true,
      confirmedAt: DateTime.now(),
    );
    _shifts = {..._shifts, closed.dateKey: closed};
    await repository.saveShift(closed);
    await _bumpStreak();

    final earnedPrimary = closed.totalIncome;
    if (splitIncome && earnedPrimary > 0) {
      final earnedDisplay = convertFromPrimary(earnedPrimary);
      await applyIncomeSplit(earnedDisplay);
      _pendingStatus =
          'Смена закрыта и распределена (${_settings.splitMainGoalPct}% / ${_settings.splitEmergencyPct}% / ${_settings.splitExpensesPct}%)';
    } else {
      _pendingStatus = 'Смена закрыта';
    }
    _invalidateCaches();
    notifyListeners();
  }

  Future<void> reopenShift(Shift shift) async {
    final reopened = shift.copyWith(
      isConfirmed: false,
      clearConfirmedAt: true,
    );
    _shifts = {..._shifts, reopened.dateKey: reopened};
    await repository.saveShift(reopened);
    _notify(status: 'Смена снова открыта');
  }

  Future<void> setPayMode(PayMode mode, {double? monthlySalary}) async {
    await updateSettings(
      _settings.copyWith(
        payMode: mode,
        monthlySalary: monthlySalary ?? _settings.monthlySalary,
      ),
      status: 'Режим оплаты: ${mode.shortLabel}',
    );
  }

  Future<void> setMonthlySalary(double amount) async {
    await updateSettings(
      _settings.copyWith(monthlySalary: amount),
      status: 'Оклад сохранён',
    );
  }

  Future<void> closeMonthlySalary(
    DateTime month, {
    required double amountInPrimary,
    bool splitIncome = true,
  }) async {
    final monthKey =
        '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';
    _settings = _settings.copyWith(
      monthlySalary: amountInPrimary,
      lastClosedSalaryMonth: monthKey,
    );
    await repository.saveSettings(_settings);
    await _bumpStreak();

    if (splitIncome && amountInPrimary > 0) {
      await applyIncomeSplit(convertFromPrimary(amountInPrimary));
      _pendingStatus =
          'Зарплата получена и распределена (${_settings.splitMainGoalPct}% / ${_settings.splitEmergencyPct}% / ${_settings.splitExpensesPct}%)';
    } else {
      _pendingStatus = 'Зарплата за месяц отмечена';
    }
    _invalidateCaches();
    notifyListeners();
  }

  Future<void> _bumpStreak() async {
    final next = FinanceCalculator.nextStreak(
      currentStreak: _settings.streakCount,
      lastDate: _settings.lastActivityDate,
    );
    _settings = _settings.copyWith(
      streakCount: next.streak,
      lastActivityDate: next.date,
    );
    await repository.saveSettings(_settings);
  }

  // ---- Goals ----

  Future<void> saveGoal(FinancialGoal goal) async {
    final idx = _goals.indexWhere((g) => g.id == goal.id);
    final oldProgress = idx >= 0 ? _goals[idx].progress : 0.0;
    final updated = List<FinancialGoal>.from(_goals);

    // Ensure single primary goal among non-emergency goals.
    if (goal.isPrimary && !goal.isEmergencyFund) {
      for (var i = 0; i < updated.length; i++) {
        if (!updated[i].isEmergencyFund && updated[i].id != goal.id) {
          updated[i] = updated[i].copyWith(isPrimary: false);
          await repository.saveGoal(updated[i]);
        }
      }
    }

    if (idx >= 0) {
      updated[idx] = goal;
    } else {
      final hasPrimary = updated.any((g) => !g.isEmergencyFund && g.isPrimary);
      updated.add(
        !goal.isEmergencyFund && !hasPrimary
            ? goal.copyWith(isPrimary: true)
            : goal,
      );
    }
    _goals = updated;
    await repository.saveGoal(idx >= 0 ? updated[idx] : updated.last);

    final newProgress = goal.progress;
    for (final milestone in [1.0, 0.75, 0.5, 0.25]) {
      if (oldProgress < milestone && newProgress >= milestone) {
        _pendingCelebration = milestone >= 1.0
            ? 'Цель «${goal.title}» достигнута! Можно гордиться собой.'
            : 'Цель «${goal.title}» прошла ${(milestone * 100).round()}%! Отличный темп.';
        break;
      }
    }
    _notify();
  }

  Future<void> addDepositToGoal(FinancialGoal goal, double amount) async {
    if (amount <= 0) return;
    await saveGoal(goal.copyWith(savedAmount: goal.savedAmount + amount));
    await _bumpStreak();
    _pendingStatus = 'Пополнено: ${goal.title}';
    notifyListeners();
  }

  Future<void> deleteGoal(String id) async {
    _goals = _goals.where((g) => g.id != id).toList();
    await repository.deleteGoal(id);
    _notify(status: 'Цель удалена');
  }

  // ---- Auto-split quick income helper ----

  Future<void> applyIncomeSplit(double amountInDisplayCurrency) async {
    if (amountInDisplayCurrency <= 0) return;
    final split = FinanceCalculator.splitIncome(
      amount: amountInDisplayCurrency,
      mainGoalPct: _settings.splitMainGoalPct,
      emergencyPct: _settings.splitEmergencyPct,
      expensesPct: _settings.splitExpensesPct,
    );
    final targetGoal = primaryGoal;
    if (targetGoal != null && split.mainGoalAmount > 0) {
      final inGoalCur = _rates.convert(
        split.mainGoalAmount,
        from: activeCurrency,
        to: targetGoal.currency,
      );
      await saveGoal(
        targetGoal.copyWith(savedAmount: targetGoal.savedAmount + inGoalCur),
      );
    }
    if (split.emergencyAmount > 0) {
      var emg = emergencyGoal;
      emg ??= FinancialGoal(
          id: 'emergency_${DateTime.now().millisecondsSinceEpoch}',
          title: 'Подушка безопасности',
          targetAmount: plan.emergencyRecommendedTotal > 0
              ? _rates.convert(
                  plan.emergencyRecommendedTotal,
                  from: activeCurrency,
                  to: _settings.primaryCurrency,
                )
              : 50000,
          savedAmount: 0,
          currency: _settings.primaryCurrency,
          deadline: DateTime.now().add(const Duration(days: 365)),
          isEmergencyFund: true,
        createdAt: DateTime.now(),
      );
      final inEmgCur = _rates.convert(
        split.emergencyAmount,
        from: activeCurrency,
        to: emg.currency,
      );
      await saveGoal(emg.copyWith(savedAmount: emg.savedAmount + inEmgCur));
    }
    await _bumpStreak();
    _pendingStatus =
        'Доход распределён: ${split.mainGoalPct}% / ${split.emergencyPct}% / ${split.expensesPct}%';
    notifyListeners();
  }

  // ---- Expenses ----

  Future<void> saveExpense(ExpenseItem expense) async {
    final idx = _expenses.indexWhere((e) => e.id == expense.id);
    final updated = List<ExpenseItem>.from(_expenses);
    if (idx >= 0) {
      updated[idx] = expense;
    } else {
      updated.insert(0, expense);
    }
    _expenses = updated;
    await repository.saveExpense(expense);
    _notify();
  }

  Future<void> toggleExpensePaid(ExpenseItem expense) async {
    await saveExpense(expense.copyWith(isPaid: !expense.isPaid));
  }

  Future<void> deleteExpense(String id) async {
    _expenses = _expenses.where((e) => e.id != id).toList();
    await repository.deleteExpense(id);
    _notify(status: 'Расход удалён');
  }

  // ---- Shift Templates ----

  Future<void> saveTemplate(ShiftTemplate template) async {
    final idx = _templates.indexWhere((t) => t.id == template.id);
    final updated = List<ShiftTemplate>.from(_templates);
    if (idx >= 0) {
      updated[idx] = template;
    } else {
      updated.add(template);
    }
    _templates = updated;
    await repository.saveTemplate(template);
    _notify(status: 'Шаблон сохранён');
  }

  Future<void> deleteTemplate(String id) async {
    _templates = _templates.where((t) => t.id != id).toList();
    await repository.deleteTemplate(id);
    _notify(status: 'Шаблон удалён');
  }

  // ---- Settings ----

  Future<void> updateSettings(AppSettings next, {String? status}) async {
    _settings = next;
    await repository.saveSettings(_settings);
    _notify(status: status);
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      updateSettings(_settings.copyWith(themeMode: mode));

  Future<void> setDisplayCurrency(AppCurrency cur) =>
      updateSettings(_settings.copyWith(displayCurrency: cur));

  Future<void> setPrimaryCurrency(AppCurrency cur) => updateSettings(
    _settings.copyWith(primaryCurrency: cur, displayCurrency: cur),
    status: 'Основная валюта: ${cur.code}',
  );

  Future<void> setFirstDayOfWeek(int day) =>
      updateSettings(_settings.copyWith(firstDayOfWeek: day == 7 ? 7 : 1));

  Future<void> setTaxRegime(TaxRegime regime, {double? customRate}) =>
      updateSettings(
        _settings.copyWith(
          taxRegime: regime,
          customTaxRate: customRate ?? _settings.customTaxRate,
        ),
      );

  Future<void> setTaxPeriod(TaxPeriod period) =>
      updateSettings(_settings.copyWith(taxPeriod: period));

  Future<void> setOnboardingDone(bool done) =>
      updateSettings(_settings.copyWith(onboardingDone: done));

  Future<void> toggleNotifications(bool enabled) async {
    if (enabled) {
      final granted = await repository.notificationService.requestPermissions();
      if (!granted) {
        _pendingStatus = 'Разрешение на уведомления не выдано';
        notifyListeners();
        return;
      }
      await repository.notificationService.scheduleDailyReminder(
        hour: _settings.reminderHour,
        minute: _settings.reminderMinute,
        body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
      );
      await updateSettings(
        _settings.copyWith(notificationsEnabled: true),
        status: 'Напоминания включены',
      );
    } else {
      await repository.notificationService.cancelDailyReminder();
      await updateSettings(
        _settings.copyWith(notificationsEnabled: false),
        status: 'Напоминания выключены',
      );
    }
  }

  Future<void> setReminderTime(int hour, int minute) async {
    await updateSettings(
      _settings.copyWith(reminderHour: hour, reminderMinute: minute),
    );
    if (_settings.notificationsEnabled) {
      await repository.notificationService.scheduleDailyReminder(
        hour: hour,
        minute: minute,
        body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
      );
    }
  }

  // ---- Backup & Reset ----

  Future<String> exportBackupJson({String? password}) =>
      repository.exportBackupJson(password: password);

  bool isEncryptedBackup(String rawPayload) =>
      repository.isEncryptedBackup(rawPayload);

  Future<void> importBackupJson(String rawJson, {String? password}) async {
    final counts = await repository.importBackupJson(
      rawJson,
      password: password,
    );
    await initialize();
    _pendingStatus =
        'Восстановлено: ${counts.shifts} смен, ${counts.goals} целей, ${counts.expenses} трат';
    notifyListeners();
  }

  Future<void> clearAllData() async {
    await repository.clearAllData();
    _shifts = {};
    _goals = [];
    _expenses = [];
    _templates = ShiftTemplate.defaults();
    _settings = const AppSettings();
    _notify(status: 'Все данные удалены');
  }

  double shiftEstimatedPay(Shift shift) =>
      convertFromPrimary(shift.totalIncome);

  double recent30DayIncomeInDisplay({DateTime? now}) {
    if (_settings.payMode == PayMode.monthly && _settings.monthlySalary > 0) {
      return convertFromPrimary(_settings.monthlySalary);
    }
    final clock = now ?? DateTime.now();
    final start = clock.subtract(const Duration(days: 30));
    final confirmed = ShiftCalculator.incomeInRange(
      _shifts,
      start,
      clock,
      confirmedOnly: true,
    );
    final raw = confirmed > 0
        ? confirmed
        : ShiftCalculator.incomeInRange(_shifts, start, clock);
    return convertFromPrimary(raw);
  }

  double incomeForTaxPeriod(TaxPeriod period, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    if (_settings.payMode == PayMode.monthly && _settings.monthlySalary > 0) {
      final mult = switch (period) {
        TaxPeriod.month => 1,
        TaxPeriod.quarter => 3,
        TaxPeriod.year => 12,
      };
      return convertFromPrimary(_settings.monthlySalary * mult);
    }
    late final DateTime start;
    late final DateTime end;
    switch (period) {
      case TaxPeriod.month:
        start = DateTime(clock.year, clock.month, 1);
        end = DateTime(clock.year, clock.month + 1, 0);
      case TaxPeriod.quarter:
        final q = ((clock.month - 1) ~/ 3) + 1;
        final sm = (q - 1) * 3 + 1;
        start = DateTime(clock.year, sm, 1);
        end = DateTime(clock.year, sm + 3, 0);
      case TaxPeriod.year:
        start = DateTime(clock.year, 1, 1);
        end = DateTime(clock.year, 12, 31);
    }
    final confirmed = ShiftCalculator.incomeInRange(
      _shifts,
      start,
      end,
      confirmedOnly: true,
    );
    final raw = confirmed > 0
        ? confirmed
        : ShiftCalculator.incomeInRange(_shifts, start, end);
    return convertFromPrimary(raw);
  }
}
