import 'package:material_ui/material_ui.dart';

/// Supported currencies shared across Ritm & Finora.
enum AppCurrency {
  rub(
    code: 'RUB',
    symbol: '₽',
    nameRu: 'Российский рубль',
    shortNameRu: 'Рубли',
    flag: '🇷🇺',
    decimals: 0,
    defaultRubPerUnit: 1.0,
  ),
  tjs(
    code: 'TJS',
    symbol: 'с.',
    nameRu: 'Таджикский сомони',
    shortNameRu: 'Сомони',
    flag: '🇹🇯',
    decimals: 2,
    defaultRubPerUnit: 8.85,
  ),
  uzs(
    code: 'UZS',
    symbol: 'сўм',
    nameRu: 'Узбекский сум',
    shortNameRu: 'Сумы',
    flag: '🇺🇿',
    decimals: 0,
    defaultRubPerUnit: 0.00672,
  ),
  kzt(
    code: 'KZT',
    symbol: '₸',
    nameRu: 'Казахстанский тенге',
    shortNameRu: 'Тенге',
    flag: '🇰🇿',
    decimals: 0,
    defaultRubPerUnit: 0.178,
  ),
  usd(
    code: 'USD',
    symbol: r'$',
    nameRu: 'Доллар США',
    shortNameRu: 'Доллары',
    flag: '🇺🇸',
    decimals: 2,
    defaultRubPerUnit: 81.90,
  ),
  eur(
    code: 'EUR',
    symbol: '€',
    nameRu: 'Евро',
    shortNameRu: 'Евро',
    flag: '🇪🇺',
    decimals: 2,
    defaultRubPerUnit: 95.40,
  ),
  krw(
    code: 'KRW',
    symbol: '₩',
    nameRu: 'Корейская вона',
    shortNameRu: 'Воны',
    flag: '🇰🇷',
    decimals: 0,
    defaultRubPerUnit: 0.0612,
  ),
  cny(
    code: 'CNY',
    symbol: '¥',
    nameRu: 'Китайский юань',
    shortNameRu: 'Юани',
    flag: '🇨🇳',
    decimals: 2,
    defaultRubPerUnit: 12.24,
  );

  const AppCurrency({
    required this.code,
    required this.symbol,
    required this.nameRu,
    required this.shortNameRu,
    required this.flag,
    required this.decimals,
    required this.defaultRubPerUnit,
  });

  final String code;
  final String symbol;
  final String nameRu;
  final String shortNameRu;
  final String flag;
  final int decimals;

  /// Baseline offline rate: how many Russian rubles equal 1 unit of this currency.
  final double defaultRubPerUnit;

  static AppCurrency? tryFromCode(String? code) {
    final normalized = (code ?? '').trim().toUpperCase();
    for (final currency in AppCurrency.values) {
      if (currency.code == normalized) return currency;
    }
    return null;
  }

  static AppCurrency fromCode(String? code) =>
      tryFromCode(code) ?? AppCurrency.rub;

  static Map<AppCurrency, double> defaultRates() => {
    for (final currency in AppCurrency.values)
      currency: currency.defaultRubPerUnit,
  };

  /// Converts [amount] from [from] to [to] using a RUB-per-unit rate table.
  static double convert({
    required double amount,
    required AppCurrency from,
    required AppCurrency to,
    required Map<AppCurrency, double> rubPerUnit,
  }) {
    if (!amount.isFinite) return 0.0;
    if (from == to) return amount;
    final rawFrom = from == AppCurrency.rub ? 1.0 : rubPerUnit[from];
    final rawTo = to == AppCurrency.rub ? 1.0 : rubPerUnit[to];
    final fromRate = (rawFrom != null && rawFrom.isFinite && rawFrom > 0)
        ? rawFrom
        : from.defaultRubPerUnit;
    final toRate = (rawTo != null && rawTo.isFinite && rawTo > 0)
        ? rawTo
        : to.defaultRubPerUnit;
    final converted = amount * fromRate / toRate;
    return converted.isFinite ? converted : 0.0;
  }
}

extension AppCurrencyStyle on AppCurrency {
  Color get accentColor => switch (this) {
    AppCurrency.rub => const Color(0xFF0F5E8C),
    AppCurrency.tjs => const Color(0xFF0B7A75),
    AppCurrency.uzs => const Color(0xFF15738F),
    AppCurrency.kzt => const Color(0xFF137A55),
    AppCurrency.usd => const Color(0xFF1A6B5C),
    AppCurrency.eur => const Color(0xFF1D4ED8),
    AppCurrency.krw => const Color(0xFF285E8E),
    AppCurrency.cny => const Color(0xFF0D6E8A),
  };
}

/// Snapshot of cached exchange rates persisted in SQLite.
class ExchangeRateSnapshot {
  const ExchangeRateSnapshot({
    required this.rubPerUnit,
    required this.updatedAt,
    required this.source,
    this.isFallback = false,
    this.manualCurrencies = const {},
  });

