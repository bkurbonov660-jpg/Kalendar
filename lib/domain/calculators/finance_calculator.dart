import 'dart:math' as math;

import '../models/app_currency.dart';
import '../models/app_settings.dart';
import '../models/expense_item.dart';
import '../models/financial_goal.dart';

/// Calculated monthly/weekly/daily income plan expressed in display currency.
class FinancialPlanSummary {
  const FinancialPlanSummary({
    required this.displayCurrency,
    required this.primaryGoalMonthlyNet,
    required this.otherGoalsMonthlyNet,
    required this.emergencyRecommendedTotal,
    required this.emergencySaved,
    required this.emergencyRemaining,
    required this.emergencyMonthlySuggested,
    required this.emergencyIncludedMonthly,
    required this.recurringExpensesMonthly,
    required this.oneTimeExpensesThisMonth,
    required this.totalNetNeededMonthly,
    required this.totalGrossNeededMonthly,
    required this.taxAmountMonthly,
    required this.taxRate,
    required this.emergencyDelayDaysOnPrimary,
    required this.primaryGoalDaily,
    required this.primaryGoalWeekly,
    required this.overallGoalProgress,
    required this.totalSavedInGoals,
    required this.totalTargetInGoals,
  });

  final AppCurrency displayCurrency;
  final double primaryGoalMonthlyNet;
  final double otherGoalsMonthlyNet;
  final double emergencyRecommendedTotal;
  final double emergencySaved;
  final double emergencyRemaining;
  final double emergencyMonthlySuggested;
  final double emergencyIncludedMonthly;
  final double recurringExpensesMonthly;
  final double oneTimeExpensesThisMonth;
  final double totalNetNeededMonthly;
  final double totalGrossNeededMonthly;
  final double taxAmountMonthly;
  final double taxRate;
  final int emergencyDelayDaysOnPrimary;
  final double primaryGoalDaily;
  final double primaryGoalWeekly;
  final double overallGoalProgress;
  final double totalSavedInGoals;
  final double totalTargetInGoals;

  double get goalsMonthlyTotal => primaryGoalMonthlyNet + otherGoalsMonthlyNet;
  double get totalGrossNeededDaily => totalGrossNeededMonthly / 30.4375;
  double get emergencyProgress => emergencyRecommendedTotal <= 0
      ? 0.0
      : (emergencySaved / emergencyRecommendedTotal).clamp(0.0, 1.0);
}

class IncomeSplitBreakdown {
  const IncomeSplitBreakdown({
    required this.totalAmount,
    required this.mainGoalAmount,
    required this.emergencyAmount,
    required this.expensesAmount,
    required this.mainGoalPct,
    required this.emergencyPct,
    required this.expensesPct,
  });

  final double totalAmount;
  final double mainGoalAmount;
  final double emergencyAmount;
  final double expensesAmount;
  final int mainGoalPct;
  final int emergencyPct;
  final int expensesPct;
}

class GoalMilestone {
  const GoalMilestone({
    required this.percent,
    required this.title,
    required this.reached,
  });

  final int percent;
  final String title;
  final bool reached;
}

/// Pure financial calculation engine adapted from PocketSpeed / Finora.
class FinanceCalculator {
  const FinanceCalculator._();

  static const double _daysPerMonth = 30.4375;

  static double requiredGrossIncome({
    required double netMonthlyNeeded,
    required double taxRate,
  }) {
    if (!netMonthlyNeeded.isFinite || netMonthlyNeeded <= 0) return 0.0;
    final safeRate = taxRate.isFinite ? taxRate.clamp(0.0, 0.85) : 0.0;
    return netMonthlyNeeded / (1.0 - safeRate);
  }

  static ({double monthly, double weekly, double daily}) requiredForGoal(
    FinancialGoal goal, {
    required AppCurrency displayCurrency,
    required ExchangeRateSnapshot rates,
    DateTime? now,
  }) {
    final remaining = rates.convert(
      goal.remainingAmount,
      from: goal.currency,
      to: displayCurrency,
    );
    if (!remaining.isFinite || remaining <= 0) {
      return (monthly: 0.0, weekly: 0.0, daily: 0.0);
    }
    final days = math.max(1, goal.daysLeft(from: now));
    final daily = remaining / days;
    final weekly = days < 7 ? remaining : daily * 7.0;
    final monthly =
        days <= 30 ? remaining : (remaining / (days / _daysPerMonth));
    return (monthly: monthly, weekly: weekly, daily: daily);
  }

