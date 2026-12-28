import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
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

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    this.onNavigateTab,
  });

  final AppController controller;
  final ValueChanged<int>? onNavigateTab;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isExporting = false;
  bool _isChangingCurrency = false;

  AppController get controller => widget.controller;

  Future<void> _exportBackup(BuildContext tileContext) async {
    if (_isExporting) return;

    final renderObject = tileContext.findRenderObject();
    final box = renderObject is RenderBox && renderObject.hasSize
        ? renderObject
        : null;
    final rawOrigin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    final origin = rawOrigin != null && rawOrigin.width > 0 && rawOrigin.height > 0
        ? rawOrigin
        : null;

    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _ExportBackupDialog(),
    );
    if (password == null || !mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _isExporting = true);
    Directory? dir;
    var shareInvoked = false;
    try {
      final encrypted = await controller.exportBackupJson(password: password);
      try {
        await for (final entry in Directory.systemTemp.list(followLinks: false)) {
          if (entry is Directory &&
              p.basename(entry.path).startsWith('ritm_backup_')) {
            try {
              await entry.delete(recursive: true);
            } catch (_) {}
          }
        }
      } catch (_) {}
      dir = await Directory.systemTemp.createTemp('ritm_backup_');
      final now = DateTime.now();
      final stamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final file = File(p.join(dir.path, 'ritm_backup_$stamp.ritm.json'));
      await file.writeAsString(encrypted, flush: true);

      shareInvoked = true;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Зашифрованная копия Ritm (AES-256)',
          sharePositionOrigin: origin,
        ),
      );
      if (result.status == ShareResultStatus.unavailable && mounted) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось открыть меню «Поделиться» на этом устройстве.',
            ),
          ),
        );
      }
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            e is FormatException
                ? e.message
                : 'Не удалось создать резервную копию.',
          ),
        ),
      );
    } finally {
      if (!shareInvoked && dir != null) {
        try {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        } catch (_) {}
      }
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _importBackupDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => _ImportBackupDialog(controller: controller),
    );
  }

  void _confirmClearAll(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => _ConfirmClearAllDialog(controller: controller),
    );
  }

  void _editAutoSplit(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.ritm.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AutoSplitSheet(controller: controller),
    );
  }

  Future<void> _changePrimaryCurrency(
    BuildContext context,
    AppCurrency nextCur,
  ) async {
    if (_isChangingCurrency) return;
    final current = controller.settings.primaryCurrency;
    if (nextCur == current) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final action = await showDialog<String>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text('Сменить валюту на ${nextCur.code}?'),
        content: Text(
          'Валюта смен, шаблонов и ставок изменится с ${current.code} на ${nextCur.code}. '
          'Цели и расходы сохранят свои собственные валюты.\n\n'
          'При выборе «Оставить числа как есть» числа в сменах, шаблонах и ставках '
          'не пересчитаются, а будут просто перемаркированы в ${nextCur.code}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop('keep'),
            child: const Text('Оставить числа как есть'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dlgCtx).pop('convert'),
            child: const Text('Пересчитать суммы по курсу'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    setState(() => _isChangingCurrency = true);
    try {
      await controller.setPrimaryCurrency(
        nextCur,
        convertExisting: action == 'convert',
      );
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Не удалось сменить основную валюту.')),
      );
    } finally {
      if (mounted) setState(() => _isChangingCurrency = false);
    }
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
                  onChanged: _isChangingCurrency
                      ? null
                      : (v) {
                          if (v != null) _changePrimaryCurrency(context, v);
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
                      builder: (ctx, child) => MediaQuery(
                        data: MediaQuery.of(ctx).copyWith(
                          alwaysUse24HourFormat: true,
                        ),
                        child: child!,
                      ),
                    );
                    if (picked != null && context.mounted) {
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
                  controller: controller,
                  onComplete: () => controller.setOnboardingDone(true),
                  onQuickAutoFill: () =>
                      showAutoFillSheet(context, controller: controller),
                  onOpenCalendar: () => widget.onNavigateTab?.call(1),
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
              Builder(
                builder: (tileCtx) => ListTile(
                  leading: _BadgeIcon(
                    Icons.enhanced_encryption_outlined,
                    c.primary,
                    c.primaryContainer,
                  ),
                  title: const Text('Экспорт в JSON (AES-256)'),
                  subtitle: Text(
                    _isExporting
                        ? 'Шифрование резервной копии…'
                        : 'Защищено вашим паролем',
                  ),
                  trailing: _isExporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _isExporting ? null : () => _exportBackup(tileCtx),
                ),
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

class _ExportBackupDialog extends StatefulWidget {
  const _ExportBackupDialog();

  @override
  State<_ExportBackupDialog> createState() => _ExportBackupDialogState();
}

class _ExportBackupDialogState extends State<_ExportBackupDialog> {
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _obscure = true;
  String? _err;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final p1 = _passCtrl.text;
    final p2 = _confirmCtrl.text;
    if (p1.trim().isEmpty) {
      setState(() => _err = 'Пароль не может состоять только из пробелов.');
      return;
    }
    if (p1.length < 6) {
      setState(() => _err = 'Минимум 6 символов.');
      return;
    }
    if (p1 != p2) {
      setState(() => _err = 'Пароли не совпадают.');
      return;
    }
    Navigator.of(context).pop(p1);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Зашифрованная копия'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Придумайте пароль (минимум 6 символов). Файл .ritm.json будет зашифрован по стандарту AES-256-GCM (PBKDF2-HMAC-SHA256) — без пароля его никто не откроет.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Пароль',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Показать пароль' : 'Скрыть пароль',
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onChanged: (_) {
                if (_err != null) setState(() => _err = null);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscure,
              decoration: const InputDecoration(labelText: 'Повторите пароль'),
              onChanged: (_) {
                if (_err != null) setState(() => _err = null);
              },
            ),
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(
                _err!,
                style: TextStyle(color: context.ritm.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Зашифровать и сохранить'),
        ),
      ],
    );
  }
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog({required this.controller});
  final AppController controller;

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  static final RegExp _encFormatPattern = RegExp(
    r'"format"\s*:\s*"ritm-backup-enc"',
  );

  final TextEditingController _textCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  bool _needsPassword = false;
  bool _obscure = true;
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _textCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final raw = _textCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _err = 'Вставьте содержимое резервной копии.');
      return;
    }
    final isEnc = widget.controller.isEncryptedBackup(raw);
    if (isEnc && _passCtrl.text.isEmpty) {
      setState(() {
        _needsPassword = true;
        _err = 'Введите пароль для расшифровки.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.controller.importBackupJson(
        raw,
        password: isEnc ? _passCtrl.text : null,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = e is FormatException
              ? e.message
              : 'Не удалось прочитать копию.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Импорт резервной копии'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Восстановление заменит текущие данные в разделах, присутствующих в копии.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.ritm.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _textCtrl,
              maxLines: 5,
              enabled: !_busy,
              decoration: const InputDecoration(
                hintText: 'Вставьте зашифрованную копию Ritm...',
              ),
              onChanged: (val) {
                final enc = _encFormatPattern.hasMatch(val);
                if (enc != _needsPassword || _err != null) {
                  setState(() {
                    _needsPassword = enc;
                    _err = null;
                  });
                }
              },
            ),
            if (_needsPassword) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _passCtrl,
                obscureText: _obscure,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: 'Пароль от резервной копии',
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Показать пароль' : 'Скрыть пароль',
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                onChanged: (_) {
                  if (_err != null) setState(() => _err = null);
                },
              ),
            ],
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(
                _err!,
                style: TextStyle(color: context.ritm.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Восстановить'),
        ),
      ],
    );
  }
}

