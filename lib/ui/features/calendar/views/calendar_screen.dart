import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/shift_calculator.dart';
import '../../../../domain/models/shift.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import 'auto_fill_sheet.dart';
import 'close_shift_sheet.dart';
import 'shift_editor_sheet.dart';

/// Fast, cached shift calendar with Mon/Sun header sync, multi-select batch editing,
/// compact mode, cell income badges, and detailed day summary panel.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _visibleMonth;
  late DateTime _selectedDate;
  bool _multiSelect = false;
  final Set<String> _selectedKeys = {};

  // Cached grid avoids regenerating 42 dates inside every itemBuilder call.
  DateTime? _cachedMonth;
  int? _cachedFirstDay;
  List<DateTime?> _cachedGrid = const [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _visibleMonth = DateTime(now.year, now.month, 1);
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  List<DateTime?> _gridFor(int firstDayOfWeek) {
    if (_cachedMonth == _visibleMonth && _cachedFirstDay == firstDayOfWeek) {
      return _cachedGrid;
    }
    _cachedMonth = _visibleMonth;
    _cachedFirstDay = firstDayOfWeek;
    _cachedGrid = ShiftCalculator.buildMonthGrid(_visibleMonth, firstDayOfWeek);
    return _cachedGrid;
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta, 1);
    });
  }

  void _jumpToday() {
    final now = DateTime.now();
    setState(() {
      _visibleMonth = DateTime(now.year, now.month, 1);
      _selectedDate = DateTime(now.year, now.month, now.day);
    });
  }

  Future<void> _confirmDeleteSelected(Shift shift, String key) async {
    final ctrl = widget.controller;
    if (shift.isConfirmed) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: const Text('Удалить закрытую смену?'),
          content: Text(
            shift.hasAppliedSplit
                ? 'Начисление в цели и подушку по этой смене будет возвращено.'
                : 'Закрытая смена будет удалена из календаря.',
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
      if (ok != true) return;
      await ctrl.deleteShift(key, reverseSplit: shift.hasAppliedSplit);
    } else {
      await ctrl.deleteShift(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final ctrl = widget.controller;
    final settings = ctrl.settings;
    final shifts = ctrl.shifts;
    final cur = ctrl.activeCurrency;
    final now = DateTime.now();
    final todayKey = Shift.formatDateKey(now);
    final selectedKey = Shift.formatDateKey(_selectedDate);
    final selectedShift = shifts[selectedKey];
    final grid = _gridFor(settings.firstDayOfWeek);
    final weekdays = ShiftCalculator.weekdayLabels(settings.firstDayOfWeek);
    final monthStats = ShiftCalculator.statsForPeriod(
      shifts,
      reference: _visibleMonth,
      isYearView: false,
      now: now,
    );

    final hasEarned = monthStats.earnedIncome != 0;
    final hasPlanned = monthStats.plannedIncome != 0;
    final hasBoth = hasEarned && hasPlanned;
    final thirdLabel = hasBoth
        ? 'Факт / План'
        : (hasEarned ? 'Получено' : 'План');
    final thirdValue = hasBoth
        ? '${AppFormatters.cellMoney(ctrl.convertFromPrimary(monthStats.earnedIncome))} / ${AppFormatters.cellMoney(ctrl.convertFromPrimary(monthStats.plannedIncome))}\u00A0${cur.symbol}'
        : AppFormatters.moneyCompact(
            ctrl.convertFromPrimary(
              hasEarned ? monthStats.earnedIncome : monthStats.plannedIncome,
            ),
            cur,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(AppFormatters.monthYearCapitalized(_visibleMonth)),
        actions: [
          IconButton(
            tooltip: 'Автографик',
            icon: Icon(Icons.auto_awesome_rounded, color: c.primary),
            onPressed: () => showAutoFillSheet(
              context,
              controller: ctrl,
              initialMonth: _visibleMonth,
            ),
          ),
          IconButton(
            tooltip: 'Выбрать несколько дат',
            icon: Icon(
              Icons.checklist_rounded,
              color: _multiSelect ? c.primary : c.textSecondary,
            ),
            onPressed: () => setState(() {
              _multiSelect = !_multiSelect;
              _selectedKeys.clear();
            }),
          ),
          IconButton(
            tooltip: 'Сегодня',
            icon: Icon(Icons.today_rounded, color: c.textSecondary),
            onPressed: _jumpToday,
          ),
        ],
      ),
      body: Column(
        children: [
          // Month switcher + compact KPI bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                _CircleArrow(
                  icon: Icons.chevron_left_rounded,
                  onTap: () => _shiftMonth(-1),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _MiniChip(
                            label: 'Закрыто',
                            value:
                                '${monthStats.confirmedShifts}/${monthStats.workShifts}',
                          ),
                        ),
                        Expanded(
                          child: _MiniChip(
                            label: 'Часов',
                            value: AppFormatters.hours(monthStats.totalHours),
                          ),
                        ),
                        Expanded(
                          child: _MiniChip(
                            label: thirdLabel,
                            value: thirdValue,
                            color: hasEarned
                                ? (monthStats.earnedIncome < 0
                                      ? c.danger
                                      : c.primary)
                                : c.teal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _CircleArrow(
                  icon: Icons.chevron_right_rounded,
                  onTap: () => _shiftMonth(1),
                ),
              ],
            ),
          ),

          // Weekday header synchronized with firstDayOfWeek setting
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                for (final label in weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Calendar grid wrapped in RepaintBoundary for 60/120fps scrolling
          Expanded(
            child: RepaintBoundary(
              child: GridView.builder(
                padding: EdgeInsets.fromLTRB(
                  14,
                  4,
                  14,
                  _multiSelect ? 88 : 10,
                ),
                physics: const BouncingScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: settings.compactCalendar ? 5 : 6,
                  crossAxisSpacing: settings.compactCalendar ? 5 : 6,
                  childAspectRatio: settings.compactCalendar ? 0.96 : 0.78,
                ),
                itemCount: grid.length,
                itemBuilder: (context, index) {
                  final date = grid[index];
                  if (date == null) return const SizedBox.shrink();
                  final key = Shift.formatDateKey(date);
                  final shift = shifts[key];
                  final isToday = key == todayKey;
                  final isSelected = _multiSelect
                      ? _selectedKeys.contains(key)
                      : key == selectedKey;
                  final isConfirmed = shift?.isConfirmed == true;

                  return _CalendarCell(
                    day: date.day,
                    shift: shift,
                    isToday: isToday,
                    isSelected: isSelected,
                    isCompleted: isConfirmed,
                    compact: settings.compactCalendar,
                    showIncome: settings.showIncomeInCells,
                    convertPay: ctrl.shiftEstimatedPay,
                    onTap: () {
                      if (_multiSelect) {
                        setState(() {
                          if (!_selectedKeys.add(key)) {
                            _selectedKeys.remove(key);
                          }
                        });
                      } else {
                        setState(() => _selectedDate = date);
                      }
                    },
                    onLongPress: () {
                      if (!_multiSelect) {
                        setState(() {
                          _multiSelect = true;
                          _selectedKeys
                            ..clear()
                            ..add(key);
                        });
                      }
                    },
                  );
                },
              ),
            ),
          ),

          // Bottom action or selected day summary
          if (_multiSelect)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              color: c.canvas,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() {
                        _multiSelect = false;
                        _selectedKeys.clear();
                      }),
                      child: const Text('Отмена'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _selectedKeys.isEmpty
                          ? null
                          : () async {
                              final keys = _selectedKeys.toList()..sort();
                              final saved = await showShiftEditorSheet(
                                context,
                                controller: ctrl,
                                dateKeys: keys,
                              );
                              if (saved && mounted) {
                                setState(() {
                                  _multiSelect = false;
                                  _selectedKeys.clear();
                                });
                              }
                            },
                      icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                      label: Text('Назначить (${_selectedKeys.length})'),
                    ),
                  ),
                ],
              ),
            )
          else
            _SelectedDayPanel(
              date: _selectedDate,
              shift: selectedShift,
              controller: ctrl,
              onEdit: () => showShiftEditorSheet(
                context,
                controller: ctrl,
                dateKeys: [selectedKey],
                initialShift: selectedShift,
              ),
              onClose: (selectedShift != null &&
                      selectedShift.type.isWorking &&
                      !selectedShift.isConfirmed)
                  ? () => showCloseShiftSheet(
                      context,
                      controller: ctrl,
                      shift: selectedShift,
                    )
                  : null,
              onDelete: selectedShift == null
                  ? null
                  : () => _confirmDeleteSelected(selectedShift, selectedKey),
            ),
        ],
      ),
    );
  }
}