  final Map<AppCurrency, double> rubPerUnit;
  final DateTime updatedAt;
  final String source;
  final bool isFallback;
  final Set<AppCurrency> manualCurrencies;

  bool get isStale {
    if (isFallback) return true;
    final now = DateTime.now();
    if (now.isBefore(updatedAt)) return true;
    return now.difference(updatedAt) >= const Duration(hours: 24);
  }

  double rateFor(AppCurrency currency) {
    if (currency == AppCurrency.rub) return 1.0;
    final v = rubPerUnit[currency];
    if (v != null && v.isFinite && v > 0) return v;
    return currency.defaultRubPerUnit;
  }

  double convert(
    double amount, {
    required AppCurrency from,
    required AppCurrency to,
  }) => AppCurrency.convert(
    amount: amount,
    from: from,
    to: to,
    rubPerUnit: rubPerUnit,
  );

  double crossRate(AppCurrency base, AppCurrency quote) =>
      convert(1.0, from: base, to: quote);

  ExchangeRateSnapshot withManualRate(AppCurrency currency, double rubValue) {
    if (currency == AppCurrency.rub) return this;
    if (!rubValue.isFinite || rubValue <= 0) return this;
    final next = Map<AppCurrency, double>.from(rubPerUnit);
    next[AppCurrency.rub] = 1.0;
    next[currency] = rubValue;
    final nextManual = Set<AppCurrency>.from(manualCurrencies)
      ..remove(AppCurrency.rub)
      ..add(currency);
    final nextSource = isFallback || source == 'Ручной курс'
        ? 'Ручной курс'
        : (source.contains(' + ручные') ? source : '$source + ручные');
    return ExchangeRateSnapshot(
      rubPerUnit: Map.unmodifiable(next),
      updatedAt: updatedAt,
      source: nextSource,
      isFallback: false,
      manualCurrencies: Set.unmodifiable(nextManual),
    );
  }

  /// Removes a manual override for [currency], resetting it to the baseline
  /// rate and marking non-fallback snapshots stale so live rates refresh.
  ExchangeRateSnapshot withoutManualRate(AppCurrency currency) {
    if (!manualCurrencies.contains(currency)) return this;
    final next = Map<AppCurrency, double>.from(rubPerUnit);
    next[AppCurrency.rub] = 1.0;
    if (currency != AppCurrency.rub) {
      next[currency] = currency.defaultRubPerUnit;
    }
    final nextManual = Set<AppCurrency>.from(manualCurrencies)..remove(currency);
    if (nextManual.isEmpty && source == 'Ручной курс') {
      return ExchangeRateSnapshot(
        rubPerUnit: Map.unmodifiable(next),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
        source: 'Базовый офлайн-курс',
        isFallback: true,
        manualCurrencies: const {},
      );
    }
    final nextSource = nextManual.isEmpty
        ? source.replaceFirst(' + ручные', '')
        : source;
    return ExchangeRateSnapshot(
      rubPerUnit: Map.unmodifiable(next),
      updatedAt: (next.isNotEmpty && !isFallback)
          ? DateTime.fromMillisecondsSinceEpoch(0)
          : updatedAt,
      source: nextSource,
      isFallback: isFallback,
      manualCurrencies: Set.unmodifiable(nextManual),
    );
  }

  /// Applies refreshed API rates while preserving user-defined manual overrides
  /// and cached entries missing from partial API responses.
  ExchangeRateSnapshot mergedWithApiRates(ExchangeRateSnapshot fresh) {
    final next = Map<AppCurrency, double>.from(rubPerUnit);
    final cleanManual = <AppCurrency>{
      for (final c in manualCurrencies)
        if (c != AppCurrency.rub &&
            rubPerUnit[c] != null &&
            rubPerUnit[c]!.isFinite &&
            rubPerUnit[c]! > 0)
          c,
    };

    for (final entry in fresh.rubPerUnit.entries) {
      final c = entry.key;
      final rate = entry.value;
      if (c == AppCurrency.rub || cleanManual.contains(c)) continue;
      if (rate.isFinite && rate > 0) {
        next[c] = rate;
      }
    }
    next[AppCurrency.rub] = 1.0;

    final baseSource = fresh.source.replaceFirst(' + ручные', '');
    return ExchangeRateSnapshot(
      rubPerUnit: Map.unmodifiable(next),
      updatedAt: fresh.updatedAt,
      source: cleanManual.isEmpty ? baseSource : '$baseSource + ручные',
      isFallback: fresh.isFallback,
      manualCurrencies: Set.unmodifiable(cleanManual),
    );
  }

  bool isManual(AppCurrency currency) => manualCurrencies.contains(currency);

  factory ExchangeRateSnapshot.fallback() => ExchangeRateSnapshot(
    rubPerUnit: AppCurrency.defaultRates(),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    source: 'Базовый офлайн-курс',
    isFallback: true,
  );
}
