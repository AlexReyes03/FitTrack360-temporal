# settings

Aqui va perfil, privacidad, permisos, notificaciones y biometria (data/domain/presentation).

## Salir con cambios sin guardar

- Perfil (`profile_page.dart`) usa `GuardedPopScope` (`core/widgets`): con
  cambios sin guardar, «Volver», el botón atrás del sistema y el gesto de borde
  de iOS muestran «¿Descartar cambios?» («Seguir editando» se queda,
  «Descartar» regresa); sin cambios o tras guardarlos regresan directo
  (UX-07, QA-08).
