import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/shift_calculator.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

/// Analytics overview tab with period toggle, hero income card (supporting PayMode.monthly),
/// safe fl_chart visualizations (light & dark safe), and weekday heatmap.
class AnalyticsTab extends StatefulWidget {
  const AnalyticsTab({super.key, required this.controller});
  final AppController controller;

  @override
  State<AnalyticsTab> createState() => _AnalyticsTabState();
}

class _AnalyticsTabState extends State<AnalyticsTab> {
  bool _isYear = false;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final cur = ctrl.activeCurrency;
    final now = DateTime.now();

    final stats = ShiftCalculator.statsForPeriod(
      ctrl.shifts,
      reference: now,
      isYearView: _isYear,
      now: now,
    );
    final isMonthly = s.payMode == PayMode.monthly;
    final salaryTotals = isMonthly
        ? s.salaryTotalsForPeriod(reference: now, isYearView: _isYear)
        : null;
    final monthlyEarned = salaryTotals != null
        ? ctrl.convertFromPrimary(salaryTotals.earned)
        : 0.0;
    final monthlyPlanned = salaryTotals != null
        ? ctrl.convertFromPrimary(salaryTotals.planned)
        : 0.0;

    final earned = isMonthly
        ? monthlyEarned
        : ctrl.convertFromPrimary(stats.earnedIncome);
    final planned = isMonthly
        ? monthlyPlanned
        : ctrl.convertFromPrimary(stats.plannedIncome);
    final forecast = isMonthly
        ? (monthlyEarned + monthlyPlanned)
        : ctrl.convertFromPrimary(stats.forecastIncome);

    // Show confirmed breakdown when earned != 0 so it matches the hero number!
    final useConfirmedBreakdown = !isMonthly && stats.earnedIncome != 0;
    final base = ctrl.convertFromPrimary(
      useConfirmedBreakdown ? stats.confirmedBaseIncome : stats.baseIncome,
    );
    final bonus = ctrl.convertFromPrimary(
      useConfirmedBreakdown ? stats.confirmedBonusIncome : stats.bonusIncome,
    );
    final otMoney = ctrl.convertFromPrimary(
      useConfirmedBreakdown
          ? stats.confirmedOvertimeIncome
          : stats.overtimeIncome,
    );
    final penalty = ctrl.convertFromPrimary(
      useConfirmedBreakdown
          ? stats.confirmedPenaltyAmount
          : stats.penaltyAmount,
    );
    final avgShift = ctrl.convertFromPrimary(stats.averageShiftIncome);

    final allBuckets = ctrl.monthlyBuckets;
    final buckets = allBuckets.length > 12
        ? allBuckets.sublist(allBuckets.length - 12)
        : allBuckets;
    final multiYear = buckets.length >= 2 &&
        buckets.first.month.year != buckets.last.month.year;

    final chartValues =
        buckets.map((b) => ctrl.convertFromPrimary(b.income)).toList();
    final rawMin = chartValues.isEmpty ? 0.0 : chartValues.reduce(math.min);
    final rawMax = chartValues.isEmpty ? 0.0 : chartValues.reduce(math.max);
    final minY = rawMin < 0 ? rawMin * 1.15 : 0.0;
    final maxY = rawMax > 0
        ? rawMax * 1.2
        : (rawMin < 0 ? math.max(1.0, rawMin.abs() * 0.2) : 100.0);
    final bottomInterval = multiYear
        ? math.max(1.0, (buckets.length / 4).ceilToDouble())
        : (buckets.length <= 6
              ? 1.0
              : math.max(1.0, (buckets.length / 6).ceilToDouble()));

