import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/app_theme.dart';
import '../../core/widgets/onboarding_dialog.dart';
import '../calendar/views/auto_fill_sheet.dart';
import '../calendar/views/calendar_screen.dart';
import '../home/views/home_screen.dart';
import '../money/views/money_screen.dart';
import '../settings/views/settings_screen.dart';

/// Root 4-tab shell matching PocketSpeed/Finora's signature floating pill dock
/// on a solid canvas apron so lists never clip behind the navigation bar.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});
  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _onboardingPrompted = false;
  bool _celebrationShowing = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleEvents);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowOnboarding();
      _handleEvents();
    });
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleEvents);
      widget.controller.addListener(_handleEvents);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeShowOnboarding();
        _handleEvents();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleEvents);
    super.dispose();
  }

  void _maybeShowOnboarding() {
    if (_onboardingPrompted || !mounted) return;
    if (widget.controller.isLoading || widget.controller.startupError != null) {
      return;
    }
    if (!widget.controller.settings.onboardingDone &&
        !widget.controller.hasAnyData) {
      _onboardingPrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showOnboardingSheet(
          context,
          controller: widget.controller,
          onComplete: () => widget.controller.setOnboardingDone(true),
          onQuickAutoFill: () =>
              showAutoFillSheet(context, controller: widget.controller),
          onOpenCalendar: () => _navigateTab(1),
        );
      });
    }
  }

  void _maybeShowCelebration() {
    if (!mounted ||
        _celebrationShowing ||
        !widget.controller.hasPendingCelebration) {
      return;
    }
    final celebration = widget.controller.consumeCelebration();
    if (celebration == null) return;
    _celebrationShowing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dlgCtx) => AlertDialog(
            backgroundColor: dlgCtx.ritm.card,
            title: const Text('Отлично!'),
            content: Text(celebration),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dlgCtx).pop(),
                child: const Text('Дальше'),
              ),
            ],
          ),
        );
      } finally {
        _celebrationShowing = false;
        if (mounted && widget.controller.hasPendingCelebration) {
          _maybeShowCelebration();
        }
      }
    });
  }

  void _handleEvents() {
    if (!mounted) return;
    _maybeShowOnboarding();
    _maybeShowCelebration();

    final status = widget.controller.consumeStatusMessage();
    if (status.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(status)));
      });
    }
  }

  void _navigateTab(int next) {
    setState(() => _index = next.clamp(0, 3));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = context.ritm;
        if (widget.controller.isLoading) {
          return Scaffold(
            body: Center(child: CircularProgressIndicator(color: c.primary)),
          );
        }

        if (widget.controller.startupError != null) {
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 52, color: c.danger),
                    const SizedBox(height: 16),
                    Text(
                      'Не удалось открыть хранилище',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.controller.startupError!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () => widget.controller.initialize(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final pages = [
          HomeScreen(
            controller: widget.controller,
            onNavigateTab: _navigateTab,
          ),
          CalendarScreen(controller: widget.controller),
          MoneyScreen(controller: widget.controller),
          SettingsScreen(
            controller: widget.controller,
            onNavigateTab: _navigateTab,
          ),
        ];

        final isLight = Theme.of(context).brightness == Brightness.light;
        final dockActive = isLight ? const Color(0xFF39E5A5) : c.primary;
        final dockInactive = Colors.white.withValues(alpha: 0.65);

        return Scaffold(
          extendBody: false,
          body: IndexedStack(index: _index, children: pages),
          bottomNavigationBar: ColoredBox(
            color: c.canvas,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 58),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.dockBg,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: c.dockBorder, width: 1),
                  ),
                  child: Row(
                    children: [
                      _DockItem(
                        icon: Icons.bolt_rounded,
                        label: 'Сегодня',
                        selected: _index == 0,
                        activeColor: dockActive,
                        inactiveColor: dockInactive,
                        onTap: () => _navigateTab(0),
                      ),
                      _DockItem(
                        icon: Icons.calendar_month_rounded,
                        label: 'Календарь',
                        selected: _index == 1,
                        activeColor: dockActive,
                        inactiveColor: dockInactive,
                        onTap: () => _navigateTab(1),
                      ),
                      _DockItem(
                        icon: Icons.insights_rounded,
                        label: 'Деньги',
                        selected: _index == 2,
                        activeColor: dockActive,
                        inactiveColor: dockInactive,
                        onTap: () => _navigateTab(2),
                      ),
                      _DockItem(
                        icon: Icons.tune_rounded,
                        label: 'Ещё',
                        selected: _index == 3,
                        activeColor: dockActive,
                        inactiveColor: dockInactive,
                        onTap: () => _navigateTab(3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected
              ? activeColor.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: selected ? activeColor : inactiveColor,
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? activeColor : inactiveColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
