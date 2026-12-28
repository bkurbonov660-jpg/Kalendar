import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/app_currency.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

/// Instant currency converter + manual rate override sheet with zero duplicate entries.
Future<void> showConverterSheet(
  BuildContext context, {
  required AppController controller,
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
    builder: (ctx) => _ConverterBody(controller: controller),
  );
}

class _ConverterBody extends StatefulWidget {
  const _ConverterBody({required this.controller});
  final AppController controller;

  @override
  State<_ConverterBody> createState() => _ConverterBodyState();
}

class _ConverterBodyState extends State<_ConverterBody> {
  final TextEditingController _amountCtrl = TextEditingController(text: '1000');
  late AppCurrency _from;
  late AppCurrency _to;

  @override
  void initState() {
    super.initState();
    _from = widget.controller.settings.primaryCurrency;
    _to = _from == AppCurrency.usd ? AppCurrency.rub : AppCurrency.usd;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _editManualRate(AppCurrency cur) {
    if (cur == AppCurrency.rub) return;
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => _EditRateDialog(
        controller: widget.controller,
        currency: cur,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final rates = widget.controller.rates;
        final amount = AppFormatters.parseAmount(_amountCtrl.text) ?? 0.0;
        final result = rates.convert(amount, from: _from, to: _to);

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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Валюты и конвертер',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Обновить курсы',
                      onPressed: widget.controller.isRefreshingRates
                          ? null
                          : () => widget.controller.refreshRates(
                              userInitiated: true,
                            ),
                      icon: widget.controller.isRefreshingRates
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                Text(
                  'Источник: ${rates.source}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Сумма'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<AppCurrency>(
                        initialValue: _from,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Из'),
                        items: [
                          for (final cur in AppCurrency.values)
                            DropdownMenuItem(
                              value: cur,
                              child: Text(
                                '${cur.flag} ${cur.code}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _from = v);
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Поменять местами',
                      onPressed: () => setState(() {
                        final tmp = _from;
                        _from = _to;
                        _to = tmp;
                      }),
                      icon: const Icon(Icons.swap_horiz_rounded),
                    ),
                    Expanded(
                      child: DropdownButtonFormField<AppCurrency>(
                        initialValue: _to,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'В'),
                        items: [
                          for (final cur in AppCurrency.values)
                            DropdownMenuItem(
                              value: cur,
                              child: Text(
                                '${cur.flag} ${cur.code}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _to = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          AppFormatters.money(result, _to, forceDecimals: true),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: c.primary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Text(
                        '1 ${_from.code} = ${AppFormatters.rate(rates.crossRate(_from, _to))} ${_to.code}',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Ручная правка курса (к RUB)',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                for (final cur in AppCurrency.values.where(
                  (x) => x != AppCurrency.rub,
                ))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${cur.flag} ${cur.code} · ${cur.nameRu}',
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: rates.isManual(cur)
                        ? Text(
                            'Задан вручную',
                            style: TextStyle(fontSize: 11.5, color: c.gold),
                          )
                        : null,
                    trailing: TextButton.icon(
                      onPressed: () => _editManualRate(cur),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: Text(
                        '${AppFormatters.rate(rates.rateFor(cur))} ₽',
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EditRateDialog extends StatefulWidget {
  const _EditRateDialog({required this.controller, required this.currency});

  final AppController controller;
  final AppCurrency currency;

  @override
  State<_EditRateDialog> createState() => _EditRateDialogState();
}

class _EditRateDialogState extends State<_EditRateDialog> {
  late final TextEditingController _ctrl;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final raw = widget.controller.rates.rateFor(widget.currency);
    final formatted = raw
        .toStringAsFixed(6)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '')
        .replaceAll('.', ',');
    _ctrl = TextEditingController(text: formatted);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final val = AppFormatters.parseAmount(_ctrl.text);
    if (val == null || !val.isFinite || val <= 0) {
      setState(() => _error = 'Введите положительный курс.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.setManualRate(widget.currency, val);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Не удалось сохранить курс.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.currency;
    return AlertDialog(
      title: Text('Курс ${cur.code} к RUB'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Сколько ₽ за 1 ${cur.code}'),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: context.ritm.danger, fontSize: 12.5),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Сохранить'),
        ),
      ],
    );
  }
}
