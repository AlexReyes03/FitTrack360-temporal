import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/connectivity_service.dart';
import '../../../core/widgets/guarded_pop_scope.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../design_system/components/glass_dialog.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../../design_system/widgets/ds_text_field.dart';
import '../domain/meal_item.dart';
import '../domain/meal_item_input.dart';
import 'meals_view_model.dart';

/// Edición de nombre, porción y macros de un MealItem ya guardado.
///
/// Valida con [MealItemInput] (errores por campo) y pide «¿Descartar
/// cambios?» al salir con cambios, con el botón Volver o el gesto del
/// sistema.
class MealItemFormPage extends StatefulWidget {
  const MealItemFormPage({
    super.key,
    required this.item,
    required this.onSave,
    this.connectivityService,
  });

  final MealItem item;
  final Future<MealMutationResult> Function(MealItem item) onSave;

  /// Fuente del banner «Sin conexión»; por defecto [ConnectivityService].
  final ConnectivityService? connectivityService;

  @override
  State<MealItemFormPage> createState() => _MealItemFormPageState();
}

class _MealItemFormPageState extends State<MealItemFormPage> {
  late final MealItemInput _initial = MealItemInput.fromItem(widget.item);
  late final _name = TextEditingController(text: _initial.name);
  late final _portion = TextEditingController(text: _initial.portion);
  late final _kcal = TextEditingController(text: _initial.kcal);
  late final _protein = TextEditingController(text: _initial.protein);
  late final _carbs = TextEditingController(text: _initial.carbs);
  late final _fat = TextEditingController(text: _initial.fat);
  late final Listenable _fields = Listenable.merge([
    _name,
    _portion,
    _kcal,
    _protein,
    _carbs,
    _fat,
  ]);

  late double _lastPortion = widget.item.servingG;

  bool _saving = false;

  /// Ya se confirmó la salida: el siguiente pop no vuelve a preguntar.
  bool _leaving = false;

  /// Error del guardado (red, operación en curso); los de captura van en
  /// [_fieldErrors].
  String? _error;
  Map<MealItemField, String> _fieldErrors = const {};

  MealItemInput get _input => MealItemInput(
    name: _name.text,
    portion: _portion.text,
    kcal: _kcal.text,
    protein: _protein.text,
    carbs: _carbs.text,
    fat: _fat.text,
  );

  bool get _dirty => _input.differsFrom(_initial);

  static String _number(double value) => MealItemInput.plainNumber(value);

  double? _parse(TextEditingController controller) =>
      parseNonNegativeNumber(controller.text);

