import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/shift_calculator.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/shift.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/currency_picker_button.dart';
import '../../../core/widgets/help_sheet.dart';
import '../../../core/widgets/onboarding_dialog.dart';
import '../../calendar/views/auto_fill_sheet.dart';
import '../../calendar/views/close_shift_sheet.dart';
import '../../calendar/views/shift_editor_sheet.dart';
import '../../help/views/faq_screen.dart';
import '../../help/views/guide_screen.dart';
import '../../money/views/goal_editor_sheet.dart';

/// Home screen («Сегодня») with unmistakable clarity:
/// - Main hero: EARNED (confirmed/closed shifts or closed monthly salary).
/// - Small card/pill right under: EXPECTED (planned shifts not yet closed).
/// - 1-tap «Закрыть смену» card that opens the split preview sheet.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onNavigateTab,
  });

  final AppController controller;
  final ValueChanged<int> onNavigateTab;

  void _showSplitIncomeSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.ritm.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _SplitIncomeSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/ritm_icon.png',
                width: 26,
                height: 26,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text('Ritm', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          CurrencyPickerButton(controller: controller),
          IconButton(
            tooltip: 'Обучение и FAQ',
            icon: Icon(Icons.help_outline_rounded, color: c.textSecondary),
            onPressed: () => showQuickOverviewSheet(
              context,
              onStartTour: () => showOnboardingSheet(
                context,
                controller: controller,
                onComplete: () => controller.setOnboardingDone(true),
                onQuickAutoFill: () =>
                    showAutoFillSheet(context, controller: controller),
                onOpenCalendar: () => onNavigateTab(1),
              ),
              onOpenGuide: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const GuideScreen()),
              ),
              onOpenFaq: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const FaqScreen()),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: c.primary,
        onRefresh: () async {
          await controller.refreshRates(userInitiated: true);
        },
        child: controller.hasAnyData ||
                controller.settings.monthlySalary > 0 ||
                controller.settings.closedSalaryMonths.isNotEmpty ||
                controller.settings.lastClosedSalaryMonth.isNotEmpty
            ? _ActiveDashboard(
                controller: controller,
                onNavigateTab: onNavigateTab,
                onSplitIncome: () => _showSplitIncomeSheet(context),
              )
            : _CleanWelcomeView(
                controller: controller,
                onNavigateTab: onNavigateTab,
              ),
      ),
    );
  }
}

class _SplitIncomeSheet extends StatefulWidget {
  const _SplitIncomeSheet({required this.controller});
  final AppController controller;

  @override
  State<_SplitIncomeSheet> createState() => _SplitIncomeSheetState();
}

