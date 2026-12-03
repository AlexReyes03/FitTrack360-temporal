import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/units/measurement_units.dart';
import '../../../../design_system/components/primary_button.dart';
import '../../../../design_system/components/secondary_button.dart';
import '../../../../design_system/tokens/app_colors.dart';
import '../../../../design_system/tokens/app_radii.dart';
import '../../../../design_system/tokens/app_spacing.dart';
import '../../../../design_system/tokens/app_typography.dart';
import '../../../../design_system/widgets/ds_text_field.dart';
import '../../domain/body_weight_validation.dart';
import '../state/progress_view_state.dart';
import 'progress_section_shell.dart';
import 'progress_status_banner.dart';

/// Formulario Liquid Glass de medición diaria: peso, medidas opcionales, notas y foto P1.
class ProgressCheckInCard extends StatefulWidget {
  const ProgressCheckInCard({
    super.key,
    this.units = MeasurementUnits.metric,
    this.status = ProgressSectionStatus.data,
    this.initialWeightText = '',
    this.initialBodyFatText = '',
    this.initialWaistText = '',
    this.initialNotesText = '',
    this.selectedPhotoLabel,
    this.selectedPhotoFile,
    this.isSubmitting = false,
    this.feedbackMessage,
    this.feedbackTone = ProgressFeedbackTone.success,
    this.savedCount = 0,
    this.onSelectPhoto,
    this.onRemovePhoto,
    this.onSubmit,
    this.onEdited,
    this.onRetry,
  });

  final ProgressSectionStatus status;

  /// Unidad en que se captura el peso; el borrador siempre sale en kg.
  final MeasurementUnits units;
  final String initialWeightText;
  final String initialBodyFatText;
  final String initialWaistText;
  final String initialNotesText;
  final String? selectedPhotoLabel;

  /// Archivo elegido para la miniatura (opcional; sin él se muestra un icono).
  final File? selectedPhotoFile;
  final bool isSubmitting;

  /// Resultado del último envío (éxito o error decidido por el ViewModel).
  final String? feedbackMessage;

  /// Tono del aviso: éxito, aviso parcial o error.
  final ProgressFeedbackTone feedbackTone;

  /// Contador de métricas guardadas (ViewModel). Cuando cambia, el
  /// formulario se limpia.
  final int savedCount;
  final VoidCallback? onSelectPhoto;
  final VoidCallback? onRemovePhoto;
  final ValueChanged<ProgressCheckInDraft>? onSubmit;

  /// Se llama al editar un campo o al fallar la validación: el aviso del
  /// envío anterior ya no aplica.
  final VoidCallback? onEdited;
  final VoidCallback? onRetry;

  @override
  State<ProgressCheckInCard> createState() => _ProgressCheckInCardState();
}

class _ProgressCheckInCardState extends State<ProgressCheckInCard> {
  late final TextEditingController _weightController;
  late final TextEditingController _bodyFatController;
  late final TextEditingController _waistController;
  late final TextEditingController _notesController;
  String? _weightError;
  String? _bodyFatError;
  String? _waistError;

