import 'dart:async';
import 'dart:convert';

import '../../../core/network/api_client.dart';
import '../domain/food_item.dart';
import '../domain/food_search_repository.dart';
import '../domain/macros.dart';
import 'meals_api_repository.dart';

/// FoodSearchRepository contra el proxy propio (`fit_track_api/src/foods/`,
/// PR #153): `GET /api/v1/foods/search?q=` → arreglo de FoodItemDto
/// `{fdcId: number, description, name, servingG: 100, kcal, proteinG,
/// carbsG, fatG, brandOwner?}` por 100 g (también acepta `{items}`).
/// Nunca llama a USDA directo. Cualquier respuesta distinta de 200 (400 por
/// `q` vacío o > 120, 503 USDA_UNAVAILABLE, otros 4xx/5xx), un payload
/// inesperado o un timeout se traducen en [FoodSearchUnavailableException];
/// [SessionExpiredException] se propaga para redirigir a `/login`.
class FoodsApiRepository implements FoodSearchRepository {
  FoodsApiRepository({
    required this._get,
    this.timeout = const Duration(seconds: 10),
  });

  factory FoodsApiRepository.fromClient(ApiClient client) =>
      FoodsApiRepository(get: client.get);

  final GetRequest _get;

  /// Mayor que el timeout de 5 s del proxy hacia USDA: si USDA tarda, el
  /// proxy alcanza a responder (503) antes de que la app corte por su cuenta.
  final Duration timeout;

  @override
  Future<List<FoodItem>> search(String query) async {
    final path = '/api/v1/foods/search?q=${Uri.encodeQueryComponent(query)}';
    try {
      final response = await _get(path).timeout(timeout);
      if (response.statusCode != 200) {
        throw const FoodSearchUnavailableException();
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      final items = body is Map<String, dynamic> ? body['items'] : body;
      if (items is! List) throw const FoodSearchUnavailableException();
      // Un elemento malformado se omite en vez de tirar toda la búsqueda.
      return [
        for (final item in items)
          if (item is Map<String, dynamic>) _fromJson(item),
      ];
    } on SessionExpiredException {
      rethrow;
    } on FoodSearchUnavailableException {
      rethrow;
    } catch (_) {
      throw const FoodSearchUnavailableException();
    }
  }

  static FoodItem _fromJson(Map<String, dynamic> json) {
    double n(String key) {
      final value = json[key];
      return value is num && value.isFinite && value >= 0
          ? value.toDouble()
          : 0;
    }

    String? text(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    final serving = json['servingG'];
    final fdcId = json['fdcId'];
    return FoodItem(
      fdcId: fdcId is num ? fdcId.toInt() : null,
      name: text('description') ?? text('name') ?? 'Sin nombre',
      baseServingG: serving is num && serving > 0 ? serving.toDouble() : 100,
      macros: Macros(
        kcal: n('kcal'),
        proteinG: n('proteinG'),
        carbsG: n('carbsG'),
        fatG: n('fatG'),
      ),
      brandOwner: text('brandOwner'),
    );
  }
}
