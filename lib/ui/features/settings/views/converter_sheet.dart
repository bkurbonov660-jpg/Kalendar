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
  String? _bannerMessage;
  bool _bannerIsError = false;
  final Set<AppCurrency> _clearing = {};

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

  Future<void> _refreshRates() async {
    if (widget.controller.isRefreshingRates) return;
    setState(() {
      _bannerMessage = null;
      _bannerIsError = false;
    });
    final err = await widget.controller.refreshRates(
      userInitiated: true,
      emitSuccessStatus: false,
    );
    if (!mounted) return;
    setState(() {
      if (err != null) {
        _bannerMessage = err;
        _bannerIsError = true;
      } else {
        _bannerMessage = 'Курсы валют обновлены';
        _bannerIsError = false;
      }
    });
  }

  Future<void> _clearManualRate(AppCurrency cur) async {
    if (_clearing.contains(cur)) return;
    setState(() {
      _clearing.add(cur);
      _bannerMessage = null;
      _bannerIsError = false;
    });
    try {
      await widget.controller.clearManualRate(cur);
      if (!mounted) return;
      setState(() {
        _bannerMessage = 'Ручной курс ${cur.code} сброшен';
        _bannerIsError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _bannerMessage = 'Не удалось сбросить ручной курс ${cur.code}.';
        _bannerIsError = true;
      });
    } finally {
      if (mounted) {
        setState(() => _clearing.remove(cur));
      }
    }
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
                          : _refreshRates,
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
                if (_bannerMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _bannerIsError
                          ? c.dangerContainer
                          : c.tealContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _bannerIsError
                              ? Icons.error_outline_rounded
                              : Icons.check_circle_outline_rounded,
                          size: 18,
                          color: _bannerIsError ? c.danger : c.teal,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _bannerMessage!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: _bannerIsError ? c.danger : c.teal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (rates.isManual(cur))
                          IconButton(
                            tooltip: 'Сбросить ручной курс',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: _clearing.contains(cur)
                                ? null
                                : () => _clearManualRate(cur),
                            icon: _clearing.contains(cur)
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    Icons.restart_alt_rounded,
                                    size: 18,
                                    color: c.gold,
                                  ),
                          ),
                        TextButton.icon(
                          onPressed: () => _editManualRate(cur),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: Text(
                            '${AppFormatters.rate(rates.rateFor(cur))} ₽',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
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
        .toStringAsFixed(8)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
    _ctrl = TextEditingController(text: formatted);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final val = AppFormatters.parsePlainDecimal(_ctrl.text);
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
            enabled: !_busy,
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
