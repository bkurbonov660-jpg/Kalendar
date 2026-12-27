import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/shift.dart';
import '../../../../domain/models/shift_template.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import 'close_shift_sheet.dart';

Future<void> showShiftEditorSheet(
  BuildContext context, {
  required AppController controller,
  required List<String> dateKeys,
  Shift? initialShift,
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
    builder: (ctx) => _ShiftEditorSheetBody(
      controller: controller,
      dateKeys: dateKeys,
      initialShift: initialShift,
    ),
  );
}

class _ShiftEditorSheetBody extends StatefulWidget {
  const _ShiftEditorSheetBody({
    required this.controller,
    required this.dateKeys,
    this.initialShift,
  });

  final AppController controller;
  final List<String> dateKeys;
  final Shift? initialShift;

  @override
  State<_ShiftEditorSheetBody> createState() => _ShiftEditorSheetBodyState();
}

class _ShiftEditorSheetBodyState extends State<_ShiftEditorSheetBody> {
  late ShiftType _type;
  late String _startTime;
  late String _endTime;
  late TextEditingController _incomeCtrl;
  late TextEditingController _bonusCtrl;
  late TextEditingController _overtimeCtrl;
  late TextEditingController _penaltyCtrl;
  late TextEditingController _noteCtrl;
  ShiftMood? _mood;

  bool get _isMultiple => widget.dateKeys.length > 1;

  @override
  void initState() {
    super.initState();
    final s = widget.initialShift;
    final defaultPay = widget.controller.settings.defaultShiftIncome;
    _type = s?.type ?? ShiftType.day;
    _startTime = s?.startTime ?? _type.defaultStart;
    _endTime = s?.endTime ?? _type.defaultEnd;
    _mood = s?.mood;

    String numText(double v) => v == 0
        ? ''
        : (v == v.roundToDouble() ? v.round().toString() : v.toString());

    _incomeCtrl = TextEditingController(
      text: s != null ? numText(s.income) : numText(defaultPay),
    );
    _bonusCtrl = TextEditingController(text: s != null ? numText(s.bonus) : '');
    _overtimeCtrl = TextEditingController(
      text: s != null ? numText(s.overtime) : '',
    );
    _penaltyCtrl = TextEditingController(
      text: s != null ? numText(s.penalty) : '',
    );
    _noteCtrl = TextEditingController(text: s?.note ?? '');
  }

