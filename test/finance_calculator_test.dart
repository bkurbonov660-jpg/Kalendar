import 'package:flutter_test/flutter_test.dart';
import 'package:ritm/domain/calculators/finance_calculator.dart';
import 'package:ritm/domain/models/app_currency.dart';
import 'package:ritm/domain/models/app_settings.dart';
import 'package:ritm/domain/models/expense_item.dart';
import 'package:ritm/domain/models/financial_goal.dart';
import 'package:ritm/domain/models/tax_regime.dart';
import 'package:ritm/ui/core/formatters.dart';

void main() {
  group('FinanceCalculator', () {
    test('requiredGrossIncome applies tax formula accurately and guards non-finite', () {
      final gross = FinanceCalculator.requiredGrossIncome(
        netMonthlyNeeded: 87000,
        taxRate: 0.13,
      );
      expect(gross, closeTo(100000, 0.01));
      expect(
        FinanceCalculator.requiredGrossIncome(
          netMonthlyNeeded: double.nan,
          taxRate: 0.13,
        ),
        0.0,
      );
      expect(
        FinanceCalculator.requiredGrossIncome(
          netMonthlyNeeded: 10000,
          taxRate: 0.99,
        ),
        closeTo(10000 / 0.15, 0.01),
      );
    });

    test('splitIncome distributes cleanly, guards negatives/NaN, and sums to 100%', () {
      final split = FinanceCalculator.splitIncome(
        amount: 10000,
        mainGoalPct: 50,
        emergencyPct: 20,
        expensesPct: 30,
      );
      expect(split.mainGoalAmount, closeTo(5000, 0.01));
      expect(split.emergencyAmount, closeTo(2000, 0.01));
      expect(split.expensesAmount, closeTo(3000, 0.01));
      expect(split.mainGoalPct + split.emergencyPct + split.expensesPct, 100);

      final rounding = FinanceCalculator.splitIncome(
        amount: 1000,
        mainGoalPct: 1,
        emergencyPct: 1,
        expensesPct: 1,
      );
      expect(
        rounding.mainGoalPct + rounding.emergencyPct + rounding.expensesPct,
        100,
      );
      expect(
        rounding.mainGoalAmount +
            rounding.emergencyAmount +
            rounding.expensesAmount,
        closeTo(1000, 0.001),
      );

      final neg = FinanceCalculator.splitIncome(
        amount: -500,
        mainGoalPct: 50,
        emergencyPct: 20,
        expensesPct: 30,
      );
      expect(neg.totalAmount, 0.0);
      expect(neg.mainGoalAmount, 0.0);
    });

    test('calculatePlan aggregates duplicate emergency goals and computes delay for <30d deadline', () {
      final now = DateTime(2026, 12, 1);
      final rates = ExchangeRateSnapshot.fallback();
      final goals = [
        FinancialGoal(
          id: 'main',
          title: 'Телефон',
          targetAmount: 20000,
          savedAmount: 0,
          currency: AppCurrency.rub,
          deadline: DateTime(2026, 12, 21), // 20 days left (<30 days)
          isPrimary: true,
          createdAt: now,
        ),
        FinancialGoal(
          id: 'emg_1',
          title: 'Подушка 1',
          targetAmount: 60000,
          savedAmount: 10000,
          currency: AppCurrency.rub,
          deadline: DateTime(2027, 12, 1),
          isEmergencyFund: true,
          createdAt: now,
        ),
        FinancialGoal(
          id: 'emg_2',
          title: 'Подушка 2',
          targetAmount: 40000,
          savedAmount: 20000,
          currency: AppCurrency.rub,
          deadline: DateTime(2027, 12, 1),
          isEmergencyFund: true,
          createdAt: now,
        ),
      ];
      final expenses = [
        ExpenseItem(
          id: 'rent',
          title: 'Аренда',
          amount: 30000,
          currency: AppCurrency.rub,
          category: ExpenseCategory.housing,
          isRecurring: true,
          date: now,
        ),
      ];
      const settings = AppSettings(
        taxRegime: TaxRegime.npd,
        emergencyUseCustomTarget: true,
        emergencyPlanMonths: 10,
        includeEmergencyInPlan: true,
      );

      final plan = FinanceCalculator.calculatePlan(
        goals: goals,
        expenses: expenses,
        settings: settings,
        displayCurrency: AppCurrency.rub,
        rates: rates,
        now: now,
      );

      // 60k + 40k target, 10k + 20k saved -> 70k remaining / 10 mo = 7000/mo
      expect(plan.emergencyRecommendedTotal, closeTo(100000, 0.01));
      expect(plan.emergencySaved, closeTo(30000, 0.01));
      expect(plan.emergencyRemaining, closeTo(70000, 0.01));
      expect(plan.emergencyMonthlySuggested, closeTo(7000, 0.01));
      expect(plan.emergencyIncludedMonthly, closeTo(7000, 0.01));
      expect(plan.emergencyDelayDaysOnPrimary, greaterThan(0));
      expect(plan.primaryGoalDaily, closeTo(1000, 0.01));
    });

    test('requiredForGoal and milestonesFor handle completed and non-finite values', () {
      final now = DateTime(2026, 12, 1);
      final done = FinancialGoal(
        id: 'done',
        title: 'Готово',
        targetAmount: 1000,
        savedAmount: 1500,
        currency: AppCurrency.rub,
        deadline: DateTime(2026, 12, 31),
        createdAt: now,
      );
      final req = FinanceCalculator.requiredForGoal(
        done,
        displayCurrency: AppCurrency.rub,
        rates: ExchangeRateSnapshot.fallback(),
        now: now,
      );
      expect(req.daily, 0.0);
      expect(req.weekly, 0.0);
      expect(req.monthly, 0.0);

      final ms = FinanceCalculator.milestonesFor(double.nan);
      expect(ms.every((m) => !m.reached), isTrue);
      final msHalf = FinanceCalculator.milestonesFor(0.5);
      expect(msHalf.where((m) => m.reached).length, 3);
    });

    test('nextStreak uses UTC days (DST-safe) and clamps negative streak', () {
      final res1 = FinanceCalculator.nextStreak(
        currentStreak: -3,
        lastDate: DateTime(2026, 3, 7, 23, 55),
        now: DateTime(2026, 3, 8, 0, 10),
      );
      expect(res1.streak, 1);

      final res2 = FinanceCalculator.nextStreak(
        currentStreak: 4,
        lastDate: DateTime(2026, 10, 24, 23, 0),
        now: DateTime(2026, 10, 25, 1, 0),
      );
      expect(res2.streak, 5);

      final same = FinanceCalculator.nextStreak(
        currentStreak: 5,
        lastDate: DateTime(2026, 10, 25, 1, 0),
        now: DateTime(2026, 10, 25, 22, 0),
      );
      expect(same.streak, 5);

      final reset = FinanceCalculator.nextStreak(
        currentStreak: 5,
        lastDate: DateTime(2026, 10, 20),
        now: DateTime(2026, 10, 25),
      );
      expect(reset.streak, 1);
    });
  });

  group('AppFormatters and domain validation', () {
    test('parseAmount accepts RU/CIS/EN whitespace, 3-decimal sub-1 values, and multi-group thousands', () {
      expect(AppFormatters.parseAmount('4 500,50'), 4500.50);
      expect(AppFormatters.parseAmount('4\u202F500,50'), 4500.50);
      expect(AppFormatters.parseAmount('4\u00A0500,50'), 4500.50);
      expect(AppFormatters.parseAmount('1.500,50'), 1500.50);
      expect(AppFormatters.parseAmount('1,500'), 1500.0);
      expect(AppFormatters.parseAmount('1,5'), 1.5);
      expect(AppFormatters.parseAmount('0,178'), 0.178);
      expect(AppFormatters.parseAmount('0,500'), 0.5);
      expect(AppFormatters.parseAmount('1234,567'), 1234.567);
      expect(AppFormatters.parseAmount('1,000,000'), 1000000.0);
      expect(AppFormatters.parseAmount('1.000.000'), 1000000.0);
      expect(AppFormatters.parseAmount('1e5'), isNull);
      expect(AppFormatters.parseAmount('+500'), isNull);
      expect(AppFormatters.parseAmount('1000'), 1000.0);
      expect(AppFormatters.parseAmount('-5'), isNull);
      expect(AppFormatters.parseAmount('NaN'), isNull);
      expect(AppFormatters.parseAmount(''), isNull);
    });

    test('money, editableNumber, and rate handle huge finite doubles and tiny UZS cross rates', () {
      expect(AppFormatters.money(-0.001, AppCurrency.rub), isNot(contains('−')));
      expect(AppFormatters.money(1e19, AppCurrency.rub), isNotEmpty);
      expect(AppFormatters.money(1e17, AppCurrency.usd), isNotEmpty);
      expect(AppFormatters.editableNumber(1e19), isNotEmpty);
      expect(AppFormatters.editableNumber(0.0, keepZero: true), '0');
      expect(AppFormatters.editableNumber(0.00672), '0,00672');
      expect(AppFormatters.rate(0.0000821), '0,0000821');
      expect(AppFormatters.cellMoney(-500), '−500');
      expect(AppFormatters.cellMoney(-1500), '−1,5k');
      expect(AppFormatters.cellMoney(999.6), '1k');
      expect(AppFormatters.moneyCompact(15000, AppCurrency.rub), contains('₽'));
      expect(AppFormatters.hours(12.02), '12\u00A0ч');
      expect(AppFormatters.percent(0.1201), '12%');
    });

    test('FinancialGoal.fromMap handles NaN share_percent and milestonesFor handles float drift', () {
      final g = FinancialGoal.fromMap({
        'id': 'g_nan',
        'title': 'Тест',
        'target_amount': 1000,
        'saved_amount': 750,
        'currency': 'UZS',
        'deadline': '2027-06-01',
        'share_percent': double.nan,
      });
      expect(g.sharePercent, 0);

      // 750 / 1000 converted via UZS->RUB default rate yields ~0.7499999999999999
      final ratio = (750 * 0.00672) / (1000 * 0.00672);
      final ms = FinanceCalculator.milestonesFor(ratio);
      expect(ms.firstWhere((m) => m.percent == 75).reached, isTrue);
    });

    test('ExchangeRateSnapshot manual overrides merge cleanly and RUB stays 1.0', () {
      final base = ExchangeRateSnapshot.fallback();
      expect(base.isStale, isTrue);

      final manual = base.withManualRate(AppCurrency.usd, 90.0);
      expect(manual.isManual(AppCurrency.usd), isTrue);
      expect(manual.rateFor(AppCurrency.usd), 90.0);
      expect(manual.withManualRate(AppCurrency.rub, 2.0).rateFor(AppCurrency.rub), 1.0);
      expect(manual.rubPerUnit.length, AppCurrency.values.length);

      final fresh = ExchangeRateSnapshot(
        rubPerUnit: {
          ...AppCurrency.defaultRates(),
          AppCurrency.usd: 82.0,
          AppCurrency.eur: 95.0,
        },
        updatedAt: DateTime.now(),
        source: 'ЦБ РФ',
      );
      final merged = manual.mergedWithApiRates(fresh);
      expect(merged.rateFor(AppCurrency.usd), 90.0);
      expect(merged.rateFor(AppCurrency.eur), 95.0);
      expect(merged.isManual(AppCurrency.usd), isTrue);
      expect(merged.isManual(AppCurrency.eur), isFalse);
      expect(AppCurrency.tryFromCode('UNKNOWN'), isNull);
    });

    test('AppSettings rejects NaN/negative/invalid month keys and preserves default-true empty bools', () {
      final s = AppSettings.fromKeyValueMap({
        'custom_tax_rate': 'NaN',
        'default_shift_income': '-500',
        'monthly_salary': 'Infinity',
        'streak_count': '-9',
        'reminder_hour': '-1',
        'emergency_months_target': '-5',
        'show_income_in_cells': '',
        'auto_split_on_close': '',
        'last_closed_salary_month': '2026-11',
        'closed_salary_months': '{"2026-12": 85000, "2026-13": 1000, "bad": -10}',
      });
      expect(s.customTaxRate, 0.10);
      expect(s.defaultShiftIncome, 0);
      expect(s.monthlySalary, 0);
      expect(s.streakCount, 0);
      expect(s.reminderHour, 20);
      expect(s.emergencyMonthsTarget, 3);
      expect(s.showIncomeInCells, isTrue);
      expect(s.autoSplitOnClose, isTrue);
      expect(s.isSalaryClosedForMonth(DateTime(2026, 12)), isTrue);
      expect(s.closedSalaryAmountForMonth(DateTime(2026, 12)), 85000);
      expect(s.closedSalaryMonths.containsKey('2026-13'), isFalse);
      expect(s.isSalaryClosedForMonth(DateTime(2026, 11)), isTrue);
      expect(s.isSalaryClosedForMonth(DateTime(2026, 10)), isFalse);
    });
  });
}
