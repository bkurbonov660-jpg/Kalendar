import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/finance_calculator.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/shift.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

/// Sheet for explicitly confirming/closing a finished shift and previewing
/// the automatic split into Goal / Emergency Cushion / Living Expenses.
Future<void> showCloseShiftSheet(
  BuildContext context, {
  required AppController controller,
  required Shift shift,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.ritm.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => _CloseShiftBody(controller: controller, shift: shift),
  );
}

class _CloseShiftBody extends StatefulWidget {
  const _CloseShiftBody({required this.controller, required this.shift});
  final AppController controller;
  final Shift shift;

  @override
  State<_CloseShiftBody> createState() => _CloseShiftBodyState();
}

class _CloseShiftBodyState extends State<_CloseShiftBody> {
  late TextEditingController _amountCtrl;
  late bool _splitEnabled;

  @override
  void initState() {
    super.initState();
    final initial = widget.shift.totalIncome > 0
        ? widget.shift.totalIncome
        : widget.controller.settings.defaultShiftIncome;
    _amountCtrl = TextEditingController(
      text: initial > 0
          ? (initial == initial.roundToDouble()
                ? initial.round().toString()
                : initial.toString())
          : '',
    );
    _splitEnabled = widget.controller.settings.autoSplitOnClose;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final entered = AppFormatters.parseAmount(_amountCtrl.text) ?? 0.0;
    final bonus = widget.shift.bonus;
    final ot = widget.shift.overtime;
    final pen = widget.shift.penalty;
    // Keep base income aligned with user's confirmed total if they tweaked it.
    final base = (entered - bonus - ot + pen).clamp(0.0, double.infinity);

    await widget.controller.confirmAndCloseShift(
      widget.shift,
      actualIncome: base,
      actualBonus: bonus,
      actualOvertime: ot,
      actualPenalty: pen,
      splitIncome: _splitEnabled && entered > 0,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final s = widget.controller.settings;
    final cur = s.primaryCurrency;
    final date = widget.shift.date;
    final dateLabel = date != null ? AppFormatters.dayFullMonth(date) : '';
    final entered = AppFormatters.parseAmount(_amountCtrl.text) ?? 0.0;
    final split = FinanceCalculator.splitIncome(
      amount: entered,
      mainGoalPct: s.splitMainGoalPct,
      emergencyPct: s.splitEmergencyPct,
      expensesPct: s.splitExpensesPct,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        2,
        20,
        sheetBottomPadding(context, min: 20),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Закрыть смену · $dateLabel',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              s.payMode == PayMode.variable
                  ? 'Введите, сколько реально заработали сегодня.'
                  : 'Проверьте итоговую сумму — её можно изменить перед закрытием.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amountCtrl,
              autofocus: s.payMode == PayMode.variable || entered <= 0,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Заработано за смену (${cur.symbol})',
                hintText: 'Например, 5000',
                prefixIcon: const Icon(Icons.payments_outlined, size: 20),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Разделить автоматически'),
              subtitle: Text(
                '${s.splitMainGoalPct}% цель · ${s.splitEmergencyPct}% подушка · ${s.splitExpensesPct}% расходы',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _splitEnabled,
              activeThumbColor: c.primary,
              onChanged: (v) => setState(() => _splitEnabled = v),
            ),
            if (_splitEnabled && entered > 0) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.cardTint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _SplitRow(
                      dot: c.primary,
                      label: 'В главную цель (${split.mainGoalPct}%)',
                      value: AppFormatters.money(split.mainGoalAmount, cur),
                    ),
                    const SizedBox(height: 6),
                    _SplitRow(
                      dot: c.goldBar,
                      label: 'В подушку (${split.emergencyPct}%)',
                      value: AppFormatters.money(split.emergencyAmount, cur),
                    ),
                    const SizedBox(height: 6),
                    _SplitRow(
                      dot: c.teal,
                      label: 'На расходы (${split.expensesPct}%)',
                      value: AppFormatters.money(split.expensesAmount, cur),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _confirm,
              icon: const Icon(Icons.check_circle_rounded, size: 19),
              label: Text(
                entered > 0
                    ? 'Подтвердить ${AppFormatters.money(entered, cur)}'
                    : 'Закрыть смену',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sheet for closing a monthly salary when user uses [PayMode.monthly].
Future<void> showCloseMonthlySalarySheet(
  BuildContext context, {
  required AppController controller,
  required DateTime month,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.ritm.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => _CloseMonthlySalaryBody(
      controller: controller,
      month: month,
    ),
  );
}

class _CloseMonthlySalaryBody extends StatefulWidget {
  const _CloseMonthlySalaryBody({
    required this.controller,
    required this.month,
  });

  final AppController controller;
  final DateTime month;

  @override
  State<_CloseMonthlySalaryBody> createState() =>
      _CloseMonthlySalaryBodyState();
}

class _CloseMonthlySalaryBodyState extends State<_CloseMonthlySalaryBody> {
  late TextEditingController _amountCtrl;
  late bool _splitEnabled;

  @override
  void initState() {
    super.initState();
    final sal = widget.controller.settings.monthlySalary;
    _amountCtrl = TextEditingController(
      text: sal > 0 ? sal.round().toString() : '',
    );
    _splitEnabled = widget.controller.settings.autoSplitOnClose;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final s = widget.controller.settings;
    final cur = s.primaryCurrency;
    final entered = AppFormatters.parseAmount(_amountCtrl.text) ?? 0.0;
    final split = FinanceCalculator.splitIncome(
      amount: entered,
      mainGoalPct: s.splitMainGoalPct,
      emergencyPct: s.splitEmergencyPct,
      expensesPct: s.splitExpensesPct,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        2,
        20,
        sheetBottomPadding(context, min: 20),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Зарплата · ${AppFormatters.monthYearCapitalized(widget.month)}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Подтвердите сумму, которую получили на руки.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amountCtrl,
              autofocus: entered <= 0,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Сумма зарплаты (${cur.symbol})',
                hintText: 'Например, 80000',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Разделить автоматически'),
              subtitle: Text(
                '${s.splitMainGoalPct}% цель · ${s.splitEmergencyPct}% подушка · ${s.splitExpensesPct}% расходы',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _splitEnabled,
              activeThumbColor: c.primary,
              onChanged: (v) => setState(() => _splitEnabled = v),
            ),
            if (_splitEnabled && entered > 0) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.cardTint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _SplitRow(
                      dot: c.primary,
                      label: 'В главную цель (${split.mainGoalPct}%)',
                      value: AppFormatters.money(split.mainGoalAmount, cur),
                    ),
                    const SizedBox(height: 6),
                    _SplitRow(
                      dot: c.goldBar,
                      label: 'В подушку (${split.emergencyPct}%)',
                      value: AppFormatters.money(split.emergencyAmount, cur),
                    ),
                    const SizedBox(height: 6),
                    _SplitRow(
                      dot: c.teal,
                      label: 'На расходы (${split.expensesPct}%)',
                      value: AppFormatters.money(split.expensesAmount, cur),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () async {
                if (entered <= 0) return;
                await widget.controller.closeMonthlySalary(
                  widget.month,
                  amountInPrimary: entered,
                  splitIncome: _splitEnabled,
                );
                if (context.mounted) Navigator.of(context).pop();
              },
              icon: const Icon(Icons.check_circle_rounded, size: 19),
              label: const Text('Подтвердить получение'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({
    required this.dot,
    required this.label,
    required this.value,
  });

  final Color dot;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
