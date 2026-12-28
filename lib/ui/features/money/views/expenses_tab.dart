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
  final FocusNode _taxFocus = FocusNode();
  double _lastSyncedTaxRate = -1;
  String? _taxError;

  @override
  void initState() {
    super.initState();
    _lastSyncedTaxRate = widget.controller.settings.customTaxRate;
    _customTaxCtrl = TextEditingController(
      text: AppFormatters.editableNumber(
        _lastSyncedTaxRate * 100,
        keepZero: true,
      ),
    );
    _taxFocus.addListener(_onTaxFocusChanged);
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant ExpensesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _syncTaxControllerIfExternal(widget.controller.settings.customTaxRate);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _taxFocus.removeListener(_onTaxFocusChanged);
    _customTaxCtrl.dispose();
    _taxFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    _syncTaxControllerIfExternal(widget.controller.settings.customTaxRate);
  }

  void _onTaxFocusChanged() {
    if (!_taxFocus.hasFocus) {
      final val = _customTaxCtrl.text.trim();
      final parsed = AppFormatters.parseAmount(val);
      if (val.isEmpty || parsed == null || parsed > 85) {
        final fallback = AppFormatters.editableNumber(
          _lastSyncedTaxRate * 100,
          keepZero: true,
        );
        _customTaxCtrl.text = fallback;
        if (_taxError != null && mounted) {
          setState(() => _taxError = null);
        }
      }
      _syncTaxControllerIfExternal(widget.controller.settings.customTaxRate);
    }
  }

  void _syncTaxControllerIfExternal(double currentRate) {
    if (!_taxFocus.hasFocus && (currentRate - _lastSyncedTaxRate).abs() > 0.0001) {
      _lastSyncedTaxRate = currentRate;
      final text = AppFormatters.editableNumber(
        currentRate * 100,
        keepZero: true,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _taxFocus.hasFocus) return;
        if (_customTaxCtrl.text != text) {
          _customTaxCtrl.text = text;
        }
        if (_taxError != null) {
          setState(() => _taxError = null);
        }
      });
    }
  }

  Rect? _shareOrigin(BuildContext btnCtx) {
    final box = btnCtx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final pos = box.localToGlobal(Offset.zero);
    return pos & box.size;
  }

  Future<void> _shareTaxReport(BuildContext btnCtx) async {
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final cur = ctrl.activeCurrency;
    final info = ctrl.incomeForTaxPeriodDetailed(s.taxPeriod);
    final rate = s.effectiveTaxRate;
    final tax = info.amount * rate;
    final net = info.amount - tax;
    final basis = info.isConfirmedBasis ? 'по закрытым сменам/окладу' : 'по плану';

    final report =
        'Ritm — налоговый расчёт (${s.taxPeriod.label.toLowerCase()}, $basis)\n'
        'Режим: ${s.taxRegime.label} (${AppFormatters.taxPercent(rate)})\n'
        'Доход за период: ${AppFormatters.money(info.amount, cur)}\n'
        'Налог к уплате: ${AppFormatters.money(tax, cur)}\n'
        'Чистыми на руки: ${AppFormatters.money(net, cur)}';

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: report,
          subject: 'Налоговый отчёт Ritm',
          sharePositionOrigin: _shareOrigin(btnCtx),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть меню отправки.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final cur = ctrl.activeCurrency;
    final plan = ctrl.plan;

    final periodInfo = ctrl.incomeForTaxPeriodDetailed(s.taxPeriod);
    final periodIncome = periodInfo.amount;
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
                    ButtonSegment(
                      value: p,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(p.label, maxLines: 1),
                      ),
                    ),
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
                      label: Text(
                        '${r.label} (${r == TaxRegime.custom ? AppFormatters.taxPercent(s.customTaxRate) : r.shortLabel})',
                      ),
                      selected: s.taxRegime == r,
                      onSelected: (_) => ctrl.setTaxRegime(r),
                    ),
                ],
              ),
              if (s.taxRegime == TaxRegime.custom) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customTaxCtrl,
                  focusNode: _taxFocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Своя ставка налога (%)',
                    hintText: 'Например, 13,5',
                    errorText: _taxError,
                  ),
                  onChanged: (val) {
                    if (val.trim().isEmpty) {
                      setState(() => _taxError = 'Введите число от 0 до 85.');
                      return;
                    }
                    final parsed = AppFormatters.parseAmount(val);
                    if (parsed == null || parsed > 85) {
                      setState(() => _taxError = 'Ставка должна быть от 0 до 85%.');
                      return;
                    }
                    final rate = parsed / 100.0;
                    _lastSyncedTaxRate = rate;
                    setState(() => _taxError = null);
                    ctrl.setTaxRegime(TaxRegime.custom, customRate: rate);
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      periodInfo.isConfirmedBasis
                          ? 'База: закрытые смены / оклад'
                          : 'База: запланированный доход',
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    _RowItem(
                      'Доход за ${s.taxPeriod.label.toLowerCase()}',
                      AppFormatters.money(periodIncome, cur),
                    ),
                    const SizedBox(height: 4),
                    _RowItem(
                      'Налог (${AppFormatters.taxPercent(taxRate)})',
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
              Builder(
                builder: (btnCtx) => SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _shareTaxReport(btnCtx),
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: const Text('Поделиться отчётом'),
                  ),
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
            const SizedBox(width: 8),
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
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: c.card,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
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
                    AppFormatters.money(
                      ctrl.convertToActive(e.amount, e.currency),
                      cur,
                    ),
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
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: c.card,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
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
                    '${e.category.label} · ${AppFormatters.dayMonth(e.date)} · ${e.isPaid ? 'Закрыта' : 'Не закрыта'}',
                    style: TextStyle(
                      color: e.isPaid ? c.primary : c.warmAccent,
                      fontSize: 12,
                    ),
                  ),
                  trailing: Text(
                    AppFormatters.money(
                      ctrl.convertToActive(e.amount, e.currency),
                      cur,
                    ),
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
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: bold ? 14.5 : 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: bold ? c.textPrimary : c.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: bold ? 16 : 14,
                fontWeight: FontWeight.w800,
                color: valueColor ?? c.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
