import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/finance_calculator.dart';
import '../../../../domain/models/app_currency.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/shift.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

/// Sheet for explicitly confirming/closing a finished shift and previewing
/// the automatic split into Goal / Emergency Cushion / Living Expenses.
Future<bool> showCloseShiftSheet(
  BuildContext context, {
  required AppController controller,
  required Shift shift,
}) async {
  final res = await showModalBottomSheet<bool>(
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
  return res == true;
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
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final hasCustomNegative = widget.shift.totalIncome < 0;
    final initial = hasCustomNegative
        ? widget.shift.totalIncome
        : (widget.shift.totalIncome > 0
            ? widget.shift.totalIncome
            : widget.controller.settings.defaultShiftIncome);
    _amountCtrl = TextEditingController(
      text: initial > 0 ? AppFormatters.editableNumber(initial) : '',
    );
    _splitEnabled = widget.controller.settings.autoSplitOnClose;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final raw = _amountCtrl.text.trim();
    double entered = 0.0;
    if (raw.isNotEmpty) {
      final parsed = AppFormatters.parseAmount(raw);
      if (parsed == null) {
        setState(() => _error = 'Введите корректную сумму (число ≥ 0).');
        return;
      }
      entered = parsed;
    }

    final bonus = widget.shift.bonus;
    final ot = widget.shift.overtime;
    final pen = widget.shift.penalty;
    final adjustedBase = entered - bonus - ot + pen;
    final hasComponents = bonus != 0 || ot != 0 || pen != 0;
    final cur = widget.controller.settings.primaryCurrency;

    final double actualIncome;
    final double actualBonus;
    final double actualOvertime;
    final double actualPenalty;
    if (entered == 0 || adjustedBase < 0) {
      if (hasComponents) {
        final message = entered == 0
            ? 'Смена закроется с итогом ${AppFormatters.money(0, cur)}, '
                  'а уже записанные премия, переработка и штраф будут обнулены. '
                  'Продолжить?'
            : 'Введённая сумма (${AppFormatters.money(entered, cur)}) меньше '
                  'уже записанных премии, переработки и штрафа. Записать итог '
                  '${AppFormatters.money(entered, cur)} в ставку и обнулить премию, '
                  'переработку и штраф?';
        final ok = await showDialog<bool>(
          context: context,
          builder: (dlgCtx) => AlertDialog(
            title: const Text('Сбросить составляющие смены?'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dlgCtx).pop(false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dlgCtx).pop(true),
                child: const Text('Записать'),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
      }
      // Never inflate income by +penalty when the user explicitly enters/clears to 0.
      actualIncome = entered;
      actualBonus = 0;
      actualOvertime = 0;
      actualPenalty = 0;
    } else {
      actualIncome = adjustedBase;
      actualBonus = bonus;
      actualOvertime = ot;
      actualPenalty = pen;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.confirmAndCloseShift(
        widget.shift,
        actualIncome: actualIncome,
        actualBonus: actualBonus,
        actualOvertime: actualOvertime,
        actualPenalty: actualPenalty,
        splitIncome: _splitEnabled && entered > 0,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось закрыть смену. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final s = widget.controller.settings;
    final cur = s.primaryCurrency;
    final date = widget.shift.date;
    final dateLabel = date != null ? AppFormatters.dayFullMonth(date) : '';
    final entered = AppFormatters.parseAmount(_amountCtrl.text) ?? 0.0;
    final hadNegativeTotal = widget.shift.totalIncome < 0;
    final adjustedBase =
        entered - widget.shift.bonus - widget.shift.overtime + widget.shift.penalty;
    final willResetComponents =
        (entered == 0 || adjustedBase < 0) &&
        (widget.shift.bonus != 0 ||
            widget.shift.overtime != 0 ||
            widget.shift.penalty != 0);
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
            if (hadNegativeTotal) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.goldContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'У этой смены отрицательный итог '
                  '(${AppFormatters.money(widget.shift.totalIncome, cur)}). '
                  'Если оставить поле пустым, смена закроется с итогом 0 '
                  '(премия, переработка и штраф будут обнулены).',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: c.gold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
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
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            if (willResetComponents) ...[
              const SizedBox(height: 6),
              Text(
                entered == 0
                    ? 'При закрытии с итогом 0 премия, переработка и штраф будут обнулены.'
                    : 'Сумма меньше разницы премии, переработки и штрафа — при сохранении эти поля будут обнулены.',
                style: TextStyle(fontSize: 12, color: c.gold),
              ),
            ],
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Разделить автоматически'),
              subtitle: Text(
                '${split.mainGoalPct}% цель · ${split.emergencyPct}% подушка · ${split.expensesPct}% расходы',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _splitEnabled,
              activeThumbColor: c.primary,
              onChanged: (v) => setState(() => _splitEnabled = v),
            ),
            if (_splitEnabled && entered > 0) ...[
              const SizedBox(height: 6),
              _SplitPreviewCard(
                controller: widget.controller,
                split: split,
                primaryCurrency: cur,
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy ? null : _confirm,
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
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final sal = widget.controller.settings.monthlySalary;
    _amountCtrl = TextEditingController(
      text: sal > 0 ? AppFormatters.editableNumber(sal) : '',
    );
    _splitEnabled = widget.controller.settings.autoSplitOnClose;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final parsed = AppFormatters.parseAmount(_amountCtrl.text);
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Введите сумму зарплаты больше 0.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.closeMonthlySalary(
        widget.month,
        amountInPrimary: parsed,
        splitIncome: _splitEnabled,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось отметить зарплату. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Разделить автоматически'),
              subtitle: Text(
                '${split.mainGoalPct}% цель · ${split.emergencyPct}% подушка · ${split.expensesPct}% расходы',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _splitEnabled,
              activeThumbColor: c.primary,
              onChanged: (v) => setState(() => _splitEnabled = v),
            ),
            if (_splitEnabled && entered > 0) ...[
              _SplitPreviewCard(
                controller: widget.controller,
                split: split,
                primaryCurrency: cur,
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: const Icon(Icons.check_circle_rounded, size: 19),
              label: const Text('Подтвердить получение'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitPreviewCard extends StatelessWidget {
  const _SplitPreviewCard({
    required this.controller,
    required this.split,
    required this.primaryCurrency,
  });

  final AppController controller;
  final IncomeSplitBreakdown split;
  final AppCurrency primaryCurrency;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final primaryGoal = controller.primaryGoal;
    double goalPreviewPrimary = 0.0;
    String? goalNote;

    if (split.mainGoalAmount > 0) {
      if (primaryGoal == null) {
        goalNote = 'Нет главной цели — эта доля останется на расходы.';
      } else if (primaryGoal.isCompleted) {
        goalNote =
            'Цель «${primaryGoal.title}» уже выполнена — доля останется на расходы.';
      } else {
        final inGoalCur = controller.rates.convert(
          split.mainGoalAmount,
          from: primaryCurrency,
          to: primaryGoal.currency,
        );
        final cappedInGoalCur = primaryGoal.targetAmount > 0
            ? math.min(inGoalCur, primaryGoal.remainingAmount)
            : inGoalCur;
        if (primaryGoal.targetAmount > 0 &&
            inGoalCur > primaryGoal.remainingAmount + 0.009) {
          goalPreviewPrimary = controller.rates.convert(
            cappedInGoalCur,
            from: primaryGoal.currency,
            to: primaryCurrency,
          );
          goalNote =
              'В цель пойдёт только остаток до «${primaryGoal.title}», излишек останется на расходы.';
        } else {
          goalPreviewPrimary = split.mainGoalAmount;
        }
      }
    }

    final remainderToExpenses =
        math.max(0.0, split.mainGoalAmount - goalPreviewPrimary);
    final expensesPreviewPrimary = split.expensesAmount + remainderToExpenses;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.cardTint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SplitRow(
            dot: c.primary,
            label: 'В главную цель (${split.mainGoalPct}%)',
            value: AppFormatters.money(goalPreviewPrimary, primaryCurrency),
          ),
          const SizedBox(height: 6),
          _SplitRow(
            dot: c.goldBar,
            label: 'В подушку (${split.emergencyPct}%)',
            value: AppFormatters.money(split.emergencyAmount, primaryCurrency),
          ),
          const SizedBox(height: 6),
          _SplitRow(
            dot: c.teal,
            label: 'На расходы (${split.expensesPct}%)',
            value:
                AppFormatters.money(expensesPreviewPrimary, primaryCurrency),
          ),
          if (goalNote != null) ...[
            const SizedBox(height: 8),
            Text(
              goalNote,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: c.gold,
                fontSize: 12,
              ),
            ),
          ],
        ],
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
        const SizedBox(width: 8),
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
