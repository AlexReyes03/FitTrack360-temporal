import 'package:flutter/foundation.dart';

import '../../../core/units/measurement_units.dart';
import '../../../core/units/units_preference.dart';
import '../domain/workout_limits.dart';
import '../domain/workout_session_draft.dart';
import '../../../core/format/app_format.dart';

/// Serie editable del registro manual: guarda el texto tal como se escribe
/// para poder marcar el error en el campo sin convertirlo a 0 o -1.
class EditableSessionSet {
  EditableSessionSet({
    required this.id,
    this.repsText = '',
    this.weightText = '0',
    this.originalWeightKg,
  });

  final String id;
  String repsText;
  String weightText;

  /// Kg guardados que precargan [weightText] (redondeado para mostrarse). Si
  /// el texto no cambia, se guardan estos kg con su precisión.
  final double? originalWeightKg;
  bool repsTouched = false;
  bool weightTouched = false;
}

/// Ejercicio del registro manual con sus series.
class EditableExerciseBlock {
  EditableExerciseBlock({
    required this.exerciseId,
    required this.name,
    required List<EditableSessionSet> sets,
  }) : sets = [...sets];

  final String exerciseId;
  final String name;
  final List<EditableSessionSet> sets;
}

/// Ejercicio quitado, para poder restaurarlo con «Deshacer».
class RemovedExercise {
  const RemovedExercise._(this.index, this.block);

  final int index;
  final EditableExerciseBlock block;
}

/// ViewModel del editor de series de un registro manual o una edición.
///
/// El peso se escribe en la unidad elegida en Perfil (UX-14) y se convierte a
/// kg al construir [sets]; el API siempre recibe kg. Las unidades se fijan al
/// abrir el editor para no reinterpretar lo que ya se escribió.
class SessionEditorViewModel extends ChangeNotifier {
  SessionEditorViewModel({
    WorkoutSessionDraft? initial,
    MeasurementUnits? units,
  }) : units = units ?? appUnitsPreference.value {
    if (initial != null) _loadDraft(initial);
  }

  static const int maxReps = WorkoutLimits.maxReps;
  static const double maxWeightKg = WorkoutLimits.maxWeightKg;
  static const int maxSets = WorkoutLimits.maxSets;

  /// Unidades en que se muestra y captura el peso.
  final MeasurementUnits units;

  /// Etiqueta del campo de peso (`Peso (kg)` o `Peso (lb)`).
  String get weightLabel => 'Peso (${units.weightSymbol})';

  double get _maxWeightInput => units.maxWeightInput(maxWeightKg);

  final List<EditableExerciseBlock> _blocks = [];
  int _nextId = 0;
  bool _showAllErrors = false;
  bool _dirty = false;
  bool _disposed = false;

  /// Se intentó agregar una serie o un ejercicio y no cabía en [maxSets].
  bool _setsLimitReached = false;

  List<EditableExerciseBlock> get blocks => List.unmodifiable(_blocks);

  /// true cuando la persona cambió algo respecto a lo que se cargó.
  bool get dirty => _dirty;

  /// Total de series de la sesión, sumando todos los ejercicios.
  int get totalSets =>
      _blocks.fold(0, (total, block) => total + block.sets.length);

  /// Error del límite de series: al intentar pasar de [maxSets] o si un
  /// borrador cargado ya lo supera.
  String? get setsError => (_setsLimitReached || totalSets > maxSets)
      ? WorkoutLimits.maxSetsError
      : null;

  bool get isValid {
    if (totalSets > maxSets) return false;
    for (final block in _blocks) {
      for (final set in block.sets) {
        if (_repsError(set.repsText) != null) return false;
        if (_weightError(set.weightText) != null) return false;
      }
    }
    return true;
  }

  /// Muestra los errores de todos los campos, aunque no se hayan tocado.
  void revealErrors() {
    _showAllErrors = true;
    _notify();
  }

  String? repsError(int block, int set) {
    final item = _blocks[block].sets[set];
    if (!_showAllErrors && !item.repsTouched) return null;
    return _repsError(item.repsText);
  }

  String? weightError(int block, int set) {
    final item = _blocks[block].sets[set];
    if (!_showAllErrors && !item.weightTouched) return null;
    return _weightError(item.weightText);
  }

  void addExercise({required String exerciseId, required String name}) {
    if (!_fits(1)) return;
    _blocks.add(
      EditableExerciseBlock(
        exerciseId: exerciseId,
        name: name,
        sets: [EditableSessionSet(id: _newId(), repsText: '10')],
      ),
    );
    _changed();
  }

  RemovedExercise removeExercise(int index) {
    final block = _blocks.removeAt(index);
    _setsLimitReached = false;
    _changed();
    return RemovedExercise._(index, block);
  }

  void restoreExercise(RemovedExercise removed) {
    if (!_fits(removed.block.sets.length)) return;
    final index = removed.index.clamp(0, _blocks.length);
    _blocks.insert(index, removed.block);
    _changed();
  }

