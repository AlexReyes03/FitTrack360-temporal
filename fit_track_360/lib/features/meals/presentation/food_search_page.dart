import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/guarded_pop_scope.dart';
import '../../../design_system/components/glass_dialog.dart';
import '../../../design_system/components/glass_surface.dart';
import '../../../design_system/components/page_header.dart';
import '../../../design_system/components/primary_button.dart';
import '../../../design_system/components/secondary_button.dart';
import '../../../design_system/components/text_link.dart';
import '../../../design_system/templates/app_scaffold_template.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../../design_system/tokens/app_typography.dart';
import '../../../design_system/widgets/ds_text_field.dart';
import '../domain/food_item.dart';
import '../domain/food_search_repository.dart';
import '../domain/meal_item_input.dart';
import '../domain/meal_type.dart';
import 'food_search_view_model.dart';
import 'meal_format.dart';

/// Vista 8: búsqueda USDA (vía proxy), porción, destino y captura manual.
/// Devuelve con `Navigator.pop` la NewMealEntry a agregar.
///
/// La captura manual valida con [MealItemInput] (errores por campo) y, si
/// hay datos capturados, pide «¿Descartar cambios?» al salir con el botón
/// Volver o con el gesto del sistema.
class FoodSearchPage extends StatefulWidget {
  const FoodSearchPage({super.key, required this.repository, this.now});

  final FoodSearchRepository repository;
  final DateTime Function()? now;

  @override
  State<FoodSearchPage> createState() => _FoodSearchPageState();
}

class _FoodSearchPageState extends State<FoodSearchPage> {
  late final FoodSearchViewModel _viewModel = FoodSearchViewModel(
    widget.repository,
  )..addListener(_onChange);

  final _query = TextEditingController();
  final _portion = TextEditingController(text: '100');
  final _name = TextEditingController();
  final _manualPortion = TextEditingController(text: '100');
  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();

  late final Listenable _manualFields = Listenable.merge([
    _name,
    _manualPortion,
    _kcal,
    _protein,
    _carbs,
    _fat,
  ]);

  bool _manual = false;
  Map<MealItemField, String> _manualErrors = const {};

  /// Valores al abrir la captura manual (el nombre puede venir de la
  /// búsqueda); cambiar algo respecto a esto cuenta como datos sin guardar.
  MealItemInput _manualSeed = const MealItemInput(portion: '100');

  /// Ya se confirmó la salida: el siguiente pop no vuelve a preguntar.
  bool _leaving = false;

  MealItemInput get _manualInput => MealItemInput(
    name: _name.text,
    portion: _manualPortion.text,
    kcal: _kcal.text,
    protein: _protein.text,
    carbs: _carbs.text,
    fat: _fat.text,
  );

  bool get _manualDirty => _manual && _manualInput.differsFrom(_manualSeed);

  void _setManual(bool manual) => setState(() {
    _manual = manual;
    _manualErrors = const {};
    if (manual) _manualSeed = _manualInput;
  });

  DateTime _now() => (widget.now ?? DateTime.now)();

  void _onChange() {
    if (_viewModel.sessionExpired && mounted) context.go('/login');
  }

