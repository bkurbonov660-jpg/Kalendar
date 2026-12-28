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
  bool _initialized = false;
  Future<void>? _initFuture;
  int _ratesEpoch = 0;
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

  bool get hasInitialized => _initialized;
  bool get hasPendingCelebration => _pendingCelebration != null;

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
    repository.resetDecryptionErrors();
    _settings = await repository.loadSettings();
    _shifts = await repository.loadShifts();
    _goals = await repository.loadGoals();
    _expenses = await repository.loadExpenses();
    _templates = await repository.loadTemplates();
    _rates = await repository.loadExchangeRates();
  }

  Future<void> initialize({bool autoRefreshRates = true}) {
    if (_initFuture != null) return _initFuture!;
    if (_initialized && startupError == null) return Future.value();
    final future = _runInitialize(autoRefreshRates: autoRefreshRates);
    _initFuture = future;
    future.whenComplete(() {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
    });
    return future;
  }

  Future<void> _runInitialize({required bool autoRefreshRates}) async {
    startupError = null;
    isLoading = true;
    _safeNotify();

    try {
      await _loadAllFromRepository();
      if (repository.decryptionErrorCount > 0) {
        _pendingStatus =
            'Часть записей (${repository.decryptionErrorCount}) не удалось расшифровать.';
      }
      _initialized = true;
    } catch (e) {
      startupError = e.toString();
    } finally {
      isLoading = false;
      _invalidateCaches();
      _safeNotify();
    }

    if (_disposed) return;
    if (startupError == null && autoRefreshRates && _rates.isStale) {
      unawaited(refreshRates(userInitiated: false));
    }
  }

  /// Refreshes exchange rates from network and merges them into cached rates.
  /// Returns `null` on success (or when superseded/skipped), or a user-facing
  /// error message on failure.
  Future<String?> refreshRates({
    bool userInitiated = false,
    bool emitSuccessStatus = true,
  }) async {
    if (isRefreshingRates) return null;
    final epoch = _ratesEpoch;
    isRefreshingRates = true;
    _safeNotify();
    try {
      final fresh = await repository.currencyApiService.fetchLatestRates();
      return await _serialized(() async {
        if (_disposed || epoch != _ratesEpoch) return null;
        final merged = _rates.mergedWithApiRates(fresh);
        await repository.saveExchangeRates(merged);
        _rates = merged;
        if (userInitiated && emitSuccessStatus) {
          _pendingStatus = 'Курсы валют обновлены';
        }
        _invalidateCaches();
        return null;
      });
    } catch (_) {
      const msg = 'Не удалось обновить курсы — используются кэш-значения';
      if (userInitiated && !_disposed) {
        _pendingStatus = msg;
      }
      return msg;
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
      _ratesEpoch++;
      try {
        await repository.saveExchangeRates(next);
        _rates = next;
        _notify(status: 'Курс ${currency.code} обновлён');
      } catch (_) {
        _rates = prev;
        _notify(status: 'Не удалось сохранить курс');
        rethrow;
      }
    });
  }

  Future<void> clearManualRate(AppCurrency currency) => _serialized(() async {
    if (!_rates.isManual(currency)) return;
    final prev = _rates;
    _ratesEpoch++;
    try {
      final updated = await repository.clearManualRate(currency);
      _rates = updated;
      _notify(status: 'Ручной курс ${currency.code} сброшен');
    } catch (_) {
      _rates = prev;
      _notify(status: 'Не удалось сбросить курс');
      rethrow;
    }
  });

  // ---- Pure planning helpers for atomic commits ----

  AppSettings _computeStreakSettings(AppSettings base) {
    final next = FinanceCalculator.nextStreak(
      currentStreak: base.streakCount,
      lastDate: base.lastActivityDate,
    );
    return base.copyWith(
      streakCount: next.streak,
      lastActivityDate: next.date,
    );
  }

  Future<void> _bumpStreakSafe() async {
    try {
      final updated = _computeStreakSettings(_settings);
      await repository.saveSettings(updated);
      _settings = updated;
    } catch (_) {
      // Non-fatal: never revert already-committed shifts or goals.
    }
  }

  ({
    List<FinancialGoal> nextGoals,
    List<FinancialGoal> upsertGoals,
    FinancialGoal finalGoal,
    String? milestone,
  }) _computeGoalSave(
    List<FinancialGoal> baseGoals,
    FinancialGoal goal, {
    bool checkMilestone = true,
  }) {
    final idx = baseGoals.indexWhere((g) => g.id == goal.id);
    final oldProgress = idx >= 0 ? baseGoals[idx].progress : 0.0;
    final updated = List<FinancialGoal>.from(baseGoals);

    final upsertGoals = <FinancialGoal>[];
    if (goal.isPrimary && !goal.isEmergencyFund) {
      for (var i = 0; i < updated.length; i++) {
        if (!updated[i].isEmergencyFund &&
            updated[i].id != goal.id &&
            updated[i].isPrimary) {
          updated[i] = updated[i].copyWith(isPrimary: false);
          upsertGoals.add(updated[i]);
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
    upsertGoals.add(finalGoal);

    String? milestoneMsg;
    if (checkMilestone) {
      final newProgress = finalGoal.progress;
      for (final milestone in [1.0, 0.75, 0.5, 0.25]) {
        if (oldProgress < milestone && newProgress >= milestone) {
          milestoneMsg = milestone >= 1.0
              ? 'Цель «${finalGoal.title}» достигнута! Можно гордиться собой.'
              : 'Цель «${finalGoal.title}» прошла ${(milestone * 100).round()}%! Отличный темп.';
          break;
        }
      }
    }

    return (
      nextGoals: updated,
      upsertGoals: upsertGoals,
      finalGoal: finalGoal,
      milestone: milestoneMsg,
    );
  }

  void _accumulateReverseShiftSplit({
    required Shift shift,
    required List<FinancialGoal> workingGoals,
    required Map<String, FinancialGoal> upsertGoals,
  }) {
    if (shift.appliedSplitGoalId != null && shift.appliedSplitGoalAmount > 0) {
      final idx = workingGoals.indexWhere(
        (g) => g.id == shift.appliedSplitGoalId,
      );
      if (idx >= 0) {
        final g = workingGoals[idx];
        final next = g.copyWith(
          savedAmount: math.max(0.0, g.savedAmount - shift.appliedSplitGoalAmount),
        );
        workingGoals[idx] = next;
        upsertGoals[next.id] = next;
      }
    }
    if (shift.appliedSplitEmergencyId != null &&
        shift.appliedSplitEmergencyAmount > 0) {
      final idx = workingGoals.indexWhere(
        (g) => g.id == shift.appliedSplitEmergencyId,
      );
      if (idx >= 0) {
        final g = workingGoals[idx];
        final next = g.copyWith(
          savedAmount: math.max(
            0.0,
            g.savedAmount - shift.appliedSplitEmergencyAmount,
          ),
        );
        workingGoals[idx] = next;
        upsertGoals[next.id] = next;
      }
    }
  }

  ({
    String? goalId,
    double goalAmount,
    String? emergencyId,
    double emergencyAmount,
    String summary,
    String? milestone,
  }) _computeIncomeSplit({
    required double amount,
    required AppCurrency sourceCurrency,
    required List<FinancialGoal> workingGoals,
    required Map<String, FinancialGoal> upsertGoals,
  }) {
    if (!amount.isFinite || amount <= 0) {
      return (
        goalId: null,
        goalAmount: 0.0,
        emergencyId: null,
        emergencyAmount: 0.0,
        summary: 'сумма не распределена',
        milestone: null,
      );
    }

    final split = FinanceCalculator.splitIncome(
      amount: amount,
      mainGoalPct: _settings.splitMainGoalPct,
      emergencyPct: _settings.splitEmergencyPct,
      expensesPct: _settings.splitExpensesPct,
    );

    String? appliedGoalId;
    double appliedGoalAmount = 0.0;
    bool goalCapped = false;
    String? milestone;

    final regulars = workingGoals.where((g) => !g.isEmergencyFund);
    final targetGoal =
        regulars.where((g) => g.isPrimary).firstOrNull ?? regulars.firstOrNull;
    if (targetGoal != null &&
        split.mainGoalAmount > 0 &&
        !targetGoal.isCompleted) {
      final inGoalCur = _rates.convert(
        split.mainGoalAmount,
        from: sourceCurrency,
        to: targetGoal.currency,
      );
      final capped = targetGoal.targetAmount > 0
          ? math.min(inGoalCur, targetGoal.remainingAmount)
          : inGoalCur;
      goalCapped = targetGoal.targetAmount > 0 && capped < inGoalCur - 1e-9;
      if (capped > 0 && capped.isFinite) {
        appliedGoalId = targetGoal.id;
        appliedGoalAmount = capped;
        final res = _computeGoalSave(
          workingGoals,
          targetGoal.copyWith(savedAmount: targetGoal.savedAmount + capped),
        );
        workingGoals
          ..clear()
          ..addAll(res.nextGoals);
        for (final g in res.upsertGoals) {
          upsertGoals[g.id] = g;
        }
        milestone = res.milestone;
      }
    }

    String? appliedEmergencyId;
    double appliedEmergencyAmount = 0.0;
    if (split.emergencyAmount > 0) {
      var emg = workingGoals.where((g) => g.isEmergencyFund).firstOrNull;
      if (emg == null) {
        const fallbackRubTarget = 50000.0;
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
        from: sourceCurrency,
        to: emg.currency,
      );
      if (inEmgCur > 0 && inEmgCur.isFinite) {
        appliedEmergencyId = emg.id;
        appliedEmergencyAmount = inEmgCur;
        final res = _computeGoalSave(
          workingGoals,
          emg.copyWith(savedAmount: emg.savedAmount + inEmgCur),
          checkMilestone: false,
        );
        workingGoals
          ..clear()
          ..addAll(res.nextGoals);
        for (final g in res.upsertGoals) {
          upsertGoals[g.id] = g;
        }
      }
    }

    final parts = <String>[];
    if (appliedGoalId != null) {
      parts.add(
        goalCapped ? 'цель (ограничено остатком)' : 'цель ${split.mainGoalPct}%',
      );
    }
    if (appliedEmergencyId != null) {
      parts.add('подушка ${split.emergencyPct}%');
    }
    final summary = parts.isEmpty
        ? 'оставлено на расходы (создайте цель для авторазбивки)'
        : 'распределено: ${parts.join(', ')}';

    return (
      goalId: appliedGoalId,
      goalAmount: appliedGoalAmount,
      emergencyId: appliedEmergencyId,
      emergencyAmount: appliedEmergencyAmount,
      summary: summary,
      milestone: milestone,
    );
  }

  // ---- Shifts ----

  Future<void> saveShift(Shift shift, {bool reverseReplacedSplit = true}) =>
      _serialized(() async {
        try {
          final existing = _shifts[shift.dateKey];
          final shouldReverse =
              reverseReplacedSplit &&
              existing != null &&
              existing.hasAppliedSplit &&
              (!shift.isConfirmed || shift.type == ShiftType.off);

          if (shouldReverse) {
            final workingGoals = List<FinancialGoal>.from(_goals);
            final upsertGoals = <String, FinancialGoal>{};
            _accumulateReverseShiftSplit(
              shift: existing,
              workingGoals: workingGoals,
              upsertGoals: upsertGoals,
            );
            final shiftToSave = shift.copyWith(clearAppliedSplit: true);
            await repository.applyAtomicBatch(
              upsertShifts: [shiftToSave],
              upsertGoals: upsertGoals.values.toList(),
            );
            _shifts = {..._shifts, shiftToSave.dateKey: shiftToSave};
            _goals = workingGoals;
          } else {
            await repository.saveShift(shift);
            _shifts = {..._shifts, shift.dateKey: shift};
          }
          await _bumpStreakSafe();
          _notify();
        } catch (_) {
          _notify(status: 'Ошибка сохранения смены');
          rethrow;
        }
      });

  Future<void> saveShiftsBatch(
    List<Shift> batch, {
    String? status,
    bool reverseOverwrittenSplits = true,
  }) => _serialized(() async {
    if (batch.isEmpty) return;
    try {
      final workingShifts = Map<String, Shift>.from(_shifts);
      final workingGoals = List<FinancialGoal>.from(_goals);
      final upsertGoals = <String, FinancialGoal>{};
      final toSave = <Shift>[];

      for (final s in batch) {
        final existing = workingShifts[s.dateKey];
        final shouldReverse =
            reverseOverwrittenSplits &&
            existing != null &&
            existing.hasAppliedSplit &&
            (!s.isConfirmed || s.type == ShiftType.off);

        final saved = shouldReverse ? s.copyWith(clearAppliedSplit: true) : s;
        if (shouldReverse) {
          _accumulateReverseShiftSplit(
            shift: existing,
            workingGoals: workingGoals,
            upsertGoals: upsertGoals,
          );
        }
        workingShifts[saved.dateKey] = saved;
        toSave.add(saved);
      }

      await repository.applyAtomicBatch(
        upsertShifts: toSave,
        upsertGoals: upsertGoals.values.toList(),
      );
      _shifts = workingShifts;
      if (upsertGoals.isNotEmpty) {
        _goals = workingGoals;
      }
      await _bumpStreakSafe();
      _notify(status: status ?? 'Сохранено смен: ${batch.length}');
    } catch (_) {
      _notify(status: 'Ошибка массового сохранения');
      rethrow;
    }
  });

  Future<void> deleteShift(String dateKey, {bool reverseSplit = false}) =>
      _serialized(() async {
        final workingGoals = List<FinancialGoal>.from(_goals);
        final upsertGoals = <String, FinancialGoal>{};
        final existing = _shifts[dateKey];
        if (reverseSplit && existing != null && existing.hasAppliedSplit) {
          _accumulateReverseShiftSplit(
            shift: existing,
            workingGoals: workingGoals,
            upsertGoals: upsertGoals,
          );
        }
        await repository.applyAtomicBatch(
          deleteShiftKeys: [dateKey],
          upsertGoals: upsertGoals.values.toList(),
        );
        _shifts = Map<String, Shift>.from(_shifts)..remove(dateKey);
        if (upsertGoals.isNotEmpty) {
          _goals = workingGoals;
        }
        _notify(status: 'Смена удалена');
      });

  Future<void> deleteShiftsBatch(
    List<String> keys, {
    bool reverseSplits = false,
  }) => _serialized(() async {
    if (keys.isEmpty) return;
    final uniqueKeys = keys.toSet().toList();
    final workingGoals = List<FinancialGoal>.from(_goals);
    final upsertGoals = <String, FinancialGoal>{};
    if (reverseSplits) {
      for (final k in uniqueKeys) {
        final existing = _shifts[k];
        if (existing != null && existing.hasAppliedSplit) {
          _accumulateReverseShiftSplit(
            shift: existing,
            workingGoals: workingGoals,
            upsertGoals: upsertGoals,
          );
        }
      }
    }
    await repository.applyAtomicBatch(
      deleteShiftKeys: uniqueKeys,
      upsertGoals: upsertGoals.values.toList(),
    );
    final next = Map<String, Shift>.from(_shifts);
    for (final k in uniqueKeys) {
      next.remove(k);
    }
    _shifts = next;
    if (upsertGoals.isNotEmpty) {
      _goals = workingGoals;
    }
    _notify(status: 'Удалено дней: ${uniqueKeys.length}');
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
    final workingGoals = List<FinancialGoal>.from(_goals);
    final upsertGoals = <String, FinancialGoal>{};
    String? milestone;
    String statusMsg = 'Смена закрыта';

    if (splitIncome && earnedPrimary.isFinite && earnedPrimary > 0) {
      final applied = _computeIncomeSplit(
        amount: earnedPrimary,
        sourceCurrency: _settings.primaryCurrency,
        workingGoals: workingGoals,
        upsertGoals: upsertGoals,
      );
      closed = closed.copyWith(
        appliedSplitGoalId: applied.goalId,
        appliedSplitGoalAmount: applied.goalAmount,
        appliedSplitEmergencyId: applied.emergencyId,
        appliedSplitEmergencyAmount: applied.emergencyAmount,
      );
      milestone = applied.milestone;
      statusMsg = 'Смена закрыта · ${applied.summary}';
    }

    final nextSettings = _computeStreakSettings(_settings);
    await repository.applyAtomicBatch(
      upsertShifts: [closed],
      upsertGoals: upsertGoals.values.toList(),
      settings: nextSettings,
    );
    _shifts = {..._shifts, closed.dateKey: closed};
    if (upsertGoals.isNotEmpty) {
      _goals = workingGoals;
    }
    _settings = nextSettings;
    if (milestone != null) _pendingCelebration = milestone;
    _notify(status: statusMsg);
  });

  Future<void> reopenShift(Shift shift) => _serialized(() async {
    final current = _shifts[shift.dateKey] ?? shift;
    final workingGoals = List<FinancialGoal>.from(_goals);
    final upsertGoals = <String, FinancialGoal>{};
    var reversed = false;
    if (current.hasAppliedSplit) {
      _accumulateReverseShiftSplit(
        shift: current,
        workingGoals: workingGoals,
        upsertGoals: upsertGoals,
      );
      reversed = true;
    }
    final reopened = current.copyWith(
      isConfirmed: false,
      clearConfirmedAt: true,
      clearAppliedSplit: true,
    );
    await repository.applyAtomicBatch(
      upsertShifts: [reopened],
      upsertGoals: upsertGoals.values.toList(),
    );
    _shifts = {..._shifts, reopened.dateKey: reopened};
    if (upsertGoals.isNotEmpty) {
      _goals = workingGoals;
    }
    _notify(
      status: reversed
          ? 'Смена снова открыта, начисление в цели возвращено'
          : 'Смена снова открыта',
    );
  });

  Future<void> setPayMode(PayMode mode, {double? monthlySalary}) =>
      _mutateSettings(
        (s) {
          final safeSalary =
              (monthlySalary != null &&
                  monthlySalary.isFinite &&
                  monthlySalary >= 0)
              ? monthlySalary
              : s.monthlySalary;
          return s.copyWith(payMode: mode, monthlySalary: safeSalary);
        },
        status: 'Режим оплаты: ${mode.shortLabel}',
      );

  Future<void> setMonthlySalary(double amount) async {
    if (!amount.isFinite || amount < 0) return;
    await _mutateSettings(
      (s) => s.copyWith(monthlySalary: amount),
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
    var nextSettings = _settings.copyWith(
      monthlySalary: keepBase,
      lastClosedSalaryMonth:
          _settings.lastClosedSalaryMonth.compareTo(key) > 0
              ? _settings.lastClosedSalaryMonth
              : key,
      closedSalaryMonths: nextClosed,
    );

    final workingGoals = List<FinancialGoal>.from(_goals);
    final upsertGoals = <String, FinancialGoal>{};
    String? milestone;
    String statusMsg = 'Зарплата за месяц отмечена';

    if (splitIncome) {
      final applied = _computeIncomeSplit(
        amount: amountInPrimary,
        sourceCurrency: _settings.primaryCurrency,
        workingGoals: workingGoals,
        upsertGoals: upsertGoals,
      );
      milestone = applied.milestone;
      statusMsg = 'Зарплата получена · ${applied.summary}';
    }

    nextSettings = _computeStreakSettings(nextSettings);
    await repository.applyAtomicBatch(
      upsertGoals: upsertGoals.values.toList(),
      settings: nextSettings,
    );
    if (upsertGoals.isNotEmpty) {
      _goals = workingGoals;
    }
    _settings = nextSettings;
    if (milestone != null) _pendingCelebration = milestone;
    _notify(status: statusMsg);
  });

  // ---- Goals ----

  Future<void> saveGoal(FinancialGoal goal) => _serialized(() async {
    final res = _computeGoalSave(_goals, goal);
    await repository.applyAtomicBatch(upsertGoals: res.upsertGoals);
    _goals = res.nextGoals;
    if (res.milestone != null) _pendingCelebration = res.milestone;
    _notify();
  });

  Future<void> saveGoalWithEmergencyFlag(
    FinancialGoal goal, {
    required bool useCustomTarget,
  }) => _serialized(() async {
    final res = _computeGoalSave(_goals, goal);
    final nextSettings = _settings.copyWith(
      emergencyUseCustomTarget: useCustomTarget,
    );
    await repository.applyAtomicBatch(
      upsertGoals: res.upsertGoals,
      settings: nextSettings,
    );
    _goals = res.nextGoals;
    _settings = nextSettings;
    if (res.milestone != null) _pendingCelebration = res.milestone;
    _notify();
  });

  Future<void> addDepositToGoal(FinancialGoal goal, double amount) =>
      _serialized(() async {
        if (!amount.isFinite || amount <= 0) return;
        final current = _goals.where((g) => g.id == goal.id).firstOrNull;
        if (current == null) return;
        final res = _computeGoalSave(
          _goals,
          current.copyWith(savedAmount: current.savedAmount + amount),
        );
        await repository.applyAtomicBatch(upsertGoals: res.upsertGoals);
        _goals = res.nextGoals;
        if (res.milestone != null) _pendingCelebration = res.milestone;
        await _bumpStreakSafe();
        _notify(status: 'Пополнено: ${current.title}');
      });

  Future<void> deleteGoal(String id) => _serialized(() async {
    final target = _goals.where((g) => g.id == id).firstOrNull;
    if (target == null) return;

    final next = _goals.where((g) => g.id != id).toList();
    final upsertGoals = <FinancialGoal>[];

    // Promote another regular goal if primary was removed.
    if (target.isPrimary && !target.isEmergencyFund) {
      final firstRegularIdx = next.indexWhere((g) => !g.isEmergencyFund);
      if (firstRegularIdx >= 0 &&
          !next.any((g) => !g.isEmergencyFund && g.isPrimary)) {
        next[firstRegularIdx] = next[firstRegularIdx].copyWith(isPrimary: true);
        upsertGoals.add(next[firstRegularIdx]);
      }
    }

    // Reset custom target toggle when the emergency fund goal is removed.
    final AppSettings? nextSettings =
        (target.isEmergencyFund && _settings.emergencyUseCustomTarget)
        ? _settings.copyWith(emergencyUseCustomTarget: false)
        : null;

    await repository.applyAtomicBatch(
      deleteGoalIds: [id],
      upsertGoals: upsertGoals,
      settings: nextSettings,
    );
    _goals = next;
    if (nextSettings != null) {
      _settings = nextSettings;
    }

    _notify(status: 'Цель удалена');
  });

  // ---- Auto-split quick income helper ----

  Future<void> applyIncomeSplit(double amountInDisplayCurrency) =>
      _serialized(() async {
        final workingGoals = List<FinancialGoal>.from(_goals);
        final upsertGoals = <String, FinancialGoal>{};
        final applied = _computeIncomeSplit(
          amount: amountInDisplayCurrency,
          sourceCurrency: activeCurrency,
          workingGoals: workingGoals,
          upsertGoals: upsertGoals,
        );
        if (upsertGoals.isNotEmpty) {
          await repository.applyAtomicBatch(
            upsertGoals: upsertGoals.values.toList(),
          );
          _goals = workingGoals;
        }
        if (applied.milestone != null) {
          _pendingCelebration = applied.milestone;
        }
        await _bumpStreakSafe();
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

  Future<void> _mutateSettings(
    AppSettings Function(AppSettings current) transform, {
    String? status,
  }) => _serialized(() async {
    final next = transform(_settings);
    await repository.saveSettings(next);
    _settings = next;
    _notify(status: status);
  });

  Future<void> updateSettings(AppSettings next, {String? status}) =>
      _serialized(() async {
        await repository.saveSettings(next);
        _settings = next;
        _notify(status: status);
      });

  Future<void> setThemeMode(ThemeMode mode) =>
      _mutateSettings((s) => s.copyWith(themeMode: mode));

  Future<void> setDisplayCurrency(AppCurrency cur) =>
      _mutateSettings((s) => s.copyWith(displayCurrency: cur));

  Future<void> setPrimaryCurrency(
    AppCurrency cur, {
    bool convertExisting = false,
  }) => _serialized(() async {
    final oldCur = _settings.primaryCurrency;
    if (oldCur == cur) return;

    double conv(double amount) =>
        _rates.convert(amount, from: oldCur, to: cur);

    final convertedShifts = convertExisting
        ? _shifts.values
              .map(
                (s) => s.copyWith(
                  income: conv(s.income),
                  bonus: conv(s.bonus),
                  overtime: conv(s.overtime),
                  penalty: conv(s.penalty),
                ),
              )
              .toList()
        : const <Shift>[];

    final convertedTpls = convertExisting
        ? _templates
              .map((t) => t.copyWith(defaultIncome: conv(t.defaultIncome)))
              .toList()
        : const <ShiftTemplate>[];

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

    await repository.applyAtomicBatch(
      upsertShifts: convertedShifts,
      upsertTemplates: convertedTpls,
      settings: nextSettings,
    );

    if (convertExisting) {
      if (convertedShifts.isNotEmpty) {
        _shifts = {for (final s in convertedShifts) s.dateKey: s};
      }
      _templates = convertedTpls;
    }
    _settings = nextSettings;
    _notify(
      status: convertExisting
          ? 'Основная валюта: ${cur.code} (суммы пересчитаны)'
          : 'Основная валюта: ${cur.code}',
    );
  });

  Future<void> setFirstDayOfWeek(int day) =>
      _mutateSettings((s) => s.copyWith(firstDayOfWeek: day == 7 ? 7 : 1));

  Future<void> setTaxRegime(TaxRegime regime, {double? customRate}) =>
      _mutateSettings((s) {
        final safeCustom = (customRate != null && customRate.isFinite)
            ? customRate.clamp(0.0, 0.85)
            : s.customTaxRate;
        return s.copyWith(taxRegime: regime, customTaxRate: safeCustom);
      });

  Future<void> setTaxPeriod(TaxPeriod period) =>
      _mutateSettings((s) => s.copyWith(taxPeriod: period));

  Future<void> setOnboardingDone(bool done) =>
      _mutateSettings((s) => s.copyWith(onboardingDone: done));

  Future<void> toggleNotifications(bool enabled) => _serialized(() async {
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
      final next = _settings.copyWith(notificationsEnabled: true);
      try {
        await repository.saveSettings(next);
      } catch (_) {
        await repository.notificationService.cancelDailyReminder();
        rethrow;
      }
      _settings = next;
      _notify(status: 'Напоминания включены');
    } else {
      final next = _settings.copyWith(notificationsEnabled: false);
      await repository.saveSettings(next);
      _settings = next;
      await repository.notificationService.cancelDailyReminder();
      _notify(status: 'Напоминания выключены');
    }
  });

  Future<void> setReminderTime(int hour, int minute) => _serialized(() async {
    final safeH = hour.clamp(0, 23);
    final safeM = minute.clamp(0, 59);
    final prev = _settings;
    var next = prev.copyWith(reminderHour: safeH, reminderMinute: safeM);
    String? status;
    var scheduledNew = false;
    var failedToSchedule = false;
    if (next.notificationsEnabled) {
      final ok = await repository.notificationService.scheduleDailyReminder(
        hour: safeH,
        minute: safeM,
        body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
      );
      if (ok) {
        scheduledNew = true;
      } else {
        failedToSchedule = true;
        next = next.copyWith(notificationsEnabled: false);
        status = 'Не удалось запланировать уведомления на этом устройстве';
      }
    }
    try {
      await repository.saveSettings(next);
    } catch (_) {
      if (scheduledNew) {
        await repository.notificationService.scheduleDailyReminder(
          hour: prev.reminderHour,
          minute: prev.reminderMinute,
          body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
        );
      }
      rethrow;
    }
    if (failedToSchedule) {
      await repository.notificationService.cancelDailyReminder();
    }
    _settings = next;
    _notify(status: status);
  });

  // ---- Backup & Reset ----

  Future<String> exportBackupJson({
    String? password,
    bool allowPlaintext = false,
  }) => _serialized(
    () => repository.exportBackupJson(
      password: password,
      allowPlaintext: allowPlaintext,
    ),
  );

  bool isEncryptedBackup(String rawPayload) =>
      repository.isEncryptedBackup(rawPayload);

  Future<void> importBackupJson(String rawJson, {String? password}) =>
      _serialized(() async {
        final counts = await repository.importBackupJson(
          rawJson,
          password: password,
        );
        _ratesEpoch++;
        await _loadAllFromRepository();
        startupError = null;
        _pendingCelebration = null;

        final notes = <String>[];
        final decryptErrors = repository.decryptionErrorCount;
        if (decryptErrors > 0) {
          notes.add('часть записей ($decryptErrors) не удалось расшифровать');
        }

        // Sync OS reminder schedule with restored settings.
        if (_settings.notificationsEnabled) {
          final granted =
              await repository.notificationService.requestPermissions();
          if (granted) {
            final ok =
                await repository.notificationService.scheduleDailyReminder(
                  hour: _settings.reminderHour,
                  minute: _settings.reminderMinute,
                  body: 'Загляни в Ritm: проверь ближайшую смену и план на день.',
                );
            if (!ok) {
              final next = _settings.copyWith(notificationsEnabled: false);
              await repository.saveSettings(next);
              _settings = next;
              await repository.notificationService.cancelDailyReminder();
              notes.add('не удалось запланировать напоминания — выключены');
            }
          } else {
            final next = _settings.copyWith(notificationsEnabled: false);
            await repository.saveSettings(next);
            _settings = next;
            await repository.notificationService.cancelDailyReminder();
            notes.add('нет разрешения на уведомления — напоминания выключены');
          }
        } else {
          await repository.notificationService.cancelDailyReminder();
        }

        final baseStatus =
            'Восстановлено: ${counts.shifts} смен, ${counts.goals} целей, ${counts.expenses} трат';
        _notify(
          status: notes.isEmpty ? baseStatus : '$baseStatus · ${notes.join('; ')}',
        );
      });

  Future<void> clearAllData() => _serialized(() async {
    await repository.clearAllData();
    _ratesEpoch++;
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
    final clock = now ?? DateTime.now();
    if (_settings.payMode == PayMode.monthly) {
      final salary =
          _settings.closedSalaryAmountForMonth(clock) ?? _settings.monthlySalary;
      if (salary.isFinite && salary > 0) {
        return convertFromPrimary(salary);
      }
    }
    final start = DateTime(clock.year, clock.month, clock.day - 29);
    final raw = ShiftCalculator.incomeInRange(_shifts, start, clock);
    return convertFromPrimary(raw);
  }

  ({double amount, bool isConfirmedBasis}) incomeForTaxPeriodDetailed(
    TaxPeriod period, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    if (_settings.payMode == PayMode.monthly) {
      switch (period) {
        case TaxPeriod.month:
          final totals = _settings.salaryTotalsForPeriod(
            reference: clock,
            isYearView: false,
          );
          final total = totals.earned + totals.planned;
          if (total > 0 || totals.closedMonths > 0) {
            return (
              amount: convertFromPrimary(total),
              isConfirmedBasis: totals.closedMonths == totals.totalMonths,
            );
          }
        case TaxPeriod.quarter:
          final q = ((clock.month - 1) ~/ 3) + 1;
          final sm = (q - 1) * 3 + 1;
          double total = 0.0;
          int closedCount = 0;
          for (var m = sm; m < sm + 3; m++) {
            final monthTotals = _settings.salaryTotalsForPeriod(
              reference: DateTime(clock.year, m, 1),
              isYearView: false,
            );
            total += monthTotals.earned + monthTotals.planned;
            closedCount += monthTotals.closedMonths;
          }
          if (total > 0 || closedCount > 0) {
            return (
              amount: convertFromPrimary(total),
              isConfirmedBasis: closedCount == 3,
            );
          }
        case TaxPeriod.year:
          final totals = _settings.salaryTotalsForPeriod(
            reference: clock,
            isYearView: true,
          );
          final total = totals.earned + totals.planned;
          if (total > 0 || totals.closedMonths > 0) {
            return (
              amount: convertFromPrimary(total),
              isConfirmedBasis: totals.closedMonths == totals.totalMonths,
            );
          }
      }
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
