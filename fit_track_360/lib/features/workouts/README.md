# workouts

Sesiones de entrenamiento, tracker en vivo e historial (data/domain/presentation).

Historial paginado (AUD-07, #267): `WorkoutsApi.fetchPage` pide `GET /api/v1/workouts?page&pageSize` (sobre `WorkoutPage`). `WorkoutHistoryViewModel` lleva la página actual, `hasMore`, `loadMore` (al llegar al final o con «Cargar más») y `refresh` (pull-to-refresh, vuelve a la página 1 sin vaciar la lista). El detalle pide solo la sesión anterior (`WorkoutsRepository.findPrevious`) y el tracker, las 100 más recientes (`list`).

## Flujo único (#228)

- **Iniciar entrenamiento → tracker** (`/app/tracker`, `TrackerSessionPage`). Se llega
  desde la pestaña Entrenamientos, la tarjeta «Entrenar ahora» de Inicio, el
  detalle de una rutina (`StartSessionButton`) y «Repetir entrenamiento» en el
  detalle de una sesión. `TrackerSessionArgs` lleva un `draft` (rutina o
  sesión repetida, varios ejercicios) o un `exercise` del catálogo. Sin
  argumentos el tracker pide elegir un ejercicio; ya no toma el primero del
  catálogo.
- **Registrar entrenamiento pasado → formulario** (`WorkoutFormPage`, botón
  «Nuevo» del historial). Pide inicio y duración y guarda la sesión
  finalizada (`endedAt = inicio + duración`). El mismo formulario edita una
  sesión.
- El tracker solo persiste la sesión al finalizar, así que ninguna sesión del
  API está «en curso»: Inicio nunca ofrece «Continuar entrenamiento» y una
  sesión antigua sin `endedAt` muestra «Duración: Sin registrar».

## Decisiones

- Lógica en ViewModels: `TrackerViewModel` (ahora con varios ejercicios),
  `WorkoutFormViewModel`, `SessionEditorViewModel` y
  `ExercisePickerViewModel`.
- Validación por campo: cada campo guarda el texto tal cual y muestra su
  error; no se convierte a 0 o -1. Los errores aparecen al tocar el campo o al
  intentar guardar.
- El descanso del perfil solo se aplica si la persona no editó el campo.
- El selector de ejercicios es una hoja glass con búsqueda (espera de 350 ms)
  y carga incremental al llegar al final de la lista.
- Etiquetas e imagen del ejercicio en el tracker usan `exercise_labels.dart` y
  `ExerciseMediaView` del catálogo.
- `GuardedPopScope` (`core/widgets`) con «¿Descartar cambios?» en el
  formulario y «¿Descartar la sesión?» en el tracker activo, también con el
  botón atrás del sistema y con el gesto de borde de iOS (QA-01): con
  `PopScope(canPop: false)` Flutter desactiva ese gesto y no avisaba nada.
- Un registro pasado necesita al menos un ejercicio con una serie; el error
  aparece debajo de «Ejercicios» (QA-01).
- El detalle muestra «Eliminar sesión» junto a Editar/Compartir, con
  confirmación `showGlassConfirmDialog` destructiva y `DELETE /workouts/:id`
  vía `WorkoutsRepository.delete`; también muestra la «Ubicación» (zona manual
  o GPS aproximado) si se capturó.
- QA en iPhone (393 pt): el título «Entrenamientos» se reduce con
  `FittedBox` en vez de partirse; el botón «Siguiente» es corto y anuncia
  «Siguiente ejercicio». `TrackerIconControl` tiene un área táctil de 48 × 48
  aunque el dibujo sea más chico, por eso peso y repeticiones van uno debajo
  del otro. Los campos numéricos anuncian su etiqueta.
- Un registro pasado empieza, por defecto, una duración antes de ahora; si
  inicio + duración queda en el futuro, la duración muestra el error y no se
  guarda.
- Finalizar con series sin completar pide confirmación e indica cuántas se
  descartarán.

## Design system (UX fase B, P6)

- Botones con texto: `SecondaryButton` (el `TrackerGlassButton` privado ya no
  existe). Guardar y finalizar usan `PrimaryButton(isLoading)` con
  «Guardando…».
- Cabeceras: `PageHeader` en todas las pantallas (detalle «Sesión»,
  formulario, «Iniciar entrenamiento», la pestaña y el tracker). La pestaña
  Entrenamientos, el tracker («Entrenamiento en curso») y el formulario
  («Registrar entrenamiento pasado», QA-12) usan `singleLineTitle: true`: el título va en una línea que se reduce, porque en
  dos líneas la palabra se cortaba a la mitad en 360 dp o con texto grande.
- Diálogos con `showGlassConfirmDialog` (`workout_dialogs.dart`), selector de
  ejercicios con `showGlassBottomSheet` y avisos con `showAppSnackBar`
  («Deshacer» al quitar un ejercicio; error al finalizar).
- Estados remotos del detalle con `RemoteLoadingView`, `RemoteErrorView` y
  `RemoteEmptyView`; `OfflineBanner` en la pestaña, el detalle y el tracker.
- Copy del glosario: «Entrenamiento en curso» y «Finalizar entrenamiento».
- Teclado: repeticiones con «Siguiente» hacia el peso; formulario con
  «Siguiente» entre duración, descanso y notas.
- Sensor propio: `test/design_system/workouts_ds_guard_test.dart`.

## Sigue en el feature

- `WorkoutNumberField` y `WorkoutStepperField`: `DsTextField` no tiene
  stepper −/+, ayuda ni sufijo (ya usan solo tokens).
- `TrackerIconControl` (botón de solo icono con variantes seleccionada y
  destructiva) y `TrackerTagChip`: el DS aún no tiene equivalentes.