  @override
  void dispose() {
    _incomeCtrl.dispose();
    _bonusCtrl.dispose();
    _overtimeCtrl.dispose();
    _penaltyCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _applyTemplate(ShiftTemplate tpl) {
    setState(() {
      _type = tpl.type;
      _startTime = tpl.startTime;
      _endTime = tpl.endTime;
      if (tpl.type.isWorking && tpl.defaultIncome > 0) {
        _incomeCtrl.text = tpl.defaultIncome == tpl.defaultIncome.roundToDouble()
            ? tpl.defaultIncome.round().toString()
            : tpl.defaultIncome.toString();
      }
    });
  }

  Future<void> _pickTime(bool isStart) async {
    final currentStr = isStart ? _startTime : _endTime;
    final parts = currentStr.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 8,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    final formatted = AppFormatters.time(picked.hour, picked.minute);
    setState(() {
      if (isStart) {
        _startTime = formatted;
      } else {
        _endTime = formatted;
      }
    });
  }

  Future<void> _save() async {
    final income = AppFormatters.parseAmount(_incomeCtrl.text) ?? 0.0;
    final bonus = AppFormatters.parseAmount(_bonusCtrl.text) ?? 0.0;
    final overtime = AppFormatters.parseAmount(_overtimeCtrl.text) ?? 0.0;
    final penalty = AppFormatters.parseAmount(_penaltyCtrl.text) ?? 0.0;

    final shifts = [
      for (final key in widget.dateKeys)
        Shift(
          dateKey: key,
          type: _type,
          income: _type.isWorking ? income : 0,
          bonus: _type.isWorking ? bonus : 0,
          overtime: _type.isWorking ? overtime : 0,
          penalty: _type.isWorking ? penalty : 0,
          startTime: _type.isWorking ? _startTime : '00:00',
          endTime: _type.isWorking ? _endTime : '00:00',
          note: _noteCtrl.text.trim(),
          mood: _type.isWorking ? _mood : null,
          isConfirmed: !_isMultiple &&
              _type.isWorking &&
              (widget.initialShift?.isConfirmed ?? false),
          confirmedAt: !_isMultiple && _type.isWorking
              ? widget.initialShift?.confirmedAt
              : null,
        ),
    ];

    if (shifts.length == 1) {
      await widget.controller.saveShift(shifts.first);
    } else {
      await widget.controller.saveShiftsBatch(shifts);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (_isMultiple) {
      await widget.controller.deleteShiftsBatch(widget.dateKeys);
    } else if (widget.dateKeys.isNotEmpty) {
      await widget.controller.deleteShift(widget.dateKeys.first);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final s = widget.controller.settings;
    final cur = s.primaryCurrency;
    final title = _isMultiple
        ? 'Смена на ${widget.dateKeys.length} дн.'
        : (Shift.parseDateKey(widget.dateKeys.first) != null
              ? AppFormatters.dayFullMonth(
                  Shift.parseDateKey(widget.dateKeys.first)!,
                )
              : 'Редактор смены');

    final templates = widget.controller.templates;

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
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (widget.initialShift != null || _isMultiple)
                  IconButton(
                    tooltip: 'Удалить',
                    onPressed: _delete,
                    icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // Quick templates strip
            if (templates.isNotEmpty) ...[
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: templates.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final tpl = templates[index];
                    return ActionChip(
                      avatar: Icon(tpl.type.icon, size: 15, color: c.textSecondary),
                      label: Text(
                        tpl.defaultIncome > 0
                            ? '${tpl.name} · ${AppFormatters.cellMoney(tpl.defaultIncome)}'
                            : tpl.name,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      onPressed: () => _applyTemplate(tpl),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Type segmented selector
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: c.cardTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  for (final t in ShiftType.values)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _type = t;
                          if (t.isWorking) {
                            _startTime = t.defaultStart;
                            _endTime = t.defaultEnd;
                          }
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _type == t ? _typeColor(c, t) : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                t.icon,
                                size: 18,
                                color: _type == t
                                    ? _typeOnColor(c, t)
                                    : c.textSecondary,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t == ShiftType.off ? 'Вых.' : t.label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _type == t
                                      ? _typeOnColor(c, t)
                                      : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_type.isWorking) ...[
              Row(
                children: [
                  Expanded(
                    child: _TimePill(
                      label: 'Начало',
                      value: _startTime,
                      onTap: () => _pickTime(true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TimePill(
                      label: 'Конец',
                      value: _endTime,
                      onTap: () => _pickTime(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _incomeCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Ставка за смену (${cur.symbol})',
                  hintText: 'Например, 4500',
                  prefixIcon: const Icon(Icons.payments_outlined, size: 20),
                ),
              ),
              if (s.showBonusField || s.showOvertimeField) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (s.showBonusField)
                      Expanded(
                        child: TextField(
                          controller: _bonusCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Премия (${cur.symbol})',
                          ),
                        ),
                      ),
                    if (s.showBonusField && s.showOvertimeField)
                      const SizedBox(width: 10),
                    if (s.showOvertimeField)
                      Expanded(
                        child: TextField(
                          controller: _overtimeCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Перераб. (${cur.symbol})',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (s.showPenaltyField) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _penaltyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Штраф / вычет (${cur.symbol})',
                  ),
                ),
              ],
            ],

            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              minLines: 1,
              decoration: const InputDecoration(
                labelText: 'Заметка (необязательно)',
                hintText: 'Объект, напарник или комментарий',
              ),
            ),

            if (s.showMoodField && _type.isWorking) ...[
              const SizedBox(height: 14),
              Text(
                'Как прошла смена?',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final m in ShiftMood.values)
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () =>
                            setState(() => _mood = _mood == m ? null : m),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _mood == m
                                ? c.primaryContainer
                                : c.cardTint,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                m.icon,
                                size: 22,
                                color: _mood == m ? c.primary : c.textSecondary,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                m.label,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: _mood == m
                                      ? c.primary
                                      : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],

            const SizedBox(height: 16),
            if (!_isMultiple && widget.initialShift != null && _type.isWorking) ...[
              if (!widget.initialShift!.isConfirmed)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: c.goldContainer,
                    foregroundColor: c.gold,
                  ),
                  onPressed: () {
                    final s = widget.initialShift!;
                    Navigator.of(context).pop();
                    showCloseShiftSheet(
                      context,
                      controller: widget.controller,
                      shift: s.copyWith(
                        type: _type,
                        income: AppFormatters.parseAmount(_incomeCtrl.text) ?? 0,
                        bonus: AppFormatters.parseAmount(_bonusCtrl.text) ?? 0,
                        overtime:
                            AppFormatters.parseAmount(_overtimeCtrl.text) ?? 0,
                        penalty:
                            AppFormatters.parseAmount(_penaltyCtrl.text) ?? 0,
                        startTime: _startTime,
                        endTime: _endTime,
                        note: _noteCtrl.text.trim(),
                        mood: _mood,
                      ),
                    );
                  },
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text('Закрыть смену и разделить'),
                )
              else
                OutlinedButton.icon(
                  onPressed: () async {
                    await widget.controller.reopenShift(widget.initialShift!);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Смена закрыта · открыть снова'),
                ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _save,
              child: Text(
                _isMultiple
                    ? 'Сохранить на ${widget.dateKeys.length} дн.'
                    : 'Сохранить смену',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _typeColor(RitmColors c, ShiftType t) => switch (t) {
    ShiftType.day => c.teal,
    ShiftType.night => c.primary,
    ShiftType.fullDay => c.goldBar,
    ShiftType.off => c.card,
  };

  Color _typeOnColor(RitmColors c, ShiftType t) => switch (t) {
    ShiftType.day => Colors.white,
    ShiftType.night => c.onPrimary,
    ShiftType.fullDay => c.onGold,
    ShiftType.off => c.textPrimary,
  };
}

class _TimePill extends StatelessWidget {
  const _TimePill({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Material(
      color: c.cardTint,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Icon(Icons.access_time_rounded, size: 18, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
