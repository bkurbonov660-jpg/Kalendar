import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/shift.dart';
import '../../../../domain/models/shift_template.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import 'close_shift_sheet.dart';

class _CloseShiftRequest {
  const _CloseShiftRequest(this.shift);
  final Shift shift;
}

/// Returns `true` if the shift(s) were modified (saved, deleted, reopened, or closed).
Future<bool> showShiftEditorSheet(
  BuildContext context, {
  required AppController controller,
  required List<String> dateKeys,
  Shift? initialShift,
}) async {
  final result = await showModalBottomSheet<Object?>(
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
  if (result is _CloseShiftRequest && context.mounted) {
    return showCloseShiftSheet(
      context,
      controller: controller,
      shift: result.shift,
    );
  }
  return result == true;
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
  bool _busy = false;
  String? _error;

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

    _incomeCtrl = TextEditingController(
      text: s != null
          ? AppFormatters.editableNumber(s.income)
          : AppFormatters.editableNumber(defaultPay),
    );
    _bonusCtrl = TextEditingController(
      text: s != null ? AppFormatters.editableNumber(s.bonus) : '',
    );
    _overtimeCtrl = TextEditingController(
      text: s != null ? AppFormatters.editableNumber(s.overtime) : '',
    );
    _penaltyCtrl = TextEditingController(
      text: s != null ? AppFormatters.editableNumber(s.penalty) : '',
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
        _incomeCtrl.text = AppFormatters.editableNumber(tpl.defaultIncome);
      }
      _error = null;
    });
  }

  Future<void> _pickTime(bool isStart) async {
    final currentStr = isStart ? _startTime : _endTime;
    final parts = currentStr.split(':');
    final initial = TimeOfDay(
      hour: parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 8).clamp(0, 23) : 8,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0).clamp(0, 59) : 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || picked == null) return;
    final formatted = AppFormatters.time(picked.hour, picked.minute);
    setState(() {
      if (isStart) {
        _startTime = formatted;
      } else {
        _endTime = formatted;
      }
    });
  }

  double? _parseOptional(TextEditingController ctrl, String fieldName) {
    final raw = ctrl.text.trim();
    if (raw.isEmpty) return 0.0;
    final parsed = AppFormatters.parseAmount(raw);
    if (parsed == null) {
      setState(() => _error = 'Некорректное значение в поле «$fieldName».');
      return null;
    }
    return parsed;
  }

  Future<void> _save() async {
    if (_busy) return;
    final income = _type.isWorking ? _parseOptional(_incomeCtrl, 'Ставка') : 0.0;
    if (income == null) return;
    final bonus = _type.isWorking ? _parseOptional(_bonusCtrl, 'Премия') : 0.0;
    if (bonus == null) return;
    final overtime =
        _type.isWorking ? _parseOptional(_overtimeCtrl, 'Перераб.') : 0.0;
    if (overtime == null) return;
    final penalty = _type.isWorking ? _parseOptional(_penaltyCtrl, 'Штраф') : 0.0;
    if (penalty == null) return;

    final existingMap = widget.controller.shifts;
    final shifts = [
      for (final key in widget.dateKeys)
        () {
          final existing = _isMultiple ? existingMap[key] : widget.initialShift;
          final keepConfirmed = _type.isWorking && (existing?.isConfirmed ?? false);
          return Shift(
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
            isConfirmed: keepConfirmed,
            confirmedAt: keepConfirmed ? existing?.confirmedAt : null,
            appliedSplitGoalId: keepConfirmed ? existing?.appliedSplitGoalId : null,
            appliedSplitGoalAmount:
                keepConfirmed ? (existing?.appliedSplitGoalAmount ?? 0) : 0,
            appliedSplitEmergencyId:
                keepConfirmed ? existing?.appliedSplitEmergencyId : null,
            appliedSplitEmergencyAmount:
                keepConfirmed ? (existing?.appliedSplitEmergencyAmount ?? 0) : 0,
          );
        }(),
    ];

    setState(() => _busy = true);
    try {
      if (shifts.length == 1) {
        await widget.controller.saveShift(shifts.first);
      } else {
        await widget.controller.saveShiftsBatch(shifts);
      }
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_busy) return;
    final existingMap = widget.controller.shifts;
    final confirmedCount = widget.dateKeys
        .where((k) => existingMap[k]?.isConfirmed == true)
        .length;
    final hasSplit = widget.dateKeys
        .any((k) => existingMap[k]?.hasAppliedSplit == true);

    var reverseSplits = false;
    if (_isMultiple || confirmedCount > 0) {
      final res = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: Text(_isMultiple ? 'Удалить ${widget.dateKeys.length} дн.?' : 'Удалить закрытую смену?'),
          content: Text(
            hasSplit
                ? 'При удалении закрытой смены начисление в цели и подушку будет возвращено.'
                : 'Запись будет удалена из календаря.',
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
      if (res != true || !mounted) return;
      reverseSplits = hasSplit;
    }

    setState(() => _busy = true);
    try {
      if (_isMultiple) {
        await widget.controller.deleteShiftsBatch(
          widget.dateKeys,
          reverseSplits: reverseSplits,
        );
      } else if (widget.dateKeys.isNotEmpty) {
        await widget.controller.deleteShift(
          widget.dateKeys.first,
          reverseSplit: reverseSplits,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                    onPressed: _busy ? null : _delete,
                    icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // Quick templates strip (dynamic height avoids font-scale clipping)
            if (templates.isNotEmpty) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (int i = 0; i < templates.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      ActionChip(
                        avatar: Icon(
                          templates[i].type.icon,
                          size: 15,
                          color: c.textSecondary,
                        ),
                        label: Text(
                          templates[i].defaultIncome > 0
                              ? '${templates[i].name} · ${AppFormatters.cellMoney(templates[i].defaultIncome)}'
                              : templates[i].name,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        onPressed: () => _applyTemplate(templates[i]),
                      ),
                    ],
                  ],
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
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 2,
                          ),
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                onChanged: (_) => setState(() => _error = null),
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
                          onChanged: (_) => setState(() => _error = null),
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
                          onChanged: (_) => setState(() => _error = null),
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
                  onChanged: (_) => setState(() => _error = null),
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
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 2,
                          ),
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(
                  color: c.danger,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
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
                  onPressed: _busy
                      ? null
                      : () {
                          final income = _parseOptional(_incomeCtrl, 'Ставка');
                          if (income == null) return;
                          final bonus = _parseOptional(_bonusCtrl, 'Премия');
                          if (bonus == null) return;
                          final overtime =
                              _parseOptional(_overtimeCtrl, 'Перераб.');
                          if (overtime == null) return;
                          final penalty = _parseOptional(_penaltyCtrl, 'Штраф');
                          if (penalty == null) return;
                          final updated = widget.initialShift!.copyWith(
                            type: _type,
                            income: income,
                            bonus: bonus,
                            overtime: overtime,
                            penalty: penalty,
                            startTime: _startTime,
                            endTime: _endTime,
                            note: _noteCtrl.text.trim(),
                            mood: _mood,
                            clearMood: _mood == null,
                          );
                          Navigator.of(context).pop(_CloseShiftRequest(updated));
                        },
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text('Закрыть смену и разделить'),
                )
              else
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await widget.controller
                                .reopenShift(widget.initialShift!);
                            if (context.mounted) {
                              Navigator.of(context).pop(true);
                            }
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Смена закрыта · открыть снова'),
                ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: _busy ? null : _save,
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.access_time_rounded, size: 18, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
