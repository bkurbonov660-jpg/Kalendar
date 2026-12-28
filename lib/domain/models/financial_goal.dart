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

  double get remainingAmount {
    if (!targetAmount.isFinite || !savedAmount.isFinite) return 0.0;
    return math.max(0.0, targetAmount - savedAmount);
  }

  double get progress {
    if (!targetAmount.isFinite || !savedAmount.isFinite || targetAmount <= 0) {
      return 0.0;
    }
    return (savedAmount / targetAmount).clamp(0.0, 1.0);
  }

  bool get isCompleted =>
      targetAmount.isFinite &&
      savedAmount.isFinite &&
      targetAmount > 0 &&
      savedAmount >= targetAmount;

  int daysLeft({DateTime? from}) {
    final ref = (from ?? DateTime.now()).toLocal();
    final localDeadline = deadline.toLocal();
    final today = DateTime.utc(ref.year, ref.month, ref.day);
    final end = DateTime.utc(
      localDeadline.year,
      localDeadline.month,
      localDeadline.day,
    );
    return math.max(1, end.difference(today).inDays);
  }

  bool isOverdue({DateTime? from}) {
    final ref = (from ?? DateTime.now()).toLocal();
    final localDeadline = deadline.toLocal();
    final today = DateTime.utc(ref.year, ref.month, ref.day);
    final end = DateTime.utc(
      localDeadline.year,
      localDeadline.month,
      localDeadline.day,
    );
    return end.isBefore(today);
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

  static double _toNonNegFinite(dynamic raw) {
    final v = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
    if (v == null || !v.isFinite || v < 0) return 0.0;
    return v;
  }

  static bool _toBool(dynamic raw) =>
      raw == true || raw == 1 || raw == '1' || raw == 'true';

  factory FinancialGoal.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    final id = rawId == null ? '' : rawId.toString().trim();
    if (id.isEmpty) {
      throw const FormatException('У цели отсутствует идентификатор.');
    }
    final rawShare = map['share_percent'];
    final share = rawShare is num
        ? (rawShare.isFinite ? rawShare.toInt() : 0)
        : (int.tryParse(rawShare?.toString() ?? '') ?? 0);
    return FinancialGoal(
      id: id,
      title: (map['title'] ?? '').toString(),
      targetAmount: _toNonNegFinite(map['target_amount']),
      savedAmount: _toNonNegFinite(map['saved_amount']),
      currency: AppCurrency.fromCode(map['currency']?.toString()),
      deadline:
          DateTime.tryParse(map['deadline']?.toString() ?? '') ??
          DateTime.now().add(const Duration(days: 180)),
      isPrimary: _toBool(map['is_primary']),
      isEmergencyFund: _toBool(map['is_emergency_fund']),
      sharePercent: share.clamp(0, 100),
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
