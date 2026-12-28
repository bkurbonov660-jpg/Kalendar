import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/app_currency.dart';
import '../../../../domain/models/expense_item.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

Future<void> showExpenseEditorSheet(
  BuildContext context, {
  required AppController controller,
  ExpenseItem? initial,
  bool defaultRecurring = true,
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
    builder: (ctx) => _ExpenseEditorBody(
      controller: controller,
      initial: initial,
      defaultRecurring: defaultRecurring,
    ),
  );
}

class _ExpenseEditorBody extends StatefulWidget {
  const _ExpenseEditorBody({
    required this.controller,
    this.initial,
    required this.defaultRecurring,
  });

  final AppController controller;
  final ExpenseItem? initial;
  final bool defaultRecurring;

  @override
  State<_ExpenseEditorBody> createState() => _ExpenseEditorBodyState();
}

class _ExpenseEditorBodyState extends State<_ExpenseEditorBody> {
  late TextEditingController _titleCtrl;
  late TextEditingController _amountCtrl;
  late AppCurrency _currency;
  late ExpenseCategory _category;
  late bool _isRecurring;
  late DateTime _date;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null ? AppFormatters.editableNumber(e.amount) : '',
    );
    _currency = e?.currency ?? widget.controller.settings.primaryCurrency;
    _category = e?.category ?? ExpenseCategory.food;
    _isRecurring = e?.isRecurring ?? widget.defaultRecurring;
    _date = e?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final firstDate = DateTime(_date.year < 2020 ? _date.year : 2020);
    final lastDate = DateTime(_date.year > 2035 ? _date.year : 2035, 12, 31);
    final initialDate = _date.isBefore(firstDate)
        ? firstDate
        : (_date.isAfter(lastDate) ? lastDate : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (!mounted || picked == null) return;
    setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    final title = _titleCtrl.text.trim();
    final amount = AppFormatters.parseAmount(_amountCtrl.text);
    if (title.isEmpty) {
      setState(() => _error = 'Введите название расхода.');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Укажите сумму больше нуля.');
      return;
    }

    final item = ExpenseItem(
      id: widget.initial?.id ?? 'exp_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      amount: amount,
      currency: _currency,
      category: _category,
      isRecurring: _isRecurring,
      date: _date,
      isPaid: widget.initial?.isPaid ?? false,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.saveExpense(item);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось сохранить расход. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_busy || widget.initial == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Удалить расход?'),
        content: Text(
          'Расход «${widget.initial!.title}» будет удалён без возможности восстановления.',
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
      await widget.controller.deleteExpense(widget.initial!.id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось удалить расход. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final currencyChanged =
        widget.initial != null && widget.initial!.currency != _currency;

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
                    widget.initial == null ? 'Новый расход' : 'Изменить расход',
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
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: c.cardTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeTab(
                      label: 'Каждый месяц',
                      selected: _isRecurring,
                      onTap: () => setState(() => _isRecurring = true),
                    ),
                  ),
                  Expanded(
                    child: _ModeTab(
                      label: 'Разовый',
                      selected: !_isRecurring,
                      onTap: () => setState(() {
                        final now = DateTime.now();
                        if (_isRecurring &&
                            (_date.year != now.year ||
                                _date.month != now.month)) {
                          _date = now;
                        }
                        _isRecurring = false;
                      }),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Название',
                hintText: 'Аренда, продукты, дорога...',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Сумма (${_currency.symbol})',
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
                      if (v != null) setState(() => _currency = v);
                    },
                  ),
                ),
              ],
            ),
            if (currencyChanged) ...[
              const SizedBox(height: 6),
              Text(
                'Сумма не пересчитывается автоматически — проверьте число в ${_currency.code}.',
                style: TextStyle(fontSize: 12, color: c.gold),
              ),
            ],
            if (!_isRecurring) ...[
              const SizedBox(height: 10),
              Material(
                color: c.cardTint,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Icon(Icons.event_rounded, color: c.primary),
                  title: const Text('Дата расхода'),
                  subtitle: Text(AppFormatters.date(_date)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _pickDate,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text('Категория', style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in ExpenseCategory.values)
                  ChoiceChip(
                    avatar: Icon(cat.icon, size: 16),
                    label: Text(cat.label),
                    selected: _category == cat,
                    onSelected: (_) => setState(() => _category = cat),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: c.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Сохранить расход'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? c.card : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.textPrimary : c.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
