import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/shift_calculator.dart';
import '../../../../domain/models/shift.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/currency_picker_button.dart';
import '../../../core/widgets/help_sheet.dart';
import '../../../core/widgets/onboarding_dialog.dart';
import '../../calendar/views/auto_fill_sheet.dart';
import '../../calendar/views/shift_editor_sheet.dart';
import '../../help/views/faq_screen.dart';
import '../../help/views/guide_screen.dart';
import '../../money/views/goal_editor_sheet.dart';

/// Home screen («Сегодня») with Finora-style zero-confusion welcome view
/// and live shift + finance dashboard once the user has data.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onNavigateTab,
  });

  final AppController controller;
  final ValueChanged<int> onNavigateTab;

  void _showSplitIncomeSheet(BuildContext context) {
    final c = context.ritm;
    final cur = controller.activeCurrency;
    final textCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: c.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          sheetBottomPadding(ctx, min: 20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Распределить доход',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                const InfoHelpButton(topic: HelpTopic.autoSplit),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Правило: ${controller.settings.splitMainGoalPct}% цель · ${controller.settings.splitEmergencyPct}% подушка · ${controller.settings.splitExpensesPct}% жизнь',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Сумма дохода (${cur.symbol})',
                hintText: 'Например, 15000',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final val = AppFormatters.parseAmount(textCtrl.text) ?? 0.0;
                if (val > 0) await controller.applyIncomeSplit(val);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Распределить'),
            ),
          ],
        ),
      ),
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
            const Text('Ritm'),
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
                onComplete: () => controller.setOnboardingDone(true),
                onQuickAutoFill: () =>
                    showAutoFillSheet(context, controller: controller),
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
        onRefresh: () => controller.refreshRates(userInitiated: true),
        child: controller.hasAnyData
            ? _ActiveDashboard(
                controller: controller,
                onNavigateTab: onNavigateTab,
                onSplitIncome: () => _showSplitIncomeSheet(context),
              )
            : _CleanWelcomeView(controller: controller),
      ),
    );
  }
}