  static IncomeSplitBreakdown splitIncome({
    required double amount,
    required int mainGoalPct,
    required int emergencyPct,
    required int expensesPct,
  }) {
    final safeAmount = (!amount.isFinite || amount <= 0) ? 0.0 : amount;
    final safeMain = math.max(0, mainGoalPct);
    final safeEmergency = math.max(0, emergencyPct);
    final safeExpenses = math.max(0, expensesPct);
    final sum = safeMain + safeEmergency + safeExpenses;

    final nMain = sum > 0 ? safeMain / sum : 0.5;
    final nEmergency = sum > 0 ? safeEmergency / sum : 0.2;

    double mainAmt = safeAmount * nMain;
    double emergencyAmt = safeAmount * nEmergency;
    double expensesAmt =
        (sum > 0 && safeExpenses == 0)
            ? 0.0
            : math.max(0.0, safeAmount - mainAmt - emergencyAmt);
    if (sum > 0 && safeExpenses == 0) {
      if (safeEmergency > 0) {
        emergencyAmt = math.max(0.0, safeAmount - mainAmt);
      } else if (safeMain > 0) {
        mainAmt = safeAmount;
        emergencyAmt = 0.0;
      }
    }

    int mainPct = (nMain * 100).round().clamp(0, 100);
    int emPct = (nEmergency * 100).round().clamp(0, 100 - mainPct);
    int expPct = math.max(0, 100 - mainPct - emPct);
    if (sum > 0 && safeExpenses == 0 && expPct > 0) {
      if (safeEmergency >= safeMain) {
        emPct += expPct;
      } else {
        mainPct += expPct;
      }
      expPct = 0;
    }

    return IncomeSplitBreakdown(
      totalAmount: safeAmount,
      mainGoalAmount: mainAmt,
      emergencyAmount: emergencyAmt,
      expensesAmount: expensesAmt,
      mainGoalPct: mainPct,
      emergencyPct: emPct,
      expensesPct: expPct,
    );
  }

