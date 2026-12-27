import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/shift_calculator.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

/// Analytics overview tab with period toggle, hero income card, KPI grid,
/// clean fl_chart visualizations (light & dark safe), and weekday heatmap.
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
    final cur = ctrl.activeCurrency;
    final now = DateTime.now();

    final stats = ShiftCalculator.statsForPeriod(
      ctrl.shifts,
      reference: now,
      isYearView: _isYear,
      now: now,
    );
    final earned = ctrl.convertFromPrimary(stats.earnedIncome);
    final planned = ctrl.convertFromPrimary(stats.plannedIncome);
    final forecast = ctrl.convertFromPrimary(stats.forecastIncome);
    final base = ctrl.convertFromPrimary(stats.baseIncome);
    final bonus = ctrl.convertFromPrimary(stats.bonusIncome);
    final otMoney = ctrl.convertFromPrimary(stats.overtimeIncome);
    final penalty = ctrl.convertFromPrimary(stats.penaltyAmount);
    final avgShift = ctrl.convertFromPrimary(stats.averageShiftIncome);

    final buckets = ctrl.monthlyBuckets;
    final weekdayData = ctrl.weekdayStats;
    const weekdays = ['ПН', 'ВТ', 'СР', 'ЧТ', 'ПТ', 'СБ', 'ВС'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _isYear ? 'Итоги ${now.year} года' : AppFormatters.monthYearCapitalized(now),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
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
              onSelectionChanged: (s) => setState(() => _isYear = s.first),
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
                  Text(
                    _isYear ? 'ЗАРАБОТАНО ЗА ГОД' : 'ЗАРАБОТАНО ЗА МЕСЯЦ',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: Colors.white60,
                    ),
                  ),
                  const Spacer(),
                  if (stats.previousPeriodIncome > 0)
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
                'Ожидается по сменам: ${AppFormatters.money(planned, cur)} · План: ${AppFormatters.money(forecast, cur)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _DarkStat('Ставка', AppFormatters.moneyCompact(base, cur), Colors.white),
                  _DarkStat('Премии', AppFormatters.moneyCompact(bonus, cur), const Color(0xFFF5C84C)),
                  _DarkStat('Перераб.', AppFormatters.moneyCompact(otMoney, cur), const Color(0xFF39E5A5)),
                  _DarkStat('Штрафы', AppFormatters.moneyCompact(penalty, cur), const Color(0xFFFF827A)),
                ],
              ),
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
              child: _KpiTile(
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
        Text('Динамика доходов', style: Theme.of(context).textTheme.titleLarge),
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
                      minY: 0,
                      maxY: buckets
                              .map((b) => ctrl.convertFromPrimary(b.income))
                              .reduce((a, b) => a > b ? a : b) *
                          1.2,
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
                            interval: 1,
                            getTitlesWidget: (v, _) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= buckets.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  AppFormatters.monthShort(buckets[idx].month),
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
                            getTitlesWidget: (v, _) => v == 0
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
                              FlSpot(
                                i.toDouble(),
                                ctrl.convertFromPrimary(buckets[i].income),
                              ),
                          ],
                          isCurved: true,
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