  @override
  void dispose() {
    for (final controller in [_name, _portion, _kcal, _protein, _carbs, _fat]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Volver (botón o gesto): con cambios pide confirmación antes de salir.
  Future<void> _attemptLeave() async {
    if (_saving || _leaving) return;
    if (_dirty) {
      final discard = await showGlassConfirmDialog(
        context: context,
        title: '¿Descartar cambios?',
        message: 'Si sales ahora, perderás lo que capturaste.',
        confirmLabel: 'Descartar',
        cancelLabel: 'Seguir editando',
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    setState(() => _leaving = true);
    _back();
  }

  void _back() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      context.go('/app/comidas');
    }
  }

  void _onPortionChanged(String _) {
    final grams = _parse(_portion);
    if (grams == null || !grams.isFinite || grams <= 0 || _lastPortion <= 0) {
      return;
    }
    final ratio = grams / _lastPortion;
    for (final controller in [_kcal, _protein, _carbs, _fat]) {
      final value = _parse(controller);
      if (value == null || !value.isFinite) continue;
      controller.text = _number(value * ratio);
    }
    _lastPortion = grams;
    setState(() {
      _error = null;
      _fieldErrors = const {};
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final check = _input.validate();
    if (!check.isValid) {
      setState(() {
        _fieldErrors = check.errors;
        _error = null;
      });
      return;
    }

    final item = MealItem(
      id: widget.item.id,
      fdcId: widget.item.fdcId,
      name: check.name,
      servingG: check.portionG!,
      macros: check.macros!,
    );

    setState(() {
      _saving = true;
      _error = null;
      _fieldErrors = const {};
    });
    final result = await widget.onSave(item);
    if (!mounted) return;
    if (result == MealMutationResult.success ||
        result == MealMutationResult.notFound) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      _saving = false;
      _error = result == MealMutationResult.busy
          ? 'Espera a que termine la operación en curso.'
          : 'No se pudo guardar el alimento. Intenta de nuevo.';
    });
  }

  /// Al corregir un campo se quita su error; los demás se conservan.
  void _clearError(MealItemField field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors = Map.of(_fieldErrors)..remove(field));
  }

  Widget _numberField(
    String key,
    TextEditingController controller,
    String label,
    MealItemField field, {
    ValueChanged<String>? onChanged,
    bool last = false,
  }) => DsTextField(
    key: Key(key),
    controller: controller,
    label: label,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    // El teclado avanza campo por campo y el último guarda (UX-06, #226).
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    onSubmitted: last ? (_) => _save() : null,
    enabled: !_saving,
    errorText: _fieldErrors[field],
    onChanged: onChanged ?? (_) => _clearError(field),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _fields,
      // QA-08: con `GuardedPopScope` el gesto de borde de iOS también
      // pregunta en lugar de quedarse bloqueado sin aviso.
      builder: (context, _) => GuardedPopScope(
        canPop: _leaving || (!_saving && !_dirty),
        onBlockedPop: _attemptLeave,
        child: AppScaffoldTemplate(
          header: PageHeader(
            title: 'Editar alimento',
            onBack: _saving ? null : _attemptLeave,
          ),
          body: SafeArea(
            // El botón queda fijo debajo de la lista: los errores por campo
            // hacen crecer el formulario, pero no lo empujan fuera de la vista.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _form()),
                _footer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _form() => ListView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.sm,
    ),
    children: [
      // Mismo aviso sin red que el resto de las subpantallas (UX-03, #223).
      // No hay nada que recargar: «Reintentar» solo vuelve a medir la red.
      OfflineBanner(service: widget.connectivityService, onRetry: () {}),
      DsTextField(
        key: const Key('edit-name'),
        controller: _name,
        label: 'Nombre',
        textInputAction: TextInputAction.next,
        textCapitalization: TextCapitalization.sentences,
        // Sin autocorrección: «Avena casera» no debe volverse «Avena camera».
        autocorrect: false,
        enableSuggestions: false,
        enabled: !_saving,
        errorText: _fieldErrors[MealItemField.name],
        onChanged: (_) => _clearError(MealItemField.name),
      ),
      const SizedBox(height: AppSpacing.sm),
      _numberField(
        'edit-portion',
        _portion,
        'Porción (g)',
        MealItemField.portion,
        onChanged: _onPortionChanged,
      ),
      const SizedBox(height: AppSpacing.sm),
      _numberField('edit-kcal', _kcal, 'Calorías (kcal)', MealItemField.kcal),
      const SizedBox(height: AppSpacing.sm),
      _numberField(
        'edit-protein',
        _protein,
        'Proteína (g)',
        MealItemField.protein,
      ),
      const SizedBox(height: AppSpacing.sm),
      _numberField(
        'edit-carbs',
        _carbs,
        'Carbohidratos (g)',
        MealItemField.carbs,
      ),
      const SizedBox(height: AppSpacing.sm),
      _numberField(
        'edit-fat',
        _fat,
        'Grasa (g)',
        MealItemField.fat,
        last: true,
      ),
    ],
  );

  Widget _footer() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.xs,
      AppSpacing.md,
      AppSpacing.md,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          Text(
            _error!,
            style: AppTypography.body.copyWith(color: AppColors.dangerText),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        PrimaryButton(
          label: 'Guardar cambios',
          loadingLabel: 'Guardando…',
          isLoading: _saving,
          onPressed: _save,
        ),
      ],
    ),
  );
}