class _CalendarCell extends StatelessWidget {
  const _CalendarCell({
    required this.day,
    required this.shift,
    required this.isToday,
    required this.isSelected,
    required this.isCompleted,
    required this.compact,
    required this.showIncome,
    required this.convertPay,
    required this.onTap,
    required this.onLongPress,
  });

  final int day;
  final Shift? shift;
  final bool isToday;
  final bool isSelected;
  final bool isCompleted;
  final bool compact;
  final bool showIncome;
  final double Function(Shift) convertPay;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    Color bg = c.card;
    Color fg = c.textPrimary;

    if (shift != null) {
      switch (shift!.type) {
        case ShiftType.day:
          bg = c.tealContainer;
          fg = c.teal;
        case ShiftType.night:
          bg = c.primaryContainer;
          fg = c.primary;
        case ShiftType.fullDay:
          bg = c.goldContainer;
          fg = c.gold;
        case ShiftType.off:
          bg = c.cardTint;
          fg = c.textSecondary;
      }
    }

    final borderColor = isSelected
        ? c.primary
        : (isToday ? c.goldBar : Colors.transparent);

    return Material(
      color: isSelected && shift == null ? c.primaryContainer : bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: borderColor,
              width: isSelected || isToday ? 2 : 0,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$day',
                      style: TextStyle(
                        fontSize: compact ? 13 : 14,
                        height: 1.05,
                        fontWeight: shift != null || isToday
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: fg,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (isCompleted && shift != null && shift!.type.isWorking)
                      Padding(
                        padding: const EdgeInsets.only(left: 1),
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 9,
                          color: c.primary,
                        ),
                      ),
                  ],
                ),
                if (!compact && shift != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    showIncome &&
                            shift!.type.isWorking &&
                            shift!.totalIncome != 0
                        ? AppFormatters.cellMoney(convertPay(shift!))
                        : shift!.type.shortLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      color: fg.withValues(alpha: 0.92),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedDayPanel extends StatelessWidget {
  const _SelectedDayPanel({
    required this.date,
    required this.shift,
    required this.controller,
    required this.onEdit,
    this.onClose,
    this.onDelete,
  });

  final DateTime date;
  final Shift? shift;
  final AppController controller;
  final VoidCallback onEdit;
  final VoidCallback? onClose;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final cur = controller.activeCurrency;
    final s = shift;

    final actionWidgets = <Widget>[
      if (onClose != null) ...[
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: c.goldBar,
            foregroundColor: c.onGold,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          onPressed: onClose,
          child: const Text('Закрыть', maxLines: 1),
        ),
        IconButton(
          tooltip: 'Изменить',
          visualDensity: VisualDensity.compact,
          onPressed: onEdit,
          icon: Icon(Icons.edit_outlined, size: 19, color: c.textSecondary),
        ),
      ] else ...[
        if (onDelete != null)
          IconButton(
            tooltip: 'Удалить',
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline_rounded, size: 20, color: c.danger),
          ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          onPressed: onEdit,
          child: Text(s == null ? 'Добавить' : 'Правка', maxLines: 1),
        ),
      ],
    ];

    final summaryInfo = Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: s == null
                ? c.cardTint
                : (s.isConfirmed
                      ? c.primaryContainer
                      : switch (s.type) {
                          ShiftType.day => c.tealContainer,
                          ShiftType.night => c.primaryContainer,
                          ShiftType.fullDay => c.goldContainer,
                          ShiftType.off => c.cardTint,
                        }),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            s?.isConfirmed == true
                ? Icons.check_circle_rounded
                : (s?.type.icon ?? Icons.add_rounded),
            color: s == null
                ? c.textSecondary
                : (s.isConfirmed
                      ? c.primary
                      : switch (s.type) {
                          ShiftType.day => c.teal,
                          ShiftType.night => c.primary,
                          ShiftType.fullDay => c.gold,
                          ShiftType.off => c.textSecondary,
                        }),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppFormatters.dayFullMonth(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              if (s == null)
                Text(
                  'Нет записи',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else if (s.type == ShiftType.off)
                Text(
                  s.note.isNotEmpty ? 'Выходной · ${s.note}' : 'Выходной день',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                Text(
                  '${s.isConfirmed ? 'Закрыта' : 'Ожидается'} · ${s.startTime}–${s.endTime}'
                  '${s.totalIncome != 0 ? ' · ${AppFormatters.money(controller.shiftEstimatedPay(s), cur)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: s.isConfirmed ? c.primary : c.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1.0);
          final stackActions = constraints.maxWidth < 310 || textScale > 1.25;
          if (stackActions) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summaryInfo,
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actionWidgets,
                  ),
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: summaryInfo),
              const SizedBox(width: 8),
              Wrap(
                spacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actionWidgets,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CircleArrow extends StatelessWidget {
  const _CircleArrow({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Material(
      color: c.card,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 22, color: c.textPrimary),
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color ?? c.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(fontSize: 10, color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
