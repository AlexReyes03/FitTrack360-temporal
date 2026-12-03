import 'workout_session.dart';

/// Página del historial `GET /api/v1/workouts` (AUD-07): mismo sobre que
/// `GET /exercises` (`items`, `total`, `page`, `pageSize`).
class WorkoutPage {
  const WorkoutPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<WorkoutSession> items;
  final int total;
  final int page;
  final int pageSize;

  /// Hay más sesiones después de esta página.
  bool get hasNext => items.isNotEmpty && page * pageSize < total;

  /// Acepta el sobre y, como degradación (API anterior a AUD-07), un array
  /// plano: en ese caso es una sola página y `total` es lo recibido.
  factory WorkoutPage.fromJson(
    Object? json, {
    required int page,
    required int pageSize,
  }) {
    if (json is List) {
      final items = List<WorkoutSession>.unmodifiable(
        json.whereType<Map<String, dynamic>>().map(WorkoutSession.fromJson),
      );
      return WorkoutPage(
        items: items,
        total: items.length,
        page: 1,
        pageSize: items.isEmpty ? pageSize : items.length,
      );
    }
    if (json is Map<String, dynamic> && json['items'] is List) {
      final items = List<WorkoutSession>.unmodifiable(
        (json['items'] as List).whereType<Map<String, dynamic>>().map(
          WorkoutSession.fromJson,
        ),
      );
      return WorkoutPage(
        items: items,
        total: _int(json['total'], items.length),
        page: _int(json['page'], page),
        pageSize: _int(json['pageSize'], pageSize),
      );
    }
    throw const FormatException('Respuesta del historial inválida');
  }

  static int _int(Object? value, int fallback) =>
      value is num && value >= 0 ? value.toInt() : fallback;
}
