/// Supported tax regimes for gross/net income calculation.
enum TaxRegime {
  none(
    id: 'none',
    label: 'Без налога',
    shortLabel: '0%',
    defaultRate: 0.0,
    description: 'Доход уже указан чистыми на руки',
  ),
  npd(
    id: 'npd',
    label: 'Самозанятость (НПД)',
    shortLabel: '6%',
    defaultRate: 0.06,
    description: 'Налог на профессиональный доход',
  ),
  ndfl(
    id: 'ndfl',
    label: 'НДФЛ',
    shortLabel: '13%',
    defaultRate: 0.13,
    description: 'Стандартная ставка налога на доход',
  ),
  custom(
    id: 'custom',
    label: 'Своя ставка',
    shortLabel: 'Своя',
    defaultRate: 0.10,
    description: 'Любой процент для вашей страны',
  );

  const TaxRegime({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.defaultRate,
    required this.description,
  });

  final String id;
  final String label;
  final String shortLabel;
  final double defaultRate;
  final String description;

  static TaxRegime fromId(String? id) {
    for (final regime in TaxRegime.values) {
      if (regime.id == id) return regime;
    }
    return TaxRegime.none;
  }
}

enum TaxPeriod {
  month(id: 'month', label: 'Месяц'),
  quarter(id: 'quarter', label: 'Квартал'),
  year(id: 'year', label: 'Год');

  const TaxPeriod({required this.id, required this.label});
  final String id;
  final String label;

  static TaxPeriod fromId(String? id) {
    for (final p in TaxPeriod.values) {
      if (p.id == id) return p;
    }
    return TaxPeriod.month;
  }
}
