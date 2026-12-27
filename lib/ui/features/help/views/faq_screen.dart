import 'package:material_ui/material_ui.dart';

import '../../../core/app_theme.dart';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  static const _items = [
    (
      q: 'Нужен ли интернет для работы Ritm?',
      a: 'Нет. Смены, цели, расходы и расчёты полностью работают офлайн и хранятся в локальной базе SQLite на вашем устройстве. Интернет нужен только для обновления курсов валют.',
    ),
    (
      q: 'Как правильно считаются ночные смены и сутки?',
      a: 'Если смена начинается в 20:00 и заканчивается в 08:00, Ritm автоматически переносит окончание на следующий день (ровно 12 часов). Для типа «Сутки» считается 24 часа.',
    ),
    (
      q: 'Почему мои цели не задваиваются при редактировании смены?',
      a: 'В Ritm накопления в целях обновляются явно (через «Пополнить» или «Распределить доход»), а прогноз сроков по сменам считается динамически от последних 30 дней. Редактирование или удаление смены никогда не ломает баланс целей.',
    ),
    (
      q: 'Как изменить ставку за смену для всего месяца?',
      a: 'Откройте «Календарь → Автографик», укажите новую ставку и выберите нужный период. Либо зажмите любую дату для мультивыбора и назначьте ставку сразу нескольким дням.',
    ),
    (
      q: 'Можно ли перенести данные на другой телефон?',
      a: 'Да. Перейдите в «Ещё → Экспорт в JSON» и сохраните файл в заметки или мессенджер. На новом устройстве вставьте этот JSON через «Импорт из JSON».',
    ),
    (
      q: 'Откуда берутся курсы валют?',
      a: 'Основной источник — открытый фид ЦБ РФ (cbr-xml-daily.ru). Если он недоступен, используется open.er-api.com. Курсы кэшируются на 24 часа, а любую валюту можно поправить вручную.',
    ),
    (
      q: 'Приложение бесплатное и есть ли реклама?',
      a: 'Нет рекламы, подписок и скрытых трекеров. Ваши данные не отправляются на сторонние серверы.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Scaffold(
      appBar: AppBar(title: const Text('Частые вопросы')),
      body: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = _items[index];
          return Material(
            color: c.card,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                item.q,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(
                  item.a,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: c.textPrimary.withValues(alpha: 0.85),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
