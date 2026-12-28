import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/shift.dart';
import '../../../../domain/models/shift_template.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

String? _templateDurationHint(ShiftType type, String start, String end) {
  if (!type.isWorking) return null;
  if (type == ShiftType.fullDay) return '+1 дн · 24 ч';
  final sParts = start.split(':');
  final eParts = end.split(':');
  if (sParts.length != 2 || eParts.length != 2) return null;
  final sh = int.tryParse(sParts[0]);
  final sm = int.tryParse(sParts[1]);
  final eh = int.tryParse(eParts[0]);
  final em = int.tryParse(eParts[1]);
  if (sh == null || sm == null || eh == null || em == null) return null;
  final startMins = sh * 60 + sm;
  final endMins = eh * 60 + em;
  if (startMins == 0 && endMins == 0) return null;
  if (endMins <= startMins) {
    final durHours = (endMins + 24 * 60 - startMins) / 60.0;
    return '+1 дн · ${AppFormatters.hours(durHours)}';
  }
  return null;
}

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key, required this.controller});
  final AppController controller;

  void _openEditor(BuildContext context, {ShiftTemplate? initial}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.ritm.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _TemplateEditorSheet(
        controller: controller,
        initial: initial,
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, ShiftTemplate tpl) async {
    final c = context.ritm;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Удалить шаблон?'),
        content: Text('Шаблон «${tpl.name}» будет удалён. Уже созданные смены останутся.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: c.onDanger,
            ),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await controller.deleteTemplate(tpl.id);
      } catch (_) {
        messenger?.showSnackBar(
          const SnackBar(content: Text('Не удалось удалить шаблон.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final templates = controller.templates;
        final cur = controller.settings.primaryCurrency;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Шаблоны смен'),
            actions: [
              IconButton(
                tooltip: 'Добавить шаблон',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openEditor(context),
              ),
            ],
          ),
          body: templates.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Шаблонов пока нет. Нажмите «+», чтобы добавить привычную смену.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    MediaQuery.viewPaddingOf(context).bottom + 28,
                  ),
                  itemCount: templates.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final tpl = templates[index];
                    final durationHint = _templateDurationHint(
                      tpl.type,
                      tpl.startTime,
                      tpl.endTime,
                    );
                    return Material(
                      color: c.card,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Icon(tpl.type.icon, color: c.primary),
                        title: Text(
                          tpl.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          tpl.type.isWorking
                              ? '${tpl.type.label} · ${tpl.startTime}–${tpl.endTime}'
                                    '${durationHint != null ? ' ($durationHint)' : ''}'
                                    '${tpl.defaultIncome > 0 ? ' · ${AppFormatters.money(tpl.defaultIncome, cur)}' : ''}'
                              : 'Выходной день',
                        ),
                        trailing: IconButton(
                          tooltip: 'Удалить шаблон',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: c.danger,
                          ),
                          onPressed: () => _confirmDelete(context, tpl),
                        ),
                        onTap: () => _openEditor(context, initial: tpl),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _TemplateEditorSheet extends StatefulWidget {
  const _TemplateEditorSheet({required this.controller, this.initial});

  final AppController controller;
  final ShiftTemplate? initial;

  @override
  State<_TemplateEditorSheet> createState() => _TemplateEditorSheetState();
}

class _TemplateEditorSheetState extends State<_TemplateEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _payCtrl;
  late ShiftType _type;
  late String _start;
  late String _end;
  late bool _hasCustomTime;
  String? _nameError;
  String? _payError;
  String? _submitError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameCtrl = TextEditingController(text: initial?.name ?? '');
    _payCtrl = TextEditingController(
      text: initial != null && initial.defaultIncome > 0
          ? AppFormatters.editableNumber(initial.defaultIncome)
          : '',
    );
    _type = initial?.type ?? ShiftType.day;
    _start = initial?.startTime ?? _type.defaultStart;
    _end = initial?.endTime ?? _type.defaultEnd;
    _hasCustomTime = initial != null &&
        (initial.startTime != initial.type.defaultStart ||
            initial.endTime != initial.type.defaultEnd);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _payCtrl.dispose();
    super.dispose();
  }

  TimeOfDay _parseTime(String hhmm, TimeOfDay fallback) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  Future<void> _pickTime({required bool isStart}) async {
    final initial = _parseTime(
      isStart ? _start : _end,
      TimeOfDay(hour: isStart ? 9 : 21, minute: 0),
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted = AppFormatters.time(picked.hour, picked.minute);
    setState(() {
      if (isStart) {
        _start = formatted;
      } else {
        _end = formatted;
      }
      _hasCustomTime = true;
      _submitError = null;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() {
        _nameError = 'Введите название шаблона.';
        _submitError = null;
      });
      return;
    }

    double income = 0;
    if (_type.isWorking && _payCtrl.text.trim().isNotEmpty) {
      final parsed = AppFormatters.parseAmount(_payCtrl.text);
      if (parsed == null || !parsed.isFinite) {
        setState(() {
          _payError = 'Введите корректную сумму.';
          _submitError = null;
        });
        return;
      }
      income = parsed;
    }

    setState(() {
      _busy = true;
      _nameError = null;
      _payError = null;
      _submitError = null;
    });

    try {
      final tpl = ShiftTemplate(
        id:
            widget.initial?.id ??
            'tpl_${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        type: _type,
        startTime: _type.isWorking ? _start : _type.defaultStart,
        endTime: _type.isWorking ? _end : _type.defaultEnd,
        defaultIncome: _type.isWorking ? income : 0,
      );
      await widget.controller.saveTemplate(tpl);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _submitError = 'Не удалось сохранить шаблон.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final durationHint = _templateDurationHint(_type, _start, _end);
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
              widget.initial == null ? 'Новый шаблон' : 'Изменить шаблон',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Название',
                hintText: 'Например, Склад день',
                errorText: _nameError,
              ),
              onChanged: (_) {
                if (_nameError != null || _submitError != null) {
                  setState(() {
                    _nameError = null;
                    _submitError = null;
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<ShiftType>(
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Тип смены'),
              items: [
                for (final t in ShiftType.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: _busy
                  ? null
                  : (v) {
                      if (v == null || v == _type) return;
                      setState(() {
                        final prevWorking = _type.isWorking;
                        _type = v;
                        if (!v.isWorking || !prevWorking || !_hasCustomTime) {
                          _start = v.defaultStart;
                          _end = v.defaultEnd;
                          _hasCustomTime = false;
                        }
                        _submitError = null;
                      });
                    },
            ),
            if (_type.isWorking) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _pickTime(isStart: true),
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text('Начало: $_start'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _pickTime(isStart: false),
                      icon: const Icon(Icons.timelapse_rounded, size: 18),
                      label: Text('Конец: $_end'),
                    ),
                  ),
                ],
              ),
              if (durationHint != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Переход на следующий день: $durationHint',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _payCtrl,
                enabled: !_busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText:
                      'Ставка по умолчанию (${widget.controller.settings.primaryCurrency.symbol})',
                  errorText: _payError,
                ),
                onChanged: (_) {
                  if (_payError != null || _submitError != null) {
                    setState(() {
                      _payError = null;
                      _submitError = null;
                    });
                  }
                },
              ),
            ],
            if (_submitError != null) ...[
              const SizedBox(height: 8),
              Text(
                _submitError!,
                style: TextStyle(color: c.danger, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Сохранить шаблон'),
            ),
          ],
        ),
      ),
    );
  }
}
