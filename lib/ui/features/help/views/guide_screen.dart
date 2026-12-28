import 'package:material_ui/material_ui.dart';

import '../../../core/app_theme.dart';
import '../../../core/widgets/help_sheet.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    const steps = [
      (
        number: '1',
        title: 'Заполните график за 10 секунд',
        body:
            'Нажмите «Автографик» во вкладке «Календарь» или «График» на главном экране. Выберите цикл (2/2, День/Ночь/2 вых., 5/2, Сутки/3 или свой), период и ставку за смену.',
        topic: HelpTopic.shiftsAutoFill,
      ),
      (
        number: '2',
        title: 'Настройте шаблоны смен',
        body:
            'В «Ещё → Шаблоны смен» сохраните свои привычные ставки и время начала и окончания. При добавлении смены они появятся сверху как быстрые кнопки.',
        topic: null,
      ),
      (
        number: '3',
        title: 'Укажите расходы и налоговый режим',
        body:
            'Во вкладке «Деньги → Траты и налог» внесите жильё, еду и дорогу. Выберите 0%, 6% (НПД), 13% (НДФЛ) или свою ставку — Ritm посчитает чистый доход.',
        topic: HelpTopic.taxRegime,
      ),
      (
        number: '4',
        title: 'Поставьте цели и подушку',
        body:
            'Во вкладке «Деньги → Цели» укажите мечту и срок. Калькулятор «Что если?» покажет, на сколько дней раньше цель закроется при ускорении.',
        topic: HelpTopic.emergencyFund,
      ),
      (
        number: '5',
        title: 'Переключайте валюту в один тап',
        body:
            'Нажмите код валюты справа вверху на экране «Сегодня» или «Деньги» — все суммы пересчитаются по свежему курсу ЦБ РФ или open.er-api.com (8 валют).',
        topic: HelpTopic.currencyRates,
      ),
      (
        number: '6',
        title: 'Сохраняйте резервную копию',
        body:
            'Все данные хранятся только на вашем телефоне. В «Ещё → Экспорт в JSON (AES-256)» можно сохранить зашифрованный вашим паролем файл .ritm.json. Для восстановления выберите «Импорт из JSON», вставьте текст JSON из файла (при необходимости с паролем) — импорт заменит текущие данные в соответствующих разделах.',
        topic: null,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Инструкция')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(Icons.lightbulb_outline_rounded, color: c.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Быстрый старт занимает меньше минуты. Рядом с любым сложным показателем есть значок «?».',
                    style: TextStyle(fontSize: 14, color: c.textPrimary, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                for (int i = 0; i < steps.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.cardTint,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            steps[i].number,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: c.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      steps[i].title,
                                      style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                  ),
                                  if (steps[i].topic != null)
                                    InfoHelpButton(
                                      topic: steps[i].topic!,
                                      size: 18,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                steps[i].body,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < steps.length - 1)
                    Divider(height: 1, indent: 58, color: c.border),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