  static FinancialPlanSummary calculatePlan({
    required List<FinancialGoal> goals,
    required List<ExpenseItem> expenses,
    required AppSettings settings,
    required AppCurrency displayCurrency,
    required ExchangeRateSnapshot rates,
    DateTime? now,
  }) {
    final refDate = now ?? DateTime.now();

    double recurringMonthly = 0.0;
    double oneTimeThisMonth = 0.0;
    for (final exp in expenses) {
      final converted = rates.convert(
        exp.amount,
        from: exp.currency,
        to: displayCurrency,
      );
      if (exp.isRecurring) {
        recurringMonthly += converted;
      } else if (exp.date.year == refDate.year &&
          exp.date.month == refDate.month) {
        oneTimeThisMonth += converted;
      }
    }

    final regularGoals = goals.where((g) => !g.isEmergencyFund).toList();
    final emergencyGoals = goals.where((g) => g.isEmergencyFund).toList();
    final primaryGoal = regularGoals.where((g) => g.isPrimary).firstOrNull ??
        regularGoals.firstOrNull;

    double primaryMonthly = 0.0;
    double primaryWeekly = 0.0;
    double primaryDaily = 0.0;
    double otherGoalsMonthly = 0.0;
    double totalSaved = 0.0;
    double totalTarget = 0.0;

    for (final goal in regularGoals) {
      totalSaved += rates.convert(
        goal.savedAmount,
        from: goal.currency,
        to: displayCurrency,
      );
      totalTarget += rates.convert(
        goal.targetAmount,
        from: goal.currency,
        to: displayCurrency,
      );

      final req = requiredForGoal(
        goal,
        displayCurrency: displayCurrency,
        rates: rates,
        now: refDate,
      );
      if (primaryGoal != null && goal.id == primaryGoal.id) {
        primaryMonthly = req.monthly;
        primaryWeekly = req.weekly;
        primaryDaily = req.daily;
      } else {
        otherGoalsMonthly += req.monthly;
      }
    }

    final emergencyTargetFromGoals = emergencyGoals.fold<double>(
      0.0,
      (sum, g) =>
          sum +
          rates.convert(
            g.targetAmount,
            from: g.currency,
            to: displayCurrency,
          ),
    );
    final emergencySaved = emergencyGoals.fold<double>(
      0.0,
      (sum, g) =>
          sum +
          rates.convert(
            g.savedAmount,
            from: g.currency,
            to: displayCurrency,
          ),
    );

    final hasActivePlan = regularGoals.isNotEmpty || recurringMonthly > 0;
    final hasCustomEmergency =
        emergencyGoals.isNotEmpty && settings.emergencyUseCustomTarget;

    final targetMonths = math.max(1, settings.emergencyMonthsTarget);
    final recommendedEmergency = emergencyGoals.isEmpty
        ? (!hasActivePlan ? 0.0 : recurringMonthly * targetMonths)
        : (hasCustomEmergency
              ? emergencyTargetFromGoals
              : (recurringMonthly > 0
                    ? recurringMonthly * targetMonths
                    : emergencyTargetFromGoals));

    final emergencyRemaining =
        math.max(0.0, recommendedEmergency - emergencySaved);
    final emergencyMonths = math.max(1, settings.emergencyPlanMonths);
    final emergencySuggestedMonthly =
        (recommendedEmergency > 0 && emergencyRemaining > 0)
            ? emergencyRemaining / emergencyMonths
            : 0.0;
    final emergencyIncludedMonthly =
        settings.includeEmergencyInPlan ? emergencySuggestedMonthly : 0.0;

    final netTotal =
        primaryMonthly +
        otherGoalsMonthly +
        recurringMonthly +
        emergencyIncludedMonthly;
    final taxRate = settings.effectiveTaxRate;
    final grossTotal = requiredGrossIncome(
      netMonthlyNeeded: netTotal,
      taxRate: taxRate,
    );

    int delayDays = 0;
    if (primaryGoal != null &&
        emergencySuggestedMonthly > 0 &&
        primaryDaily > 0 &&
        !primaryGoal.isCompleted) {
      final remainingPrimary = rates.convert(
        primaryGoal.remainingAmount,
        from: primaryGoal.currency,
        to: displayCurrency,
      );
      final currentDays = math.max(1, primaryGoal.daysLeft(from: refDate));
      final emergencyDaily = emergencySuggestedMonthly / _daysPerMonth;
      final reducedDaily = math.max(
        primaryDaily * 0.2,
        primaryDaily - emergencyDaily,
      );
      if (reducedDaily > 0 && reducedDaily.isFinite) {
        final slowerRaw = remainingPrimary / reducedDaily;
        if (slowerRaw.isFinite) {
          delayDays = math.max(0, slowerRaw.ceil() - currentDays);
        }
      }
    }

    return FinancialPlanSummary(
      displayCurrency: displayCurrency,
      primaryGoalMonthlyNet: primaryMonthly,
      otherGoalsMonthlyNet: otherGoalsMonthly,
      emergencyRecommendedTotal: recommendedEmergency,
      emergencySaved: emergencySaved,
      emergencyRemaining: emergencyRemaining,
      emergencyMonthlySuggested: emergencySuggestedMonthly,
      emergencyIncludedMonthly: emergencyIncludedMonthly,
      recurringExpensesMonthly: recurringMonthly,
      oneTimeExpensesThisMonth: oneTimeThisMonth,
      totalNetNeededMonthly: netTotal,
      totalGrossNeededMonthly: grossTotal,
      taxAmountMonthly: math.max(0.0, grossTotal - netTotal),
      taxRate: taxRate,
      emergencyDelayDaysOnPrimary: delayDays,
      primaryGoalDaily: primaryDaily,
      primaryGoalWeekly: primaryWeekly,
      overallGoalProgress:
          totalTarget > 0 ? (totalSaved / totalTarget).clamp(0.0, 1.0) : 0.0,
      totalSavedInGoals: totalSaved,
      totalTargetInGoals: totalTarget,
    );
  }

  static List<GoalMilestone> milestonesFor(double progress) {
    final safe = progress.isFinite ? progress : 0.0;
    final pct = safe > 0 ? (safe * 100 + 1e-9).floor() : 0;
    return [
      GoalMilestone(percent: 10, title: 'Старт', reached: pct >= 10),
      GoalMilestone(percent: 25, title: 'Четверть', reached: pct >= 25),
      GoalMilestone(percent: 50, title: 'Половина', reached: pct >= 50),
      GoalMilestone(percent: 75, title: 'Финиш', reached: pct >= 75),
      GoalMilestone(percent: 100, title: 'Победа', reached: pct >= 100),
    ];
  }

  static ({int streak, DateTime date}) nextStreak({
    required int currentStreak,
    required DateTime? lastDate,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final todayUtc = DateTime.utc(ref.year, ref.month, ref.day);
    if (lastDate == null) return (streak: 1, date: today);
    final lastUtc = DateTime.utc(lastDate.year, lastDate.month, lastDate.day);
    final diff = todayUtc.difference(lastUtc).inDays;
    if (diff <= 0) return (streak: math.max(1, currentStreak), date: today);
    if (diff == 1) return (streak: math.max(0, currentStreak) + 1, date: today);
    return (streak: 1, date: today);
  }
}