  /// Anclas para desplazar la pantalla al primer campo con error (QA-07).
  final _weightKey = GlobalKey();
  final _bodyFatKey = GlobalKey();
  final _waistKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _weightController = TextEditingController(text: widget.initialWeightText);
    _bodyFatController = TextEditingController(text: widget.initialBodyFatText);
    _waistController = TextEditingController(text: widget.initialWaistText);
    _notesController = TextEditingController(text: widget.initialNotesText);
  }

  @override
  void didUpdateWidget(covariant ProgressCheckInCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.savedCount == oldWidget.savedCount) return;
    _weightController.clear();
    _bodyFatController.clear();
    _waistController.clear();
    _notesController.clear();
    _weightError = null;
    _bodyFatError = null;
    _waistError = null;
  }

  @override
  void dispose() {
    _weightController.dispose();
    _bodyFatController.dispose();
    _waistController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _handleSubmit() {
    final weightValidation = validateBodyWeight(
      _weightController.text,
      widget.units,
    );
    final bodyFatValidation = validateBodyFatPercent(_bodyFatController.text);
    final waistValidation = validateWaistCm(_waistController.text);
    setState(() {
      _weightError = weightValidation.error;
      _bodyFatError = bodyFatValidation.error;
      _waistError = waistValidation.error;
    });
    final weightKg = weightValidation.weightKg;
    if (weightKg == null ||
        bodyFatValidation.error != null ||
        waistValidation.error != null) {
      widget.onEdited?.call();
      _revealFirstError();
      return;
    }

    widget.onSubmit?.call(
      ProgressCheckInDraft(
        weightKg: weightKg,
        bodyFatPercent: bodyFatValidation.value,
        waistCm: waistValidation.value,
        notesText: _notesController.text.trim(),
        hasPhotoSelected: widget.selectedPhotoLabel != null,
      ),
    );
  }

  /// El error puede quedar fuera de la vista si el usuario bajó hasta el
  /// botón: tras pintar los mensajes, desplaza al primer campo inválido en el
  /// orden visual (peso, grasa, cintura).
  void _revealFirstError() {
    final target = _weightError != null
        ? _weightKey
        : _bodyFatError != null
        ? _bodyFatKey
        : _waistKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fieldContext = target.currentContext;
      if (!mounted || fieldContext == null) return;
      Scrollable.ensureVisible(
        fieldContext,
        alignment: 0.2,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = widget.selectedPhotoLabel != null;

    return ProgressSectionShell(
      title: 'Nueva medición',
      subtitle: 'Registra tu peso, una nota breve y una foto opcional',
      status: widget.status,
      emptyTitle: 'Formulario no disponible',
      emptyDescription: 'Intenta nuevamente en unos momentos.',
      emptyIcon: Icons.monitor_weight_outlined,
      loadingMessage: 'Cargando formulario…',
      errorMessage: 'No se pudo cargar el formulario de medición.',
      onRetry: widget.onRetry,
      skeletonLines: 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: _weightKey,
            child: DsTextField(
              key: const Key('checkin-weight-field'),
              controller: _weightController,
              label: 'Peso corporal (${widget.units.weightSymbol})',
              hint: 'Ej. ${widget.units.weightNumber(74.2)}',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              enabled: !widget.isSubmitting,
              errorText: _weightError,
              onChanged: (_) {
                widget.onEdited?.call();
                if (_weightError != null) {
                  setState(() => _weightError = null);
                }
              },
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: KeyedSubtree(
                  key: _bodyFatKey,
                  child: DsTextField(
                    key: const Key('checkin-body-fat-field'),
                    controller: _bodyFatController,
                    label: '% grasa corporal (opcional)',
                    hint: 'Ej. 18.5',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    enabled: !widget.isSubmitting,
                    errorText: _bodyFatError,
                    onChanged: (_) {
                      widget.onEdited?.call();
                      if (_bodyFatError != null) {
                        setState(() => _bodyFatError = null);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: KeyedSubtree(
                  key: _waistKey,
                  child: DsTextField(
                    key: const Key('checkin-waist-field'),
                    controller: _waistController,
                    label: 'Cintura en cm (opcional)',
                    hint: 'Ej. 82.0',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    enabled: !widget.isSubmitting,
                    errorText: _waistError,
                    onChanged: (_) {
                      widget.onEdited?.call();
                      if (_waistError != null) {
                        setState(() => _waistError = null);
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          DsTextField(
            key: const Key('checkin-notes-field'),
            controller: _notesController,
            label: 'Notas del día (opcional)',
            hint: 'Ej. Medición en ayunas, buen descanso',
            textCapitalization: TextCapitalization.sentences,
            // Último campo: «Listo» guarda la medición (UX-06, #226).
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!widget.isSubmitting) _handleSubmit();
            },
            enabled: !widget.isSubmitting,
            onChanged: (_) => widget.onEdited?.call(),
          ),
          const SizedBox(height: AppSpacing.sm),
          _PhotoSlotButton(
            selectedPhotoLabel: widget.selectedPhotoLabel,
            selectedPhotoFile: widget.selectedPhotoFile,
            hasPhoto: hasPhoto,
            enabled: !widget.isSubmitting,
            onTap: widget.onSelectPhoto,
          ),
          if (hasPhoto && widget.onRemovePhoto != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Align(
                alignment: Alignment.centerRight,
                child: SecondaryButton(
                  key: const Key('checkin-remove-photo'),
                  label: 'Eliminar',
                  semanticLabel: 'Eliminar la foto elegida',
                  icon: Icons.close_rounded,
                  size: SecondaryButtonSize.compact,
                  onPressed: widget.isSubmitting ? null : widget.onRemovePhoto,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.base),
          PrimaryButton(
            label: 'Guardar medición',
            loadingLabel: 'Guardando…',
            isLoading: widget.isSubmitting,
            onPressed: _handleSubmit,
          ),
          if (widget.feedbackMessage != null) ...[
            const SizedBox(height: AppSpacing.sm),
            ProgressStatusBanner(
              message: widget.feedbackMessage!,
              tone: widget.feedbackTone,
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoSlotButton extends StatelessWidget {
  const _PhotoSlotButton({
    required this.selectedPhotoLabel,
    required this.selectedPhotoFile,
    required this.hasPhoto,
    required this.enabled,
    this.onTap,
  });

  final String? selectedPhotoLabel;
  final File? selectedPhotoFile;
  final bool hasPhoto;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = hasPhoto
        ? 'Foto adjunta a la medición'
        : 'Agregar foto de progreso';
    final subtitle =
        selectedPhotoLabel ?? 'Opcional · Cámara o galería privada';
    final action = enabled ? onTap : null;
    return Semantics(
      container: true,
      button: true,
      enabled: action != null,
      label: '$title. $subtitle',
      onTap: action,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('checkin-photo-slot'),
          onTap: action,
          borderRadius: BorderRadius.circular(AppRadii.inner),
          child: Ink(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.inner),
              color: AppColors.controlFillIdle,
              border: Border.all(
                color: hasPhoto
                    ? AppColors.glassBorderStrong
                    : AppColors.glassBorder,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.option),
                    color: AppColors.glassDivider,
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: hasPhoto && selectedPhotoFile != null
                      ? Image.file(
                          selectedPhotoFile!,
                          key: const Key('checkin-photo-thumbnail'),
                          fit: BoxFit.cover,
                          semanticLabel: 'Miniatura de la foto elegida',
                          errorBuilder: (context, error, stackTrace) =>
                              const _PhotoSlotIcon(hasPhoto: true),
                        )
                      : _PhotoSlotIcon(hasPhoto: hasPhoto),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.label.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.hairline),
                      Text(
                        subtitle,
                        style: AppTypography.meta.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoSlotIcon extends StatelessWidget {
  const _PhotoSlotIcon({required this.hasPhoto});

  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    return Icon(
      hasPhoto ? Icons.photo_library_outlined : Icons.add_a_photo_outlined,
      color: AppColors.textPrimary,
      size: 20,
    );
  }
}