  void addSet(int block) {
    if (!_fits(1)) return;
    final sets = _blocks[block].sets;
    final last = sets.isEmpty ? null : sets.last;
    sets.add(
      EditableSessionSet(
        id: _newId(),
        repsText: last?.repsText ?? '10',
        weightText: last?.weightText ?? '0',
        originalWeightKg: last?.originalWeightKg,
      ),
    );
    _changed();
  }

  void removeSet(int block, int set) {
    final sets = _blocks[block].sets;
    if (sets.length <= 1) return;
    sets.removeAt(set);
    _setsLimitReached = false;
    _changed();
  }

  void setReps(int block, int set, String value) {
    final item = _blocks[block].sets[set];
    item
      ..repsText = value
      ..repsTouched = true;
    _changed();
  }

  void setWeight(int block, int set, String value) {
    final item = _blocks[block].sets[set];
    item
      ..weightText = value
      ..weightTouched = true;
    _changed();
  }

  void incrementReps(int block, int set) {
    final current = int.tryParse(_blocks[block].sets[set].repsText) ?? 0;
    setReps(block, set, '${(current + 1).clamp(1, maxReps)}');
  }

  void decrementReps(int block, int set) {
    final current = int.tryParse(_blocks[block].sets[set].repsText) ?? 0;
    setReps(block, set, current <= 1 ? '1' : '${current - 1}');
  }

  void incrementWeight(int block, int set) {
    final current = _parseWeight(_blocks[block].sets[set].weightText) ?? 0;
    final next = (current + units.weightStep)
        .clamp(0, _maxWeightInput)
        .toDouble();
    setWeight(block, set, MeasurementUnits.inputNumber(next));
  }

  void decrementWeight(int block, int set) {
    final current = _parseWeight(_blocks[block].sets[set].weightText) ?? 0;
    final next = current - units.weightStep;
    setWeight(block, set, MeasurementUnits.inputNumber(next <= 0 ? 0 : next));
  }

  /// Ejercicios en el orden actual (solo tiene sentido si [isValid]).
  List<PlannedExercise> get exercises => [
    for (var i = 0; i < _blocks.length; i++)
      PlannedExercise(
        exerciseId: _blocks[i].exerciseId,
        exerciseName: _blocks[i].name,
        position: i,
        targetSets: _blocks[i].sets.length,
        targetReps: int.tryParse(_blocks[i].sets.first.repsText) ?? 1,
      ),
  ];

  /// Series con orden global consecutivo (solo tiene sentido si [isValid]).
  List<PlannedSet> get sets {
    var order = 0;
    return [
      for (final block in _blocks)
        for (final set in block.sets)
          PlannedSet(
            exerciseId: block.exerciseId,
            order: ++order,
            weightKg:
                units.weightInputToKg(
                  set.weightText,
                  originalKg: set.originalWeightKg,
                ) ??
                0,
            reps: int.tryParse(set.repsText) ?? 0,
          ),
    ];
  }

  void _loadDraft(WorkoutSessionDraft draft) {
    final ordered = [...draft.exercises]
      ..sort((a, b) => a.position.compareTo(b.position));
    for (final exercise in ordered) {
      final exact = draft.sets
          ?.where((s) => s.exerciseId == exercise.exerciseId)
          .toList();
      final sets = exact != null && exact.isNotEmpty
          ? [
              for (final set in exact)
                EditableSessionSet(
                  id: _newId(),
                  repsText: '${set.reps}',
                  weightText: units.weightInput(set.weightKg),
                  originalWeightKg: set.weightKg,
                ),
            ]
          : [
              for (var i = 0; i < exercise.targetSets; i++)
                EditableSessionSet(
                  id: _newId(),
                  repsText: '${exercise.targetReps}',
                ),
            ];
      _blocks.add(
        EditableExerciseBlock(
          exerciseId: exercise.exerciseId,
          name: exercise.exerciseName.isEmpty
              ? 'Ejercicio ${exercise.exerciseId}'
              : exercise.exerciseName,
          sets: sets.isEmpty
              ? [EditableSessionSet(id: _newId(), repsText: '10')]
              : sets,
        ),
      );
    }
  }

  /// true si [additionalSets] caben en la sesión; si no, enciende el error.
  bool _fits(int additionalSets) {
    if (totalSets + additionalSets <= maxSets) return true;
    _setsLimitReached = true;
    _notify();
    return false;
  }

  String _newId() => 'set-${_nextId++}';

  static String? _repsError(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return 'Indica las repeticiones';
    final value = int.tryParse(text);
    if (value == null || value < 1 || value > maxReps) {
      return 'De 1 a ${AppFormat.number(maxReps)}';
    }
    return null;
  }

  String? _weightError(String raw) {
    if (raw.trim().isEmpty) return null; // Vacío = peso corporal (0 kg).
    final value = _parseWeight(raw);
    if (value == null || value < 0 || units.weightToKg(value) > maxWeightKg) {
      return 'De 0 a ${units.maxWeightLabel(maxWeightKg)}';
    }
    return null;
  }

  static double? _parseWeight(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text.replaceAll(',', '.'));
    return value != null && value.isFinite ? value : null;
  }

  void _changed() {
    _dirty = true;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
