# home

Aqui va el resumen del dia: workout, macros y pasos (data/domain/presentation).

## Decisiones (UX-13, #233)

- **Recarga al volver a Inicio.** `StatefulShellRoute` conserva el estado de
  cada rama, así que `AppShellPage` publica la pestaña activa con
  `AppShellTabScope`. Cuando el usuario vuelve a Inicio desde otra pestaña,
  `HomeShellPage` llama a `HomeDashboardViewModel.refresh()` y actualiza el
  saludo. También hay `RefreshIndicator` (color `AppColors.accentWhite`, fondo
  `AppColors.bgMid`).
- **`refresh()` frente a `load()`.** `refresh()` deja a la vista los bloques con
  datos o vacíos mientras llega la respuesta (sin esqueletos que parpadeen);
  un bloque en error sí vuelve a cargar. `load()` sigue reiniciando todo.
- **Refrescar no sincroniza FCM.** Solo la carga inicial sincroniza el token;
  el ciclo de vida de notificaciones lo controla Perfil.
- **Estados vacíos con acción.** `DashboardBlockShell` acepta
  `emptyActionLabel`/`onEmptyAction` (mismo criterio que `RemoteEmptyView`: el
  botón aparece solo con etiqueta y callback). Nutrición → Comidas, Sesión →
  Entrenos, Métrica → Progreso.
- **Accesos rápidos sin palabras partidas.** Las etiquetas son cortas
  («Entrenar», «Comida», «Foto de progreso»). Si la palabra más larga no cabe
  entera en la columna (pantallas estrechas o texto grande), el bloque pasa
  de cuadrícula de tres columnas a una fila por acceso.

## Decisiones (#252, #256)

- **Scroll de Inicio con `PageStorageKey`.** `homeDashboardScrollKey` guarda el
  offset en el `PageStorage` de la ruta de Inicio; si el `Scrollable` se vuelve
  a crear, recupera la posición en vez de volver arriba.
- **Cuerpo del shell en su propio contenedor de semántica.** El navigator
  anidado de cada pestaña pinta un `ModalBarrier` con `BlockSemantics`, que
  borraba del árbol de accesibilidad el header (logo y campana).
  `HomeNavigationShell` envuelve el cuerpo en `Semantics(container: true)`.
- Las pruebas del shell real comparten `test/features/home/support/home_shell_harness.dart`.

## Decisiones (UX fase B: #221, #223, #225, #226)

- **Estados con los componentes comunes.** `DashboardBlockShell` conserva el
  título del bloque y resuelve carga, vacío y error con `RemoteLoadingView`,
  `RemoteEmptyView` y `RemoteErrorView` en su variante compacta. Ya no hay
  `_SkeletonBody`/`_EmptyBody`/`_ErrorBody` ni `DashboardGlassPillButton`: las
  acciones son `SecondaryButton` compacto (botón, 48 dp).
- **Tokens.** Tarjetas con `AppSpacing.cardPadding` y separadas con
  `AppSpacing.sectionGap`; tipografía y colores salen de `AppTypography` y
  `AppColors`, sin `fontSize` ni `Color(0x…)` literales.
- **Contraste.** Los textos informativos usan `textSecondary`, no
  `textMuted`: dentro de un tile `textMuted` queda por debajo de 4.5:1.
- **Copy.** Lo que falta para la meta sale de `AppFormat.remaining` («Restan
  1,700 kcal», «Meta alcanzada», «Excedes la meta por 250 kcal») y las cifras
  llevan separador de miles.
