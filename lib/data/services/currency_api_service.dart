import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/app_currency.dart';

/// Fetches daily exchange rates from open public APIs (CBR primary, open.er-api fallback).
class CurrencyApiService {
  CurrencyApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const int _maxResponseBytes = 2 * 1024 * 1024;

  static final Uri _cbrUri =
      Uri.parse('https://www.cbr-xml-daily.ru/daily_json.js');
  static final Uri _erApiUri =
      Uri.parse('https://open.er-api.com/v6/latest/RUB');

  Future<ExchangeRateSnapshot> fetchLatestRates() async {
    try {
      final response =
          await _client.get(_cbrUri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final rawBody = _decodeUtf8Body(response);
        if (rawBody != null) {
          final snapshot = parseCbrJson(rawBody);
          if (snapshot != null) return snapshot;
        }
      }
    } catch (_) {
      // Fall through to secondary API.
    }

    try {
      final response =
          await _client.get(_erApiUri).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final rawBody = _decodeUtf8Body(response);
        if (rawBody != null) {
          final snapshot = parseErApiJson(rawBody);
          if (snapshot != null) return snapshot;
        }
      }
    } catch (_) {
      // Handled by caller fallback.
    }

    throw const CurrencyFetchException(
      'Не удалось обновить курсы. Используются сохранённые значения.',
    );
  }

  static String? _decodeUtf8Body(http.Response response) {
    if (response.bodyBytes.length > _maxResponseBytes) return null;
    try {
      return utf8.decode(response.bodyBytes);
    } on FormatException {
      return null;
    }
  }

  static double? _parsePositiveFinite(dynamic raw) {
    final v = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
    if (v == null || !v.isFinite || v <= 0) return null;
    return v;
  }

  static ExchangeRateSnapshot? parseCbrJson(String rawBody) {
    if (rawBody.length > _maxResponseBytes) return null;
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final valute = decoded['Valute'];
    if (valute is! Map<String, dynamic>) return null;

    final rates = <AppCurrency, double>{AppCurrency.rub: 1.0};
    var parsedCount = 0;
    for (final currency in AppCurrency.values) {
      if (currency == AppCurrency.rub) continue;
      final entry = valute[currency.code];
      if (entry is Map) {
        final nominal = _parsePositiveFinite(entry['Nominal']);
        final value = _parsePositiveFinite(entry['Value']);
        if (nominal != null && value != null) {
          final rate = value / nominal;
          if (rate.isFinite && rate > 0) {
            rates[currency] = rate;
            parsedCount++;
          }
        }
      }
    }

    if (parsedCount == 0) return null;

    return ExchangeRateSnapshot(
      rubPerUnit: rates,
      updatedAt: DateTime.now(),
      source: 'ЦБ РФ',
      isFallback: false,
    );
  }

  static ExchangeRateSnapshot? parseErApiJson(String rawBody) {
    if (rawBody.length > _maxResponseBytes) return null;
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawBody);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['result'] != 'success' || decoded['base_code'] != 'RUB') {
      return null;
    }
    final map = decoded['rates'];
    if (map is! Map<String, dynamic>) return null;

    final rates = <AppCurrency, double>{AppCurrency.rub: 1.0};
    var parsedCount = 0;
    for (final currency in AppCurrency.values) {
      if (currency == AppCurrency.rub) continue;
      final unitsPerRub = _parsePositiveFinite(map[currency.code]);
      if (unitsPerRub != null) {
        final rate = 1.0 / unitsPerRub;
        if (rate.isFinite && rate > 0) {
          rates[currency] = rate;
          parsedCount++;
        }
      }
    }

    if (parsedCount == 0) return null;

    return ExchangeRateSnapshot(
      rubPerUnit: rates,
      updatedAt: DateTime.now(),
      source: 'open.er-api.com',
      isFallback: false,
    );
  }

  void dispose() => _client.close();
}

class CurrencyFetchException implements Exception {
  const CurrencyFetchException(this.message);
  final String message;

  @override
  String toString() => message;
}
