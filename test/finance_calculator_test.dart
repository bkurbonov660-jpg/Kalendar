import 'package:flutter_test/flutter_test.dart';
import 'package:ritm/domain/calculators/finance_calculator.dart';
import 'package:ritm/domain/models/app_currency.dart';
import 'package:ritm/ui/core/formatters.dart';

void main() {
  test('requiredGrossIncome applies tax formula accurately', () {
    final gross = FinanceCalculator.requiredGrossIncome(
      netMonthlyNeeded: 87000,
      taxRate: 0.13,
    );
    expect(gross, closeTo(100000, 0.01));
  });

  test('splitIncome distributes 50/20/30 without losing cents', () {
    final split = FinanceCalculator.splitIncome(
      amount: 10000,
      mainGoalPct: 50,
      emergencyPct: 20,
      expensesPct: 30,
    );
    expect(split.mainGoalAmount, closeTo(5000, 0.01));
    expect(split.emergencyAmount, closeTo(2000, 0.01));
    expect(split.expensesAmount, closeTo(3000, 0.01));
  });

  test('AppFormatters.parseAmount accepts Russian commas and spaces', () {
    expect(AppFormatters.parseAmount('4 500,50'), 4500.50);
    expect(AppFormatters.parseAmount('1000'), 1000.0);
    expect(AppFormatters.parseAmount('-5'), isNull);
    expect(AppFormatters.parseAmount(''), isNull);
  });

  test('ExchangeRateSnapshot manual override replaces cleanly without duplicates', () {
    final base = ExchangeRateSnapshot.fallback();
    final updated = base.withManualRate(AppCurrency.usd, 90.0);
    expect(updated.rateFor(AppCurrency.usd), 90.0);
    expect(updated.rubPerUnit.length, AppCurrency.values.length);
  });
}