class _CleanWelcomeView extends StatelessWidget {
  const _CleanWelcomeView({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Text(
          'Смены, доход\nи цели — в одном месте',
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
          'Спокойный календарь без таблиц и рекламы. Всё хранится только на вашем телефоне.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 22),
        const _StepItem(
          num: '1',
          title: 'Заполните график за 10 секунд',
          subtitle: '2/2, День/Ночь, 5/2, Сутки/3 или свой цикл со ставкой',
        ),
        const SizedBox(height: 14),
        const _StepItem(
          num: '2',
          title: 'Видьте доход, часы и налог',
          subtitle: 'Автопрогноз месяца, премии, переработки и вычеты',
        ),
        const SizedBox(height: 14),
        const _StepItem(
          num: '3',
          title: 'Держите цели и траты под рукой',
          subtitle: 'Подушка безопасности, расходы и 8 валют с живыми курсами',
        ),
        const SizedBox(height: 26),
        FilledButton.icon(
          onPressed: () => showAutoFillSheet(context, controller: controller),
          icon: const Icon(Icons.auto_awesome_rounded, size: 19),
          label: const Text('Заполнить график смен'),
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
        const SizedBox(height: 10),
        Center(
          child: TextButton.icon(
            onPressed: () => showOnboardingSheet(
              context,
              onComplete: () => controller.setOnboardingDone(true),
              onQuickAutoFill: () =>
                  showAutoFillSheet(context, controller: controller),
            ),
            icon: Icon(Icons.play_circle_outline_rounded, size: 18, color: c.gold),
            label: Text(
              'Показать краткое обучение (3 шага)',
              style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

class _StepItem extends StatelessWidget {
  const _StepItem({
    required this.num,
    required this.title,
    required this.subtitle,
  });

  final String num;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.cardTint, shape: BoxShape.circle),
          child: Text(
            num,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: c.primary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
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
    final cur = ctrl.activeCurrency;
    final now = DateTime.now();
    final todayKey = Shift.formatDateKey(now);
    final todayShift = ctrl.shifts[todayKey];
    final nextInfo = ShiftCalculator.nextOrActiveShift(ctrl.shifts, now: now);
    final stats = ShiftCalculator.statsForPeriod(
      ctrl.shifts,
      reference: now,
      isYearView: false,
      now: now,
    );
    final monthIncome = ctrl.convertFromPrimary(stats.totalIncome);
    final forecastIncome = ctrl.convertFromPrimary(stats.forecastIncome);
    final primaryGoal = ctrl.primaryGoal;
    final plan = ctrl.plan;
    final expensesMonthly = plan.recurringExpensesMonthly;
    final coverRatio = expensesMonthly > 0
        ? (forecastIncome / expensesMonthly).clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        // Live countdown pill (replaces unused NextShiftWidget from old script!)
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
                    if (ctrl.settings.streakCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.card.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${ctrl.settings.streakCount} дн.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Hero month earnings directly on canvas (Finora style)
        Row(
          children: [
            Expanded(
              child: Text(
                'Заработок · ${AppFormatters.monthYearCapitalized(now)}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            Text(
              '${AppFormatters.shiftsRu(stats.workShifts)} · ${AppFormatters.hours(stats.totalHours)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            AppFormatters.money(monthIncome, cur),
            style: Theme.of(context).textTheme.displayMedium,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Прогноз до конца месяца: ${AppFormatters.money(forecastIncome, cur)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (expensesMonthly > 0) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: coverRatio,
              minHeight: 8,
              backgroundColor: c.cardTint,
              color: coverRatio >= 1.0 ? c.primary : c.teal,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            coverRatio >= 1.0
                ? 'Покрывает постоянные траты (${AppFormatters.moneyCompact(expensesMonthly, cur)}/мес)'
                : 'До покрытия трат (${AppFormatters.moneyCompact(expensesMonthly, cur)}): ${AppFormatters.percent(coverRatio)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 16),

        // Quick action pills
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () => showShiftEditorSheet(
                  context,
                  controller: ctrl,
                  dateKeys: [todayKey],
                  initialShift: todayShift,
                ),
                icon: Icon(
                  todayShift == null ? Icons.add_rounded : Icons.edit_rounded,
                  size: 18,
                ),
                label: Text(todayShift == null ? 'Смена' : 'Сегодня'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () => showAutoFillSheet(context, controller: ctrl),
                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                label: const Text('График'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: widget.onSplitIncome,
                icon: const Icon(Icons.pie_chart_outline_rounded, size: 17),
                label: const Text('Доход'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Today's shift card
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
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: todayShift == null
                          ? c.cardTint
                          : (todayShift.type == ShiftType.day
                                ? c.tealContainer
                                : (todayShift.type == ShiftType.night
                                      ? c.primaryContainer
                                      : (todayShift.type == ShiftType.fullDay
                                            ? c.goldContainer
                                            : c.cardTint))),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      todayShift?.type.icon ?? Icons.calendar_today_rounded,
                      color: todayShift == null
                          ? c.textSecondary
                          : (todayShift.type == ShiftType.day
                                ? c.teal
                                : (todayShift.type == ShiftType.night
                                      ? c.primary
                                      : (todayShift.type == ShiftType.fullDay
                                            ? c.gold
                                            : c.textSecondary))),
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
                        if (todayShift != null &&
                            todayShift.type.isWorking &&
                            todayShift.totalIncome > 0)
                          Text(
                            AppFormatters.money(
                              ctrl.shiftEstimatedPay(todayShift),
                              cur,
                            ),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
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

        // Primary goal card (if set)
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
                          child: Text(
                            '${AppFormatters.moneyCompact(ctrl.convertToActive(primaryGoal.savedAmount, primaryGoal.currency), cur)} из ${AppFormatters.moneyCompact(ctrl.convertToActive(primaryGoal.targetAmount, primaryGoal.currency), cur)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: c.primaryContainer,
                            foregroundColor: c.primary,
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () => showDepositSheet(
                            context,
                            controller: ctrl,
                            goal: primaryGoal,
                            prefillAmount: plan.primaryGoalDaily,
                          ),
                          child: const Text('+ Пополнить'),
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
              subtitle: const Text('Узнайте, сколько смен нужно до мечты'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showGoalEditorSheet(context, controller: ctrl),
            ),
          ),

        const SizedBox(height: 12),

        // Tax plan quick summary card
        if (plan.totalNetNeededMonthly > 0)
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
                    'Нужно заработать в месяц (с налогом ${(plan.taxRate * 100).round()}%): ${AppFormatters.money(plan.totalGrossNeededMonthly, cur)}',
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
    );
  }
}
