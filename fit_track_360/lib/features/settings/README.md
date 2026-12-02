# settings

Aqui va perfil, privacidad, permisos, notificaciones y biometria (data/domain/presentation).

## Salir con cambios sin guardar

- Perfil (`profile_page.dart`) usa `GuardedPopScope` (`core/widgets`): con
  cambios sin guardar, «Volver», el botón atrás del sistema y el gesto de borde
  de iOS muestran «¿Descartar cambios?» («Seguir editando» se queda,
  «Descartar» regresa); sin cambios o tras guardarlos regresan directo
  (UX-07, QA-08).
- «Descartar» restablece el formulario con los datos guardados (H-04 de QA6):
  el shell conserva Perfil montado y, sin esto, los cambios seguían ahí al
  volver a la pestaña y el siguiente «Guardar cambios» los enviaba.
- Decisión para la pestaña raíz (`/app/perfil`, sin pantalla debajo): el gesto
  de borde de iOS no hace nada, con o sin cambios, igual que en las demás
  pestañas raíz (no hay a dónde volver). El botón atrás del sistema (Android)
  sí pregunta para no salir de la app con cambios; «Descartar» restablece el
  formulario y se queda en Perfil en lugar de saltar a Inicio. Si Perfil se
  abrió encima de otra pantalla, «Descartar» restablece y regresa.
