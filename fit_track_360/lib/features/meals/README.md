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
