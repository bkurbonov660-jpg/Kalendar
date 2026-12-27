import 'package:flutter_test/flutter_test.dart';
import 'package:ritm/domain/calculators/shift_calculator.dart';
import 'package:ritm/domain/models/shift.dart';

void main() {
  group('Shift duration and overnight handling', () {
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
      // Dec 1, 2026 is Tuesday -> index 1 when week starts Monday.
      expect(dec2026Mon[0], isNull);
      expect(dec2026Mon[1]?.day, 1);

      final dec2026Sun = ShiftCalculator.buildMonthGrid(DateTime(2026, 12, 1), 7);
      // Dec 1, 2026 is Tuesday -> index 2 when week starts Sunday.
      expect(dec2026Sun[0], isNull);
      expect(dec2026Sun[1], isNull);
      expect(dec2026Sun[2]?.day, 1);
    });

    test('statsForPeriod separates earnedIncome from plannedIncome', () {
      final shifts = {
        '2026-12-01': const Shift(
          dateKey: '2026-12-01',
          type: ShiftType.day,
          income: 5000,
          isConfirmed: true,
        ),
        '2026-12-02': const Shift(
          dateKey: '2026-12-02',
          type: ShiftType.day,
          income: 7000,
          isConfirmed: false,
        ),
      };
      final stats = ShiftCalculator.statsForPeriod(
        shifts,
        reference: DateTime(2026, 12, 1),
        isYearView: false,
        now: DateTime(2026, 12, 3),
      );
      expect(stats.earnedIncome, 5000);
      expect(stats.plannedIncome, 7000);
      expect(stats.confirmedShifts, 1);
      expect(stats.pendingShifts, 1);
      expect(
        ShiftCalculator.nextShiftToClose(shifts, now: DateTime(2026, 12, 3))
            ?.dateKey,
        '2026-12-02',
      );
    });
  });
}
