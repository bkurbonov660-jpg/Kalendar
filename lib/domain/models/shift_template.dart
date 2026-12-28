import 'shift.dart';

/// Reusable shift preset with default time and pay rate for fast 1-tap filling.
class ShiftTemplate {
  const ShiftTemplate({
    required this.id,
    required this.name,
    required this.type,
    required this.startTime,
    required this.endTime,
    this.defaultIncome = 0,
  });

  final String id;
  final String name;
  final ShiftType type;
  final String startTime;
  final String endTime;
  final double defaultIncome;

  Shift toShift(String dateKey) => Shift(
    dateKey: dateKey,
    type: type,
    income: type == ShiftType.off ? 0 : defaultIncome,
    startTime: startTime,
    endTime: endTime,
  );

  ShiftTemplate copyWith({
    String? id,
    String? name,
    ShiftType? type,
    String? startTime,
    String? endTime,
    double? defaultIncome,
  }) => ShiftTemplate(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
    defaultIncome: defaultIncome ?? this.defaultIncome,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'type': type.id,
    'start_time': startTime,
    'end_time': endTime,
    'default_income': defaultIncome,
  };

  factory ShiftTemplate.fromMap(Map<String, dynamic> map) {
    final rawId = map['id'];
    final id = rawId == null ? '' : rawId.toString().trim();
    if (id.isEmpty) {
      throw const FormatException('У шаблона отсутствует идентификатор.');
    }
    final rawIncome = map['default_income'];
    final parsedIncome = rawIncome is num
        ? rawIncome.toDouble()
        : double.tryParse(rawIncome?.toString() ?? '');
    final type = ShiftType.fromId(map['type']?.toString());
    final rawStart = map['start_time']?.toString().trim();
    final rawEnd = map['end_time']?.toString().trim();
    return ShiftTemplate(
      id: id,
      name: (map['name'] ?? 'Смена').toString(),
      type: type,
      startTime: (rawStart != null && rawStart.isNotEmpty)
          ? rawStart
          : type.defaultStart,
      endTime: (rawEnd != null && rawEnd.isNotEmpty)
          ? rawEnd
          : type.defaultEnd,
      defaultIncome:
          (parsedIncome != null && parsedIncome.isFinite && parsedIncome >= 0)
              ? parsedIncome
              : 0.0,
    );
  }

  static List<ShiftTemplate> defaults() => const [
    ShiftTemplate(
      id: 'tpl_day',
      name: 'Дневная',
      type: ShiftType.day,
      startTime: '08:00',
      endTime: '20:00',
      defaultIncome: 0,
    ),
    ShiftTemplate(
      id: 'tpl_night',
      name: 'Ночная',
      type: ShiftType.night,
      startTime: '20:00',
      endTime: '08:00',
      defaultIncome: 0,
    ),
    ShiftTemplate(
      id: 'tpl_24h',
      name: 'Сутки',
      type: ShiftType.fullDay,
      startTime: '08:00',
      endTime: '08:00',
      defaultIncome: 0,
    ),
    ShiftTemplate(
      id: 'tpl_off',
      name: 'Выходной',
      type: ShiftType.off,
      startTime: '00:00',
      endTime: '00:00',
      defaultIncome: 0,
    ),
  ];
}
