import 'package:material_ui/material_ui.dart';

/// Shift categories with clean Russian labels and default start/end times.
enum ShiftType {
  day(
    id: 'day',
    label: 'День',
    shortLabel: 'Д',
    defaultStart: '08:00',
    defaultEnd: '20:00',
    icon: Icons.wb_sunny_outlined,
  ),
  night(
    id: 'night',
    label: 'Ночь',
    shortLabel: 'Н',
    defaultStart: '20:00',
    defaultEnd: '08:00',
    icon: Icons.nights_stay_outlined,
  ),
  fullDay(
    id: '24h',
    label: 'Сутки',
    shortLabel: '24',
    defaultStart: '08:00',
    defaultEnd: '08:00',
    icon: Icons.schedule_rounded,
  ),
  off(
    id: 'off',
    label: 'Выходной',
    shortLabel: 'В',
    defaultStart: '00:00',
    defaultEnd: '00:00',
    icon: Icons.weekend_outlined,
  );

  const ShiftType({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.defaultStart,
    required this.defaultEnd,
    required this.icon,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String defaultStart;
  final String defaultEnd;
  final IconData icon;

  bool get isWorking => this != ShiftType.off;

  static ShiftType fromId(String? id) {
    for (final t in ShiftType.values) {
      if (t.id == id) return t;
    }
    return ShiftType.day;
  }
}

enum ShiftMood {
  great(id: 'great', label: 'Отлично', icon: Icons.sentiment_very_satisfied_rounded),
  good(id: 'good', label: 'Хорошо', icon: Icons.sentiment_satisfied_rounded),
  tired(id: 'tired', label: 'Устал', icon: Icons.sentiment_dissatisfied_rounded),
  sick(id: 'sick', label: 'Тяжело', icon: Icons.sick_outlined);

  const ShiftMood({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;

  static ShiftMood? fromId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final m in ShiftMood.values) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// A single calendar day shift entry keyed by `YYYY-MM-DD`.
class Shift {
  const Shift({
    required this.dateKey,
    required this.type,
    this.income = 0,
    this.bonus = 0,
    this.overtime = 0,
    this.penalty = 0,
    this.startTime = '08:00',
    this.endTime = '20:00',
    this.note = '',
    this.mood,
    this.isConfirmed = false,
    this.confirmedAt,
    this.appliedSplitGoalId,
    this.appliedSplitGoalAmount = 0,
    this.appliedSplitEmergencyId,
    this.appliedSplitEmergencyAmount = 0,
  });

  final String dateKey;
  final ShiftType type;
  final double income;
  final double bonus;
  final double overtime;
  final double penalty;
  final String startTime;
  final String endTime;
  final String note;
  final ShiftMood? mood;

  /// True only after the user explicitly taps «Закрыть смену».
  /// Until then, [totalIncome] counts as planned/expected rather than earned.
  final bool isConfirmed;
  final DateTime? confirmedAt;

  /// Exact deposits applied when this shift was closed, enabling lossless reversal.
  final String? appliedSplitGoalId;
  final double appliedSplitGoalAmount;
  final String? appliedSplitEmergencyId;
  final double appliedSplitEmergencyAmount;

  bool get hasAppliedSplit =>
      (appliedSplitGoalId != null && appliedSplitGoalAmount > 0) ||
      (appliedSplitEmergencyId != null && appliedSplitEmergencyAmount > 0);

  double get totalIncome =>
      type == ShiftType.off ? 0.0 : (income + bonus + overtime - penalty);

  DateTime? get date => parseDateKey(dateKey);

  /// Accurate shift duration in hours, correctly handling overnight and 24h shifts.
  double get durationHours {
    if (type == ShiftType.off) return 0.0;
    if (type == ShiftType.fullDay) return 24.0;
    final startHm =
        _parseHourMinuteOrNull(startTime) ??
        _parseHourMinuteOrNull(type.defaultStart) ??
        (8, 0);
    final endHm =
        _parseHourMinuteOrNull(endTime) ??
        _parseHourMinuteOrNull(type.defaultEnd) ??
        (20, 0);
    final startMins = startHm.$1 * 60 + startHm.$2;
    var endMins = endHm.$1 * 60 + endHm.$2;
    if (startMins == 0 && endMins == 0) return 0.0;
    if (endMins <= startMins) {
      endMins += 24 * 60;
    }
    return (endMins - startMins) / 60.0;
  }

  /// Overtime hours beyond standard 12-hour shift threshold.
  double get overtimeHours {
    if (type == ShiftType.off) return 0.0;
    final dur = durationHours;
    return dur > 12.0 ? dur - 12.0 : 0.0;
  }

  DateTime? get startDateTime {
    final d = date;
    if (d == null || type == ShiftType.off) return null;
    final parts =
        _parseHourMinuteOrNull(startTime) ??
        _parseHourMinuteOrNull(type.defaultStart) ??
        (8, 0);
    return DateTime(d.year, d.month, d.day, parts.$1, parts.$2);
  }

  DateTime? get endDateTime {
    final d = date;
    if (d == null || type == ShiftType.off) return null;
    final startHm =
        _parseHourMinuteOrNull(startTime) ??
        _parseHourMinuteOrNull(type.defaultStart) ??
        (8, 0);
    if (type == ShiftType.fullDay) {
      return DateTime(d.year, d.month, d.day + 1, startHm.$1, startHm.$2);
    }
    final endHm =
        _parseHourMinuteOrNull(endTime) ??
        _parseHourMinuteOrNull(type.defaultEnd) ??
        (20, 0);
    final startMins = startHm.$1 * 60 + startHm.$2;
    final endMins = endHm.$1 * 60 + endHm.$2;
    if (startMins == 0 && endMins == 0) {
      return DateTime(d.year, d.month, d.day, startHm.$1, startHm.$2);
    }
    final dayOffset = endMins <= startMins ? 1 : 0;
    return DateTime(d.year, d.month, d.day + dayOffset, endHm.$1, endHm.$2);
  }

  bool isCompletedAt(DateTime now) {
    final end = endDateTime;
    if (end == null) return false;
    return now.isAfter(end);
  }

  bool isInProgressAt(DateTime now) {
    final start = startDateTime;
    final end = endDateTime;
    if (start == null || end == null) return false;
    return !now.isBefore(start) && now.isBefore(end);
  }

  Shift copyWith({
    String? dateKey,
    ShiftType? type,
    double? income,
    double? bonus,
    double? overtime,
    double? penalty,
    String? startTime,
    String? endTime,
    String? note,
    ShiftMood? mood,
    bool clearMood = false,
    bool? isConfirmed,
    DateTime? confirmedAt,
    bool clearConfirmedAt = false,
    String? appliedSplitGoalId,
    double? appliedSplitGoalAmount,
    String? appliedSplitEmergencyId,
    double? appliedSplitEmergencyAmount,
    bool clearAppliedSplit = false,
  }) {
    return Shift(
      dateKey: dateKey ?? this.dateKey,
      type: type ?? this.type,
      income: income ?? this.income,
      bonus: bonus ?? this.bonus,
      overtime: overtime ?? this.overtime,
      penalty: penalty ?? this.penalty,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      note: note ?? this.note,
      mood: clearMood ? null : (mood ?? this.mood),
      isConfirmed: isConfirmed ?? this.isConfirmed,
      confirmedAt: clearConfirmedAt ? null : (confirmedAt ?? this.confirmedAt),
      appliedSplitGoalId: clearAppliedSplit
          ? null
          : (appliedSplitGoalId ?? this.appliedSplitGoalId),
      appliedSplitGoalAmount: clearAppliedSplit
          ? 0
          : (appliedSplitGoalAmount ?? this.appliedSplitGoalAmount),
      appliedSplitEmergencyId: clearAppliedSplit
          ? null
          : (appliedSplitEmergencyId ?? this.appliedSplitEmergencyId),
      appliedSplitEmergencyAmount: clearAppliedSplit
          ? 0
          : (appliedSplitEmergencyAmount ?? this.appliedSplitEmergencyAmount),
    );
  }

  Map<String, dynamic> toMap() => {
    'date_key': dateKey,
    'type': type.id,
    'income': income,
    'bonus': bonus,
    'overtime': overtime,
    'penalty': penalty,
    'start_time': startTime,
    'end_time': endTime,
    'note': note,
    'mood': mood?.id,
    'is_confirmed': isConfirmed ? 1 : 0,
    'confirmed_at': confirmedAt?.toIso8601String(),
    'split_goal_id': appliedSplitGoalId,
    'split_goal_amount': appliedSplitGoalAmount,
    'split_emergency_id': appliedSplitEmergencyId,
    'split_emergency_amount': appliedSplitEmergencyAmount,
  };

  static double _toNonNegFinite(dynamic raw) {
    final v = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
    if (v == null || !v.isFinite || v < 0) return 0.0;
    return v;
  }

  static bool _toBool(dynamic raw) =>
      raw == true || raw == 1 || raw == '1' || raw == 'true';

  factory Shift.fromMap(Map<String, dynamic> map) {
    final key = (map['date_key'] ?? map['dateKey'] ?? '').toString().trim();
    if (parseDateKey(key) == null) {
      throw FormatException('Некорректная дата смены: $key');
    }
    final type = ShiftType.fromId(map['type']?.toString());
    final rawStart = (map['start_time'] ?? map['startTime'])?.toString().trim();
    final rawEnd = (map['end_time'] ?? map['endTime'])?.toString().trim();
    final startTime =
        (rawStart != null && _parseHourMinuteOrNull(rawStart) != null)
        ? rawStart
        : type.defaultStart;
    final endTime = (rawEnd != null && _parseHourMinuteOrNull(rawEnd) != null)
        ? rawEnd
        : type.defaultEnd;
    final confirmedRaw = map['confirmed_at']?.toString() ?? '';
    final sgId = map['split_goal_id']?.toString().trim();
    final seId = map['split_emergency_id']?.toString().trim();
    return Shift(
      dateKey: key,
      type: type,
      income: _toNonNegFinite(map['income']),
      bonus: _toNonNegFinite(map['bonus']),
      overtime: _toNonNegFinite(map['overtime']),
      penalty: _toNonNegFinite(map['penalty']),
      startTime: startTime,
      endTime: endTime,
      note: (map['note'] ?? '').toString(),
      mood: ShiftMood.fromId(map['mood']?.toString()),
      isConfirmed: _toBool(map['is_confirmed']),
      confirmedAt: confirmedRaw.isEmpty ? null : DateTime.tryParse(confirmedRaw),
      appliedSplitGoalId: (sgId == null || sgId.isEmpty) ? null : sgId,
      appliedSplitGoalAmount: _toNonNegFinite(map['split_goal_amount']),
      appliedSplitEmergencyId: (seId == null || seId.isEmpty) ? null : seId,
      appliedSplitEmergencyAmount: _toNonNegFinite(map['split_emergency_amount']),
    );
  }

  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseDateKey(String key) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) return null;
    final parts = key.split('-');
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    if (y < 1900 || y > 2200 || m < 1 || m > 12 || d < 1 || d > 31) return null;
    final parsed = DateTime(y, m, d);
    if (parsed.year != y || parsed.month != m || parsed.day != d) return null;
    return parsed;
  }

  static (int, int)? _parseHourMinuteOrNull(String value) {
    final trimmed = value.trim();
    final parts = trimmed.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    if (h == 24 && m == 0) return (0, 0);
    if (h < 0 || h > 23 || m < 0 || m > 59) return null;
    return (h, m);
  }
}
