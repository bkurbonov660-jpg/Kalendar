import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/app_currency.dart';
import '../../../../domain/models/financial_goal.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

Future<void> showGoalEditorSheet(
  BuildContext context, {
  required AppController controller,
  FinancialGoal? initial,
  bool isEmergency = false,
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
    builder: (ctx) => _GoalEditorBody(
      controller: controller,
      initial: initial,
      isEmergency: isEmergency,
    ),
  );
}

class _GoalEditorBody extends StatefulWidget {
  const _GoalEditorBody({
    required this.controller,
    this.initial,
    required this.isEmergency,
  });

  final AppController controller;
  final FinancialGoal? initial;
  final bool isEmergency;

  @override
  State<_GoalEditorBody> createState() => _GoalEditorBodyState();
}

class _GoalEditorBodyState extends State<_GoalEditorBody> {
  late TextEditingController _titleCtrl;
  late TextEditingController _targetCtrl;
  late TextEditingController _savedCtrl;
  late TextEditingController _shareCtrl;
  late AppCurrency _currency;
  late DateTime _deadline;
  late bool _isPrimary;
  late bool _useCustomTarget;
  bool _busy = false;
  String? _error;

  double _autoEmergencyTargetIn(AppCurrency cur) {
    final s = widget.controller.settings;
    final autoInDisplay =
        widget.controller.plan.recurringExpensesMonthly *
        s.emergencyMonthsTarget;
    return widget.controller.rates.convert(
      autoInDisplay,
      from: widget.controller.activeCurrency,
      to: cur,
    );
  }

