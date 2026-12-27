import 'package:intl/intl.dart';

import '../../domain/models/app_currency.dart';

/// Locale-aware Russian formatting helpers for currencies, hours, percentages, and dates.
class AppFormatters {
  const AppFormatters._();

  static final NumberFormat _intFormat = NumberFormat('#,##0', 'ru_RU');
  static final NumberFormat _decFormat = NumberFormat('#,##0.00', 'ru_RU');
  static final DateFormat _shortDate = DateFormat('d MMM yyyy', 'ru_RU');
  static final DateFormat _dayMonth = DateFormat('d MMM', 'ru_RU');
  static final DateFormat _dayFullMonth = DateFormat('d MMMM', 'ru_RU');
  static final DateFormat _monthYear = DateFormat('LLLL yyyy', 'ru_RU');
  static final DateFormat _monthShort = DateFormat('MMM', 'ru_RU');
  static final DateFormat _dateTime = DateFormat('d MMM, HH:mm', 'ru_RU');
  static final DateFormat _fullNumericDate = DateFormat('dd.MM.yyyy', 'ru_RU');

  static String money(
    double amount,
    AppCurrency currency, {
    bool showSign = false,
    bool forceDecimals = false,
  }) {
    final absVal = amount.abs();
    final useDecimals =
        forceDecimals || (currency.decimals > 0 && absVal > 0 && absVal < 1000);
    final raw = useDecimals
        ? _decFormat.format(absVal)
        : _intFormat.format(absVal.round());
    final sign = amount < 0
        ? '−'
        : showSign && amount > 0
        ? '+'
        : '';
    return '$sign$raw\u00A0${currency.symbol}';
  }

  static String moneyCompact(double amount, AppCurrency currency) {
    final absVal = amount.abs();
    final sign = amount < 0 ? '−' : '';
    if (absVal >= 1000000000) {
      final v = (absVal / 1000000000).toStringAsFixed(1).replaceAll('.', ',');
      return '$sign$v\u00A0млрд\u00A0${currency.symbol}';
    }
    if (absVal >= 1000000) {
      final v = (absVal / 1000000)
          .toStringAsFixed(absVal >= 10000000 ? 1 : 2)
          .replaceAll('.', ',');
      return '$sign$v\u00A0млн\u00A0${currency.symbol}';
    }
    if (absVal >= 10000) {
      final v = (absVal / 1000).toStringAsFixed(absVal >= 100000 ? 0 : 1);
      return '$sign${v.replaceAll('.0', '').replaceAll('.', ',')}k';
    }
    return money(amount, currency);
  }

  static String cellMoney(double amount) {
    final absVal = amount.abs();
    if (absVal >= 1000000) {
      return '${(absVal / 1000000).toStringAsFixed(1)}M';
    }
    if (absVal >= 1000) {
      final v = absVal / 1000;
      return v == v.roundToDouble() || v >= 10
          ? '${v.round()}k'
          : '${v.toStringAsFixed(1)}k';
    }
    return absVal.round().toString();
  }

  static String rate(double value) {
    if (value >= 100) return value.toStringAsFixed(2).replaceAll('.', ',');
    if (value >= 1) return value.toStringAsFixed(3).replaceAll('.', ',');
    if (value >= 0.01) return value.toStringAsFixed(4).replaceAll('.', ',');
    return value.toStringAsFixed(5).replaceAll('.', ',');
  }

  static String hours(double value) {
    if (value == value.roundToDouble()) return '${value.round()}\u00A0ч';
    return '${value.toStringAsFixed(1).replaceAll('.', ',')}\u00A0ч';
  }

  static String percent(double ratio) {
    final pct = (ratio * 100).clamp(0, 999);
    if (pct == pct.roundToDouble()) return '${pct.round()}%';
    return '${pct.toStringAsFixed(1).replaceAll('.', ',')}%';
  }

  static String date(DateTime d) => _shortDate.format(d);
  static String dayMonth(DateTime d) => _dayMonth.format(d);
  static String dayFullMonth(DateTime d) => _dayFullMonth.format(d);
  static String monthShort(DateTime d) => _monthShort.format(d);
  static String dateTime(DateTime d) => _dateTime.format(d);
  static String numericDate(DateTime d) => _fullNumericDate.format(d);

  static String monthYearCapitalized(DateTime d) {
    final s = _monthYear.format(d);
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  static String time(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static String countdown(Duration d) {
    if (d.isNegative) return '0 мин';
    final days = d.inDays;
    final hours = d.inHours.remainder(24);
    final mins = d.inMinutes.remainder(60);
    if (days > 0) return '$days дн $hours ч';
    if (hours > 0) return '$hours ч $mins мин';
    return '$mins мин';
  }

  static String shiftsRu(int count) {
    final n = count.abs() % 100;
    final n1 = n % 10;
    if (n > 10 && n < 20) return '$count смен';
    if (n1 == 1) return '$count смена';
    if (n1 >= 2 && n1 <= 4) return '$count смены';
    return '$count смен';
  }

  static String daysRu(int days) {
    final n = days.abs() % 100;
    final n1 = n % 10;
    if (n > 10 && n < 20) return '$days дней';
    if (n1 == 1) return '$days день';
    if (n1 >= 2 && n1 <= 4) return '$days дня';
    return '$days дней';
  }

  /// Comma-safe and space-safe decimal parser for RU/CIS keyboards.
  static double? parseAmount(String input) {
    final cleaned = input
        .replaceAll(' ', '')
        .replaceAll('\u00A0', '')
        .replaceAll(',', '.')
        .trim();
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed < 0) {
      return null;
    }
    return parsed;
  }
}