class _SplitIncomeSheetState extends State<_SplitIncomeSheet> {
  final TextEditingController _textCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final val = AppFormatters.parseAmount(_textCtrl.text);
    if (val == null || val <= 0) {
      setState(() => _error = 'Введите сумму больше 0.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.applyIncomeSplit(val);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось распределить доход. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final cur = ctrl.activeCurrency;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        sheetBottomPadding(context, min: 20),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Распределить доход',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const InfoHelpButton(topic: HelpTopic.autoSplit),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Правило: ${ctrl.settings.splitMainGoalPct}% цель · ${ctrl.settings.splitEmergencyPct}% подушка · ${ctrl.settings.splitExpensesPct}% расходы',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _textCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Сумма дохода (${cur.symbol})',
                hintText: 'Например, 5000',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: const Text('Распределить'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CleanWelcomeView extends StatelessWidget {
  const _CleanWelcomeView({
    required this.controller,
    required this.onNavigateTab,
  });

  final AppController controller;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final payMode = controller.settings.payMode;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Text(
          'Смены, доход\nи цели — просто',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.9,
            height: 1.1,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Выберите, как вы зарабатываете, чтобы мы правильно считали деньги.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        for (final mode in PayMode.values) ...[
          Material(
            color: payMode == mode ? c.primaryContainer : c.card,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => controller.setPayMode(mode),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: payMode == mode ? c.primary : Colors.transparent,
                    width: 1.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      mode.icon,
                      color: payMode == mode ? c.primary : c.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mode.label,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            mode.description,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (payMode == mode)
                      Icon(Icons.check_circle_rounded, color: c.primary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () {
            if (payMode == PayMode.monthly) {
              showCloseMonthlySalarySheet(
                context,
                controller: controller,
                month: DateTime.now(),
              );
            } else {
              showAutoFillSheet(context, controller: controller);
            }
          },
          icon: Icon(
            payMode == PayMode.monthly
                ? Icons.account_balance_wallet_outlined
                : Icons.auto_awesome_rounded,
            size: 19,
          ),
          label: Text(
            payMode == PayMode.monthly
                ? 'Подтвердить получение зарплаты'
                : 'Заполнить график смен',
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => showShiftEditorSheet(
            context,
            controller: controller,
            dateKeys: [Shift.formatDateKey(DateTime.now())],
          ),
          icon: const Icon(Icons.add_rounded, size: 19),
          label: const Text('Добавить одну смену'),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            onPressed: () => showOnboardingSheet(
              context,
              controller: controller,
              onComplete: () => controller.setOnboardingDone(true),
              onQuickAutoFill: () =>
                  showAutoFillSheet(context, controller: controller),
              onOpenCalendar: () => onNavigateTab(1),
            ),
            icon: Icon(Icons.play_circle_outline_rounded, size: 18, color: c.gold),
            label: Text(
              'Как это работает (3 шага)',
              style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActiveDashboard extends StatefulWidget {
  const _ActiveDashboard({
    required this.controller,
    required this.onNavigateTab,
    required this.onSplitIncome,
  });

  final AppController controller;
  final ValueChanged<int> onNavigateTab;
  final VoidCallback onSplitIncome;

  @override
  State<_ActiveDashboard> createState() => _ActiveDashboardState();
}

class _ActiveDashboardState extends State<_ActiveDashboard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final cur = ctrl.activeCurrency;
    final now = DateTime.now();
    final todayKey = Shift.formatDateKey(now);
    final todayShift = ctrl.shifts[todayKey];
    final nextInfo = ShiftCalculator.nextOrActiveShift(ctrl.shifts, now: now);
    final pendingShift = ShiftCalculator.nextShiftToClose(ctrl.shifts, now: now);
    final stats = ShiftCalculator.statsForPeriod(
      ctrl.shifts,
      reference: now,
      isYearView: false,
      now: now,
    );

    final isMonthly = s.payMode == PayMode.monthly;
    final salaryClosed = s.isSalaryClosedForMonth(now);
    final closedAmount = s.closedSalaryAmountForMonth(now) ?? s.monthlySalary;
    final monthlySalary = ctrl.convertFromPrimary(
      salaryClosed ? closedAmount : s.monthlySalary,
    );

    // Hero shows ONLY CONFIRMED/EARNED money!
    final earnedDisplay = isMonthly
        ? (salaryClosed ? monthlySalary : 0.0)
        : ctrl.convertFromPrimary(stats.earnedIncome);
    final expectedDisplay = isMonthly
        ? (salaryClosed ? 0.0 : monthlySalary)
        : ctrl.convertFromPrimary(stats.plannedIncome);

    final primaryGoal = ctrl.primaryGoal;
    final plan = ctrl.plan;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        // 1. Live countdown pill
        if (nextInfo != null) ...[
          Material(
            color: nextInfo.isActive ? c.primaryContainer : c.goldContainer,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => widget.onNavigateTab(1),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Icon(
                      nextInfo.isActive
                          ? Icons.play_circle_fill_rounded
                          : Icons.timer_outlined,
                      size: 19,
                      color: nextInfo.isActive ? c.primary : c.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        nextInfo.isActive
                            ? 'Идёт смена (${nextInfo.shift.type.label}) · до конца ${AppFormatters.countdown(nextInfo.targetTime.difference(now))}'
                            : 'До смены: ${AppFormatters.countdown(nextInfo.targetTime.difference(now))} · ${AppFormatters.dayMonth(nextInfo.targetTime)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: nextInfo.isActive ? c.primary : c.gold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 2. Hero: CONFIRMED earned money
        Row(
          children: [
            Expanded(
              child: Text(
                'Заработано · ${AppFormatters.monthYearCapitalized(now)}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isMonthly
                    ? (salaryClosed ? 'Оклад получен' : 'Оклад не отмечен')
                    : '${stats.confirmedShifts}/${stats.workShifts} смен',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            AppFormatters.money(earnedDisplay, cur),
            style: Theme.of(context).textTheme.displayMedium,
          ),
        ),
        const SizedBox(height: 8),

        // 3. Small window right underneath: EXPECTED / PLANNED income
        if (expectedDisplay > 0 || (!isMonthly && stats.pendingShifts > 0))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, size: 17, color: c.teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isMonthly
                        ? 'Оклад за месяц (ожидается)'
                        : 'Ожидается по сменам (${stats.pendingShifts} шт.)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      AppFormatters.money(expectedDisplay, cur),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: c.teal,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

        const SizedBox(height: 14),

        // 4. Quick action pills — NO wrapping!
        Row(
          children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => showShiftEditorSheet(
                  context,
                  controller: ctrl,
                  dateKeys: [todayKey],
                  initialShift: todayShift,
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_rounded, size: 17),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Смена',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => showAutoFillSheet(context, controller: ctrl),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 16),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'График',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: isMonthly && !salaryClosed
                    ? () => showCloseMonthlySalarySheet(
                        context,
                        controller: ctrl,
                        month: now,
                      )
                    : widget.onSplitIncome,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.pie_chart_outline_rounded, size: 16),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Доход',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 5. Explicit Close Shift / Receive Monthly Salary prompt card
        if (isMonthly && !salaryClosed) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackVertically =
                    constraints.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18;
                final header = Row(
                  children: [
                    Icon(Icons.account_balance_wallet_outlined, color: c.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Зарплата за месяц',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            s.monthlySalary > 0
                                ? 'Подтвердите получение ${AppFormatters.money(monthlySalary, cur)}'
                                : 'Укажите сумму оклада',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final action = FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => showCloseMonthlySalarySheet(
                    context,
                    controller: ctrl,
                    month: now,
                  ),
                  child: const Text('Получил'),
                );
                if (stackVertically) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 10),
                      action,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: 8),
                    action,
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ] else if (!isMonthly && pendingShift != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.goldContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackVertically =
                    constraints.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18;
                final header = Row(
                  children: [
                    Icon(Icons.check_circle_outline_rounded, color: c.gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Закрыть смену · ${pendingShift.date != null ? AppFormatters.dayMonth(pendingShift.date!) : ''}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            pendingShift.totalIncome > 0 && s.autoSplitOnClose
                                ? '${AppFormatters.money(ctrl.shiftEstimatedPay(pendingShift), cur)} → разделим по целям'
                                : (pendingShift.totalIncome != 0
                                      ? AppFormatters.money(
                                          ctrl.shiftEstimatedPay(pendingShift),
                                          cur,
                                        )
                                      : 'Укажите, сколько заработали за день'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final action = FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.goldBar,
                    foregroundColor: c.onGold,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => showCloseShiftSheet(
                    context,
                    controller: ctrl,
                    shift: pendingShift,
                  ),
                  child: const Text('Закрыть'),
                );
                if (stackVertically) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 10),
                      action,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: 8),
                    action,
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 6. Today card
        Material(
          color: c.card,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => showShiftEditorSheet(
              context,
              controller: ctrl,
              dateKeys: [todayKey],
              initialShift: todayShift,
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: todayShift == null
                          ? c.cardTint
                          : (todayShift.isConfirmed
                                ? c.primaryContainer
                                : c.tealContainer),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      todayShift?.isConfirmed == true
                          ? Icons.check_circle_rounded
                          : (todayShift?.type.icon ?? Icons.calendar_today_rounded),
                      color: todayShift == null
                          ? c.textSecondary
                          : (todayShift.isConfirmed ? c.primary : c.teal),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Сегодня, ${AppFormatters.dayFullMonth(now)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          todayShift == null
                              ? 'Смена не отмечена'
                              : (todayShift.type == ShiftType.off
                                    ? 'Выходной день'
                                    : '${todayShift.type.label} · ${todayShift.startTime}–${todayShift.endTime}'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (todayShift != null && todayShift.type.isWorking)
                          Text(
                            todayShift.isConfirmed
                                ? 'Закрыта · ${AppFormatters.money(ctrl.shiftEstimatedPay(todayShift), cur)}'
                                : (todayShift.totalIncome != 0
                                      ? 'Ожидается · ${AppFormatters.money(ctrl.shiftEstimatedPay(todayShift), cur)}'
                                      : (isMonthly
                                            ? 'Рабочий день (оклад учитывается за месяц)'
                                            : 'Нажмите после смены, чтобы внести сумму')),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: todayShift.isConfirmed
                                  ? c.primary
                                  : c.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 7. Primary goal card
        if (primaryGoal != null)
          Material(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => widget.onNavigateTab(2),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.flag_rounded, size: 18, color: c.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            primaryGoal.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AppFormatters.percent(primaryGoal.progress),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: c.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: primaryGoal.progress,
                        minHeight: 8,
                        backgroundColor: c.cardTint,
                        color: c.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${AppFormatters.moneyCompact(ctrl.convertToActive(primaryGoal.savedAmount, primaryGoal.currency), cur)} из ${AppFormatters.moneyCompact(ctrl.convertToActive(primaryGoal.targetAmount, primaryGoal.currency), cur)}',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: c.primaryContainer,
                              foregroundColor: c.primary,
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () {
                              final prefillInGoalCur = ctrl.rates.convert(
                                plan.primaryGoalDaily,
                                from: cur,
                                to: primaryGoal.currency,
                              );
                              showDepositSheet(
                                context,
                                controller: ctrl,
                                goal: primaryGoal,
                                prefillAmount: prefillInGoalCur,
                              );
                            },
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('+ Пополнить', maxLines: 1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Material(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.flag_outlined, color: c.primary),
              ),
              title: const Text('Поставить цель'),
              subtitle: const Text('Чтобы деньги со смен копились на мечту'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showGoalEditorSheet(context, controller: ctrl),
            ),
          ),

        if (plan.totalNetNeededMonthly > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.tealContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(Icons.calculate_outlined, color: c.teal, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Нужно в месяц (налог ${AppFormatters.taxPercent(plan.taxRate)}): ${AppFormatters.money(plan.totalGrossNeededMonthly, cur)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.teal,
                    ),
                  ),
                ),
                const InfoHelpButton(topic: HelpTopic.requiredIncome, size: 17),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
