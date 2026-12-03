# meals

Aqui va el registro de comidas y macros (data/domain/presentation).

## Salir con cambios sin guardar

- «Editar alimento» (`meal_item_form_page.dart`) y la captura manual de
  «Agregar alimento» (`food_search_page.dart`) usan `GuardedPopScope`
  (`core/widgets`): con cambios, «Volver», el botón atrás del sistema y el
  gesto de borde de iOS muestran «¿Descartar cambios?» («Seguir editando» se
  queda, «Descartar» regresa); sin cambios regresan directo (QA-08). Con
  `PopScope(canPop: false)` Flutter desactiva el gesto de borde y no avisaba
  nada.

## Design system (UX fase B)

- Subpantallas con `PageHeader` («Agregar alimento», «Editar alimento»);
  «Volver» pasa por la misma confirmación de descarte.
- Diálogos con `showGlassConfirmDialog`/`GlassDialog`, menú ⋮ con
  `showGlassBottomSheet` y avisos con `showAppSnackBar` (con variante).
- Estados remotos comunes (`RemoteLoadingView`, `RemoteEmptyView`,
  `RemoteErrorView`) también en la búsqueda de alimentos; banner
  `OfflineBanner` en Comidas y en la búsqueda.
- Pull-to-refresh en Comidas: `MealsViewModel.refresh` recarga sin pasar por
  «cargando» y, si falla, conserva el resumen y muestra el error compacto
  encima (`refreshError`).
- Tarjetas con `AppSpacing.cardPadding` y separación `sectionGap`.
- `test/design_system/meals_routines_ds_guard_test.dart` impide volver a usar
  literales de estilo, overlays, `TextButton` o spinners crudos aquí y en
  Rutinas.
