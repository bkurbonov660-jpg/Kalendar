import 'package:material_ui/material_ui.dart';

import '../../../domain/models/app_settings.dart';
import '../app_controller.dart';
import '../app_theme.dart';

/// Opens a crisp, full-screen 3-step onboarding route (zero bottom-sheet clipping!).
Future<void> showOnboardingSheet(
  BuildContext context, {
  required AppController controller,
  required VoidCallback onComplete,
  required VoidCallback onQuickAutoFill,
  VoidCallback? onOpenCalendar,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _OnboardingScreen(
        controller: controller,
        onComplete: onComplete,
        onQuickAutoFill: onQuickAutoFill,
        onOpenCalendar: onOpenCalendar,
      ),
    ),
  );
}

class _OnboardingScreen extends StatefulWidget {
  const _OnboardingScreen({
    required this.controller,
    required this.onComplete,
    required this.onQuickAutoFill,
    this.onOpenCalendar,
  });

  final AppController controller;
  final VoidCallback onComplete;
  final VoidCallback onQuickAutoFill;
  final VoidCallback? onOpenCalendar;

  @override
  State<_OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<_OnboardingScreen> {
  final PageController _pageController = PageController();
  int _page = 0;
  bool _busy = false;
  late PayMode _selectedMode;

  @override
  void initState() {
    super.initState();
    _selectedMode = widget.controller.settings.payMode;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish({bool openPrimaryAction = false, bool skipped = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    var saved = true;
    try {
      if (_selectedMode != widget.controller.settings.payMode) {
        await widget.controller.setPayMode(_selectedMode);
      }
    } catch (_) {
      saved = false;
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось сохранить режим оплаты. Попробуйте ещё раз.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!saved || !mounted) return;
    Navigator.of(context).pop();
    widget.onComplete();
    if (openPrimaryAction) {
      if (_selectedMode == PayMode.monthly && widget.onOpenCalendar != null) {
        widget.onOpenCalendar!();
      } else {
        widget.onQuickAutoFill();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final isLast = _page == 2;

    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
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
                  Flexible(
                    child: Text(
                      'Ritm',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _busy ? null : () => _finish(skipped: true),
                    child: Text(
                      'Пропустить',
                      style: TextStyle(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),

            // Full-height flexible PageView — every slide scrolls safely if screen is short.
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _SlidePayMode(
                    selectedMode: _selectedMode,
                    onSelect: (m) => setState(() => _selectedMode = m),
                  ),
                  _SlideCloseShift(payMode: _selectedMode),
                  _SlideReady(payMode: _selectedMode),
                ],
              ),
            ),

            // Bottom indicator + navigation buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < 3; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _page == i ? 26 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _page == i ? c.primary : c.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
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
                        onPressed: _busy
                            ? null
                            : () => _finish(openPrimaryAction: true),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(
                          _selectedMode == PayMode.monthly
                              ? 'Открыть календарь'
                              : 'Заполнить график смен',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _finish(),
                        child: const Text('Начать работу'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlidePayMode extends StatelessWidget {
  const _SlidePayMode({required this.selectedMode, required this.onSelect});

  final PayMode selectedMode;
  final ValueChanged<PayMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              'Шаг 1 из 3',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Как вы получаете\nзарплату?',
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Выберите подходящий вариант — поменять можно в любой момент в «Ещё».',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          for (final mode in PayMode.values) ...[
            Material(
              color: selectedMode == mode ? c.primaryContainer : c.card,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => onSelect(mode),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: selectedMode == mode ? c.primary : c.border,
                      width: selectedMode == mode ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: selectedMode == mode ? c.card : c.cardTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          mode.icon,
                          color: selectedMode == mode
                              ? c.primary
                              : c.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mode.label,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              mode.description,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (selectedMode == mode)
                        Icon(Icons.check_circle_rounded, color: c.primary),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _SlideCloseShift extends StatelessWidget {
  const _SlideCloseShift({required this.payMode});
  final PayMode payMode;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final isMonthly = payMode == PayMode.monthly;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.goldContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              'Шаг 2 из 3',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.gold,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isMonthly
                ? 'Зарплата засчитывается\nпосле получения'
                : 'Деньги засчитываются\nпосле смены',
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 8),
          Text(
            isMonthly
                ? 'Пока зарплата не подтверждена — оклад виден как «Ожидается». Получили деньги? Нажмите «Получил».'
                : 'Пока смена не закрыта — сумма видна как «Ожидается». Отработали и уверены? Нажмите «Закрыть смену».',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          _InfoCard(
            icon: Icons.schedule_rounded,
            iconColor: c.teal,
            bg: c.tealContainer,
            title: '1. План (Ожидается)',
            subtitle: isMonthly
                ? 'Заранее видно ожидаемый оклад за месяц.'
                : 'Заранее видно, сколько вы заработаете по графику.',
          ),
          const SizedBox(height: 10),
          _InfoCard(
            icon: Icons.check_circle_outline_rounded,
            iconColor: c.gold,
            bg: c.goldContainer,
            title: isMonthly ? '2. Подтвердить зарплату' : '2. Закрыть смену',
            subtitle: isMonthly
                ? 'Нажмите «Получил» — сумму можно поправить перед сохранением.'
                : 'Подтвердите сумму — её можно поправить перед закрытием.',
          ),
          const SizedBox(height: 10),
          _InfoCard(
            icon: Icons.pie_chart_outline_rounded,
            iconColor: c.primary,
            bg: c.primaryContainer,
            title: '3. Всё само делится',
            subtitle: 'Деньги сразу распределяются на цель, подушку и расходы.',
          ),
        ],
      ),
    );
  }
}

class _SlideReady extends StatelessWidget {
  const _SlideReady({required this.payMode});
  final PayMode payMode;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final isMonthly = payMode == PayMode.monthly;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.tealContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              'Шаг 3 из 3',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.teal,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Всё понятно\nс первого экрана',
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Выбран режим: «${payMode.label}». Все 4 вкладки внизу подписаны простыми словами.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          _InfoCard(
            icon: Icons.bolt_rounded,
            iconColor: c.primary,
            bg: c.primaryContainer,
            title: 'Сегодня',
            subtitle: isMonthly
                ? 'Заработано, ожидаемый оклад и кнопка «Получил».'
                : 'Заработано, ожидается, ближайшая смена и кнопка «Закрыть».',
          ),
          const SizedBox(height: 10),
          _InfoCard(
            icon: Icons.calendar_month_rounded,
            iconColor: c.teal,
            bg: c.tealContainer,
            title: 'Календарь',
            subtitle: isMonthly
                ? 'Учёт рабочих дней, часов и выходных по месяцам.'
                : 'Автозаполнение циклов (2/2, 5/2, свой) и выбор дат.',
          ),
          const SizedBox(height: 10),
          _InfoCard(
            icon: Icons.insights_rounded,
            iconColor: c.gold,
            bg: c.goldContainer,
            title: 'Деньги',
            subtitle: 'Аналитика, цели, подушка, расходы и налоги.',
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.iconColor,
    required this.bg,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final Color bg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
