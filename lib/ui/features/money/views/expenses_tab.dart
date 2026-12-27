import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../domain/models/tax_regime.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/help_sheet.dart';
import 'expense_editor_sheet.dart';

/// Combined Expenses + Tax Calculator tab (light & dark theme safe, no hardcoded dark boxes).
class ExpensesTab extends StatefulWidget {
  const ExpensesTab({super.key, required this.controller});
  final AppController controller;

  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab> {
  late TextEditingController _customTaxCtrl;

  @override
  void initState() {
    super.initState();
    _customTaxCtrl = TextEditingController(
      text: (widget.controller.settings.customTaxRate * 100).round().toString(),
    );
  }

  @override
  void dispose() {
    _customTaxCtrl.dispose();
    super.dispose();
  }

  Future<void> _shareTaxReport() async {
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final cur = ctrl.activeCurrency;
    final income = ctrl.incomeForTaxPeriod(s.taxPeriod);
    final rate = s.effectiveTaxRate;
    final tax = income * rate;
    final net = income - tax;

    final report =
        'Ritm — налоговый расчёт (${s.taxPeriod.label.toLowerCase()})\n'
        'Режим: ${s.taxRegime.label} (${(rate * 100).round()}%)\n'
        'Доход за период: ${AppFormatters.money(income, cur, forceDecimals: true)}\n'
        'Налог к уплате: ${AppFormatters.money(tax, cur, forceDecimals: true)}\n'
        'Чистыми на руки: ${AppFormatters.money(net, cur, forceDecimals: true)}';

    await SharePlus.instance.share(ShareParams(text: report, subject: 'Налоговый отчёт Ritm'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final cur = ctrl.activeCurrency;
    final plan = ctrl.plan;

    final periodIncome = ctrl.incomeForTaxPeriod(s.taxPeriod);
    final taxRate = s.effectiveTaxRate;
    final taxAmount = periodIncome * taxRate;
    final netIncome = periodIncome - taxAmount;

    final recurring = ctrl.recurringExpenses;
    final oneTime = ctrl.oneTimeExpenses;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // Tax calculator card
        Container(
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
                  Icon(Icons.calculate_outlined, color: c.teal, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Налоговый калькулятор',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const InfoHelpButton(topic: HelpTopic.taxRegime),
                ],
              ),
              const SizedBox(height: 10),
              // Period selector (Month / Quarter / Year)
              SegmentedButton<TaxPeriod>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide.none,
                  backgroundColor: c.cardTint,
                  selectedBackgroundColor: c.tealContainer,
                  selectedForegroundColor: c.teal,
                ),
                segments: [
                  for (final p in TaxPeriod.values)
                    ButtonSegment(value: p, label: Text(p.label)),
                ],
                selected: {s.taxPeriod},
                onSelectionChanged: (sel) => ctrl.setTaxPeriod(sel.first),
              ),
              const SizedBox(height: 10),
              // Regime chips
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in TaxRegime.values)
                    ChoiceChip(
                      label: Text('${r.label} (${r == TaxRegime.custom ? '${(s.customTaxRate * 100).round()}%' : r.shortLabel})'),
                      selected: s.taxRegime == r,
                      onSelected: (_) => ctrl.setTaxRegime(r),
                    ),
                ],
              ),
              if (s.taxRegime == TaxRegime.custom) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customTaxCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Своя ставка налога (%)',
                    hintText: 'Например, 15',
                  ),
                  onChanged: (val) {
                    final parsed = AppFormatters.parseAmount(val);
                    if (parsed != null && parsed >= 0 && parsed <= 85) {
                      ctrl.setTaxRegime(
                        TaxRegime.custom,
                        customRate: parsed / 100.0,
                      );
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.cardTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _RowItem(
                      'Доход за ${s.taxPeriod.label.toLowerCase()}',
                      AppFormatters.money(periodIncome, cur),
                    ),
                    const SizedBox(height: 4),
                    _RowItem(
                      'Налог (${(taxRate * 100).round()}%)',
                      AppFormatters.money(taxAmount, cur),
                      valueColor: c.danger,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Divider(color: c.border),
                    ),
                    _RowItem(
                      'Чистыми на руки',
                      AppFormatters.money(netIncome, cur),
                      bold: true,
                      valueColor: c.primary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _shareTaxReport,
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('Поделиться отчётом'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Expenses section header
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Расходы', style: Theme.of(context).textTheme.titleLarge),
                  Text(
                    'Обязательных: ${AppFormatters.money(plan.recurringExpensesMonthly, cur)}/мес',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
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
                  showExpenseEditorSheet(context, controller: ctrl),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Добавить'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (recurring.isEmpty && oneTime.isEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              'Добавьте жильё, еду и дорогу — Ritm покажет, сколько нужно заработать сменами, чтобы всё закрыть.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),

        if (recurring.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'РЕГУЛЯРНЫЕ В МЕСЯЦ',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          for (final e in recurring)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.cardTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(e.category.icon, size: 19, color: c.textPrimary),
                ),
                title: Text(e.title),
                subtitle: Text(e.category.label),
                trailing: Text(
                  AppFormatters.money(ctrl.convertToActive(e.amount, e.currency), cur),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                onTap: () => showExpenseEditorSheet(
                  context,
                  controller: ctrl,
                  initial: e,
                ),
              ),
            ),
          const SizedBox(height: 10),
        ],

        if (oneTime.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'РАЗОВЫЕ ПОКУПКИ',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          for (final e in oneTime)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                leading: IconButton(
                  tooltip: e.isPaid ? 'Отметить неоплаченной' : 'Закрыть трату',
                  icon: Icon(
                    e.isPaid
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: e.isPaid ? c.primary : c.warmAccent,
                  ),
                  onPressed: () => ctrl.toggleExpensePaid(e),
                ),
                title: Text(
                  e.title,
                  style: TextStyle(
                    decoration: e.isPaid ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text(
                  '${e.category.label} · ${e.isPaid ? 'Закрыта' : 'Не закрыта'}',
                  style: TextStyle(
                    color: e.isPaid ? c.primary : c.warmAccent,
                    fontSize: 12,
                  ),
                ),
                trailing: Text(
                  AppFormatters.money(ctrl.convertToActive(e.amount, e.currency), cur),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                onTap: () => showExpenseEditorSheet(
                  context,
                  controller: ctrl,
                  initial: e,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _RowItem extends StatelessWidget {
  const _RowItem(
    this.label,
    this.value, {
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 14.5 : 13.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: bold ? c.textPrimary : c.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 16 : 14,
            fontWeight: FontWeight.w800,
            color: valueColor ?? c.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
