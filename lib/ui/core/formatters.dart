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
  static final DateFormat _monthShortYear = DateFormat('MMM yy', 'ru_RU');
  static final DateFormat _dateTime = DateFormat('d MMM, HH:mm', 'ru_RU');
  static final DateFormat _fullNumericDate = DateFormat('dd.MM.yyyy', 'ru_RU');

  static String money(
    double amount,
    AppCurrency currency, {
    bool showSign = false,
    bool forceDecimals = false,
  }) {
    if (!amount.isFinite) return '—';
    final absVal = amount.abs();
    final useDecimals =
        forceDecimals ||
        (currency.decimals > 0 &&
            absVal > 0 &&
            absVal < 1000 &&
            (absVal * 100).round() < 100000);
    final roundedZero = useDecimals
        ? (absVal < 1 && (absVal * 100).round() == 0)
        : absVal < 0.5;
    final raw = useDecimals
        ? _decFormat.format(roundedZero ? 0.0 : absVal)
        : _intFormat.format(absVal.roundToDouble());
    final sign = roundedZero
        ? ''
        : amount < 0
        ? '−'
        : showSign && amount > 0
        ? '+'
        : '';
    return '$sign$raw\u00A0${currency.symbol}';
  }

  static String moneyCompact(double amount, AppCurrency currency) {
    if (!amount.isFinite) return '—';
    final absVal = amount.abs();
    final sign = amount < 0 && absVal >= 0.5 ? '−' : '';
    if (absVal >= 999500000) {
      final v = (absVal / 1000000000).toStringAsFixed(1).replaceAll('.', ',');
      return '$sign$v\u00A0млрд\u00A0${currency.symbol}';
    }
    if (absVal >= 999500) {
      final v = (absVal / 1000000)
          .toStringAsFixed(absVal >= 9995000 ? 1 : 2)
          .replaceAll('.', ',');
      return '$sign$v\u00A0млн\u00A0${currency.symbol}';
    }
    if (absVal >= 10000) {
      final v = (absVal / 1000).toStringAsFixed(absVal >= 100000 ? 0 : 1);
      final clean = v.endsWith('.0') ? v.substring(0, v.length - 2) : v;
      return '$sign${clean.replaceAll('.', ',')}k\u00A0${currency.symbol}';
    }
    return money(amount, currency);
  }

  static String cellMoney(double amount) {
    if (!amount.isFinite) return '—';
    final absVal = amount.abs();
    final sign = amount < 0 && absVal >= 0.5 ? '−' : '';
    if (absVal >= 999500000) {
      final v = (absVal / 1000000000).toStringAsFixed(1).replaceAll('.', ',');
      final clean = v.endsWith(',0') ? v.substring(0, v.length - 2) : v;
      return '$sign${clean}B';
    }
    if (absVal >= 999500) {
      final v = (absVal / 1000000).toStringAsFixed(1).replaceAll('.', ',');
      final clean = v.endsWith(',0') ? v.substring(0, v.length - 2) : v;
      return '$sign${clean}M';
    }
    if (absVal >= 999.5) {
      final v = absVal / 1000;
      if (v >= 9.95) return '$sign${v.round()}k';
      final s = v.toStringAsFixed(1).replaceAll('.', ',');
      final clean = s.endsWith(',0') ? s.substring(0, s.length - 2) : s;
      return '$sign${clean}k';
    }
    return '$sign${absVal.round()}';
  }

  static String rate(double value) {
    if (!value.isFinite) return '—';
    final absVal = value.abs();
    if (absVal >= 100) return value.toStringAsFixed(2).replaceAll('.', ',');
    if (absVal >= 1) return value.toStringAsFixed(3).replaceAll('.', ',');
    if (absVal >= 0.01) return value.toStringAsFixed(4).replaceAll('.', ',');
    if (absVal == 0) return '0';
    final decimals = absVal >= 0.001 ? 6 : 7;
    final trimmed = value
        .toStringAsFixed(decimals)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
    if (trimmed == '-0') return '0';
    return trimmed.replaceAll('.', ',');
  }

  static String hours(double value) {
    if (!value.isFinite) return '—';
    final s = value.toStringAsFixed(1);
    final clean = s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    return '${clean == '-0' ? '0' : clean.replaceAll('.', ',')}\u00A0ч';
  }

  static String percent(double ratio) {
    if (!ratio.isFinite) return '—';
    final pct = (ratio * 100).clamp(0.0, 999.0);
    final s = pct.toStringAsFixed(1);
    final clean = s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    return '${clean.replaceAll('.', ',')}%';
  }

  /// Formats a percentage value like `13.5` cleanly (`13,5%` or `13%`).
  static String taxPercent(double rateRatio) {
    if (!rateRatio.isFinite) return '—';
    final pct = (rateRatio * 100).clamp(0.0, 100.0);
    if ((pct - pct.roundToDouble()).abs() < 0.001) return '${pct.round()}%';
    final s = pct.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    return '${s.replaceAll('.', ',')}%';
  }

  static String date(DateTime d) => _shortDate.format(d);

  static String dayMonth(DateTime d, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    return d.year == ref.year ? _dayMonth.format(d) : _shortDate.format(d);
  }

  static String dayFullMonth(DateTime d, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    return d.year == ref.year ? _dayFullMonth.format(d) : _shortDate.format(d);
  }

  static String monthShort(DateTime d, {bool includeYear = false}) =>
      includeYear ? _monthShortYear.format(d) : _monthShort.format(d);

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

  /// Editable number text preserving decimals when present (avoids truncating cents).
  static String editableNumber(double value, {bool keepZero = false}) {
    if (!value.isFinite) return '';
    if (value == 0) return keepZero ? '0' : '';
    final absVal = value.abs();
    if (absVal >= 0.01 && (value - value.roundToDouble()).abs() < 0.0001) {
      if (absVal < 9e15) {
        return value.round().toString();
      }
      return value.roundToDouble().toStringAsFixed(0);
    }
    final decimals = absVal < 0.01 ? 6 : 2;
    final formatted = value
        .toStringAsFixed(decimals)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '')
        .replaceAll('.', ',');
    if (formatted == '0' || formatted == '-0') {
      return keepZero ? '0' : '';
    }
    return formatted;
  }

  /// Comma-safe and Unicode-whitespace-safe decimal parser for RU/CIS/EN keyboards.
  static double? parseAmount(String input) {
    var cleaned = input.replaceAll(RegExp(r'[\s\u00A0\u202F\u2009]+'), '').trim();
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('-') || RegExp(r'[eE+]').hasMatch(cleaned)) {
      return null;
    }

    final hasDot = cleaned.contains('.');
    final hasComma = cleaned.contains(',');
    if (hasDot && hasComma) {
      // Treat whichever separator occurs last as the decimal mark.
      final lastDot = cleaned.lastIndexOf('.');
      final lastComma = cleaned.lastIndexOf(',');
      if (lastComma > lastDot) {
        cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
      } else {
        cleaned = cleaned.replaceAll(',', '');
      }
    } else if (hasComma) {
      if (RegExp(r'^[1-9]\d{0,2}(,\d{3}){2,}$').hasMatch(cleaned)) {
        cleaned = cleaned.replaceAll(',', '');
      } else {
        final parts = cleaned.split(',');
        if (parts.length == 2 &&
            RegExp(r'^[1-9]\d{0,2}$').hasMatch(parts[0]) &&
            RegExp(r'^\d{3}$').hasMatch(parts[1])) {
          // Single-comma thousands group like "1,500" (EN); decimals like "0,500" or "1234,567" keep the fraction.
          cleaned = '${parts[0]}${parts[1]}';
        } else if (parts.length == 2) {
          cleaned = '${parts[0]}.${parts[1]}';
        } else {
          return null;
        }
      }
    } else if (hasDot &&
        RegExp(r'^[1-9]\d{0,2}(\.\d{3}){2,}$').hasMatch(cleaned)) {
      cleaned = cleaned.replaceAll('.', '');
    }

    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return parsed == 0 ? 0.0 : parsed;
  }

  /// Plain decimal parser that treats `,` and `.` solely as decimal separators
  /// (never as thousands separators). Safe for 3-decimal rates like `92,345` or `0,178`.
  static double? parsePlainDecimal(String input) {
    var cleaned = input.replaceAll(RegExp(r'[\s\u00A0\u202F\u2009]+'), '').trim();
    if (cleaned.isEmpty) return null;
    if (RegExp(r'[-+eE]').hasMatch(cleaned)) return null;
    cleaned = cleaned.replaceAll(',', '.');
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return parsed == 0 ? 0.0 : parsed;
  }
}