    final weekdayData = ctrl.weekdayStats;
    const weekdays = ['ПН', 'ВТ', 'СР', 'ЧТ', 'ПТ', 'СБ', 'ВС'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _isYear
                    ? 'Итоги ${now.year} года'
                    : AppFormatters.monthYearCapitalized(now),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                side: BorderSide.none,
                backgroundColor: c.cardTint,
                selectedBackgroundColor: c.card,
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('Месяц')),
                ButtonSegment(value: true, label: Text('Год')),
              ],
              selected: {_isYear},
              onSelectionChanged: (sel) => setState(() => _isYear = sel.first),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Hero card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.dockBg,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isYear ? 'ЗАРАБОТАНО ЗА ГОД' : 'ЗАРАБОТАНО ЗА МЕСЯЦ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: Colors.white60,
                      ),
                    ),
                  ),
                  if (!isMonthly && stats.previousPeriodIncome > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (stats.deltaPercent >= 0
                                ? const Color(0xFF39E5A5)
                                : const Color(0xFFFF827A))
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${stats.deltaPercent >= 0 ? '+' : ''}${stats.deltaPercent.toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: stats.deltaPercent >= 0
                              ? const Color(0xFF39E5A5)
                              : const Color(0xFFFF827A),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  AppFormatters.money(earned, cur),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isMonthly
                    ? 'Режим оклада · ожидается: ${AppFormatters.money(planned, cur)}'
                    : 'Ожидается: ${AppFormatters.money(planned, cur)} · Прогноз: ${AppFormatters.money(forecast, cur)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              if (!isMonthly) ...[
                const SizedBox(height: 12),
                Text(
                  useConfirmedBreakdown
                      ? 'По закрытым сменам:'
                      : 'По запланированным сменам:',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _DarkStat('Ставка', AppFormatters.moneyCompact(base, cur), Colors.white),
                    _DarkStat('Премии', AppFormatters.moneyCompact(bonus, cur), const Color(0xFFF5C84C)),
                    _DarkStat('Перераб.', AppFormatters.moneyCompact(otMoney, cur), const Color(0xFF39E5A5)),
                    _DarkStat('Штрафы', AppFormatters.moneyCompact(penalty, cur), const Color(0xFFFF827A)),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2x2 KPI Grid
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                icon: Icons.work_outline_rounded,
                color: c.teal,
                bg: c.tealContainer,
                label: 'Рабочих смен',
                value: '${stats.workShifts}',
                sub: 'Вых.: ${stats.offDays}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiTile(
                icon: Icons.schedule_rounded,
                color: c.gold,
                bg: c.goldContainer,
                label: 'Часов',
                value: AppFormatters.hours(stats.totalHours),
                sub: 'Сверх: ${AppFormatters.hours(stats.overtimeHours)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: isMonthly
                  ? _KpiTile(
                      icon: Icons.account_balance_wallet_outlined,
                      color: c.primary,
                      bg: c.primaryContainer,
                      label: 'Закрыто месяцев',
                      value:
                          '${salaryTotals!.closedMonths}/${salaryTotals.totalMonths}',
                      sub:
                          'Оклад: ${AppFormatters.moneyCompact(ctrl.convertFromPrimary(s.monthlySalary), cur)}',
                    )
                  : _KpiTile(
                      icon: Icons.trending_up_rounded,
                      color: c.primary,
                      bg: c.primaryContainer,
                      label: 'Средняя смена',
                      value: AppFormatters.moneyCompact(avgShift, cur),
                      sub: stats.totalHours > 0
                          ? '${AppFormatters.moneyCompact(ctrl.convertFromPrimary(stats.hourlyRate), cur)}/ч'
                          : '—',
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiTile(
                icon: Icons.wb_sunny_outlined,
                color: c.warmAccent,
                bg: c.warmContainer,
                label: 'День / Ночь / 24',
                value: '${stats.dayShifts} / ${stats.nightShifts} / ${stats.fullDayShifts}',
                sub: 'Типы смен',
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Income line chart
        Text('Динамика доходов (план + факт)', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
          ),
          child: buckets.length < 2
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'График появится, когда будут смены минимум в двух разных месяцах.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : SizedBox(
                  height: 190,
                  child: LineChart(
                    LineChartData(
                      clipData: const FlClipData.all(),
                      minY: minY,
                      maxY: maxY,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: bottomInterval,
                            reservedSize: 28,
                            getTitlesWidget: (v, _) {
                              final idx = v.round();
                              if ((v - idx).abs() > 0.01 ||
                                  idx < 0 ||
                                  idx >= buckets.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  AppFormatters.monthShort(
                                    buckets[idx].month,
                                    includeYear: multiYear,
                                  ),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: c.textSecondary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 44,
                            maxIncluded: false,
                            getTitlesWidget: (v, _) =>
                                (rawMin >= 0 && rawMax > 0 && v == 0)
                                    ? const SizedBox.shrink()
                                    : Text(
                                        AppFormatters.cellMoney(v),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: c.textSecondary,
                                        ),
                                      ),
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (int i = 0; i < buckets.length; i++)
                              FlSpot(i.toDouble(), chartValues[i]),
                          ],
                          isCurved: true,
                          preventCurveOverShooting: true,
                          curveSmoothness: 0.3,
                          color: c.primary,
                          barWidth: 3.5,
                          isStrokeCapRound: true,
                          dotData: const FlDotData(show: true),
                          belowBarData: BarAreaData(
                            show: true,
                            color: c.primary.withValues(alpha: 0.14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 18),

        // Weekday heatmap chips
        Text('По дням недели', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Средний доход за смену',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < 7; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: (weekdayData.avgIncome[i + 1] ?? 0) > 0
                            ? c.primaryContainer
                            : c.cardTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${weekdays[i]}: ${AppFormatters.cellMoney(ctrl.convertFromPrimary(weekdayData.avgIncome[i + 1] ?? 0))}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: (weekdayData.avgIncome[i + 1] ?? 0) > 0
                              ? c.primary
                              : c.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Чаще всего выходные',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < 7; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: (weekdayData.offCounts[i + 1] ?? 0) > 0
                            ? c.goldContainer
                            : c.cardTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${weekdays[i]}: ${weekdayData.offCounts[i + 1] ?? 0}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: (weekdayData.offCounts[i + 1] ?? 0) > 0
                              ? c.gold
                              : c.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DarkStat extends StatelessWidget {
  const _DarkStat(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.icon,
    required this.color,
    required this.bg,
    required this.label,
    required this.value,
    required this.sub,
  });

  final IconData icon;
  final Color color;
  final Color bg;
  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            sub,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
