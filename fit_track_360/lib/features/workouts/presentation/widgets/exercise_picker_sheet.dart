import 'package:flutter/material.dart';

import '../../../../core/async_state.dart';
import '../../../../core/widgets/remote_state_views.dart';
import '../../../../design_system/components/glass_bottom_sheet.dart';
import '../../../../design_system/components/secondary_button.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../../../design_system/widgets/ds_text_field.dart';
import '../../../auth/data/auth_api.dart';
import '../../../exercises/data/exercise.dart';
import '../../../exercises/data/exercise_labels.dart';
import '../../../exercises/data/exercises_api.dart';
import '../../../exercises/presentation/widgets/exercise_media_view.dart';
import '../exercise_picker_view_model.dart';
import '../../../exercises/presentation/exercise_display_name.dart';

/// Abre el selector glass de ejercicios y devuelve el elegido (o null).
///
/// Hoja inferior del DS ([showGlassBottomSheet]) con búsqueda y carga
/// incremental al llegar al final de la lista. Se cierra con el asa, el velo
/// o el gesto de volver.
Future<Exercise?> showExercisePickerSheet(
  BuildContext context, {
  required ExercisesApi api,
  String title = 'Elegir ejercicio',
}) {
  return showGlassBottomSheet<Exercise>(
    context: context,
    title: title,
    isScrollControlled: true,
    builder: (_) => ExercisePickerSheet(api: api),
  );
}

/// Contenido del selector: búsqueda y resultados paginados.
class ExercisePickerSheet extends StatefulWidget {
  const ExercisePickerSheet({super.key, required this.api});

  final ExercisesApi api;

  @override
  State<ExercisePickerSheet> createState() => _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends State<ExercisePickerSheet> {
  late final ExercisePickerViewModel _viewModel = ExercisePickerViewModel(
    api: widget.api,
  );
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _viewModel.load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Alto fijo para que la hoja no salte al filtrar; con el teclado abierto
    // la hoja lo reduce y la lista se desplaza.
    final height = MediaQuery.sizeOf(context).height * 0.75;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DsTextField(
                controller: _searchController,
                label: 'Buscar',
                hint: 'Nombre del ejercicio',
                textInputAction: TextInputAction.search,
                onChanged: _viewModel.search,
                onSubmitted: _viewModel.search,
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: ListenableBuilder(
                  listenable: _viewModel,
                  builder: (context, _) => _results(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _results() {
    return switch (_viewModel.state) {
      AsyncLoading() => const RemoteLoadingView(
        message: 'Cargando ejercicios…',
      ),
      AsyncError(:final error) => RemoteErrorView(
        title: 'No se pudo cargar',
        message: error is AuthApiException
            ? error.message
            : 'No se pudo conectar',
        onRetry: _viewModel.load,
      ),
      AsyncEmpty() => const RemoteEmptyView(
        title: 'Sin resultados',
        message: 'Prueba con otro nombre.',
        icon: Icons.search_off_rounded,
      ),
      AsyncData(:final data) => ListView.builder(
        key: const Key('exercise-picker-list'),
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        itemCount: data.length + 1,
        itemBuilder: (context, index) {
          if (index == data.length) return _footer();
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: _ExerciseOption(
              exercise: data[index],
              onTap: () => Navigator.of(context).pop(data[index]),
            ),
          );
        },
      ),
    };
  }

  /// Al construirse el pie (fin de la lista) se pide la siguiente página.
  Widget _footer() {
    final error = _viewModel.loadMoreError;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Column(
          children: [
            Text(
              error,
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(color: AppColors.dangerText),
            ),
            const SizedBox(height: AppSpacing.xs),
            SecondaryButton(
              label: 'Reintentar',
              semanticLabel: 'Reintentar cargar más ejercicios',
              size: SecondaryButtonSize.compact,
              onPressed: _viewModel.loadMore,
            ),
          ],
        ),
      );
    }
    if (!_viewModel.hasMore) return const SizedBox(height: AppSpacing.xs);
    if (!_viewModel.loadingMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _viewModel.loadMore();
      });
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: RemoteLoadingIndicator(semanticLabel: 'Cargando más ejercicios'),
      ),
    );
  }
}

class _ExerciseOption extends StatelessWidget {
  const _ExerciseOption({required this.exercise, required this.onTap});

  /// Lado de la miniatura del ejercicio.
  static const double _thumbnailSize = 52;

  final Exercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = exerciseTitle(exercise);
    final tags =
        '${translateBodyPart(exercise.bodyPart)} · '
        '${translateEquipment(exercise.equipment)}';
    // Cada opción se anuncia como botón con nombre y etiquetas (QA-11).
    return Semantics(
      container: true,
      button: true,
      label: '$name, $tags',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.option),
          child: Ink(
            padding: const EdgeInsets.all(AppSpacing.xs),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.option),
              color: AppColors.glassTileFill,
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: _thumbnailSize,
                  child: ExerciseMediaView(exercise: exercise),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: AppTypography.cardTitle),
                      const SizedBox(height: AppSpacing.hairline),
                      Text(tags, style: AppTypography.caption),
                    ],
                  ),
                ),
                const Icon(
                  Icons.add_circle_outline_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