  @override
  void dispose() {
    _viewModel.dispose();
    for (final controller in [
      _query,
      _portion,
      _name,
      _manualPortion,
      _kcal,
      _protein,
      _carbs,
      _fat,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// La vista se abre con `context.push('/app/comidas/buscar')` desde Comidas:
  /// si hay ruta previa se cierra sin resultado; si se llego sin historial,
  /// vuelve a `/app/comidas`.
  /// Volver (botón o gesto): con datos capturados pide confirmación.
  Future<void> _attemptLeave() async {
    if (_leaving) return;
    if (_manualDirty) {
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
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app/comidas');
    }
  }

  double? _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.'));

  void _addSelected() {
    final entry = _viewModel.buildEntry(_now());
    if (entry != null) context.pop(entry);
  }

  void _addManual() {
    final check = _manualInput.validate();
    final entry = check.isValid
        ? _viewModel.buildManualEntry(
            name: check.name,
            portionG: check.portionG,
            macros: check.macros,
            eatenAt: _now(),
          )
        : null;
    if (entry == null) {
      setState(() => _manualErrors = check.errors);
      return;
    }
    _leaving = true;
    context.pop(entry);
  }

  void _clearManualError(MealItemField field) {
    if (!_manualErrors.containsKey(field)) return;
    setState(() => _manualErrors = Map.of(_manualErrors)..remove(field));
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppTypography.body.copyWith(
      color: AppColors.textSecondary,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([_viewModel, _manualFields]),
      // QA-08: con `GuardedPopScope` el gesto de borde de iOS también
      // pregunta en lugar de quedarse bloqueado sin aviso.
      builder: (context, _) => GuardedPopScope(
        canPop: _leaving || !_manualDirty,
        onBlockedPop: _attemptLeave,
        child: AppScaffoldTemplate(
          header: PageHeader(title: 'Agregar alimento', onBack: _attemptLeave),
          body: SafeArea(
            // En captura manual el botón queda fijo debajo de la lista: los
            // errores por campo no lo empujan fuera de la vista.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _content(secondary)),
                if (_manual) _manualFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(TextStyle secondary) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Comida de destino', style: AppTypography.body),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          children: [
            for (final type in MealType.values)
              ChoiceChip(
                label: Text(type.label),
                selected: _viewModel.destination == type,
                onSelected: (_) => _viewModel.setDestination(type),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (!_manual) ..._searchSection(secondary),
        if (_manual) ..._manualSection(secondary),
        const SizedBox(height: AppSpacing.sm),
        // Con el aviso de error o sin resultados, ese aviso ya ofrece la captura manual.
        if (_manual || !_viewModel.offersManualCapture)
          Align(
            alignment: Alignment.centerLeft,
            child: TextLink(
              label: _manual ? 'Volver a la búsqueda' : 'Captura manual',
              subtle: true,
              onPressed: () => _setManual(!_manual),
            ),
          ),
      ],
    ),
  );

  List<Widget> _searchSection(TextStyle secondary) {
    final selected = _viewModel.selected;
    return [
      DsTextField(
        key: const Key('food-search'),
        controller: _query,
        label: 'Búsqueda',
        hint: 'En inglés, por ejemplo «oats»',
        onChanged: _viewModel.onQueryChanged,
      ),
      const SizedBox(height: AppSpacing.xs),
      Text('USDA registra los alimentos en inglés.', style: secondary),
      const SizedBox(height: AppSpacing.sm),
      if (_viewModel.results case final results?)
        results.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: AppColors.accentWhite),
          ),
          data: (items) => Column(
            children: [
              for (final food in items) _resultTile(food, selected, secondary),
            ],
          ),
          error: (_, _) => _fallback(
            'La búsqueda no está disponible. ¿Quieres capturarlo a mano?',
          ),
          empty: () => _fallback('Sin resultados. ¿Quieres capturarlo a mano?'),
        ),
      if (selected != null) ...[
        const SizedBox(height: AppSpacing.sm),
        DsTextField(
          key: const Key('food-portion'),
          controller: _portion,
          label: 'Porción (g)',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _viewModel.setPortion(_parse(_portion) ?? 0),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(formatMacros(_viewModel.selectedMacros), style: secondary),
        const SizedBox(height: AppSpacing.sm),
        PrimaryButton(
          label: 'Agregar a ${_viewModel.destination.label}',
          onPressed: _viewModel.buildEntry(_now()) == null
              ? null
              : _addSelected,
        ),
      ],
    ];
  }

  Widget _resultTile(FoodItem food, FoodItem? selected, TextStyle secondary) {
    final isSelected = identical(food, selected);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: GestureDetector(
        onTap: () => _viewModel.select(food),
        child: GlassSurface(
          padding: const EdgeInsets.all(AppSpacing.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isSelected ? '✓ ${food.name}' : food.name,
                style: AppTypography.body,
              ),
              Text(
                '${formatAmount(food.baseServingG)} g · '
                '${formatMacros(food.macros)}',
                style: secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallback(String message) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(message, style: AppTypography.body),
      const SizedBox(height: AppSpacing.xs),
      SecondaryButton(
        key: const Key('open-manual'),
        label: 'Captura manual',
        size: SecondaryButtonSize.compact,
        onPressed: () {
          _name.text = _query.text.trim();
          _setManual(true);
        },
      ),
    ],
  );

  Widget _manualField(
    String key,
    TextEditingController controller,
    String label,
    MealItemField field, {
    bool numeric = true,
  }) => DsTextField(
    key: Key(key),
    controller: controller,
    label: label,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    // Nombres de alimentos: sin autocorrección ni sugerencias, el teclado
    // cambiaba «Avena casera» por «Avena camera» (QA-02).
    autocorrect: numeric ? null : false,
    enableSuggestions: numeric ? null : false,
    errorText: _manualErrors[field],
    onChanged: (_) => _clearManualError(field),
  );

  List<Widget> _manualSection(TextStyle secondary) => [
    Text('Captura manual', style: AppTypography.body),
    const SizedBox(height: AppSpacing.xs),
    Text('Captura los valores de la porción que comiste.', style: secondary),
    const SizedBox(height: AppSpacing.sm),
    _manualField(
      'manual-name',
      _name,
      'Nombre',
      MealItemField.name,
      numeric: false,
    ),
    const SizedBox(height: AppSpacing.sm),
    _manualField(
      'manual-portion',
      _manualPortion,
      'Porción (g)',
      MealItemField.portion,
    ),
    const SizedBox(height: AppSpacing.sm),
    _manualField('manual-kcal', _kcal, 'Calorías (kcal)', MealItemField.kcal),
    const SizedBox(height: AppSpacing.sm),
    _manualField(
      'manual-protein',
      _protein,
      'Proteína (g)',
      MealItemField.protein,
    ),
    const SizedBox(height: AppSpacing.sm),
    _manualField(
      'manual-carbs',
      _carbs,
      'Carbohidratos (g)',
      MealItemField.carbs,
    ),
    const SizedBox(height: AppSpacing.sm),
    _manualField('manual-fat', _fat, 'Grasa (g)', MealItemField.fat),
  ];

  Widget _manualFooter() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.xs,
      AppSpacing.md,
      AppSpacing.md,
    ),
    child: PrimaryButton(
      label: 'Agregar a ${_viewModel.destination.label}',
      onPressed: _addManual,
    ),
  );
}
