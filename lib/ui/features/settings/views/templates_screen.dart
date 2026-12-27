import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/shift.dart';
import '../../../../domain/models/shift_template.dart';
import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key, required this.controller});
  final AppController controller;

  void _openEditor(BuildContext context, {ShiftTemplate? initial}) {
    final nameCtrl = TextEditingController(text: initial?.name ?? '');
    final payCtrl = TextEditingController(
      text: initial != null && initial.defaultIncome > 0
          ? initial.defaultIncome.round().toString()
          : '',
    );
    var type = initial?.type ?? ShiftType.day;
    var start = initial?.startTime ?? type.defaultStart;
    var end = initial?.endTime ?? type.defaultEnd;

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
        builder: (ctx, setState) => Padding(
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
              Text(
                initial == null ? 'Новый шаблон' : 'Изменить шаблон',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Название',
                  hintText: 'Например, Склад день',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ShiftType>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Тип смены'),
                items: [
                  for (final t in ShiftType.values)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    type = v;
                    start = v.defaultStart;
                    end = v.defaultEnd;
                  });
                },
              ),
              if (type.isWorking) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: payCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText:
                        'Ставка по умолчанию (${controller.settings.primaryCurrency.symbol})',
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  final tpl = ShiftTemplate(
                    id: initial?.id ??
                        'tpl_${DateTime.now().millisecondsSinceEpoch}',
                    name: name,
                    type: type,
                    startTime: start,
                    endTime: end,
                    defaultIncome: AppFormatters.parseAmount(payCtrl.text) ?? 0,
                  );
                  await controller.saveTemplate(tpl);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Сохранить шаблон'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final templates = controller.templates;
        final cur = controller.settings.primaryCurrency;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Шаблоны смен'),
            actions: [
              IconButton(
                tooltip: 'Добавить шаблон',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openEditor(context),
              ),
            ],
          ),
          body: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            itemCount: templates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final tpl = templates[index];
              return Container(
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ListTile(
                  leading: Icon(tpl.type.icon, color: c.primary),
                  title: Text(tpl.name),
                  subtitle: Text(
                    tpl.type.isWorking
                        ? '${tpl.type.label} · ${tpl.startTime}–${tpl.endTime}'
                            '${tpl.defaultIncome > 0 ? ' · ${AppFormatters.money(tpl.defaultIncome, cur)}' : ''}'
                        : 'Выходной день',
                  ),
                  trailing: IconButton(
                    icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                    onPressed: () => controller.deleteTemplate(tpl.id),
                  ),
                  onTap: () => _openEditor(context, initial: tpl),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
