import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Concise, plain-language contextual help topics for `?` buttons across Ritm.
enum HelpTopic {
  shiftsAutoFill(
    title: 'Автозаполнение графика',
    summary:
        'Не нужно нажимать на каждый день вручную. Выберите период, цикл (например, 2/2 или День/Ночь/2 вых.) и ставку за смену — Ritm сам заполнит календарь и сразу посчитает прогноз дохода.',
    formula: '2/2 · День/Ночь/2 вых. · 5/2 · 3/3 · Сутки/3 · Свой цикл',
    example:
        'Если вы работаете 2/2 по 4 500 ₽ за смену, выберите 1–31 число — приложение сразу покажет ~15–16 смен и ~72 000 ₽ за месяц.',
    tip: 'Создайте шаблоны смен в «Ещё → Шаблоны смен», чтобы менять ставку за 1 секунду.',
  ),
  requiredIncome(
    title: 'Как считается план дохода',
    summary:
        'Ritm складывает все ваши ежемесячные расходы, взнос на цели и подушку (если включена), а затем пересчитывает сумму до вычета налога.',
    formula: '(Цели + Подушка + Расходы) ÷ (1 − ставка налога)',
    example:
        'Если на руки нужно 80 000 ₽ при НДФЛ 13%, то до налога требуется 80 000 ÷ 0,87 ≈ 91 954 ₽ в месяц.',
    tip: 'Если вы указываете ставки за смены уже чистыми на руки — выберите режим «Без налога (0%)».',
  ),
  emergencyFund(
    title: 'Зачем нужна подушка безопасности',
    summary:
        'Резерв «на чёрный день» защищает ваши основные цели. При внезапной трате или пропуске смен не придётся брать кредит.',
    formula: 'Рекомендуемый запас = 3–6 × регулярные расходы/мес.',
    example:
        'При расходах 40 000 ₽/мес. подушка на 3 месяца — это 120 000 ₽.',
    tip: 'Во вкладке «Деньги → Цели» можно включить или выключить подушку из общего плана.',
  ),
  taxRegime(
    title: 'Налоговый калькулятор',
    summary:
        'Показывает, сколько налогов вы заплатите за выбранный месяц, квартал или год от заработка за смены.',
    formula: 'Налог = Доход × Ставка · Чистыми = Доход − Налог',
    example:
        'При доходе 90 000 ₽ и ставке НПД 6% налог составит 5 400 ₽, а на руки останется 84 600 ₽.',
    tip: 'Нажмите «Поделиться отчётом», чтобы сохранить или отправить расчёт.',
  ),
  autoSplit(
    title: 'Автораспределение дохода',
    summary:
        'Помогает сразу раскладывать полученную зарплату или смену по правилу 50 / 20 / 30: на главную цель, в подушку и на жизнь.',
    formula: 'По умолчанию: 50% цель · 20% подушка · 30% расходы',
    example:
        'Из 50 000 ₽: 25 000 ₽ уйдут в цель, 10 000 ₽ — в подушку, 15 000 ₽ останутся на текущие траты.',
    tip: 'Проценты меняются в «Ещё → Автораспределение».',
  ),
  currencyRates(
    title: 'Мультивалютность и курсы',
    summary:
        'Поддерживаются RUB, TJS, UZS, KZT, USD, EUR, KRW и CNY. Курсы загружаются из открытых источников ЦБ РФ и open.er-api.com и кэшируются на 24 часа.',
    formula: 'ЦБ РФ (daily_json) → резерв open.er-api.com → ручная правка',
    example:
        'Переключите валюту кнопкой в правом верхнем углу — все доходы, смены и цели пересчитаются мгновенно.',
    tip: 'Курс любой валюты можно задать вручную в «Ещё → Валюты и конвертер».',
  );

  const HelpTopic({
    required this.title,
    required this.summary,
    required this.formula,
    required this.example,
    required this.tip,
  });

  final String title;
  final String summary;
  final String formula;
  final String example;
  final String tip;
}

class InfoHelpButton extends StatelessWidget {
  const InfoHelpButton({super.key, required this.topic, this.size = 18});

  final HelpTopic topic;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Пояснение: ${topic.title}',
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(
        Icons.help_outline_rounded,
        size: size,
        color: context.ritm.textSecondary,
      ),
      onPressed: () => showHelpTopicSheet(context, topic),
    );
  }
}

Future<void> showHelpTopicSheet(BuildContext context, HelpTopic topic) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.ritm.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final c = ctx.ritm;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: c.teal, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          topic.title,
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(topic.summary, style: Theme.of(ctx).textTheme.bodyLarge),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.cardTint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      topic.formula,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Пример: ${topic.example}',
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.goldContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Совет: ${topic.tip}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: c.gold,
                        height: 1.38,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              10,
              20,
              sheetBottomPadding(ctx, min: 20),
            ),
            child: FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Понятно'),
            ),
          ),
        ],
      );
    },
  );
}

Future<void> showQuickOverviewSheet(
  BuildContext context, {
  required VoidCallback onStartTour,
  required VoidCallback onOpenGuide,
  required VoidCallback onOpenFaq,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.ritm.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final c = ctx.ritm;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, sheetBottomPadding(ctx, min: 24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Подсказки и обучение',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Нажимайте значок «?» рядом с показателями, чтобы получить простое объяснение с примером.',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            Material(
              color: c.cardTint,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.play_circle_outline_rounded, color: c.gold),
                    title: const Text('Пройти краткий тур'),
                    subtitle: const Text('3 экрана — и всё понятно'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onStartTour();
                    },
                  ),
                  Divider(height: 1, indent: 56, color: c.border),
                  ListTile(
                    leading: Icon(Icons.menu_book_rounded, color: c.primary),
                    title: const Text('Инструкция по использованию'),
                    subtitle: const Text('Пошаговый старт за 1 минуту'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onOpenGuide();
                    },
                  ),
                  Divider(height: 1, indent: 56, color: c.border),
                  ListTile(
                    leading: Icon(Icons.quiz_outlined, color: c.teal),
                    title: const Text('Частые вопросы (FAQ)'),
                    subtitle: const Text('Ответы о сменах, налогах и валютах'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onOpenFaq();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Автографик ?'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    showHelpTopicSheet(context, HelpTopic.shiftsAutoFill);
                  },
                ),
                ActionChip(
                  label: const Text('Налоги ?'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    showHelpTopicSheet(context, HelpTopic.taxRegime);
                  },
                ),
                ActionChip(
                  label: const Text('50 / 20 / 30 ?'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    showHelpTopicSheet(context, HelpTopic.autoSplit);
                  },
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
