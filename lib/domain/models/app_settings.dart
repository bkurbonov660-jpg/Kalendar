import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'app_currency.dart';
import 'tax_regime.dart';

/// How the user gets paid:
/// - [daily]: fixed pay per shift (e.g., 4 500 ₽/смена).
/// - [variable]: depends on the day (e.g., 5 000 ₽ today, 7 000 ₽ tomorrow).
/// - [monthly]: fixed monthly salary (e.g., 80 000 ₽/мес).
enum PayMode {
  daily(
    id: 'daily',
    label: 'Фикс за смену',
    shortLabel: 'По сменам',
    description: 'Одинаковая сумма за каждую рабочую смену',
    icon: Icons.payments_outlined,
  ),
  variable(
    id: 'variable',
    label: 'Свободный доход',
    shortLabel: 'Разный',
    description: 'Сегодня 5 000 ₽, завтра 7 000 ₽ — вводите по факту',
    icon: Icons.trending_up_rounded,
  ),
  monthly(
    id: 'monthly',
    label: 'Оклад за месяц',
    shortLabel: 'По месяцам',
    description: 'Одна зарплата раз в месяц (календарь считает дни и часы)',
    icon: Icons.account_balance_wallet_outlined,
  );

  const PayMode({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.icon,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String description;
  final IconData icon;

  static PayMode fromId(String? id) {
    for (final m in PayMode.values) {
      if (m.id == id) return m;
    }
    return PayMode.daily;
  }
}

/// Persisted user preferences for Ritm.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.dark,
    this.primaryCurrency = AppCurrency.rub,
    this.displayCurrency = AppCurrency.rub,
    this.firstDayOfWeek = 1,
    this.compactCalendar = false,
    this.showIncomeInCells = true,
    this.showBonusField = true,
    this.showOvertimeField = true,
    this.showPenaltyField = true,
    this.showMoodField = true,
    this.taxRegime = TaxRegime.none,
    this.customTaxRate = 0.10,
    this.taxPeriod = TaxPeriod.month,
    this.splitMainGoalPct = 50,
    this.splitEmergencyPct = 20,
    this.splitExpensesPct = 30,
    this.emergencyMonthsTarget = 3,
    this.emergencyPlanMonths = 12,
    this.includeEmergencyInPlan = false,
    this.emergencyUseCustomTarget = false,
    this.notificationsEnabled = false,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.streakCount = 0,
    this.lastActivityDate,
    this.onboardingDone = false,
    this.defaultShiftIncome = 0,
    this.payMode = PayMode.daily,
    this.monthlySalary = 0,
    this.lastClosedSalaryMonth = '',
    this.closedSalaryMonths = const {},
    this.autoSplitOnClose = true,
  });

  final ThemeMode themeMode;
  final AppCurrency primaryCurrency;
  final AppCurrency displayCurrency;
  final int firstDayOfWeek; // 1 = Monday, 7 = Sunday
  final bool compactCalendar;
  final bool showIncomeInCells;
  final bool showBonusField;
  final bool showOvertimeField;
  final bool showPenaltyField;
  final bool showMoodField;
  final TaxRegime taxRegime;
  final double customTaxRate;
  final TaxPeriod taxPeriod;
  final int splitMainGoalPct;
  final int splitEmergencyPct;
  final int splitExpensesPct;
  final int emergencyMonthsTarget;
  final int emergencyPlanMonths;
  final bool includeEmergencyInPlan;
  final bool emergencyUseCustomTarget;
  final bool notificationsEnabled;
  final int reminderHour;
  final int reminderMinute;
  final int streakCount;
  final DateTime? lastActivityDate;
  final bool onboardingDone;
  final double defaultShiftIncome;
  final PayMode payMode;
  final double monthlySalary;
  final String lastClosedSalaryMonth; // Legacy single-month field
  final Map<String, double> closedSalaryMonths; // 'YYYY-MM' -> actual salary
  final bool autoSplitOnClose;

  static const Set<String> knownKeys = {
    'theme_mode',
    'primary_currency',
    'display_currency',
    'first_day_of_week',
    'compact_calendar',
    'show_income_in_cells',
    'show_bonus',
    'show_overtime',
    'show_penalty',
    'show_mood',
    'tax_regime',
    'custom_tax_rate',
    'tax_period',
    'split_main_pct',
    'split_emergency_pct',
    'split_expenses_pct',
    'emergency_months_target',
    'emergency_plan_months',
    'include_emergency_in_plan',
    'emergency_use_custom_target',
    'notifications_enabled',
    'reminder_hour',
    'reminder_minute',
    'streak_count',
    'last_activity_date',
    'onboarding_done',
    'default_shift_income',
    'pay_mode',
    'monthly_salary',
    'last_closed_salary_month',
    'closed_salary_months',
    'auto_split_on_close',
  };

  double get effectiveTaxRate => switch (taxRegime) {
    TaxRegime.custom =>
      customTaxRate.isFinite ? customTaxRate.clamp(0.0, 0.85) : 0.10,
    _ => taxRegime.defaultRate,
  };

  static final RegExp _monthKeyRegex = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

  static String monthKey(DateTime month) =>
      '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';

  bool isSalaryClosedForMonth(DateTime month) {
    final key = monthKey(month);
    return closedSalaryMonths.containsKey(key) || lastClosedSalaryMonth == key;
  }

  double? closedSalaryAmountForMonth(DateTime month) {
    final key = monthKey(month);
    if (closedSalaryMonths.containsKey(key)) return closedSalaryMonths[key];
    if (lastClosedSalaryMonth == key) return monthlySalary;
    return null;
  }

  /// Computes earned and planned salary totals for a single month or full year.
  ({double earned, double planned, int closedMonths, int totalMonths})
  salaryTotalsForPeriod({
    required DateTime reference,
    required bool isYearView,
    bool includeFuturePlanned = true,
  }) {
    final months = isYearView
        ? [for (int m = 1; m <= 12; m++) DateTime(reference.year, m, 1)]
        : [DateTime(reference.year, reference.month, 1)];
    final safeSalary =
        (monthlySalary.isFinite && monthlySalary > 0) ? monthlySalary : 0.0;
    double earned = 0.0;
    double planned = 0.0;
    int closedCount = 0;

    for (final m in months) {
      if (isSalaryClosedForMonth(m)) {
        final amt = closedSalaryAmountForMonth(m) ?? safeSalary;
        if (amt.isFinite && amt >= 0) {
          earned += amt;
        }
        closedCount++;
      } else if (includeFuturePlanned) {
        planned += safeSalary;
      }
    }

    return (
      earned: earned,
      planned: planned,
      closedMonths: closedCount,
      totalMonths: months.length,
    );
  }

  AppSettings copyWith({
    ThemeMode? themeMode,
    AppCurrency? primaryCurrency,
    AppCurrency? displayCurrency,
    int? firstDayOfWeek,
    bool? compactCalendar,
    bool? showIncomeInCells,
    bool? showBonusField,
    bool? showOvertimeField,
    bool? showPenaltyField,
    bool? showMoodField,
    TaxRegime? taxRegime,
    double? customTaxRate,
    TaxPeriod? taxPeriod,
    int? splitMainGoalPct,
    int? splitEmergencyPct,
    int? splitExpensesPct,
    int? emergencyMonthsTarget,
    int? emergencyPlanMonths,
    bool? includeEmergencyInPlan,
    bool? emergencyUseCustomTarget,
    bool? notificationsEnabled,
    int? reminderHour,
    int? reminderMinute,
    int? streakCount,
    DateTime? lastActivityDate,
    bool clearLastActivity = false,
    bool? onboardingDone,
    double? defaultShiftIncome,
    PayMode? payMode,
    double? monthlySalary,
    String? lastClosedSalaryMonth,
    Map<String, double>? closedSalaryMonths,
    bool? autoSplitOnClose,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    primaryCurrency: primaryCurrency ?? this.primaryCurrency,
    displayCurrency: displayCurrency ?? this.displayCurrency,
    firstDayOfWeek: firstDayOfWeek ?? this.firstDayOfWeek,
    compactCalendar: compactCalendar ?? this.compactCalendar,
    showIncomeInCells: showIncomeInCells ?? this.showIncomeInCells,
    showBonusField: showBonusField ?? this.showBonusField,
    showOvertimeField: showOvertimeField ?? this.showOvertimeField,
    showPenaltyField: showPenaltyField ?? this.showPenaltyField,
    showMoodField: showMoodField ?? this.showMoodField,
    taxRegime: taxRegime ?? this.taxRegime,
    customTaxRate: customTaxRate ?? this.customTaxRate,
    taxPeriod: taxPeriod ?? this.taxPeriod,
    splitMainGoalPct: splitMainGoalPct ?? this.splitMainGoalPct,
    splitEmergencyPct: splitEmergencyPct ?? this.splitEmergencyPct,
    splitExpensesPct: splitExpensesPct ?? this.splitExpensesPct,
    emergencyMonthsTarget: emergencyMonthsTarget ?? this.emergencyMonthsTarget,
    emergencyPlanMonths: emergencyPlanMonths ?? this.emergencyPlanMonths,
    includeEmergencyInPlan:
        includeEmergencyInPlan ?? this.includeEmergencyInPlan,
    emergencyUseCustomTarget:
        emergencyUseCustomTarget ?? this.emergencyUseCustomTarget,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    reminderHour: reminderHour ?? this.reminderHour,
    reminderMinute: reminderMinute ?? this.reminderMinute,
    streakCount: streakCount ?? this.streakCount,
    lastActivityDate: clearLastActivity
        ? null
        : (lastActivityDate ?? this.lastActivityDate),
    onboardingDone: onboardingDone ?? this.onboardingDone,
    defaultShiftIncome: defaultShiftIncome ?? this.defaultShiftIncome,
    payMode: payMode ?? this.payMode,
    monthlySalary: monthlySalary ?? this.monthlySalary,
    lastClosedSalaryMonth:
        lastClosedSalaryMonth ?? this.lastClosedSalaryMonth,
    closedSalaryMonths: closedSalaryMonths ?? this.closedSalaryMonths,
    autoSplitOnClose: autoSplitOnClose ?? this.autoSplitOnClose,
  );

  Map<String, String> toKeyValueMap() => {
    'theme_mode': themeMode.name,
    'primary_currency': primaryCurrency.code,
    'display_currency': displayCurrency.code,
    'first_day_of_week': firstDayOfWeek.toString(),
    'compact_calendar': compactCalendar ? '1' : '0',
    'show_income_in_cells': showIncomeInCells ? '1' : '0',
    'show_bonus': showBonusField ? '1' : '0',
    'show_overtime': showOvertimeField ? '1' : '0',
    'show_penalty': showPenaltyField ? '1' : '0',
    'show_mood': showMoodField ? '1' : '0',
    'tax_regime': taxRegime.id,
    'custom_tax_rate': customTaxRate.toString(),
    'tax_period': taxPeriod.id,
    'split_main_pct': splitMainGoalPct.toString(),
    'split_emergency_pct': splitEmergencyPct.toString(),
    'split_expenses_pct': splitExpensesPct.toString(),
    'emergency_months_target': emergencyMonthsTarget.toString(),
    'emergency_plan_months': emergencyPlanMonths.toString(),
    'include_emergency_in_plan': includeEmergencyInPlan ? '1' : '0',
    'emergency_use_custom_target': emergencyUseCustomTarget ? '1' : '0',
    'notifications_enabled': notificationsEnabled ? '1' : '0',
    'reminder_hour': reminderHour.toString(),
    'reminder_minute': reminderMinute.toString(),
    'streak_count': streakCount.toString(),
    'last_activity_date': lastActivityDate?.toIso8601String() ?? '',
    'onboarding_done': onboardingDone ? '1' : '0',
    'default_shift_income': defaultShiftIncome.toString(),
    'pay_mode': payMode.id,
    'monthly_salary': monthlySalary.toString(),
    'last_closed_salary_month': lastClosedSalaryMonth,
    'closed_salary_months': jsonEncode({
      for (final entry in closedSalaryMonths.entries)
        if (_monthKeyRegex.hasMatch(entry.key) &&
            entry.value.isFinite &&
            entry.value >= 0)
          entry.key: entry.value,
    }),
    'auto_split_on_close': autoSplitOnClose ? '1' : '0',
  };

  static bool _parseBoolDefaultTrue(String? raw) {
    if (raw == null || raw.isEmpty) return true;
    return raw == '1';
  }

  static double _parseNonNegativeDouble(
    String? raw, {
    double fallback = 0.0,
    double? max,
  }) {
    final parsed = double.tryParse(raw ?? '');
    if (parsed == null || !parsed.isFinite || parsed < 0) return fallback;
    return max != null ? parsed.clamp(0.0, max) : parsed;
  }

  static int _parseNonNegativeInt(
    String? raw, {
    int fallback = 0,
    int max = 1000000,
  }) {
    final parsed = int.tryParse(raw ?? '');
    if (parsed == null || parsed < 0) return fallback;
    return parsed > max ? max : parsed;
  }

  factory AppSettings.fromKeyValueMap(Map<String, String> map) {
    final themeName = map['theme_mode'] ?? 'dark';
    final theme = switch (themeName) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final lastStr = map['last_activity_date'] ?? '';
    final legacyClosedMonth = map['last_closed_salary_month'] ?? '';
    final salary = _parseNonNegativeDouble(map['monthly_salary']);

    final closedMonths = <String, double>{};
    final closedRaw = map['closed_salary_months'];
    if (closedRaw != null && closedRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(closedRaw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            final key = k.toString();
            final amt = v is num ? v.toDouble() : double.tryParse(v.toString());
            if (_monthKeyRegex.hasMatch(key) &&
                amt != null &&
                amt.isFinite &&
                amt >= 0) {
              closedMonths[key] = amt;
            }
          });
        }
      } catch (_) {}
    }
    if (_monthKeyRegex.hasMatch(legacyClosedMonth) &&
        !closedMonths.containsKey(legacyClosedMonth) &&
        salary > 0) {
      closedMonths[legacyClosedMonth] = salary;
    }

    var sMain = _parseNonNegativeInt(map['split_main_pct'], fallback: 50, max: 100);
    var sEm = _parseNonNegativeInt(map['split_emergency_pct'], fallback: 20, max: 100);
    var sExp = _parseNonNegativeInt(map['split_expenses_pct'], fallback: 30, max: 100);
    if (sMain + sEm + sExp == 0) {
      sMain = 50;
      sEm = 20;
      sExp = 30;
    }

    return AppSettings(
      themeMode: theme,
      primaryCurrency: AppCurrency.fromCode(map['primary_currency']),
      displayCurrency: AppCurrency.fromCode(map['display_currency']),
      firstDayOfWeek: (int.tryParse(map['first_day_of_week'] ?? '') ?? 1) == 7
          ? 7
          : 1,
      compactCalendar: map['compact_calendar'] == '1',
      showIncomeInCells: _parseBoolDefaultTrue(map['show_income_in_cells']),
      showBonusField: _parseBoolDefaultTrue(map['show_bonus']),
      showOvertimeField: _parseBoolDefaultTrue(map['show_overtime']),
      showPenaltyField: _parseBoolDefaultTrue(map['show_penalty']),
      showMoodField: _parseBoolDefaultTrue(map['show_mood']),
      taxRegime: TaxRegime.fromId(map['tax_regime']),
      customTaxRate: _parseNonNegativeDouble(
        map['custom_tax_rate'],
        fallback: 0.10,
        max: 0.85,
      ),
      taxPeriod: TaxPeriod.fromId(map['tax_period']),
      splitMainGoalPct: sMain,
      splitEmergencyPct: sEm,
      splitExpensesPct: sExp,
      emergencyMonthsTarget: _parseNonNegativeInt(
        map['emergency_months_target'],
        fallback: 3,
        max: 12,
      ).clamp(1, 12),
      emergencyPlanMonths: _parseNonNegativeInt(
        map['emergency_plan_months'],
        fallback: 12,
        max: 36,
      ).clamp(1, 36),
      includeEmergencyInPlan: map['include_emergency_in_plan'] == '1',
      emergencyUseCustomTarget: map['emergency_use_custom_target'] == '1',
      notificationsEnabled: map['notifications_enabled'] == '1',
      reminderHour: _parseNonNegativeInt(
        map['reminder_hour'],
        fallback: 20,
        max: 23,
      ),
      reminderMinute: _parseNonNegativeInt(
        map['reminder_minute'],
        fallback: 0,
        max: 59,
      ),
      streakCount: _parseNonNegativeInt(map['streak_count'], fallback: 0),
      lastActivityDate: lastStr.isEmpty ? null : DateTime.tryParse(lastStr),
      onboardingDone: map['onboarding_done'] == '1',
      defaultShiftIncome: _parseNonNegativeDouble(map['default_shift_income']),
      payMode: PayMode.fromId(map['pay_mode']),
      monthlySalary: salary,
      lastClosedSalaryMonth: legacyClosedMonth,
      closedSalaryMonths: closedMonths,
      autoSplitOnClose: _parseBoolDefaultTrue(map['auto_split_on_close']),
    );
  }
}
