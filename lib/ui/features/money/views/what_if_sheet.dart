import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/calculators/finance_calculator.dart';
import '../../../../domain/models/financial_goal.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

/// Interactive "What if?" accelerator calculator adapted from PocketSpeed/Finora.
Future<void> showWhatIfSheet(
  BuildContext context, {
  required AppController controller,
  required FinancialGoal goal,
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
    builder: (ctx) => _WhatIfBody(controller: controller, goal: goal),
  );
}

class _WhatIfBody extends StatefulWidget {
  const _WhatIfBody({required this.controller, required this.goal});
  final AppController controller;
  final FinancialGoal goal;

  @override
  State<_WhatIfBody> createState() => _WhatIfBodyState();
}

class _WhatIfBodyState extends State<_WhatIfBody> {
  double _multiplier = 1.3;
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final ctrl = widget.controller;
    final goal = widget.goal;
    final cur = ctrl.activeCurrency;
    final remaining = ctrl.convertToActive(goal.remainingAmount, goal.currency);
    final req = FinanceCalculator.requiredForGoal(
      goal,
      displayCurrency: cur,
      rates: ctrl.rates,
    );
    final isDone = goal.isCompleted || remaining <= 0 || req.daily <= 0;
    final isOverdue = !isDone && goal.isOverdue();
    final currentDays = goal.daysLeft();
    final canAccelerate = !isDone && !isOverdue && currentDays > 1;
    final baseDaily = isDone ? 0.0 : req.daily;
    final newDaily = baseDaily * _multiplier;
    final newDays = isDone || newDaily <= 0
        ? 0
        : math.max(1, (remaining / newDaily).ceil());
    final savedDays = !canAccelerate ? 0 : math.max(0, currentDays - newDays);
    final now = DateTime.now();
    final newDeadline = DateTime(now.year, now.month, now.day + newDays);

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
              'Что если ускорить «${goal.title}»?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              isDone
                  ? 'Эта цель уже выполнена — ускорять её больше не нужно.'
                  : (isOverdue
                        ? 'Срок цели уже прошёл — обновите дату в редакторе цели.'
                        : (!canAccelerate
                              ? 'До срока остался 1 день — ускорить дату нельзя. Перенесите срок позже или пополните цель.'
                              : 'Подвиньте ползунок и посмотрите, на сколько дней раньше цель закроется.')),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.goldContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Text(
                    isDone
                        ? 'Цель достигнута!'
                        : (isOverdue
                              ? 'Срок цели прошёл'
                              : (savedDays > 0
                                    ? 'Быстрее на ${AppFormatters.daysRu(savedDays)}'
                                    : 'Текущий темп')),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: c.gold,
                    ),
                  ),
                  if (!isDone && !isOverdue) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${AppFormatters.money(canAccelerate ? newDaily : baseDaily, cur)}/день · готово ${AppFormatters.date(canAccelerate ? newDeadline : DateTime(now.year, now.month, now.day + currentDays))}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (canAccelerate) ...[
              const SizedBox(height: 12),
              Slider(
                value: _multiplier,
                min: 1.0,
                max: 2.5,
                divisions: 15,
                activeColor: c.goldBar,
                label: '${(_multiplier * 100).round()}%',
                onChanged: (v) => setState(() {
                  _multiplier = v;
                  _error = null;
                }),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '100% (как сейчас)',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '250% (рывок)',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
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
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy
                  ? null
                  : (!canAccelerate || savedDays <= 0
                      ? () => Navigator.of(context).pop()
                      : () async {
                          final nav = Navigator.of(context);
                          setState(() {
                            _busy = true;
                            _error = null;
                          });
                          try {
                            await ctrl.saveGoal(
                              goal.copyWith(deadline: newDeadline),
                            );
                            if (mounted) nav.pop();
                          } catch (_) {
                            if (mounted) {
                              setState(
                                () => _error =
                                    'Не удалось обновить дату цели. Попробуйте ещё раз.',
                              );
                            }
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        }),
              child: Text(
                !canAccelerate || savedDays <= 0
                    ? 'Закрыть'
                    : 'Применить новую дату',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
