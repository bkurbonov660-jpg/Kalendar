import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ritm/data/services/currency_api_service.dart';
import 'package:ritm/domain/models/app_currency.dart';
import 'package:ritm/ui/core/formatters.dart';

void main() {
  group('CurrencyApiService', () {
    test('parseCbrJson skips entries with missing/invalid Nominal instead of 1000x inflation', () {
      final raw = jsonEncode({
        'Valute': {
          'USD': {'Nominal': 1, 'Value': 82.5},
          'KZT': {'Nominal': 0, 'Value': 17.8}, // invalid Nominal
          'UZS': {'Nominal': 'bad', 'Value': 67.2}, // invalid Nominal
          'TJS': {'Value': 91.0}, // missing Nominal
          'EUR': {'Nominal': 1, 'Value': 95.25},
        },
      });
      final snap = CurrencyApiService.parseCbrJson(raw);
      expect(snap, isNotNull);
      expect(snap!.source, 'ЦБ РФ');
      expect(snap.rateFor(AppCurrency.usd), 82.5);
      expect(snap.rateFor(AppCurrency.eur), 95.25);
      // Unparsed currencies must NOT be padded with defaults!
      expect(snap.rubPerUnit.containsKey(AppCurrency.kzt), isFalse);
      expect(snap.rubPerUnit.containsKey(AppCurrency.uzs), isFalse);
      expect(snap.rubPerUnit.containsKey(AppCurrency.tjs), isFalse);
      expect(snap.rubPerUnit[AppCurrency.rub], 1.0);
    });

    test('parseErApiJson rejects non-success and non-RUB base_code', () {
      final wrongBase = jsonEncode({
        'result': 'success',
        'base_code': 'USD',
        'rates': {'EUR': 0.9, 'RUB': 82.0},
      });
      expect(CurrencyApiService.parseErApiJson(wrongBase), isNull);

      final failedResult = jsonEncode({
        'result': 'error',
        'base_code': 'RUB',
        'rates': {'USD': 0.012},
      });
      expect(CurrencyApiService.parseErApiJson(failedResult), isNull);

      final ok = jsonEncode({
        'result': 'success',
        'base_code': 'RUB',
        'rates': {'USD': 0.0125, 'EUR': 0.01},
      });
      final snap = CurrencyApiService.parseErApiJson(ok);
      expect(snap, isNotNull);
      expect(snap!.rateFor(AppCurrency.usd), closeTo(80.0, 0.001));
      expect(snap.rateFor(AppCurrency.eur), closeTo(100.0, 0.001));
      expect(snap.rubPerUnit.containsKey(AppCurrency.kzt), isFalse);
    });

    test('malformed JSON returns null safely', () {
      expect(CurrencyApiService.parseCbrJson('{not valid'), isNull);
      expect(CurrencyApiService.parseErApiJson('{not valid'), isNull);
    });

    test('partial API snapshot preserves cached rates and manual overrides', () {
      final cached = ExchangeRateSnapshot(
        rubPerUnit: {
          AppCurrency.rub: 1.0,
          AppCurrency.usd: 99.0,
          AppCurrency.kzt: 0.19,
          AppCurrency.eur: 90.0,
        },
        updatedAt: DateTime(2026, 12, 27),
        source: 'ЦБ РФ',
        manualCurrencies: const {AppCurrency.usd},
      );
      final partial = CurrencyApiService.parseCbrJson(
        jsonEncode({
          'Valute': {
            'USD': {'Nominal': 1, 'Value': 82.0},
            'EUR': {'Nominal': 1, 'Value': 95.0},
          },
        }),
      )!;
      final merged = cached.mergedWithApiRates(partial);
      expect(merged.rateFor(AppCurrency.usd), 99.0); // manual protected
      expect(merged.rateFor(AppCurrency.eur), 95.0); // updated from API
      expect(merged.rateFor(AppCurrency.kzt), 0.19); // cached preserved!
      expect(merged.isManual(AppCurrency.usd), isTrue);
      expect(merged.source, contains('+ ручные'));

      final cleared = merged.withoutManualRate(AppCurrency.usd);
      expect(cleared.isManual(AppCurrency.usd), isFalse);
      expect(cleared.rateFor(AppCurrency.usd), AppCurrency.usd.defaultRubPerUnit);
      expect(cleared.isStale, isTrue);
      expect(cleared.source, isNot(contains('+ ручные')));
    });

    test('withoutManualRate on manual-only offline snapshot reverts to fallback', () {
      final manual = ExchangeRateSnapshot.fallback().withManualRate(
        AppCurrency.usd,
        120.0,
      );
      expect(manual.source, 'Ручной курс');
      expect(manual.isFallback, isFalse);
      final cleared = manual.withoutManualRate(AppCurrency.usd);
      expect(cleared.isFallback, isTrue);
      expect(cleared.source, 'Базовый офлайн-курс');
      expect(cleared.rateFor(AppCurrency.usd), AppCurrency.usd.defaultRubPerUnit);
    });

    test('http response without charset decodes UTF-8 properly', () {
      final body = jsonEncode({
        'Valute': {
          'USD': {'Name': 'Доллар США', 'Nominal': 1, 'Value': 83.25},
        },
      });
      final resp = http.Response.bytes(
        Uint8List.fromList(utf8.encode(body)),
        200,
        headers: {'content-type': 'application/json'},
      );
      expect(utf8.decode(resp.bodyBytes), contains('Доллар США'));
      final parsed = CurrencyApiService.parseCbrJson(utf8.decode(resp.bodyBytes));
      expect(parsed?.rateFor(AppCurrency.usd), 83.25);
    });
  });

  group('Exchange rate decimal parsing', () {
    test('parsePlainDecimal handles 3-decimal rates without 1000x corruption', () {
      expect(AppFormatters.parsePlainDecimal('92,345'), 92.345);
      expect(AppFormatters.parsePlainDecimal('92.345'), 92.345);
      expect(AppFormatters.parsePlainDecimal('0,178'), 0.178);
      expect(AppFormatters.parsePlainDecimal('0,00672'), 0.00672);
      expect(AppFormatters.parsePlainDecimal('101,425'), 101.425);
      expect(AppFormatters.parsePlainDecimal('-5'), isNull);
      expect(AppFormatters.parsePlainDecimal('1e5'), isNull);
    });
  });
}
