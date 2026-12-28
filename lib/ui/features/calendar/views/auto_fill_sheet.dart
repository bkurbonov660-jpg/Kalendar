import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/shift_calculator.dart';
import '../../../../domain/models/shift.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/help_sheet.dart';

Future<void> showAutoFillSheet(
  BuildContext context, {
  required AppController controller,
  DateTime? initialMonth,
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
    builder: (ctx) => _AutoFillSheetBody(
      controller: controller,
      initialMonth: initialMonth ?? DateTime.now(),
    ),
  );
}

class _AutoFillSheetBody extends StatefulWidget {
  const _AutoFillSheetBody({
    required this.controller,
    required this.initialMonth,
  });

  final AppController controller;
  final DateTime initialMonth;

  @override
  State<_AutoFillSheetBody> createState() => _AutoFillSheetBodyState();
}

class _AutoFillSheetBodyState extends State<_AutoFillSheetBody> {
  late DateTime _startDate;
  late DateTime _endDate;
  ShiftPatternPreset? _preset = ShiftPatternPreset.twoByTwo;
  bool _useCustom = false;
  bool _skipConfirmed = true;
  bool _busy = false;
  final List<ShiftType> _customCycle = [
    ShiftType.day,
    ShiftType.day,
    ShiftType.off,
    ShiftType.off,
  ];
  late TextEditingController _rateCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final m = widget.initialMonth;
    _startDate = DateTime(m.year, m.month, 1);
    _endDate = DateTime(m.year, m.month + 1, 0);
    final def = widget.controller.settings.defaultShiftIncome;
    _rateCtrl = TextEditingController(
      text: AppFormatters.editableNumber(def),
    );
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    super.dispose();
  }

  List<ShiftType> get _activeSequence =>
      _useCustom ? _customCycle : (_preset?.sequence ?? const [ShiftType.day]);

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _error = null;
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = DateTime(picked.year, picked.month + 1, 0);
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _apply() async {
    if (_busy) return;
    if (_endDate.isBefore(_startDate)) {
      setState(() => _error = 'Дата окончания не может быть раньше начала.');
      return;
    }
    if (_activeSequence.isEmpty) {
      setState(() => _error = 'Добавьте хотя бы один день в цикл.');
      return;
    }

    final rawRate = _rateCtrl.text.trim();
    double rate = 0.0;
    if (rawRate.isNotEmpty) {
      final parsed = AppFormatters.parseAmount(rawRate);
      if (parsed == null) {
        setState(() => _error = 'Введите корректную ставку (число ≥ 0).');
        return;
      }
      rate = parsed;
    }

    final generatedAll = ShiftCalculator.generatePattern(
      start: _startDate,
      end: _endDate,
      sequence: _activeSequence,
      defaultDayIncome: rate,
      defaultNightIncome: rate,
      default24hIncome: rate,
    );

    final existingShifts = widget.controller.shifts;
    int confirmedInRange = 0;
    int confirmedWithSplitInRange = 0;
    for (final s in generatedAll) {
      final existing = existingShifts[s.dateKey];
      if (existing?.isConfirmed == true) {
        confirmedInRange++;
        if (existing!.hasAppliedSplit) {
          confirmedWithSplitInRange++;
        }
      }
    }

    final toSave = _skipConfirmed
        ? generatedAll
            .where((s) => existingShifts[s.dateKey]?.isConfirmed != true)
            .toList()
        : generatedAll;

    if (toSave.isEmpty) {
      setState(() => _error = 'Все дни в периоде уже закрыты.');
      return;
    }

    if (!_skipConfirmed && confirmedInRange > 0) {
      final content = confirmedWithSplitInRange > 0
          ? 'В выбранном периоде уже закрыто смен: $confirmedInRange '
              '(с начислениями в цели и подушку: $confirmedWithSplitInRange). '
              'Они будут заменены новыми незакрытыми сменами: премии и заметки '
              'сотрутся, а начисления в цели и подушку по этим сменам будут возвращены.'
          : 'В выбранном периоде уже закрыто смен: $confirmedInRange. '
              'Они будут заменены новыми незакрытыми сменами (премии и заметки сотрутся).';
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: const Text('Перезаписать закрытые смены?'),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dlgCtx).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dlgCtx).pop(true),
              child: const Text('Перезаписать'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.saveShiftsBatch(
        toSave,
        status: _skipConfirmed && confirmedInRange > 0
            ? 'Заполнено: ${toSave.length} (закрытых пропущено: $confirmedInRange)'
            : 'Заполнено дней: ${toSave.length}',
        reverseOverwrittenSplits: true,
      );
      if (rate > 0) {
        await widget.controller.updateSettings(
          widget.controller.settings.copyWith(defaultShiftIncome: rate),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось сохранить график. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final cur = widget.controller.settings.primaryCurrency;
    final startUtc = DateTime.utc(
      _startDate.year,
      _startDate.month,
      _startDate.day,
    );
    final endUtc = DateTime.utc(_endDate.year, _endDate.month, _endDate.day);
    final daysCount =
        endUtc.isBefore(startUtc) ? 0 : endUtc.difference(startUtc).inDays + 1;

    final existingShifts = widget.controller.shifts;
    int confirmedInRange = 0;
    if (!endUtc.isBefore(startUtc)) {
      var d = DateTime(_startDate.year, _startDate.month, _startDate.day);
      final end = DateTime(_endDate.year, _endDate.month, _endDate.day);
      while (!d.isAfter(end)) {
        if (existingShifts[Shift.formatDateKey(d)]?.isConfirmed == true) {
          confirmedInRange++;
        }
        d = DateTime(d.year, d.month, d.day + 1);
      }
    }
    final toSaveCount = _skipConfirmed
        ? (daysCount - confirmedInRange).clamp(0, daysCount)
        : daysCount;
    final allAlreadyConfirmed =
        daysCount > 0 && _skipConfirmed && toSaveCount == 0;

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
                    'Автозаполнение графика',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const InfoHelpButton(topic: HelpTopic.shiftsAutoFill),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Выберите цикл и ставку — Ritm сам расставит смены.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _DateCard(
                    label: 'С даты',
                    value: AppFormatters.numericDate(_startDate),
                    onTap: () => _pickDate(true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DateCard(
                    label: 'По дату',
                    value: AppFormatters.numericDate(_endDate),
                    onTap: () => _pickDate(false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Ставка за рабочую смену (${cur.symbol})',
                hintText: 'Например, 4500 (необязательно)',
                prefixIcon: const Icon(Icons.payments_outlined, size: 20),
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 16),

            Text(
              'Паттерн графика',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in ShiftPatternPreset.values)
                  ChoiceChip(
                    label: Text(p.label),
                    selected: !_useCustom && _preset == p,
                    onSelected: (_) => setState(() {
                      _useCustom = false;
                      _preset = p;
                    }),
                  ),
                ChoiceChip(
                  label: const Text('Свой цикл'),
                  selected: _useCustom,
                  onSelected: (_) => setState(() => _useCustom = true),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (_useCustom) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.cardTint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Нажмите на день, чтобы сменить тип:',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (int i = 0; i < _customCycle.length; i++)
                          Semantics(
                            button: true,
                            label:
                                'День ${i + 1}: ${_customCycle[i].label}. Нажмите, чтобы сменить тип',
                            child: Material(
                              color: c.card,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() {
                                  final nextIdx =
                                      (_customCycle[i].index + 1) %
                                      ShiftType.values.length;
                                  _customCycle[i] = ShiftType.values[nextIdx];
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: c.border),
                                  ),
                                  child: Text(
                                    '${i + 1}: ${_customCycle[i].shortLabel}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (_customCycle.length < 14)
                          IconButton.filledTonal(
                            tooltip: 'Добавить день',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.add, size: 18),
                            onPressed: () => setState(
                              () => _customCycle.add(ShiftType.off),
                            ),
                          ),
                        if (_customCycle.length > 2)
                          IconButton.filledTonal(
                            tooltip: 'Убрать день',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.remove, size: 18),
                            onPressed: () =>
                                setState(() => _customCycle.removeLast()),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (_preset != null)
              Text(
                _preset!.subtitle,
                style: Theme.of(context).textTheme.bodySmall,
              ),

            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Не перезаписывать закрытые смены'),
              subtitle: Text(
                confirmedInRange > 0
                    ? 'Сохранит уже подтверждённые смены (в периоде: $confirmedInRange)'
                    : 'Сохранит ваши уже подтверждённые смены и премии',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _skipConfirmed,
              activeThumbColor: c.primary,
              onChanged: (v) => setState(() {
                _skipConfirmed = v;
                _error = null;
              }),
            ),

            if (allAlreadyConfirmed) ...[
              const SizedBox(height: 6),
              Text(
                'Все дни в периоде уже закрыты',
                style: TextStyle(
                  color: c.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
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
            FilledButton.icon(
              onPressed: _busy || toSaveCount == 0 ? null : _apply,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text('Заполнить ($toSaveCount дн.)'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateCard extends StatelessWidget {
  const _DateCard({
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
