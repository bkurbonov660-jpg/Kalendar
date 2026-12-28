import 'dart:math' as math;

import '../models/shift.dart';

/// Aggregated statistics for a month or year.
/// Clearly separates [earnedIncome] (confirmed/closed shifts) from
/// [plannedIncome] (scheduled shifts not yet confirmed by the user).
class ShiftPeriodStats {
  const ShiftPeriodStats({
    required this.totalIncome,
    required this.earnedIncome,
    required this.plannedIncome,
    required this.baseIncome,
    required this.bonusIncome,
    required this.overtimeIncome,
    required this.penaltyAmount,
    required this.totalHours,
    required this.overtimeHours,
    required this.workShifts,
    required this.confirmedShifts,
    required this.pendingShifts,
    required this.dayShifts,
    required this.nightShifts,
    required this.fullDayShifts,
    required this.offDays,
    required this.completedIncome,
    required this.forecastIncome,
    required this.averageShiftIncome,
    required this.previousPeriodIncome,
    this.confirmedBaseIncome = 0,
    this.confirmedBonusIncome = 0,
    this.confirmedOvertimeIncome = 0,
    this.confirmedPenaltyAmount = 0,
  });

  /// Total scheduled + earned income for the period.
  final double totalIncome;

  /// ONLY shifts explicitly confirmed/closed by the user.
  final double earnedIncome;

  /// Shifts NOT yet closed (expected amount).
  final double plannedIncome;

  final double baseIncome;
  final double bonusIncome;
  final double overtimeIncome;
  final double penaltyAmount;
  final double confirmedBaseIncome;
  final double confirmedBonusIncome;
  final double confirmedOvertimeIncome;
  final double confirmedPenaltyAmount;
  final double totalHours;
  final double overtimeHours;
  final int workShifts;
  final int confirmedShifts;
  final int pendingShifts;
  final int dayShifts;
  final int nightShifts;
  final int fullDayShifts;
  final int offDays;
  final double completedIncome;
  final double forecastIncome;
  final double averageShiftIncome;
  final double previousPeriodIncome;

  double get deltaAmount => earnedIncome - previousPeriodIncome;

  double get deltaPercent {
    if (previousPeriodIncome <= 0) return 0.0;
    return (deltaAmount / previousPeriodIncome) * 100.0;
  }

  double get hourlyRate => totalHours > 0 ? totalIncome / totalHours : 0.0;
}

/// Monthly chart bucket.
class MonthlyBucket {
  const MonthlyBucket({
    required this.month,
    required this.income,
    required this.earnedIncome,
    required this.overtimeHours,
    required this.overtimeMoney,
    required this.shiftsCount,
  });

  final DateTime month;
  final double income;
  final double earnedIncome;
  final double overtimeHours;
  final double overtimeMoney;
  final int shiftsCount;
}

/// Built-in rotation presets for fast schedule autofill.
enum ShiftPatternPreset {
  twoByTwo(
    id: '2x2',
    label: '2 / 2',
    subtitle: '2 дневные смены, 2 выходных',
    sequence: [ShiftType.day, ShiftType.day, ShiftType.off, ShiftType.off],
  ),
  dayNightOff(
    id: '1d1n2off',
    label: 'День / Ночь / 2 вых.',
    subtitle: 'Классический сменный цикл',
    sequence: [ShiftType.day, ShiftType.night, ShiftType.off, ShiftType.off],
  ),
  fiveByTwo(
    id: '5x2',
    label: '5 / 2',
    subtitle: '5 рабочих дней, 2 выходных',
    sequence: [
      ShiftType.day,
      ShiftType.day,
      ShiftType.day,
      ShiftType.day,
      ShiftType.day,
      ShiftType.off,
      ShiftType.off,
    ],
  ),
  threeByThree(
    id: '3x3',
    label: '3 / 3',
    subtitle: '3 рабочих дня, 3 выходных',
    sequence: [
      ShiftType.day,
      ShiftType.day,
      ShiftType.day,
      ShiftType.off,
      ShiftType.off,
      ShiftType.off,
    ],
  ),
  oneByThree(
    id: '1x3',
    label: 'Сутки / 3',
    subtitle: '1 сутки через 3 выходных',
    sequence: [ShiftType.fullDay, ShiftType.off, ShiftType.off, ShiftType.off],
  );

