import 'package:material_ui/material_ui.dart';

import '../../../core/app_controller.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/currency_picker_button.dart';
import 'analytics_tab.dart';
import 'expenses_tab.dart';
import 'goals_tab.dart';

class MoneyScreen extends StatefulWidget {
  const MoneyScreen({super.key, required this.controller, this.initialTab = 0});

  final AppController controller;
  final int initialTab;

  @override
  State<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends State<MoneyScreen> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);
  }

  @override
  void didUpdateWidget(covariant MoneyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      _tabIndex = widget.initialTab.clamp(0, 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ritm;
    const labels = ['Обзор', 'Цели', 'Траты и налог'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Деньги'),
        actions: [
          CurrencyPickerButton(controller: widget.controller),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: c.cardTint,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  for (int i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: _tabIndex == i,
                        label: labels[i],
                        child: Material(
                          color: _tabIndex == i ? c.card : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              FocusScope.of(context).unfocus();
                              if (_tabIndex != i) {
                                setState(() => _tabIndex = i);
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 9,
                                horizontal: 4,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  labels[i],
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: _tabIndex == i
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: _tabIndex == i
                                        ? c.textPrimary
                                        : c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                AnalyticsTab(controller: widget.controller),
                GoalsTab(controller: widget.controller),
                ExpensesTab(controller: widget.controller),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
