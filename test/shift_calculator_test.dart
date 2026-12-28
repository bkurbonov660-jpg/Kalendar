import 'package:flutter_test/flutter_test.dart';
import 'package:ritm/domain/calculators/shift_calculator.dart';
import 'package:ritm/domain/models/shift.dart';

void main() {
  group('Shift duration, strict date parsing, and serialization', () {
    test('night shift crossing midnight calculates 12 hours', () {
      const night = Shift(
        dateKey: '2026-12-10',
        type: ShiftType.night,
        income: 5000,
        startTime: '20:00',
        endTime: '08:00',
      );
      expect(night.durationHours, 12.0);
      expect(night.overtimeHours, 0.0);
      expect(night.endDateTime, DateTime(2026, 12, 11, 8, 0));
      expect(night.isCompletedAt(DateTime(2026, 12, 11, 7, 0)), isFalse);
      expect(night.isCompletedAt(DateTime(2026, 12, 11, 9, 0)), isTrue);
    });

    test('24h shift calculates 24h duration and 12h overtime', () {
      const s = Shift(
        dateKey: '2026-12-10',
        type: ShiftType.fullDay,
        income: 8000,
        bonus: 1000,
        penalty: 500,
      );
      expect(s.durationHours, 24.0);
      expect(s.overtimeHours, 12.0);
      expect(s.totalIncome, 8500.0);
    });

    test('off day always reports 0 income and 0 hours', () {
      const off = Shift(
        dateKey: '2026-12-11',
        type: ShiftType.off,
        income: 9999,
      );
      expect(off.durationHours, 0.0);
      expect(off.totalIncome, 0.0);
    });

    test('parseDateKey rejects calendar rollover dates like 2026-02-31', () {
      expect(Shift.parseDateKey('2026-02-31'), isNull);
      expect(Shift.parseDateKey('2026-13-01'), isNull);
      expect(Shift.parseDateKey('2026-12-28'), DateTime(2026, 12, 28));
    });

    test('reversible split metadata round-trips cleanly via toMap/fromMap', () {
      const original = Shift(
        dateKey: '2026-12-12',
        type: ShiftType.day,
        income: 5000,
        isConfirmed: true,
        appliedSplitGoalId: 'goal_1',
        appliedSplitGoalAmount: 2500,
        appliedSplitEmergencyId: 'emergency_fund_main',
        appliedSplitEmergencyAmount: 1000,
      );
      expect(original.hasAppliedSplit, isTrue);
      final restored = Shift.fromMap(original.toMap());
      expect(restored.appliedSplitGoalId, 'goal_1');
      expect(restored.appliedSplitGoalAmount, 2500);
      expect(restored.appliedSplitEmergencyId, 'emergency_fund_main');
      expect(restored.appliedSplitEmergencyAmount, 1000);
      final cleared = restored.copyWith(clearAppliedSplit: true);
      expect(cleared.hasAppliedSplit, isFalse);
    });

    test('fromMap defaults missing times by ShiftType and handoff is half-open', () {
      final night = Shift.fromMap({'date_key': '2026-12-10', 'type': 'night'});
      expect(night.startTime, '20:00');
      expect(night.endTime, '08:00');
      expect(night.durationHours, 12.0);
      expect(night.isInProgressAt(DateTime(2026, 12, 11, 8, 0)), isFalse);

      final day = Shift.fromMap({'date_key': '2026-12-11', 'type': 'day'});
      expect(day.startTime, '08:00');
      expect(day.endTime, '20:00');
      expect(day.isInProgressAt(DateTime(2026, 12, 11, 8, 0)), isTrue);

      const zeroDay = Shift(
        dateKey: '2026-12-12',
        type: ShiftType.day,
        startTime: '00:00',
        endTime: '00:00',
      );
      expect(zeroDay.durationHours, 0.0);

      final full = Shift.fromMap({'date_key': '2026-12-13', 'type': '24h'});
      expect(full.durationHours, 24.0);
    });
  });

  group('ShiftCalculator', () {
    test('generatePattern creates accurate 2x2 schedule with rates', () {
      final list = ShiftCalculator.generatePattern(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 8),
        sequence: ShiftPatternPreset.twoByTwo.sequence,
        defaultDayIncome: 4500,
      );
      expect(list.length, 8);
      expect(list[0].type, ShiftType.day);
      expect(list[0].income, 4500);
      expect(list[2].type, ShiftType.off);
      expect(list[2].income, 0);
      expect(list[4].type, ShiftType.day);
    });

    test('generatePattern returns empty if end is before start', () {
      final list = ShiftCalculator.generatePattern(
        start: DateTime(2026, 12, 10),
        end: DateTime(2026, 12, 1),
        sequence: ShiftPatternPreset.twoByTwo.sequence,
      );
      expect(list, isEmpty);
    });

    test('weekdayLabels and buildMonthGrid align for Monday and Sunday', () {
      expect(ShiftCalculator.weekdayLabels(1).first, 'ПН');
      expect(ShiftCalculator.weekdayLabels(7).first, 'ВС');

      final dec2026Mon = ShiftCalculator.buildMonthGrid(DateTime(2026, 12, 1), 1);
      expect(dec2026Mon[0], isNull);
      expect(dec2026Mon[1]?.day, 1);

      final dec2026Sun = ShiftCalculator.buildMonthGrid(DateTime(2026, 12, 1), 7);
      expect(dec2026Sun[0], isNull);
      expect(dec2026Sun[1], isNull);
      expect(dec2026Sun[2]?.day, 1);
    });

    test('nextShiftToClose returns oldest unconfirmed shift and skips future-start today shift', () {
      final shifts = {
        '2026-12-03': const Shift(
          dateKey: '2026-12-03',
          type: ShiftType.day,
          income: 5000,
          startTime: '08:00',
        ),
        '2026-12-01': const Shift(
          dateKey: '2026-12-01',
          type: ShiftType.day,
          income: 4000,
          startTime: '08:00',
        ),
        '2026-12-05': const Shift(
          dateKey: '2026-12-05',
          type: ShiftType.night,
          income: 6000,
          startTime: '20:00',
        ),
      };
      // At 12:00 on Dec 5, oldest unconfirmed started shift is Dec 1.
      expect(
        ShiftCalculator.nextShiftToClose(
          shifts,
          now: DateTime(2026, 12, 5, 12, 0),
        )?.dateKey,
        '2026-12-01',
      );
      // Only a night shift starting at 20:00 today -> skipped at 12:00!
      expect(
        ShiftCalculator.nextShiftToClose(
          {'2026-12-05': shifts['2026-12-05']!},
          now: DateTime(2026, 12, 5, 12, 0),
        ),
        isNull,
      );
    });

    test('statsForPeriod tracks confirmed breakdown and handles penalty-only / negative shifts', () {
      final shifts = {
        '2026-12-01': const Shift(
          dateKey: '2026-12-01',
          type: ShiftType.day,
          income: 5000,
          bonus: 500,
          overtime: 300,
          penalty: 200,
          isConfirmed: true,
        ),
        '2026-12-02': const Shift(
          dateKey: '2026-12-02',
          type: ShiftType.day,
          income: 0,
          penalty: 1000,
          isConfirmed: false,
        ),
      };
      final stats = ShiftCalculator.statsForPeriod(
        shifts,
        reference: DateTime(2026, 12, 1),
        isYearView: false,
        now: DateTime(2026, 12, 3),
      );
      expect(stats.earnedIncome, 5600);
      expect(stats.confirmedBaseIncome, 5000);
      expect(stats.confirmedBonusIncome, 500);
      expect(stats.confirmedOvertimeIncome, 300);
      expect(stats.confirmedPenaltyAmount, 200);
      expect(stats.plannedIncome, -1000);
      expect(stats.totalIncome, 4600);
      // Shift with explicit penalty is NOT treated as an unpriced future shift.
      expect(stats.forecastIncome, 4600);
    });

    test('estimateDaysToGoal guards overflow, invalid percent, and non-finite inputs', () {
      expect(
        ShiftCalculator.estimateDaysToGoal(
          remaining: 10000,
          recent30DayIncome: 30000,
          sharePercent: 10,
        ),
        100,
      );
      expect(
        ShiftCalculator.estimateDaysToGoal(
          remaining: double.infinity,
          recent30DayIncome: 30000,
          sharePercent: 50,
        ),
        isNull,
      );
      expect(
        ShiftCalculator.estimateDaysToGoal(
          remaining: 1000,
          recent30DayIncome: 30000,
          sharePercent: 200, // clamped to 100%
        ),
        1,
      );
    });
  });
}
