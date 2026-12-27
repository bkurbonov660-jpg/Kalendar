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
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.initial;
    String numTxt(double v) => v <= 0
        ? ''
        : (v == v.roundToDouble() ? v.round().toString() : v.toString());

    _titleCtrl = TextEditingController(
      text: g?.title ?? (widget.isEmergency ? 'Подушка безопасности' : ''),
    );
    _targetCtrl = TextEditingController(text: g != null ? numTxt(g.targetAmount) : '');
    _savedCtrl = TextEditingController(text: g != null ? numTxt(g.savedAmount) : '');
    _shareCtrl = TextEditingController(
      text: g != null && g.sharePercent > 0 ? g.sharePercent.toString() : '',
    );
    _currency = g?.currency ?? widget.controller.settings.primaryCurrency;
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline.isBefore(now) ? now : _deadline,
      firstDate: now,
      lastDate: DateTime(now.year + 15),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final target = AppFormatters.parseAmount(_targetCtrl.text) ?? 0.0;
    final saved = AppFormatters.parseAmount(_savedCtrl.text) ?? 0.0;
    final share = (int.tryParse(_shareCtrl.text.trim()) ?? 0).clamp(0, 100);

    if (title.isEmpty) {
      setState(() => _error = 'Введите название цели.');
      return;
    }
    if (target <= 0) {
      setState(() => _error = 'Укажите сумму больше нуля.');
      return;
    }

    final goal = FinancialGoal(
      id: widget.initial?.id ??
          (widget.isEmergency
              ? 'emergency_${DateTime.now().millisecondsSinceEpoch}'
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

    if (widget.isEmergency) {
      await widget.controller.updateSettings(
        widget.controller.settings.copyWith(emergencyUseCustomTarget: true),
      );
    }
    await widget.controller.saveGoal(goal);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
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
                    onPressed: () async {
                      await widget.controller.deleteGoal(widget.initial!.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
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
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _targetCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Нужно накопить (${_currency.symbol})',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<AppCurrency>(
                    initialValue: _currency,
                    decoration: const InputDecoration(labelText: 'Валюта'),
                    items: [
                      for (final cur in AppCurrency.values)
                        DropdownMenuItem(value: cur, child: Text(cur.code)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _currency = v);
                    },
                  ),
                ),
              ],
            ),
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
                        _deadline = DateTime(n.year, n.month + months, n.day);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Сделать главной целью'),
                value: _isPrimary,
                activeThumbColor: c.primary,
                onChanged: (v) => setState(() => _isPrimary = v),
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
              onPressed: _save,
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
  final textCtrl = TextEditingController(
    text: prefillAmount != null && prefillAmount > 0
        ? prefillAmount.round().toString()
        : '',
  );
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.ritm.card,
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
          Text(
            'Пополнить «${goal.title}»',
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: textCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Сумма (${goal.currency.symbol})',
              hintText: 'Например, 5000',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final amt = AppFormatters.parseAmount(textCtrl.text) ?? 0.0;
              if (amt > 0) {
                await controller.addDepositToGoal(goal, amt);
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    ),
  );
}
