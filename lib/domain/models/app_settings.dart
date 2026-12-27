import 'package:material_ui/material_ui.dart';

import 'app_currency.dart';
import 'tax_regime.dart';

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

  double get effectiveTaxRate => switch (taxRegime) {
    TaxRegime.custom => customTaxRate.clamp(0.0, 0.85),
    _ => taxRegime.defaultRate,
  };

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
  };

  factory AppSettings.fromKeyValueMap(Map<String, String> map) {
    final themeName = map['theme_mode'] ?? 'dark';
    final theme = switch (themeName) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final lastStr = map['last_activity_date'] ?? '';
    return AppSettings(
      themeMode: theme,
      primaryCurrency: AppCurrency.fromCode(map['primary_currency']),
      displayCurrency: AppCurrency.fromCode(map['display_currency']),
      firstDayOfWeek: (int.tryParse(map['first_day_of_week'] ?? '') ?? 1) == 7
          ? 7
          : 1,
      compactCalendar: map['compact_calendar'] == '1',
      showIncomeInCells: (map['show_income_in_cells'] ?? '1') == '1',
      showBonusField: (map['show_bonus'] ?? '1') == '1',
      showOvertimeField: (map['show_overtime'] ?? '1') == '1',
      showPenaltyField: (map['show_penalty'] ?? '1') == '1',
      showMoodField: (map['show_mood'] ?? '1') == '1',
      taxRegime: TaxRegime.fromId(map['tax_regime']),
      customTaxRate:
          (double.tryParse(map['custom_tax_rate'] ?? '') ?? 0.10).clamp(0.0, 0.85),
      taxPeriod: TaxPeriod.fromId(map['tax_period']),
      splitMainGoalPct: int.tryParse(map['split_main_pct'] ?? '') ?? 50,
      splitEmergencyPct: int.tryParse(map['split_emergency_pct'] ?? '') ?? 20,
      splitExpensesPct: int.tryParse(map['split_expenses_pct'] ?? '') ?? 30,
      emergencyMonthsTarget:
          (int.tryParse(map['emergency_months_target'] ?? '') ?? 3).clamp(1, 12),
      emergencyPlanMonths:
          (int.tryParse(map['emergency_plan_months'] ?? '') ?? 12).clamp(1, 36),
      includeEmergencyInPlan: map['include_emergency_in_plan'] == '1',
      emergencyUseCustomTarget: map['emergency_use_custom_target'] == '1',
      notificationsEnabled: map['notifications_enabled'] == '1',
      reminderHour:
          (int.tryParse(map['reminder_hour'] ?? '') ?? 20).clamp(0, 23),
      reminderMinute:
          (int.tryParse(map['reminder_minute'] ?? '') ?? 0).clamp(0, 59),
      streakCount: int.tryParse(map['streak_count'] ?? '') ?? 0,
      lastActivityDate: lastStr.isEmpty ? null : DateTime.tryParse(lastStr),
      onboardingDone: map['onboarding_done'] == '1',
      defaultShiftIncome:
          double.tryParse(map['default_shift_income'] ?? '') ?? 0.0,
    );
  }
}
