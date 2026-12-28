import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../domain/models/app_currency.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/help_sheet.dart';
import '../../../core/widgets/onboarding_dialog.dart';
import '../../calendar/views/auto_fill_sheet.dart';
import '../../help/views/faq_screen.dart';
import '../../help/views/guide_screen.dart';
import '../../help/views/legal_screen.dart';
import 'converter_sheet.dart';
import 'templates_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});
  final AppController controller;

  Future<void> _exportBackup(BuildContext context) async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? err;

    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Зашифрованная копия'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Придумайте пароль (минимум 4 символа). Файл будет зашифрован по стандарту AES-256-GCM — без пароля его никто не откроет.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Пароль'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Повторите пароль'),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(
                  err!,
                  style: TextStyle(color: ctx.ritm.danger, fontSize: 12.5),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final p1 = passCtrl.text.trim();
                final p2 = confirmCtrl.text.trim();
                if (p1.length < 4) {
                  setState(() => err = 'Минимум 4 символа.');
                  return;
                }
                if (p1 != p2) {
                  setState(() => err = 'Пароли не совпадают.');
                  return;
                }
                Navigator.of(ctx).pop(p1);
              },
              child: const Text('Зашифровать и сохранить'),
            ),
          ],
        ),
      ),
    );
    passCtrl.dispose();
    confirmCtrl.dispose();
    if (password == null) return;

    final encrypted = await controller.exportBackupJson(password: password);
    await SharePlus.instance.share(
      ShareParams(
        text: encrypted,
        subject: 'Зашифрованная копия Ritm (AES-256)',
      ),
    );
  }

  void _importBackupDialog(BuildContext context) {
    final textCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var needsPassword = false;
    String? err;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Импорт резервной копии'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: textCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'Вставьте зашифрованную копию Ritm...',
                  ),
                  onChanged: (val) {
                    final enc = controller.isEncryptedBackup(val.trim());
                    if (enc != needsPassword) {
                      setState(() {
                        needsPassword = enc;
                        err = null;
                      });
                    }
                  },
                ),
                if (needsPassword) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Пароль от резервной копии',
                    ),
                  ),
                ],
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    err!,
                    style: TextStyle(color: ctx.ritm.danger, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () async {
                final raw = textCtrl.text.trim();
                if (raw.isEmpty) return;
                if (controller.isEncryptedBackup(raw) &&
                    passCtrl.text.trim().isEmpty) {
                  setState(() {
                    needsPassword = true;
                    err = 'Введите пароль для расшифровки.';
                  });
                  return;
                }
                try {
                  await controller.importBackupJson(
                    raw,
                    password: passCtrl.text.trim().isEmpty
                        ? null
                        : passCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } catch (e) {
                  setState(() {
                    err = e is FormatException
                        ? e.message
                        : 'Не удалось прочитать копию.';
                  });
                }
              },
              child: const Text('Восстановить'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmClearAll(BuildContext context) {
    final c = context.ritm;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить все данные?'),
        content: const Text(
          'Будут безвозвратно удалены все смены, цели, расходы, шаблоны и настройки на этом устройстве.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              await controller.clearAllData();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Удалить всё'),
          ),
        ],
      ),
    );
  }

  void _editAutoSplit(BuildContext context) {
    var mainPct = controller.settings.splitMainGoalPct.toDouble();
    var emgPct = controller.settings.splitEmergencyPct.toDouble();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.ritm.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final expPct = (100 - mainPct - emgPct).clamp(0, 100);
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              sheetBottomPadding(ctx, min: 20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Автораспределение дохода',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                    const InfoHelpButton(topic: HelpTopic.autoSplit),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Главная цель: ${mainPct.round()}%'),
                Slider(
                  value: mainPct,
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (v) => setState(() {
                    mainPct = v;
                    if (mainPct + emgPct > 100) emgPct = 100 - mainPct;
                  }),
                ),
                Text('Подушка: ${emgPct.round()}%'),
                Slider(
                  value: emgPct,
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (v) => setState(() {
                    emgPct = v;
                    if (mainPct + emgPct > 100) mainPct = 100 - emgPct;
                  }),
                ),
                Text(
                  'На жизнь / расходы: ${expPct.round()}%',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    await controller.updateSettings(
                      controller.settings.copyWith(
                        splitMainGoalPct: mainPct.round(),
                        splitEmergencyPct: emgPct.round(),
                        splitExpensesPct: expPct.round(),
                      ),
                      status: 'Правило обновлено',
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    final s = controller.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Ещё')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _SectionLabel('ВНЕШНИЙ ВИД И КАЛЕНДАРЬ'),
          _SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Тема', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          side: BorderSide.none,
                          backgroundColor: c.cardTint,
                          selectedBackgroundColor: c.primaryContainer,
                          selectedForegroundColor: c.primary,
                        ),
                        segments: const [
                          ButtonSegment(value: ThemeMode.dark, label: Text('Тёмная')),
                          ButtonSegment(value: ThemeMode.light, label: Text('Светлая')),
                          ButtonSegment(value: ThemeMode.system, label: Text('Система')),
                        ],
                        selected: {s.themeMode},
                        onSelectionChanged: (sel) =>
                            controller.setThemeMode(sel.first),
                      ),
                    ),
                  ],
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.calendar_today_rounded, c.teal, c.tealContainer),
                title: const Text('Первый день недели'),
                trailing: Text(
                  s.firstDayOfWeek == 1 ? 'Пн' : 'Вс',
                  style: TextStyle(color: c.primary, fontWeight: FontWeight.w700),
                ),
                onTap: () => controller.setFirstDayOfWeek(
                  s.firstDayOfWeek == 1 ? 7 : 1,
                ),
              ),
              _Div(c),
              SwitchListTile(
                secondary: _BadgeIcon(Icons.view_compact_alt_outlined, c.gold, c.goldContainer),
                title: const Text('Компактный календарь'),
                subtitle: const Text('Больше дат на экране'),
                value: s.compactCalendar,
                activeThumbColor: c.primary,
                onChanged: (v) => controller.updateSettings(
                  s.copyWith(compactCalendar: v),
                ),
              ),
              _Div(c),
              SwitchListTile(
                secondary: _BadgeIcon(Icons.payments_outlined, c.primary, c.primaryContainer),
                title: const Text('Суммы прямо в ячейках'),
                value: s.showIncomeInCells,
                activeThumbColor: c.primary,
                onChanged: (v) => controller.updateSettings(
                  s.copyWith(showIncomeInCells: v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _SectionLabel('СМЕНЫ И ФИНАНСЫ'),
          _SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Тип зарплаты',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<PayMode>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          side: BorderSide.none,
                          backgroundColor: c.cardTint,
                          selectedBackgroundColor: c.primaryContainer,
                          selectedForegroundColor: c.primary,
                        ),
                        segments: [
                          for (final m in PayMode.values)
                            ButtonSegment(
                              value: m,
                              label: Text(
                                m.shortLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        selected: {s.payMode},
                        onSelectionChanged: (sel) =>
                            controller.setPayMode(sel.first),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.payMode.description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.layers_outlined, c.primary, c.primaryContainer),
                title: const Text('Шаблоны смен'),
                subtitle: const Text('Привычные ставки и время'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TemplatesScreen(controller: controller),
                  ),
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.currency_exchange_rounded, c.teal, c.tealContainer),
                title: const Text('Валюты и конвертер'),
                subtitle: Text(
                  '${s.primaryCurrency.flag} ${s.primaryCurrency.code} · ${controller.rates.source}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showConverterSheet(context, controller: controller),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.pie_chart_outline_rounded, c.gold, c.goldContainer),
                title: const Text('Автораспределение'),
                subtitle: Text(
                  '${s.splitMainGoalPct}% цель · ${s.splitEmergencyPct}% подушка · ${s.splitExpensesPct}% жизнь',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _editAutoSplit(context),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.public_rounded, c.textSecondary, c.cardTint),
                title: const Text('Основная валюта ставок'),
                trailing: DropdownButton<AppCurrency>(
                  value: s.primaryCurrency,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final cur in AppCurrency.values)
                      DropdownMenuItem(value: cur, child: Text(cur.code)),
                  ],
                  onChanged: (v) {
                    if (v != null) controller.setPrimaryCurrency(v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _SectionLabel('ПОЛЯ РЕДАКТОРА СМЕН'),
          _SettingsCard(
            children: [
              SwitchListTile(
                title: const Text('Премия'),
                value: s.showBonusField,
                activeThumbColor: c.primary,
                onChanged: (v) =>
                    controller.updateSettings(s.copyWith(showBonusField: v)),
              ),
              _Div(c),
              SwitchListTile(
                title: const Text('Переработка'),
                value: s.showOvertimeField,
                activeThumbColor: c.primary,
                onChanged: (v) =>
                    controller.updateSettings(s.copyWith(showOvertimeField: v)),
              ),
              _Div(c),
              SwitchListTile(
                title: const Text('Штраф / вычет'),
                value: s.showPenaltyField,
                activeThumbColor: c.primary,
                onChanged: (v) =>
                    controller.updateSettings(s.copyWith(showPenaltyField: v)),
              ),
              _Div(c),
              SwitchListTile(
                title: const Text('Настроение после смены'),
                value: s.showMoodField,
                activeThumbColor: c.primary,
                onChanged: (v) =>
                    controller.updateSettings(s.copyWith(showMoodField: v)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _SectionLabel('НАПОМИНАНИЯ'),
          _SettingsCard(
            children: [
              SwitchListTile(
                secondary: _BadgeIcon(
                  Icons.notifications_none_rounded,
                  c.gold,
                  c.goldContainer,
                ),
                title: const Text('Ежедневное напоминание'),
                subtitle: Text(
                  s.notificationsEnabled
                      ? 'Каждый день в ${AppFormatters.time(s.reminderHour, s.reminderMinute)}'
                      : 'Выключено',
                ),
                value: s.notificationsEnabled,
                activeThumbColor: c.primary,
                onChanged: controller.toggleNotifications,
              ),
              if (s.notificationsEnabled) ...[
                _Div(c),
                ListTile(
                  title: const Text('Время напоминания'),
                  trailing: Text(
                    AppFormatters.time(s.reminderHour, s.reminderMinute),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: c.primary,
                    ),
                  ),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: s.reminderHour,
                        minute: s.reminderMinute,
                      ),
                    );
                    if (picked != null) {
                      await controller.setReminderTime(picked.hour, picked.minute);
                    }
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          _SectionLabel('ОБУЧЕНИЕ И ДОКУМЕНТЫ'),
          _SettingsCard(
            children: [
              ListTile(
                leading: _BadgeIcon(Icons.play_circle_outline_rounded, c.gold, c.goldContainer),
                title: const Text('Пройти краткий тур'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showOnboardingSheet(
                  context,
                  onComplete: () => controller.setOnboardingDone(true),
                  onQuickAutoFill: () =>
                      showAutoFillSheet(context, controller: controller),
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.menu_book_rounded, c.primary, c.primaryContainer),
                title: const Text('Инструкция'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const GuideScreen()),
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.quiz_outlined, c.teal, c.tealContainer),
                title: const Text('Частые вопросы (FAQ)'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const FaqScreen()),
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.privacy_tip_outlined, c.textSecondary, c.cardTint),
                title: const Text('Политика конфиденциальности'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LegalScreen(type: LegalDocType.privacy),
                  ),
                ),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.description_outlined, c.textSecondary, c.cardTint),
                title: const Text('Пользовательское соглашение'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LegalScreen(type: LegalDocType.terms),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _SectionLabel('ДАННЫЕ И РЕЗЕРВНАЯ КОПИЯ'),
          _SettingsCard(
            children: [
              ListTile(
                leading: _BadgeIcon(Icons.enhanced_encryption_outlined, c.primary, c.primaryContainer),
                title: const Text('Экспорт в JSON (AES-256)'),
                subtitle: const Text('Защищено вашим паролем'),
                onTap: () => _exportBackup(context),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.download_rounded, c.teal, c.tealContainer),
                title: const Text('Импорт из JSON'),
                subtitle: const Text('Восстановить из резервной копии'),
                onTap: () => _importBackupDialog(context),
              ),
              _Div(c),
              ListTile(
                leading: _BadgeIcon(Icons.delete_forever_rounded, c.danger, c.dangerContainer),
                title: Text(
                  'Удалить все данные',
                  style: TextStyle(color: c.danger, fontWeight: FontWeight.w600),
                ),
                onTap: () => _confirmClearAll(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.ritm.card,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Div extends StatelessWidget {
  const _Div(this.c);
  final RitmColors c;

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, indent: 16, endIndent: 16, color: c.border);
}

class _BadgeIcon extends StatelessWidget {
  const _BadgeIcon(this.icon, this.fg, this.bg);
  final IconData icon;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 19, color: fg),
    );
  }
}
