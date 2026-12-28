import 'dart:async';
import 'dart:math' as math;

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

/// Central state controller with serialized mutations, rollback safety,
/// reversible shift splits, and cached aggregates for smooth 60/120fps scrolling.
class AppController extends ChangeNotifier {
  AppController({required this.repository});

  static const String emergencyFundId = 'emergency_fund_main';

  final RitmRepository repository;

  bool isLoading = true;
  bool isRefreshingRates = false;
  String? startupError;

  bool _disposed = false;
  Future<void> _serialQueue = Future.value();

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

  double convertFromPrimary(double amountInPrimary) => _rates.convert(
    amountInPrimary,
    from: _settings.primaryCurrency,
    to: activeCurrency,
  );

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

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  void _notify({String? status}) {
    if (status != null) _pendingStatus = status;
    _invalidateCaches();
    _safeNotify();
  }

  /// Runs stateful async mutations strictly sequentially to avoid race conditions
  /// (e.g. duplicate emergency funds or lost concurrent goal deposits).
  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) completer.complete(result);
      } catch (e, st) {
        if (!completer.isCompleted) completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _loadAllFromRepository() async {
    _settings = await repository.loadSettings();
    _shifts = await repository.loadShifts();
    _goals = await repository.loadGoals();
    _expenses = await repository.loadExpenses();
    _templates = await repository.loadTemplates();
    _rates = await repository.loadExchangeRates();
  }

  Future<void> initialize({bool autoRefreshRates = true}) async {
    startupError = null;
    isLoading = true;
    _safeNotify();

    try {
      await _loadAllFromRepository();
      if (repository.decryptionErrorCount > 0) {
        _pendingStatus =
            'Часть записей (${repository.decryptionErrorCount}) не удалось расшифровать.';
      }
    } catch (e) {
      startupError = e.toString();
    } finally {
      isLoading = false;
      _invalidateCaches();
      _safeNotify();
    }

    if (startupError == null && autoRefreshRates && _rates.isStale) {
      unawaited(refreshRates(userInitiated: false));
    }
  }

  Future<void> refreshRates({bool userInitiated = true}) async {
    if (isRefreshingRates) return;
    isRefreshingRates = true;
    _safeNotify();
    try {
      _rates = await repository.refreshRates();
      if (userInitiated) _pendingStatus = 'Курсы валют обновлены';
      _invalidateCaches();
    } catch (_) {
      if (userInitiated) {
        _pendingStatus = 'Не удалось обновить курсы — используются кэш-значения';
      }
    } finally {
      isRefreshingRates = false;
      _safeNotify();
    }
  }

  Future<void> setManualRate(AppCurrency currency, double rubPerUnit) async {
    if (currency == AppCurrency.rub || !rubPerUnit.isFinite || rubPerUnit <= 0) {
      return;
    }
    await _serialized(() async {
      final prev = _rates;
      final next = _rates.withManualRate(currency, rubPerUnit);
      try {
        await repository.saveExchangeRates(next);
        _rates = next;
        _notify(status: 'Курс ${currency.code} обновлён');
      } catch (_) {
        _rates = prev;
        _notify(status: 'Не удалось сохранить курс');
      }
    });
  }

  // ---- Shifts ----

  Future<void> saveShift(Shift shift) => _serialized(() async {
    final prev = _shifts;
    try {
      await repository.saveShift(shift);
      _shifts = {..._shifts, shift.dateKey: shift};
      await _bumpStreak();
      _notify();
    } catch (_) {
      _shifts = prev;
      _notify(status: 'Ошибка сохранения смены');
      rethrow;
    }
  });

  Future<void> saveShiftsBatch(List<Shift> batch, {String? status}) =>
      _serialized(() async {
        if (batch.isEmpty) return;
        final prev = _shifts;
        try {
          await repository.saveShiftsBatch(batch);
          final next = Map<String, Shift>.from(_shifts);
          for (final s in batch) {
            next[s.dateKey] = s;
          }
          _shifts = next;
          await _bumpStreak();
          _notify(status: status ?? 'Сохранено смен: ${batch.length}');
        } catch (_) {
          _shifts = prev;
          _notify(status: 'Ошибка массового сохранения');
          rethrow;
        }
      });

  Future<void> deleteShift(String dateKey, {bool reverseSplit = false}) =>
      _serialized(() async {
        final existing = _shifts[dateKey];
        if (reverseSplit && existing != null && existing.hasAppliedSplit) {
          await _reverseShiftSplitLocked(existing);
        }
        await repository.deleteShift(dateKey);
        _shifts = Map<String, Shift>.from(_shifts)..remove(dateKey);
        _notify(status: 'Смена удалена');
      });

  Future<void> deleteShiftsBatch(
    List<String> keys, {
    bool reverseSplits = false,
  }) => _serialized(() async {
    if (keys.isEmpty) return;
    if (reverseSplits) {
      for (final k in keys) {
        final existing = _shifts[k];
        if (existing != null && existing.hasAppliedSplit) {
          await _reverseShiftSplitLocked(existing);
        }
      }
    }
    await repository.deleteShiftsBatch(keys);
    final next = Map<String, Shift>.from(_shifts);
    for (final k in keys) {
      next.remove(k);
    }
    _shifts = next;
    _notify(status: 'Удалено дней: ${keys.length}');
  });

  /// Confirms a shift as finished, saves actual earned pay, and optionally
  /// splits the amount across the primary goal, emergency cushion, and expenses.
  /// Guarded against double-tapping / double-crediting.
  Future<void> confirmAndCloseShift(
    Shift shift, {
    double? actualIncome,
    double? actualBonus,
    double? actualOvertime,
    double? actualPenalty,
    bool splitIncome = true,
  }) => _serialized(() async {
    final existing = _shifts[shift.dateKey];
    if (existing != null && existing.isConfirmed) {
      _notify(status: 'Эта смена уже закрыта');
      return;
    }

    var closed = shift.copyWith(
      income: actualIncome ?? shift.income,
      bonus: actualBonus ?? shift.bonus,
      overtime: actualOvertime ?? shift.overtime,
      penalty: actualPenalty ?? shift.penalty,
      isConfirmed: true,
      confirmedAt: DateTime.now(),
      clearAppliedSplit: true,
    );

    final earnedPrimary = closed.totalIncome;
    String statusMsg = 'Смена закрыта';

    if (splitIncome && earnedPrimary.isFinite && earnedPrimary > 0) {
      final earnedDisplay = convertFromPrimary(earnedPrimary);
      final applied = await _applyIncomeSplitLocked(
        earnedDisplay,
        bumpStreak: false,
      );
      closed = closed.copyWith(
        appliedSplitGoalId: applied.goalId,
        appliedSplitGoalAmount: applied.goalAmount,
        appliedSplitEmergencyId: applied.emergencyId,
        appliedSplitEmergencyAmount: applied.emergencyAmount,
      );
      statusMsg = 'Смена закрыта · ${applied.summary}';
    }

    await repository.saveShift(closed);
    _shifts = {..._shifts, closed.dateKey: closed};
    await _bumpStreak();
    _notify(status: statusMsg);
  });

  Future<void> reopenShift(Shift shift) => _serialized(() async {
    final current = _shifts[shift.dateKey] ?? shift;
    var reversed = false;
    if (current.hasAppliedSplit) {
      await _reverseShiftSplitLocked(current);
      reversed = true;
    }
    final reopened = current.copyWith(
      isConfirmed: false,
      clearConfirmedAt: true,
      clearAppliedSplit: true,
    );
    await repository.saveShift(reopened);
    _shifts = {..._shifts, reopened.dateKey: reopened};
    _notify(
      status: reversed
          ? 'Смена снова открыта, начисление в цели возвращено'
          : 'Смена снова открыта',
    );
  });

  Future<void> _reverseShiftSplitLocked(Shift shift) async {
    if (shift.appliedSplitGoalId != null && shift.appliedSplitGoalAmount > 0) {
      final idx = _goals.indexWhere((g) => g.id == shift.appliedSplitGoalId);
      if (idx >= 0) {
        final g = _goals[idx];
        final next = g.copyWith(
          savedAmount: math.max(0.0, g.savedAmount - shift.appliedSplitGoalAmount),
        );
        await _saveGoalLocked(next, checkMilestone: false);
      }
    }
    if (shift.appliedSplitEmergencyId != null &&
        shift.appliedSplitEmergencyAmount > 0) {
      final idx = _goals.indexWhere((g) => g.id == shift.appliedSplitEmergencyId);
      if (idx >= 0) {
        final g = _goals[idx];
        final next = g.copyWith(
          savedAmount:
              math.max(0.0, g.savedAmount - shift.appliedSplitEmergencyAmount),
        );
        await _saveGoalLocked(next, checkMilestone: false);
      }
    }
  }

  Future<void> setPayMode(PayMode mode, {double? monthlySalary}) async {
    final safeSalary = (monthlySalary != null &&
            monthlySalary.isFinite &&
            monthlySalary >= 0)
        ? monthlySalary
        : _settings.monthlySalary;
    await updateSettings(
      _settings.copyWith(payMode: mode, monthlySalary: safeSalary),
      status: 'Режим оплаты: ${mode.shortLabel}',
    );
  }

  Future<void> setMonthlySalary(double amount) async {
    if (!amount.isFinite || amount < 0) return;
    await updateSettings(
      _settings.copyWith(monthlySalary: amount),
      status: 'Оклад сохранён',
    );
  }

  Future<void> closeMonthlySalary(
    DateTime month, {
    required double amountInPrimary,
    bool splitIncome = true,
  }) => _serialized(() async {
    if (!amountInPrimary.isFinite || amountInPrimary <= 0) return;
    final key = AppSettings.monthKey(month);
    if (_settings.isSalaryClosedForMonth(month)) {
      _notify(status: 'Зарплата за этот месяц уже отмечена');
      return;
    }

    final nextClosed = Map<String, double>.from(_settings.closedSalaryMonths);
    nextClosed[key] = amountInPrimary;
    final keepBase = _settings.monthlySalary > 0
        ? _settings.monthlySalary
        : amountInPrimary;
    final nextSettings = _settings.copyWith(
      monthlySalary: keepBase,
      lastClosedSalaryMonth:
          _settings.lastClosedSalaryMonth.compareTo(key) > 0
              ? _settings.lastClosedSalaryMonth
              : key,
      closedSalaryMonths: nextClosed,
    );
    await repository.saveSettings(nextSettings);
    _settings = nextSettings;

    String statusMsg = 'Зарплата за месяц отмечена';
    if (splitIncome) {
      final applied = await _applyIncomeSplitLocked(
        convertFromPrimary(amountInPrimary),
        bumpStreak: false,
      );
      statusMsg = 'Зарплата получена · ${applied.summary}';
    }
    await _bumpStreak();
    _notify(status: statusMsg);
  });

  Future<void> _bumpStreak() async {
    final next = FinanceCalculator.nextStreak(
      currentStreak: _settings.streakCount,
      lastDate: _settings.lastActivityDate,
    );
    final updated = _settings.copyWith(
      streakCount: next.streak,
      lastActivityDate: next.date,
    );
    await repository.saveSettings(updated);
    _settings = updated;
  }

  // ---- Goals ----

  Future<void> _saveGoalLocked(
    FinancialGoal goal, {
    bool checkMilestone = true,
  }) async {
    final idx = _goals.indexWhere((g) => g.id == goal.id);
    final oldProgress = idx >= 0 ? _goals[idx].progress : 0.0;
    final updated = List<FinancialGoal>.from(_goals);

    final toPersist = <FinancialGoal>[];
    if (goal.isPrimary && !goal.isEmergencyFund) {
      for (var i = 0; i < updated.length; i++) {
        if (!updated[i].isEmergencyFund &&
            updated[i].id != goal.id &&
            updated[i].isPrimary) {
          updated[i] = updated[i].copyWith(isPrimary: false);
          toPersist.add(updated[i]);
        }
      }
    }

    late final FinancialGoal finalGoal;
    if (idx >= 0) {
      finalGoal = goal;
      updated[idx] = finalGoal;
    } else {
      final hasPrimary = updated.any((g) => !g.isEmergencyFund && g.isPrimary);
      finalGoal = (!goal.isEmergencyFund && !hasPrimary)
          ? goal.copyWith(isPrimary: true)
          : goal;
      updated.add(finalGoal);
    }
    toPersist.add(finalGoal);

    for (final g in toPersist) {
      await repository.saveGoal(g);
    }
    _goals = updated;

    if (checkMilestone) {
      final newProgress = finalGoal.progress;
      for (final milestone in [1.0, 0.75, 0.5, 0.25]) {
        if (oldProgress < milestone && newProgress >= milestone) {
          _pendingCelebration = milestone >= 1.0
              ? 'Цель «${finalGoal.title}» достигнута! Можно гордиться собой.'
              : 'Цель «${finalGoal.title}» прошла ${(milestone * 100).round()}%! Отличный темп.';
          break;
        }
      }
    }
  }

  Future<void> saveGoal(FinancialGoal goal) => _serialized(() async {
    await _saveGoalLocked(goal);
    _notify();
  });

  Future<void> addDepositToGoal(FinancialGoal goal, double amount) =>
      _serialized(() async {
        if (!amount.isFinite || amount <= 0) return;
        final current = _goals.where((g) => g.id == goal.id).firstOrNull;
        if (current == null) return;
        await _saveGoalLocked(
          current.copyWith(savedAmount: current.savedAmount + amount),
        );
        await _bumpStreak();
        _notify(status: 'Пополнено: ${current.title}');
      });

  Future<void> deleteGoal(String id) => _serialized(() async {
    final target = _goals.where((g) => g.id == id).firstOrNull;
    if (target == null) return;

    await repository.deleteGoal(id);
    final next = _goals.where((g) => g.id != id).toList();

    // Promote another regular goal if primary was removed.
    if (target.isPrimary && !target.isEmergencyFund) {
      final firstRegularIdx = next.indexWhere((g) => !g.isEmergencyFund);
      if (firstRegularIdx >= 0 && !next.any((g) => !g.isEmergencyFund && g.isPrimary)) {
        next[firstRegularIdx] = next[firstRegularIdx].copyWith(isPrimary: true);
        await repository.saveGoal(next[firstRegularIdx]);
      }
    }
    _goals = next;

    // Reset custom target toggle when the emergency fund goal is removed.
    if (target.isEmergencyFund && _settings.emergencyUseCustomTarget) {
      final updatedSettings = _settings.copyWith(
        emergencyUseCustomTarget: false,
      );
      await repository.saveSettings(updatedSettings);
      _settings = updatedSettings;
    }

    _notify(status: 'Цель удалена');
  });

  // ---- Auto-split quick income helper ----

  Future<
    ({
      String? goalId,
      double goalAmount,
      String? emergencyId,
      double emergencyAmount,
      String summary,
    })
  > _applyIncomeSplitLocked(
    double amountInDisplayCurrency, {
    required bool bumpStreak,
  }) async {
    if (!amountInDisplayCurrency.isFinite || amountInDisplayCurrency <= 0) {
      return (
        goalId: null,
        goalAmount: 0.0,
        emergencyId: null,
        emergencyAmount: 0.0,
        summary: 'сумма не распределена',
      );
    }

    final split = FinanceCalculator.splitIncome(
      amount: amountInDisplayCurrency,
      mainGoalPct: _settings.splitMainGoalPct,
      emergencyPct: _settings.splitEmergencyPct,
      expensesPct: _settings.splitExpensesPct,
    );

    String? appliedGoalId;
    double appliedGoalAmount = 0.0;
    final targetGoal = primaryGoal;
    if (targetGoal != null &&
        split.mainGoalAmount > 0 &&
        !targetGoal.isCompleted) {
      final inGoalCur = _rates.convert(
        split.mainGoalAmount,
        from: activeCurrency,
        to: targetGoal.currency,
      );
      final capped = targetGoal.targetAmount > 0
          ? math.min(inGoalCur, targetGoal.remainingAmount)
          : inGoalCur;
      if (capped > 0 && capped.isFinite) {
        appliedGoalId = targetGoal.id;
        appliedGoalAmount = capped;
        await _saveGoalLocked(
          targetGoal.copyWith(savedAmount: targetGoal.savedAmount + capped),
        );
      }
    }

    String? appliedEmergencyId;
    double appliedEmergencyAmount = 0.0;
    if (split.emergencyAmount > 0) {
      var emg = emergencyGoal;
      if (emg == null) {
        final fallbackRubTarget = 50000.0;
        final computedTarget = plan.emergencyRecommendedTotal > 0
            ? _rates.convert(
                plan.emergencyRecommendedTotal,
                from: activeCurrency,
                to: _settings.primaryCurrency,
              )
            : _rates.convert(
                fallbackRubTarget,
                from: AppCurrency.rub,
                to: _settings.primaryCurrency,
              );
        emg = FinancialGoal(
          id: emergencyFundId,
          title: 'Подушка безопасности',
          targetAmount: computedTarget.isFinite && computedTarget > 0
              ? computedTarget
              : 1000,
          savedAmount: 0,
          currency: _settings.primaryCurrency,
          deadline: DateTime.now().add(const Duration(days: 365)),
          isEmergencyFund: true,
          createdAt: DateTime.now(),
        );
      }
      final inEmgCur = _rates.convert(
        split.emergencyAmount,
        from: activeCurrency,
        to: emg.currency,
      );
      if (inEmgCur > 0 && inEmgCur.isFinite) {
        appliedEmergencyId = emg.id;
        appliedEmergencyAmount = inEmgCur;
        await _saveGoalLocked(
          emg.copyWith(savedAmount: emg.savedAmount + inEmgCur),
          checkMilestone: false,
        );
      }
    }

    if (bumpStreak) {
      await _bumpStreak();
    }

    final parts = <String>[];
    if (appliedGoalId != null) parts.add('цель ${split.mainGoalPct}%');
    if (appliedEmergencyId != null) parts.add('подушка ${split.emergencyPct}%');
    final summary = parts.isEmpty
        ? 'оставлено на расходы (создайте цель для авторазбивки)'
        : 'распределено: ${parts.join(', ')}';

    return (
      goalId: appliedGoalId,
      goalAmount: appliedGoalAmount,
      emergencyId: appliedEmergencyId,
      emergencyAmount: appliedEmergencyAmount,
      summary: summary,
    );
  }

  Future<void> applyIncomeSplit(double amountInDisplayCurrency) =>
      _serialized(() async {
        final applied = await _applyIncomeSplitLocked(
          amountInDisplayCurrency,
          bumpStreak: true,
        );
        _notify(status: 'Доход: ${applied.summary}');
      });

  // ---- Expenses ----

  Future<void> saveExpense(ExpenseItem expense) => _serialized(() async {
    await repository.saveExpense(expense);
    final idx = _expenses.indexWhere((e) => e.id == expense.id);
    final updated = List<ExpenseItem>.from(_expenses);
    if (idx >= 0) {
      updated[idx] = expense;
    } else {
      updated.insert(0, expense);
    }
    _expenses = updated;
    _notify();
  });

  Future<void> toggleExpensePaid(ExpenseItem expense) =>
      saveExpense(expense.copyWith(isPaid: !expense.isPaid));

  Future<void> deleteExpense(String id) => _serialized(() async {
    await repository.deleteExpense(id);
    _expenses = _expenses.where((e) => e.id != id).toList();
    _notify(status: 'Расход удалён');
  });

  // ---- Shift Templates ----

  Future<void> saveTemplate(ShiftTemplate template) => _serialized(() async {
    await repository.saveTemplate(template);
    final idx = _templates.indexWhere((t) => t.id == template.id);
    final updated = List<ShiftTemplate>.from(_templates);
    if (idx >= 0) {
      updated[idx] = template;
    } else {
      updated.add(template);
    }
    _templates = updated;
    _notify(status: 'Шаблон сохранён');
  });

  Future<void> deleteTemplate(String id) => _serialized(() async {
    await repository.deleteTemplate(id);
    _templates = _templates.where((t) => t.id != id).toList();
    _notify(status: 'Шаблон удалён');
  });

  // ---- Settings ----

  Future<void> updateSettings(AppSettings next, {String? status}) =>
      _serialized(() async {
        await repository.saveSettings(next);
        _settings = next;
        _notify(status: status);
      });

  Future<void> setThemeMode(ThemeMode mode) =>
      updateSettings(_settings.copyWith(themeMode: mode));

  Future<void> setDisplayCurrency(AppCurrency cur) =>
      updateSettings(_settings.copyWith(displayCurrency: cur));

  Future<void> setPrimaryCurrency(
    AppCurrency cur, {
    bool convertExisting = false,
  }) => _serialized(() async {
    final oldCur = _settings.primaryCurrency;
    if (oldCur == cur) return;

    double conv(double amount) =>
        _rates.convert(amount, from: oldCur, to: cur);

    if (convertExisting) {
      final convertedShifts = _shifts.values
          .map(
            (s) => s.copyWith(
              income: conv(s.income),
              bonus: conv(s.bonus),
              overtime: conv(s.overtime),
              penalty: conv(s.penalty),
            ),
          )
          .toList();
      if (convertedShifts.isNotEmpty) {
        await repository.saveShiftsBatch(convertedShifts);
        _shifts = {for (final s in convertedShifts) s.dateKey: s};
      }
      final convertedTpls = _templates
          .map((t) => t.copyWith(defaultIncome: conv(t.defaultIncome)))
          .toList();
      for (final t in convertedTpls) {
        await repository.saveTemplate(t);
      }
      _templates = convertedTpls;
    }

    final nextClosed = convertExisting
        ? _settings.closedSalaryMonths.map((k, v) => MapEntry(k, conv(v)))
        : _settings.closedSalaryMonths;
    final nextSettings = _settings.copyWith(
      primaryCurrency: cur,
      displayCurrency: cur,
      defaultShiftIncome: convertExisting
          ? conv(_settings.defaultShiftIncome)
          : _settings.defaultShiftIncome,
      monthlySalary: convertExisting
          ? conv(_settings.monthlySalary)
          : _settings.monthlySalary,
      closedSalaryMonths: nextClosed,
    );
    await repository.saveSettings(nextSettings);
    _settings = nextSettings;
    _notify(
      status: convertExisting
          ? 'Основная валюта: ${cur.code} (суммы пересчитаны)'
          : 'Основная валюта: ${cur.code}',
    );
  });

  Future<void> setFirstDayOfWeek(int day) =>
      updateSettings(_settings.copyWith(firstDayOfWeek: day == 7 ? 7 : 1));

  Future<void> setTaxRegime(TaxRegime regime, {double? customRate}) {
    final safeCustom = (customRate != null && customRate.isFinite)
        ? customRate.clamp(0.0, 0.85)
        : _settings.customTaxRate;
    return updateSettings(
      _settings.copyWith(taxRegime: regime, customTaxRate: safeCustom),
    );
  }

  Future<void> setTaxPeriod(TaxPeriod period) =>
      updateSettings(_settings.copyWith(taxPeriod: period));

  Future<void> setOnboardingDone(bool done) =>
      updateSettings(_settings.copyWith(onboardingDone: done));

  Future<void> toggleNotifications(bool enabled) async {
    if (enabled) {
      final granted = await repository.notificationService.requestPermissions();
      if (!granted) {
        _notify(status: 'Разрешение на уведомления не выдано');
        return;
      }
      final ok = await repository.notificationService.scheduleDailyReminder(
        hour: _settings.reminderHour,
        minute: _settings.reminderMinute,
        body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
      );
      if (!ok) {
        _notify(status: 'Не удалось запланировать уведомления на этом устройстве');
        return;
      }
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
    final safeH = hour.clamp(0, 23);
    final safeM = minute.clamp(0, 59);
    await updateSettings(
      _settings.copyWith(reminderHour: safeH, reminderMinute: safeM),
    );
    if (_settings.notificationsEnabled) {
      await repository.notificationService.scheduleDailyReminder(
        hour: safeH,
        minute: safeM,
        body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
      );
    }
  }

  // ---- Backup & Reset ----

  Future<String> exportBackupJson({
    String? password,
    bool allowPlaintext = false,
  }) => repository.exportBackupJson(
    password: password,
    allowPlaintext: allowPlaintext,
  );

  bool isEncryptedBackup(String rawPayload) =>
      repository.isEncryptedBackup(rawPayload);

  Future<void> importBackupJson(String rawJson, {String? password}) =>
      _serialized(() async {
        final counts = await repository.importBackupJson(
          rawJson,
          password: password,
        );
        await _loadAllFromRepository();
        _pendingCelebration = null;

        // Sync OS reminder schedule with restored settings.
        if (_settings.notificationsEnabled) {
          final granted =
              await repository.notificationService.requestPermissions();
          if (granted) {
            await repository.notificationService.scheduleDailyReminder(
              hour: _settings.reminderHour,
              minute: _settings.reminderMinute,
              body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
            );
          }
        } else {
          await repository.notificationService.cancelDailyReminder();
        }

        _notify(
          status:
              'Восстановлено: ${counts.shifts} смен, ${counts.goals} целей, ${counts.expenses} трат',
        );
      });

  Future<void> clearAllData() => _serialized(() async {
    await repository.clearAllData();
    _shifts = {};
    _goals = [];
    _expenses = [];
    _templates = ShiftTemplate.defaults();
    _settings = const AppSettings();
    _rates = ExchangeRateSnapshot.fallback();
    _pendingCelebration = null;
    startupError = null;
    _notify(status: 'Все данные удалены');
  });

  double shiftEstimatedPay(Shift shift) =>
      convertFromPrimary(shift.totalIncome);

  /// 30-calendar-day pace income (combines confirmed past shifts with
  /// remaining unconfirmed shifts inside `[today-29, today]` so closing one
  /// small shift never collapses the estimate).
  double recent30DayIncomeInDisplay({DateTime? now}) {
    if (_settings.payMode == PayMode.monthly && _settings.monthlySalary > 0) {
      return convertFromPrimary(_settings.monthlySalary);
    }
    final clock = now ?? DateTime.now();
    final start = DateTime(clock.year, clock.month, clock.day - 29);
    final raw = ShiftCalculator.incomeInRange(_shifts, start, clock);
    return convertFromPrimary(raw);
  }

  ({double amount, bool isConfirmedBasis}) incomeForTaxPeriodDetailed(
    TaxPeriod period, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    if (_settings.payMode == PayMode.monthly && _settings.monthlySalary > 0) {
      final mult = switch (period) {
        TaxPeriod.month => 1,
        TaxPeriod.quarter => 3,
        TaxPeriod.year => 12,
      };
      return (
        amount: convertFromPrimary(_settings.monthlySalary * mult),
        isConfirmedBasis: _settings.isSalaryClosedForMonth(clock),
      );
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
    if (confirmed > 0) {
      return (
        amount: convertFromPrimary(confirmed),
        isConfirmedBasis: true,
      );
    }
    final planned = ShiftCalculator.incomeInRange(_shifts, start, end);
    return (
      amount: convertFromPrimary(planned),
      isConfirmedBasis: false,
    );
  }

  double incomeForTaxPeriod(TaxPeriod period, {DateTime? now}) =>
      incomeForTaxPeriodDetailed(period, now: now).amount;
}
