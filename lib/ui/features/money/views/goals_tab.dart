import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/finance_calculator.dart';
import '../../../../domain/calculators/shift_calculator.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/help_sheet.dart';
import 'goal_editor_sheet.dart';
import 'what_if_sheet.dart';

/// Goals & Emergency Fund tab adapted from PocketSpeed / Finora.
class GoalsTab extends StatelessWidget {
  const GoalsTab({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final plan = controller.plan;
    final cur = controller.activeCurrency;
    final goals = controller.regularGoals;
    final emg = controller.emergencyGoal;
    final recent30 = controller.recent30DayIncomeInDisplay();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // Emergency fund cushion card
        Material(
          color: c.goldContainer,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, color: c.gold, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Подушка безопасности',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: c.gold,
                      ),
                    ),
                  ),
                  const InfoHelpButton(topic: HelpTopic.emergencyFund),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${AppFormatters.money(plan.emergencySaved, cur)} из ${AppFormatters.money(plan.emergencyRecommendedTotal, cur)}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: plan.emergencyProgress,
                  minHeight: 8,
                  backgroundColor: c.card.withValues(alpha: 0.6),
                  color: c.goldBar,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      emg == null
                          ? 'Авторасчёт: ${controller.settings.emergencyMonthsTarget} мес. расходов'
                          : (plan.emergencyRemaining > 0
                                ? 'Осталось: ${AppFormatters.moneyCompact(plan.emergencyRemaining, cur)}'
                                : 'Подушка собрана!'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: c.goldBar,
                      foregroundColor: c.onGold,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => showGoalEditorSheet(
                      context,
                      controller: controller,
                      initial: emg,
                      isEmergency: true,
                    ),
                    child: Text(emg == null ? 'Настроить' : 'Изменить'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Учитывать в общем плане месяца',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                value: controller.settings.includeEmergencyInPlan,
                activeThumbColor: c.goldBar,
                onChanged: (v) => controller.updateSettings(
                  controller.settings.copyWith(includeEmergencyInPlan: v),
                ),
              ),
            ],
          ),
          ),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            Expanded(
              child: Text(
                'Мои цели',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: c.primaryContainer,
                foregroundColor: c.primary,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: const StadiumBorder(),
              ),
              onPressed: () =>
                  showGoalEditorSheet(context, controller: controller),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Новая'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (goals.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Целей пока нет',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Например: телефон, поездка или ремонт. Ritm посчитает, сколько откладывать в день и когда накопите.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () =>
                      showGoalEditorSheet(context, controller: controller),
                  icon: const Icon(Icons.flag_rounded, size: 18),
                  label: const Text('Поставить первую цель'),
                ),
              ],
            ),
          )
        else
          for (final g in goals) ...[
            Builder(
              builder: (context) {
                final saved = controller.convertToActive(g.savedAmount, g.currency);
                final target = controller.convertToActive(g.targetAmount, g.currency);
                final rem = (target - saved).clamp(0.0, double.infinity);
                final req = FinanceCalculator.requiredForGoal(
                  g,
                  displayCurrency: cur,
                  rates: controller.rates,
                );
                final etaDays = ShiftCalculator.estimateDaysToGoal(
                  remaining: rem,
                  recent30DayIncome: recent30,
                  sharePercent: g.sharePercent,
                );
                final milestones = FinanceCalculator.milestonesFor(g.progress);
                final isOverdue = !g.isCompleted && g.isOverdue();

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (g.isPrimary)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.star_rounded,
                                size: 18,
                                color: c.goldBar,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              g.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (isOverdue)
                            Container(
                              margin: const EdgeInsets.only(right: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: c.danger.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                'Просрочено',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: c.danger,
                                ),
                              ),
                            ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Изменить цель',
                            icon: Icon(Icons.edit_outlined, size: 19, color: c.textSecondary),
                            onPressed: () => showGoalEditorSheet(
                              context,
                              controller: controller,
                              initial: g,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppFormatters.money(saved, cur)} из ${AppFormatters.money(target, cur)} · ${AppFormatters.percent(g.progress)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: g.progress,
                          minHeight: 8,
                          backgroundColor: c.cardTint,
                          color: isOverdue ? c.danger : c.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final m in milestones)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: m.reached ? c.primaryContainer : c.cardTint,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '${m.percent}%',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: m.reached ? c.primary : c.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        g.isCompleted
                            ? 'Цель выполнена!'
                            : isOverdue
                                ? 'Срок ${AppFormatters.date(g.deadline)} прошёл · осталось ${AppFormatters.moneyCompact(rem, cur)}'
                                    '${etaDays != null ? ' (при ${g.sharePercent}%: ~${AppFormatters.daysRu(etaDays)})' : ''}'
                                : 'План: ${AppFormatters.moneyCompact(req.daily, cur)}/день · срок ${AppFormatters.date(g.deadline)}'
                                    '${etaDays != null ? ' (при ${g.sharePercent}%: ~${AppFormatters.daysRu(etaDays)})' : ''}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: isOverdue ? c.danger : null,
                          fontWeight: isOverdue ? FontWeight.w600 : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 40),
                              ),
                              onPressed: () => showDepositSheet(
                                context,
                                controller: controller,
                                goal: g,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: const Text('Пополнить'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 40),
                                backgroundColor: c.goldContainer,
                                foregroundColor: c.gold,
                              ),
                              onPressed: g.isCompleted
                                  ? null
                                  : () => showWhatIfSheet(
                                      context,
                                      controller: controller,
                                      goal: g,
                                    ),
                              icon: const Icon(Icons.bolt_rounded, size: 17),
                              label: const Text('Что если?'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
      ],
    );
  }
}
