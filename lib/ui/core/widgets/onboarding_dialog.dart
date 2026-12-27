import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Crisp, zero-clutter 3-slide interactive onboarding sheet so any new user
/// immediately understands what Ritm does and where every tool lives.
Future<void> showOnboardingSheet(
  BuildContext context, {
  required VoidCallback onComplete,
  required VoidCallback onQuickAutoFill,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: context.ritm.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => _OnboardingContent(
      onComplete: () {
        Navigator.of(ctx).pop();
        onComplete();
      },
      onQuickAutoFill: () {
        Navigator.of(ctx).pop();
        onComplete();
        onQuickAutoFill();
      },
    ),
  );
}

class _OnboardingContent extends StatefulWidget {
  const _OnboardingContent({
    required this.onComplete,
    required this.onQuickAutoFill,
  });

  final VoidCallback onComplete;
  final VoidCallback onQuickAutoFill;

  @override
  State<_OnboardingContent> createState() => _OnboardingContentState();
}

class _OnboardingContentState extends State<_OnboardingContent> {
  final PageController _pageController = PageController();
  int _page = 0;

  static const _slides = [
    (
      badge: 'Шаг 1 из 3',
      title: 'График смен за 10 секунд',
      body:
          'Заполняйте календарь циклами (2/2, День/Ночь, 5/2, Сутки/3) сразу со ставкой и временем — без ручного ввода каждого дня.',
      points: [
        ('День, ночь, сутки, выходной', Icons.calendar_month_rounded),
        ('Таймер до следующей смены', Icons.timer_outlined),
        ('Массовый выбор нескольких дат', Icons.checklist_rounded),
      ],
      accent: 'teal',
    ),
    (
      badge: 'Шаг 2 из 3',
      title: 'Видно реальный доход и налог',
      body:
          'Считаем оклад, премии, переработки, штрафы и прогноз на месяц. Внутри — налоговый калькулятор (0%, 6%, 13% или свой %).',
      points: [
        ('Графики дохода и переработок', Icons.show_chart_rounded),
        ('Автопрогноз до конца месяца', Icons.trending_up_rounded),
        ('Экспорт налогового отчёта', Icons.ios_share_rounded),
      ],
      accent: 'primary',
    ),
    (
      badge: 'Шаг 3 из 3',
      title: 'Цели, траты и полная приватность',
      body:
          'Ставьте цели, копите подушку безопасности и ведите регулярные траты. Все данные хранятся только на вашем телефоне — без серверов и рекламы.',
      points: [
        ('Финансовые цели и «Что если?»', Icons.flag_rounded),
        ('8 валют с живыми курсами ЦБ РФ', Icons.currency_exchange_rounded),
        ('Бэкап в JSON в любой момент', Icons.backup_outlined),
      ],
      accent: 'gold',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final isLast = _page == _slides.length - 1;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        sheetBottomPadding(context, min: 20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: c.border,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/ritm_icon.png',
                  width: 26,
                  height: 26,
                ),
              ),
              const SizedBox(width: 8),
              Text('Знакомство с Ritm', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              TextButton(
                onPressed: widget.onComplete,
                child: Text(
                  'Пропустить',
                  style: TextStyle(color: c.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 310,
            child: PageView.builder(
              controller: _pageController,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, index) {
                final s = _slides[index];
                final tintBg = switch (s.accent) {
                  'teal' => c.tealContainer,
                  'gold' => c.goldContainer,
                  _ => c.primaryContainer,
                };
                final tintFg = switch (s.accent) {
                  'teal' => c.teal,
                  'gold' => c.gold,
                  _ => c.primary,
                };

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tintBg,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        s.badge,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tintFg,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.title,
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(s.body, style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 18),
                    for (final item in s.points) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: c.cardTint,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(item.$2, size: 19, color: tintFg),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.$1,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < _slides.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _page == i ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _page == i ? c.primary : c.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (!isLast)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => _pageController.nextPage(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                ),
                child: const Text('Дальше'),
              ),
            )
          else ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: widget.onQuickAutoFill,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: const Text('Заполнить график смен'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: widget.onComplete,
                child: const Text('Осмотреться самостоятельно'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
