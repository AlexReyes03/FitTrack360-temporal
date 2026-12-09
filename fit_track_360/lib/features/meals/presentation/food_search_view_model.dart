import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/async_state.dart';
import '../../../core/network/api_client.dart';
import '../domain/food_item.dart';
import '../domain/food_search_repository.dart';
import '../domain/macros.dart';
import '../domain/meal_entry.dart';
import '../domain/meal_item_input.dart';
import '../domain/meal_type.dart';

/// Búsqueda USDA con debounce, porción y comida de destino (W11-FE-04.3).
class FoodSearchViewModel extends ChangeNotifier {
  FoodSearchViewModel(
    this._repository, {
    this._destination = MealType.breakfast,
  });

  static const debounceDuration = Duration(milliseconds: 400);
  static const minQueryLength = 2;

  final FoodSearchRepository _repository;

  Timer? _debounce;
  int _requestId = 0;
  bool _disposed = false;

  /// null mientras no hay búsqueda.
  AsyncState<List<FoodItem>>? _results;
  AsyncState<List<FoodItem>>? get results => _results;

  bool _sessionExpired = false;
  bool get sessionExpired => _sessionExpired;

  FoodItem? _selected;
  FoodItem? get selected => _selected;

  double _portionG = 100;
  double get portionG => _portionG;

  MealType _destination;
  MealType get destination => _destination;

  /// Sin resultados, error o timeout del proxy: se ofrece captura manual.
  bool get offersManualCapture =>
      _results is AsyncEmpty<List<FoodItem>> ||
      _results is AsyncError<List<FoodItem>>;

  Macros get selectedMacros => _selected?.forPortion(_portionG) ?? Macros.zero;

  /// Término de la última búsqueda lanzada (o pendiente de debounce).
  String _term = '';

  void onQueryChanged(String query) {
    final term = query.trim();
    // Agregar un espacio al final no repite la búsqueda ni borra lo elegido.
    if (term == _term) return;
    _debounce?.cancel();
    _term = term;
    // Una respuesta en vuelo de un término anterior ya no debe pintarse.
    _requestId++;
    // El alimento elegido pertenece a la búsqueda anterior: sin esto, la
    // porción y «Agregar» seguían visibles para un alimento que ya no está
    // en la lista.
    _selected = null;
    if (term.length < minQueryLength) {
      _results = null;
      _notify();
      return;
    }
    _debounce = Timer(debounceDuration, () => _search(term));
    _notify();
  }

  /// Busca ya, sin esperar el debounce (tecla «Buscar» del teclado).
  void searchNow(String query) {
    final term = query.trim();
    if (term.length < minQueryLength) return;
    _debounce?.cancel();
    _term = term;
    _selected = null;
    _search(term);
  }

  /// Repite la última búsqueda (error, timeout o sin conexión).
  void retry() {
    if (_term.length < minQueryLength) return;
    _debounce?.cancel();
    _search(_term);
  }

  Future<void> _search(String term) async {
    final id = ++_requestId;
    _results = const AsyncLoading();
    _notify();
    try {
      final items = await _repository.search(term);
      if (id != _requestId) return;
      _results = AsyncState.fromData(items);
    } on SessionExpiredException {
      if (id != _requestId) return;
      _sessionExpired = true;
      _results = null;
    } catch (error, stackTrace) {
      if (id != _requestId) return;
      _results = AsyncError(error, stackTrace);
    }
    _notify();
  }

  void select(FoodItem? food) {
    _selected = food;
    _notify();
  }

  void setPortion(double grams) {
    _portionG = grams;
    _notify();
  }

  void setDestination(MealType type) {
    _destination = type;
    _notify();
  }

  /// Entrada para el alimento elegido; null si falta alimento o porción.
  NewMealEntry? buildEntry(DateTime eatenAt) {
    final food = _selected;
    if (food == null || _portionG <= 0) return null;
    return NewMealEntry(
      mealType: _destination,
      eatenAt: eatenAt,
      name: food.name,
      fdcId: food.fdcId?.toString(),
      portionG: _portionG,
      macros: food.forPortion(_portionG),
    );
  }

  /// Captura manual: los macros son los de la porción capturada.
  /// null si falta nombre, la porción no es positiva, hay macros negativos,
  /// los macros suman más gramos que la porción o las calorías no coinciden
  /// con los macros (reglas de [MealItemInput.validate]). Para mostrar el
  /// error de cada campo, la vista valida antes con [MealItemInput].
  NewMealEntry? buildManualEntry({
    required String name,
    required double? portionG,
    required Macros? macros,
    required DateTime eatenAt,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || portionG == null || portionG <= 0) return null;
    if (macros == null ||
        [
          macros.kcal,
          macros.proteinG,
          macros.carbsG,
          macros.fatG,
        ].any((value) => value < 0)) {
      return null;
    }
    if (macros.proteinG + macros.carbsG + macros.fatG > portionG ||
        !MacroEnergy.isCoherent(macros)) {
      return null;
    }
    return NewMealEntry(
      mealType: _destination,
      eatenAt: eatenAt,
      name: trimmed,
      portionG: portionG,
      macros: macros,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
