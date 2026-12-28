import 'package:material_ui/material_ui.dart';

import 'app_currency.dart';

enum ExpenseCategory {
  housing(id: 'housing', label: 'Жильё', icon: Icons.home_outlined),
  utilities(id: 'utilities', label: 'Связь и ЖКХ', icon: Icons.bolt_outlined),
  food(id: 'food', label: 'Еда', icon: Icons.restaurant_outlined),
  transport(id: 'transport', label: 'Дорога', icon: Icons.directions_bus_outlined),
  health(id: 'health', label: 'Здоровье', icon: Icons.favorite_border_rounded),
  family(id: 'family', label: 'Семья', icon: Icons.people_outline_rounded),
  leisure(id: 'leisure', label: 'Отдых', icon: Icons.local_cafe_outlined),
  other(id: 'other', label: 'Другое', icon: Icons.category_outlined);

  const ExpenseCategory({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;

  static ExpenseCategory fromId(String? id) {
    for (final c in ExpenseCategory.values) {
      if (c.id == id) return c;
    }
    return ExpenseCategory.other;
  }
}

/// Recurring monthly or one-time expense item.
class ExpenseItem {
  const ExpenseItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.currency,
    required this.category,
    required this.isRecurring,
    required this.date,
    this.isPaid = false,
  });

  final String id;
  final String title;
  final double amount;
  final AppCurrency currency;
  final ExpenseCategory category;
  final bool isRecurring;
  final DateTime date;
  final bool isPaid;

  ExpenseItem copyWith({
    String? id,
    String? title,
    double? amount,
    AppCurrency? currency,
    ExpenseCategory? category,
    bool? isRecurring,
    DateTime? date,
    bool? isPaid,
  }) => ExpenseItem(
    id: id ?? this.id,
    title: title ?? this.title,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    category: category ?? this.category,
    isRecurring: isRecurring ?? this.isRecurring,
    date: date ?? this.date,
    isPaid: isPaid ?? this.isPaid,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'amount': amount,
    'currency': currency.code,
    'category': category.id,
    'is_recurring': isRecurring ? 1 : 0,
    'date': date.toIso8601String(),
    'is_paid': isPaid ? 1 : 0,
  };

  static double _toNonNegFinite(dynamic raw) {
    final v = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
    if (v == null || !v.isFinite || v < 0) return 0.0;
    return v;
  }

  static bool _toBool(dynamic raw) =>
      raw == true || raw == 1 || raw == '1' || raw == 'true';

  factory ExpenseItem.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    final id = rawId == null ? '' : rawId.toString().trim();
    if (id.isEmpty) {
      throw const FormatException('У расхода отсутствует идентификатор.');
    }
    final isRecurring = _toBool(map['is_recurring']);
    final rawDate = map['date']?.toString().trim();
    final DateTime date;
    if (rawDate != null && rawDate.isNotEmpty) {
      final parsed = DateTime.tryParse(rawDate);
      if (parsed == null) {
        throw FormatException('Некорректная дата расхода: $rawDate');
      }
      date = parsed;
    } else if (isRecurring) {
      date = DateTime(2000, 1, 1);
    } else {
      throw const FormatException('У расхода отсутствует дата.');
    }
    return ExpenseItem(
      id: id,
      title: (map['title'] ?? '').toString(),
      amount: _toNonNegFinite(map['amount']),
      currency: AppCurrency.fromCode(map['currency']?.toString()),
      category: ExpenseCategory.fromId(map['category']?.toString()),
      isRecurring: isRecurring,
      date: date,
      isPaid: _toBool(map['is_paid']),
    );
  }
}