  const ShiftPatternPreset({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.sequence,
  });

  final String id;
  final String label;
  final String subtitle;
  final List<ShiftType> sequence;
}

/// Pure, fast calculation engine for shift schedules and analytics.
class ShiftCalculator {
  const ShiftCalculator._();

  static ShiftPeriodStats statsForPeriod(
    Map<String, Shift> shifts, {
    required DateTime reference,
    required bool isYearView,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();

    double total = 0;
    double earned = 0;
    double planned = 0;
    double base = 0;
    double bonus = 0;
    double otMoney = 0;
    double penalty = 0;
    double cBase = 0;
    double cBonus = 0;
    double cOtMoney = 0;
    double cPenalty = 0;
    double hours = 0;
    double otHours = 0;
    int work = 0;
    int confirmed = 0;
    int pending = 0;
    int day = 0;
    int night = 0;
    int full = 0;
    int off = 0;
    double completedInc = 0;
    double knownIncSum = 0;
    int knownIncCnt = 0;
    int futureNoIncomeCnt = 0;
    double prevEarned = 0;

    final prevMonthDate = DateTime(reference.year, reference.month - 1, 1);

    for (final s in shifts.values) {
      final d = s.date;
      if (d == null) continue;

      final inPrev = isYearView
          ? d.year == reference.year - 1
          : (d.year == prevMonthDate.year && d.month == prevMonthDate.month);
      if (inPrev && s.isConfirmed) {
        prevEarned += s.totalIncome;
      }

      final inCurrent = isYearView
          ? d.year == reference.year
          : (d.year == reference.year && d.month == reference.month);
      if (!inCurrent) continue;

      if (s.type == ShiftType.off) {
        off++;
        continue;
      }

      work++;
      switch (s.type) {
        case ShiftType.day:
          day++;
        case ShiftType.night:
          night++;
        case ShiftType.fullDay:
          full++;
        case ShiftType.off:
          break;
      }

      final inc = s.totalIncome;
      total += inc;
      if (s.isConfirmed) {
        confirmed++;
        earned += inc;
        cBase += s.income;
        cBonus += s.bonus;
        cOtMoney += s.overtime;
        cPenalty += s.penalty;
      } else {
        pending++;
        planned += inc;
      }

      base += s.income;
      bonus += s.bonus;
      otMoney += s.overtime;
      penalty += s.penalty;
      hours += s.durationHours;
      otHours += s.overtimeHours;

      final done = s.isCompletedAt(clock);
      if (done) {
        completedInc += inc;
      }
      final today = DateTime(clock.year, clock.month, clock.day);
      final hasExplicitMoney =
          s.income != 0 || s.bonus != 0 || s.overtime != 0 || s.penalty != 0;
      if (inc > 0) {
        knownIncSum += inc;
        knownIncCnt++;
      } else if (!s.isConfirmed && !hasExplicitMoney) {
        final start = s.startDateTime;
        final isFutureOrCurrent =
            start != null ? !start.isBefore(clock) : !d.isBefore(today);
        if (isFutureOrCurrent) {
          futureNoIncomeCnt++;
        }
      }
    }

    final avg = knownIncCnt > 0 ? knownIncSum / knownIncCnt : 0.0;
    final forecast = total + futureNoIncomeCnt * avg;

    return ShiftPeriodStats(
      totalIncome: total,
      earnedIncome: earned,
      plannedIncome: planned,
      baseIncome: base,
      bonusIncome: bonus,
      overtimeIncome: otMoney,
      penaltyAmount: penalty,
      confirmedBaseIncome: cBase,
      confirmedBonusIncome: cBonus,
      confirmedOvertimeIncome: cOtMoney,
      confirmedPenaltyAmount: cPenalty,
      totalHours: hours,
      overtimeHours: otHours,
      workShifts: work,
      confirmedShifts: confirmed,
      pendingShifts: pending,
      dayShifts: day,
      nightShifts: night,
      fullDayShifts: full,
      offDays: off,
      completedIncome: completedInc,
      forecastIncome: forecast,
      averageShiftIncome: avg,
      previousPeriodIncome: prevEarned,
    );
  }

  /// Finds the oldest working shift up to now (already started or past)
  /// that hasn't been confirmed/closed yet.
  static Shift? nextShiftToClose(Map<String, Shift> shifts, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final todayEnd = DateTime(clock.year, clock.month, clock.day, 23, 59, 59);
    Shift? candidate;
    DateTime? candidateDate;

    for (final s in shifts.values) {
      if (!s.type.isWorking || s.isConfirmed) continue;
      final d = s.date;
      if (d == null || d.isAfter(todayEnd)) continue;
      // Don't prompt to close a shift scheduled for later today before it even starts.
      final start = s.startDateTime;
      if (start != null && start.isAfter(clock)) continue;
      if (candidateDate == null || d.isBefore(candidateDate)) {
        candidateDate = d;
        candidate = s;
      }
    }
    return candidate;
  }

  /// Finds either the shift currently in progress or the closest upcoming shift.
  static ({Shift shift, bool isActive, DateTime targetTime})? nextOrActiveShift(
    Map<String, Shift> shifts, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    Shift? active;
    DateTime? activeStart;
    DateTime? activeEnd;
    Shift? closest;
    DateTime? closestStart;

    for (final s in shifts.values) {
      if (!s.type.isWorking || s.isConfirmed) continue;
      if (s.isInProgressAt(clock)) {
        final start = s.startDateTime;
        final end = s.endDateTime;
        if (start != null && end != null) {
          if (activeStart == null ||
              start.isAfter(activeStart) ||
              (start.isAtSameMomentAs(activeStart) &&
                  s.dateKey.compareTo(active!.dateKey) > 0)) {
            active = s;
            activeStart = start;
            activeEnd = end;
          }
        }
        continue;
      }
      final start = s.startDateTime;
      if (start != null && start.isAfter(clock)) {
        if (closestStart == null ||
            start.isBefore(closestStart) ||
            (start.isAtSameMomentAs(closestStart) &&
                s.dateKey.compareTo(closest!.dateKey) < 0)) {
          closestStart = start;
          closest = s;
        }
      }
    }

    if (active != null && activeEnd != null) {
      return (shift: active, isActive: true, targetTime: activeEnd);
    }
    if (closest == null || closestStart == null) return null;
    return (shift: closest, isActive: false, targetTime: closestStart);
  }

  /// Computes chronological monthly buckets for line/bar charts.
  static List<MonthlyBucket> monthlyBuckets(Map<String, Shift> shifts) {
    final map = <DateTime, _MutableBucket>{};
    for (final s in shifts.values) {
      if (!s.type.isWorking) continue;
      final d = s.date;
      if (d == null) continue;
      final key = DateTime(d.year, d.month, 1);
      final b = map.putIfAbsent(key, () => _MutableBucket());
      b.income += s.totalIncome;
      if (s.isConfirmed) b.earned += s.totalIncome;
      b.otHours += s.overtimeHours;
      b.otMoney += s.overtime;
      b.count++;
    }
    final keys = map.keys.toList()..sort();
    return [
      for (final k in keys)
        MonthlyBucket(
          month: k,
          income: map[k]!.income,
          earnedIncome: map[k]!.earned,
          overtimeHours: map[k]!.otHours,
          overtimeMoney: map[k]!.otMoney,
          shiftsCount: map[k]!.count,
        ),
    ];
  }

  /// Average income and off-day counts by ISO weekday (1 = Mon .. 7 = Sun).
  static ({Map<int, double> avgIncome, Map<int, int> offCounts}) weekdayStats(
    Map<String, Shift> shifts,
  ) {
    final sum = {for (int i = 1; i <= 7; i++) i: 0.0};
    final cnt = {for (int i = 1; i <= 7; i++) i: 0};
    final off = {for (int i = 1; i <= 7; i++) i: 0};

    for (final s in shifts.values) {
      final d = s.date;
      if (d == null) continue;
      if (s.type == ShiftType.off) {
        off[d.weekday] = (off[d.weekday] ?? 0) + 1;
      } else {
        sum[d.weekday] = (sum[d.weekday] ?? 0) + s.totalIncome;
        cnt[d.weekday] = (cnt[d.weekday] ?? 0) + 1;
      }
    }

    final avg = {
      for (int i = 1; i <= 7; i++) i: cnt[i]! > 0 ? sum[i]! / cnt[i]! : 0.0,
    };
    return (avgIncome: avg, offCounts: off);
  }

  /// Total income inside inclusive date range `[start, end]`.
  static double incomeInRange(
    Map<String, Shift> shifts,
    DateTime start,
    DateTime end, {
    bool confirmedOnly = false,
  }) {
    final sDay = DateTime(start.year, start.month, start.day);
    final eDay = DateTime(end.year, end.month, end.day);
    double total = 0;
    for (final s in shifts.values) {
      if (!s.type.isWorking) continue;
      if (confirmedOnly && !s.isConfirmed) continue;
      final d = s.date;
      if (d == null) continue;
      final day = DateTime(d.year, d.month, d.day);
      if (!day.isBefore(sDay) && !day.isAfter(eDay)) {
        total += s.totalIncome;
      }
    }
    return total;
  }

  /// Generates shifts for `[start, end]` repeating [sequence] with default rates & times.
  static List<Shift> generatePattern({
    required DateTime start,
    required DateTime end,
    required List<ShiftType> sequence,
    double defaultDayIncome = 0,
    double defaultNightIncome = 0,
    double default24hIncome = 0,
    String dayStart = '08:00',
    String dayEnd = '20:00',
    String nightStart = '20:00',
    String nightEnd = '08:00',
    String fullStart = '08:00',
    String fullEnd = '08:00',
  }) {
    final sDay = DateTime(start.year, start.month, start.day);
    final eDay = DateTime(end.year, end.month, end.day);
    if (sequence.isEmpty || eDay.isBefore(sDay)) return const [];

    final result = <Shift>[];
    var cur = sDay;
    var i = 0;
    while (!cur.isAfter(eDay)) {
      final type = sequence[i % sequence.length];
      final key = Shift.formatDateKey(cur);
      result.add(switch (type) {
        ShiftType.day => Shift(
          dateKey: key,
          type: type,
          income: defaultDayIncome,
          startTime: dayStart,
          endTime: dayEnd,
        ),
        ShiftType.night => Shift(
          dateKey: key,
          type: type,
          income: defaultNightIncome,
          startTime: nightStart,
          endTime: nightEnd,
        ),
        ShiftType.fullDay => Shift(
          dateKey: key,
          type: type,
          income: default24hIncome,
          startTime: fullStart,
          endTime: fullEnd,
        ),
        ShiftType.off => Shift(
          dateKey: key,
          type: type,
          income: 0,
          startTime: '00:00',
          endTime: '00:00',
        ),
      });
      cur = DateTime(cur.year, cur.month, cur.day + 1);
      i++;
    }
    return result;
  }

  /// Cached month grid builder aligned to [firstDayOfWeek]: 1=Mon, 7=Sun.
  static List<DateTime?> buildMonthGrid(DateTime month, int firstDayOfWeek) {
    final first = DateTime(month.year, month.month, 1);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final offset = firstDayOfWeek == 7
        ? first.weekday % 7
        : (first.weekday - 1) % 7;
    final dates = List<DateTime?>.filled(offset, null, growable: true);
    for (int d = 1; d <= lastDay; d++) {
      dates.add(DateTime(month.year, month.month, d));
    }
    while (dates.length % 7 != 0) {
      dates.add(null);
    }
    return dates;
  }

  static List<String> weekdayLabels(int firstDayOfWeek) {
    if (firstDayOfWeek == 7) {
      return const ['ВС', 'ПН', 'ВТ', 'СР', 'ЧТ', 'ПТ', 'СБ'];
    }
    return const ['ПН', 'ВТ', 'СР', 'ЧТ', 'ПТ', 'СБ', 'ВС'];
  }

  static int? estimateDaysToGoal({
    required double remaining,
    required double recent30DayIncome,
    required int sharePercent,
  }) {
    if (!remaining.isFinite || !recent30DayIncome.isFinite) return null;
    if (remaining <= 0) return 0;
    final safePct = sharePercent.clamp(0, 100);
    if (recent30DayIncome <= 0 || safePct <= 0) return null;
    final dailyShare = (recent30DayIncome / 30.0) * (safePct / 100.0);
    if (!dailyShare.isFinite || dailyShare <= 0) return null;
    final est = remaining / dailyShare;
    if (!est.isFinite || est <= 0 || est >= 1e9) return null;
    return math.max(1, est.ceil());
  }
}

class _MutableBucket {
  double income = 0;
  double earned = 0;
  double otHours = 0;
  double otMoney = 0;
  int count = 0;
}
