# progress

Métricas corporales y fotos de progreso (data/domain/presentation).

## Estado W12-11 (#130) — entrega parcial

### Desbloqueado (este PR)

- Ruta `/app/progreso` → `ProgressShellPage` + `ProgressPage` (UI Liquid Glass).
- Fotos vía `POST/GET/DELETE /api/v1/photos` (`ProgressPhotosApi`, implementa `domain/ProgressPhotosRepository`; el VM depende solo de la interfaz).
- El multipart declara el formato real de la imagen (jpeg/png/webp por firma o extensión); el API rechaza `application/octet-stream`.
- Tipos de estado de la vista en `presentation/state/progress_view_state.dart` (sin depender de `widgets/`).
- Check-in: peso validado en el formulario (número finito, 20–500 kg, coma o punto); todavía no se persiste y la vista lo dice.
- Upload de `ProgressPhotoPage` migrado desde `/storage/files` a `/photos`.
- 404 de foto ajena/inexistente → `ProgressPhotoUnavailableException` ("Foto no disponible"), sin 403.
- Comparación: solo con fotos subidas en la sesión actual (no hay listado en el API).

### Bloqueado por #122 (CRUD métricas Nest)

- Check-in de peso / `BodyMetric` persistido.
- Historial con diff vs semana previa.
- Gráfica real y filtro 7d–1y con serie de métricas.
- `metricId` opcional en upload (listo en cliente; sin IDs de métrica hasta #122).

### Gap adicional de fotos

- No existe `GET /api/v1/photos` (list). La comparación inicial vs actual no puede armarse desde el servidor sin IDs previos o listado.

## UX-09 (#229) — fotos, refresco y check-in

- `data/ProgressPhotoSessionStore`: registro en memoria de las fotos subidas en la sesión, compartido por `/app/foto`, el check-in y la comparación. `ProgressViewModel` lo escucha, así que una foto subida en `/app/foto` aparece en Progreso sin reiniciar. Se limpia solo al cerrar o expirar la sesión (escucha `appSessionInvalidations`), así que otra cuenta no ve esas fotos. La tarjeta de comparación carga las miniaturas reales con `ProgressPhotoLoader`. Al cerrar la app se pierde hasta que exista `GET /api/v1/photos`.
- `comparisonFromPhotos` (dominio): con una foto la comparación lleva solo la inicial, así que «Ver detalle» nunca abre una pantalla vacía.
- `/app/foto`: botón «Volver», hoja Cámara/Galería (sin «Continuar sin foto»), `PermissionDeniedNotice` si se niega la cámara, «Foto guardada» sin ID interno y CTA «Ver comparación».
- Medición (antes «check-in»): hoja Cámara/Galería (la cámara pide permiso), miniatura de la foto elegida y acción «Eliminar». El aviso usa `ProgressFeedbackTone` (éxito, aviso o error) con `ProgressStatusBanner`, un adaptador fino sobre el `StatusBanner` del DS.
- Pull-to-refresh (QA-11, UX-03): `ProgressPage.onRefresh` envuelve la lista en `AppRefreshIndicator`; el shell llama a `ProgressViewModel.refreshMetrics`, que recarga sin pasar por «cargando» y, si falla con datos en pantalla, los conserva y avisa con un snackbar.
- La gráfica expone un resumen con `Semantics`. Las etiquetas del eje X se colocan con la misma geometría que el trazo.

## UX fase B, P4 — design system

- Sin literales de estilo: tipografía, colores, espaciado y radios salen de los tokens (`AppTypography`, `AppColors`, `AppSpacing`, `AppRadii`). Lo vigila `test/design_system/progress_ds_guard_test.dart`.
- `ProgressSectionShell` usa `AppSpacing.cardPadding` y resuelve carga, vacío y error con `RemoteLoadingView`/`RemoteEmptyView`/`RemoteErrorView` en su variante compacta.
- `PageHeader` en Progreso (apilado), `/app/foto` y la comparación de fotos; `SecondaryButton` y `TextLink` en lugar de botones privados o `TextButton` sueltos.
- `OfflineBanner` en Progreso (su «Reintentar» recarga las métricas) y en `/app/foto`.
- Selector de rango con opciones de 48 dp, anunciadas como botón con estado «seleccionado».
- Copy según `docs/copy/glosario.md`: «medición» en lugar de «check-in» y «Eliminar» en lugar de «Quitar». Sin referencias internas a issues ni «Sesión expirada.»: la app ya lleva a iniciar sesión.
