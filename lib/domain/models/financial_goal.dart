import 'dart:math' as math;

import 'app_currency.dart';

/// Financial goal (primary dream, secondary goal, or emergency cushion).
class FinancialGoal {
  const FinancialGoal({
    required this.id,
    required this.title,
    required this.targetAmount,
    required this.savedAmount,
    required this.currency,
    required this.deadline,
    this.isPrimary = false,
    this.isEmergencyFund = false,
    this.sharePercent = 0,
    required this.createdAt,
  });

  final String id;
  final String title;
  final double targetAmount;
  final double savedAmount;
  final AppCurrency currency;
  final DateTime deadline;
  final bool isPrimary;
  final bool isEmergencyFund;

  /// Optional % of completed shift income allocated to this goal in analytics.
  final int sharePercent;
  final DateTime createdAt;

  double get remainingAmount => math.max(0.0, targetAmount - savedAmount);

  double get progress {
    if (targetAmount <= 0) return 0.0;
    return (savedAmount / targetAmount).clamp(0.0, 1.0);
  }

  bool get isCompleted => targetAmount > 0 && savedAmount >= targetAmount;

  int daysLeft({DateTime? from}) {
    final ref = from ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final end = DateTime(deadline.year, deadline.month, deadline.day);
    return math.max(1, end.difference(today).inDays);
  }

  FinancialGoal copyWith({
    String? id,
    String? title,
    double? targetAmount,
    double? savedAmount,
    AppCurrency? currency,
    DateTime? deadline,
    bool? isPrimary,
    bool? isEmergencyFund,
    int? sharePercent,
    DateTime? createdAt,
  }) => FinancialGoal(
    id: id ?? this.id,
    title: title ?? this.title,
    targetAmount: targetAmount ?? this.targetAmount,
    savedAmount: savedAmount ?? this.savedAmount,
    currency: currency ?? this.currency,
    deadline: deadline ?? this.deadline,
    isPrimary: isPrimary ?? this.isPrimary,
    isEmergencyFund: isEmergencyFund ?? this.isEmergencyFund,
    sharePercent: sharePercent ?? this.sharePercent,
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'target_amount': targetAmount,
    'saved_amount': savedAmount,
    'currency': currency.code,
    'deadline': deadline.toIso8601String(),
    'is_primary': isPrimary ? 1 : 0,
    'is_emergency_fund': isEmergencyFund ? 1 : 0,
    'share_percent': sharePercent,
    'created_at': createdAt.toIso8601String(),
  };

  factory FinancialGoal.fromMap(Map<String, dynamic> map) => FinancialGoal(
    id: map['id'].toString(),
    title: (map['title'] ?? '').toString(),
    targetAmount: (map['target_amount'] as num?)?.toDouble() ?? 0.0,
    savedAmount: (map['saved_amount'] as num?)?.toDouble() ?? 0.0,
    currency: AppCurrency.fromCode(map['currency']?.toString()),
    deadline:
        DateTime.tryParse(map['deadline']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 180)),
    isPrimary: (map['is_primary'] ?? 0) == 1,
    isEmergencyFund: (map['is_emergency_fund'] ?? 0) == 1,
    sharePercent: (map['share_percent'] as num?)?.toInt() ?? 0,
    createdAt:
        DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
  );
}