class _ConfirmClearAllDialog extends StatefulWidget {
  const _ConfirmClearAllDialog({required this.controller});
  final AppController controller;

  @override
  State<_ConfirmClearAllDialog> createState() => _ConfirmClearAllDialogState();
}

class _ConfirmClearAllDialogState extends State<_ConfirmClearAllDialog> {
  bool _busy = false;

  Future<void> _clear() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.controller.clearAllData();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return AlertDialog(
      title: const Text('Удалить все данные?'),
      content: const Text(
        'Будут безвозвратно удалены все смены, цели, расходы, шаблоны, курсы и настройки на этом устройстве.',
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: c.danger,
            foregroundColor: c.onDanger,
          ),
          onPressed: _busy ? null : _clear,
          child: _busy
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.onDanger,
                  ),
                )
              : const Text('Удалить всё'),
        ),
      ],
    );
  }
}

class _AutoSplitSheet extends StatefulWidget {
  const _AutoSplitSheet({required this.controller});
  final AppController controller;

  @override
  State<_AutoSplitSheet> createState() => _AutoSplitSheetState();
}

class _AutoSplitSheetState extends State<_AutoSplitSheet> {
  late double _mainPct;
  late double _emgPct;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mainPct = widget.controller.settings.splitMainGoalPct.clamp(0, 100).toDouble();
    _emgPct = widget.controller.settings.splitEmergencyPct
        .clamp(0, 100 - _mainPct.round())
        .toDouble();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final mainRounded = _mainPct.round().clamp(0, 100);
    final emgRounded = _emgPct.round().clamp(0, 100 - mainRounded);
    final expRounded = (100 - mainRounded - emgRounded).clamp(0, 100);
    try {
      await widget.controller.updateSettings(
        widget.controller.settings.copyWith(
          splitMainGoalPct: mainRounded,
          splitEmergencyPct: emgRounded,
          splitExpensesPct: expRounded,
        ),
        status: 'Правило обновлено',
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Не удалось сохранить правило. Попробуйте ещё раз.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final expPct = (100 - _mainPct - _emgPct).clamp(0, 100);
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
                    'Автораспределение дохода',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const InfoHelpButton(topic: HelpTopic.autoSplit),
              ],
            ),
            const SizedBox(height: 12),
            Text('Главная цель: ${_mainPct.round()}%'),
            Slider(
              value: _mainPct,
              min: 0,
              max: 100,
              divisions: 20,
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                      _mainPct = v.clamp(0.0, 100.0);
                      if (_mainPct + _emgPct > 100) _emgPct = 100 - _mainPct;
                      _error = null;
                    }),
            ),
            Text('Подушка: ${_emgPct.round()}%'),
            Slider(
              value: _emgPct,
              min: 0,
              max: 100,
              divisions: 20,
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                      _emgPct = v.clamp(0.0, 100.0);
                      if (_mainPct + _emgPct > 100) _mainPct = 100 - _emgPct;
                      _error = null;
                    }),
            ),
            Text(
              'На жизнь / расходы: ${expPct.round()}%',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: context.ritm.danger, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }
}