  @override
  void initState() {
    super.initState();
    final g = widget.initial;
    final s = widget.controller.settings;
    _currency = g?.currency ?? s.primaryCurrency;
    _useCustomTarget = widget.isEmergency
        ? (g != null ? s.emergencyUseCustomTarget : false)
        : false;
    final autoTarget = widget.isEmergency
        ? _autoEmergencyTargetIn(_currency)
        : 0.0;
    final initialTargetText = g != null
        ? AppFormatters.editableNumber(
            (!widget.isEmergency || _useCustomTarget || autoTarget <= 0)
                ? g.targetAmount
                : autoTarget,
          )
        : (widget.isEmergency && autoTarget > 0
              ? AppFormatters.editableNumber(autoTarget)
              : '');

    _titleCtrl = TextEditingController(
      text: g?.title ?? (widget.isEmergency ? 'Подушка безопасности' : ''),
    );
    _targetCtrl = TextEditingController(text: initialTargetText);
    _savedCtrl = TextEditingController(
      text: g != null ? AppFormatters.editableNumber(g.savedAmount) : '',
    );
    _shareCtrl = TextEditingController(
      text: g != null && g.sharePercent > 0 ? g.sharePercent.toString() : '',
    );
    _deadline = g?.deadline ?? DateTime.now().add(const Duration(days: 180));
    _isPrimary = g?.isPrimary ?? widget.controller.regularGoals.isEmpty;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _targetCtrl.dispose();
    _savedCtrl.dispose();
    _shareCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final lastDate = DateTime(now.year + 15);
    final safeInitial = _deadline.isBefore(now)
        ? now
        : (_deadline.isAfter(lastDate) ? lastDate : _deadline);
    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: now,
      lastDate: lastDate,
    );
    if (!mounted || picked == null) return;
    setState(() => _deadline = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    final title = _titleCtrl.text.trim();
    final parsedTarget = AppFormatters.parseAmount(_targetCtrl.text);
    final savedRaw = _savedCtrl.text.trim();
    final saved = savedRaw.isEmpty ? 0.0 : AppFormatters.parseAmount(savedRaw);

    if (title.isEmpty) {
      setState(() => _error = 'Введите название цели.');
      return;
    }

    double target;
    if (widget.isEmergency && !_useCustomTarget) {
      final autoTarget = _autoEmergencyTargetIn(_currency);
      target = autoTarget > 0
          ? autoTarget
          : (widget.initial?.targetAmount ?? 0.0);
    } else {
      if (parsedTarget == null || parsedTarget <= 0) {
        setState(() => _error = 'Укажите сумму больше нуля.');
        return;
      }
      target = parsedTarget;
    }

    if (saved == null) {
      setState(() => _error = 'Некорректная накопленная сумма.');
      return;
    }

    int share = 0;
    if (!widget.isEmergency) {
      final shareRaw = _shareCtrl.text.trim();
      if (shareRaw.isNotEmpty) {
        final parsedShare = int.tryParse(shareRaw);
        if (parsedShare == null || parsedShare < 0 || parsedShare > 100) {
          setState(
            () => _error = 'Доля дохода должна быть целым числом от 0 до 100%.',
          );
          return;
        }
        share = parsedShare;
      }
    }

    final goal = FinancialGoal(
      id: widget.initial?.id ??
          (widget.isEmergency
              ? AppController.emergencyFundId
              : 'goal_${DateTime.now().millisecondsSinceEpoch}'),
      title: title,
      targetAmount: target,
      savedAmount: saved,
      currency: _currency,
      deadline: _deadline,
      isPrimary: widget.isEmergency ? false : _isPrimary,
      isEmergencyFund: widget.isEmergency,
      sharePercent: share,
      createdAt: widget.initial?.createdAt ?? DateTime.now(),
    );

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.isEmergency) {
        await widget.controller.saveGoalWithEmergencyFlag(
          goal,
          useCustomTarget: _useCustomTarget,
        );
      } else {
        await widget.controller.saveGoal(goal);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось сохранить цель. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_busy || widget.initial == null) return;
    final g = widget.initial!;
    final hasSaved = g.savedAmount > 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(
          widget.isEmergency
              ? 'Удалить подушку безопасности?'
              : 'Удалить цель?',
        ),
        content: Text(
          hasSaved
              ? 'Накопления (${AppFormatters.money(g.savedAmount, g.currency)}) будут удалены без возможности восстановления.'
              : 'Цель «${g.title}» будет удалена без возможности восстановления.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: dlgCtx.ritm.danger,
              foregroundColor: dlgCtx.ritm.onDanger,
            ),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.deleteGoal(g.id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось удалить цель. Попробуйте ещё раз.',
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
    final currencyChanged =
        widget.initial != null && widget.initial!.currency != _currency;
    final isEmergencyAuto = widget.isEmergency && !_useCustomTarget;
    final emergencyAutoTarget = isEmergencyAuto
        ? _autoEmergencyTargetIn(_currency)
        : 0.0;
    final regularGoals = widget.controller.regularGoals;
    final isSoleRegularGoal =
        !widget.isEmergency &&
        (regularGoals.isEmpty ||
            (regularGoals.length == 1 &&
                widget.initial?.id == regularGoals.first.id));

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
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isEmergency
                        ? 'Подушка безопасности'
                        : (widget.initial == null ? 'Новая цель' : 'Изменить цель'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (widget.initial != null)
                  IconButton(
                    tooltip: 'Удалить',
                    onPressed: _busy ? null : _delete,
                    icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Название',
                hintText: 'Телефон, поездка, ремонт...',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            if (widget.isEmergency) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Авторасчёт по расходам'),
                subtitle: Text(
                  'Цель равна ${s.emergencyMonthsTarget} мес. обязательных расходов',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: !_useCustomTarget,
                activeThumbColor: c.primary,
                onChanged: (autoEnabled) => setState(() {
                  _useCustomTarget = !autoEnabled;
                  if (autoEnabled) {
                    final autoTarget = _autoEmergencyTargetIn(_currency);
                    _targetCtrl.text = autoTarget > 0
                        ? AppFormatters.editableNumber(autoTarget)
                        : '';
                  }
                  _error = null;
                }),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _targetCtrl,
                    enabled: !isEmergencyAuto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Нужно накопить (${_currency.symbol})',
                      helperText: isEmergencyAuto
                          ? 'Обновляется автоматически'
                          : null,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<AppCurrency>(
                    isExpanded: true,
                    initialValue: _currency,
                    decoration: const InputDecoration(
                      labelText: 'Валюта',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 14,
                      ),
                    ),
                    items: [
                      for (final cur in AppCurrency.values)
                        DropdownMenuItem(
                          value: cur,
                          child: Text(cur.code, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _currency = v;
                          if (isEmergencyAuto) {
                            final autoTarget = _autoEmergencyTargetIn(v);
                            _targetCtrl.text = autoTarget > 0
                                ? AppFormatters.editableNumber(autoTarget)
                                : '';
                          }
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            if (isEmergencyAuto && emergencyAutoTarget <= 0) ...[
              const SizedBox(height: 6),
              Text(
                'Добавьте регулярные расходы в разделе «Траты и налог» для авторасчёта подушки',
                style: TextStyle(fontSize: 12, color: c.gold),
              ),
            ],
            if (currencyChanged) ...[
              const SizedBox(height: 6),
              Text(
                'Числа не пересчитываются автоматически — проверьте суммы в ${_currency.code}.',
                style: TextStyle(fontSize: 12, color: c.gold),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _savedCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Уже есть (${_currency.symbol})',
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                ),
                if (!widget.isEmergency) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _shareCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Доля дохода (%)',
                        hintText: 'Например, 20',
                      ),
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                    ),
                  ),
                ],
              ],
            ),
            if (!widget.isEmergency) ...[
              const SizedBox(height: 10),
              Material(
                color: c.cardTint,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Icon(Icons.event_rounded, color: c.primary),
                  title: const Text('Срок достижения'),
                  subtitle: Text(AppFormatters.date(_deadline)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _pickDeadline,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final months in [1, 3, 6, 12])
                    ActionChip(
                      label: Text('$months мес.'),
                      onPressed: () => setState(() {
                        final n = DateTime.now();
                        final totalMonths = (n.year * 12 + (n.month - 1)) + months;
                        final targetYear = totalMonths ~/ 12;
                        final targetMonth = (totalMonths % 12) + 1;
                        final maxDay = DateTime(targetYear, targetMonth + 1, 0).day;
                        _deadline = DateTime(
                          targetYear,
                          targetMonth,
                          n.day > maxDay ? maxDay : n.day,
                        );
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Сделать главной целью'),
                subtitle: isSoleRegularGoal
                    ? Text(
                        'Единственная цель всегда считается главной.',
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    : null,
                value: isSoleRegularGoal ? true : _isPrimary,
                activeThumbColor: c.primary,
                onChanged: isSoleRegularGoal
                    ? null
                    : (v) => setState(() => _isPrimary = v),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: TextStyle(
                  color: c.danger,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Сохранить цель'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showDepositSheet(
  BuildContext context, {
  required AppController controller,
  required FinancialGoal goal,
  double? prefillAmount,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.ritm.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _DepositSheetBody(
      controller: controller,
      goal: goal,
      prefillAmount: prefillAmount,
    ),
  );
}

class _DepositSheetBody extends StatefulWidget {
  const _DepositSheetBody({
    required this.controller,
    required this.goal,
    this.prefillAmount,
  });

  final AppController controller;
  final FinancialGoal goal;
  final double? prefillAmount;

  @override
  State<_DepositSheetBody> createState() => _DepositSheetBodyState();
}

class _DepositSheetBodyState extends State<_DepositSheetBody> {
  late final TextEditingController _textCtrl;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final pre = widget.prefillAmount;
    _textCtrl = TextEditingController(
      text: pre != null && pre.isFinite && pre > 0
          ? AppFormatters.editableNumber(pre)
          : '',
    );
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final amt = AppFormatters.parseAmount(_textCtrl.text);
    if (amt == null || amt <= 0) {
      setState(() => _error = 'Введите сумму больше 0.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.addDepositToGoal(widget.goal, amt);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось пополнить цель. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            Text(
              'Пополнить «${widget.goal.title}»',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _textCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Сумма (${widget.goal.currency.symbol})',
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
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    );
  }
}
