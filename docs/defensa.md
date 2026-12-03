# Defensa final (H7) — FitTrack360

> **Hito:** H7, semana 15 (7–11 dic 2026). **Corte de este documento:** 2026-12-03, `main` en `84f9577`.
> **Qué se califica (enunciado, secciones 7 y 9):** nota de equipo + evidencia individual (commits, demostración de su capacidad y preguntas). Cada integrante explica y **modifica en vivo** su parte (5 min); no vale que lo haga otra persona.
> **Regla de este guion:** solo se muestra lo que está en `main`. Lo que esté en un PR abierto el día de la defensa se dice como «en revisión».

## 1. Guion de la demo (≈18 min)

Una sola persona maneja el teléfono por bloque. Quien presenta es quien habla; los demás no corrigen en voz alta.

| # | Min | Presenta | Qué se muestra (en este orden) | Capacidad / requisito |
| --- | --- | --- | --- | --- |
| 0 | 1.5 | `@AlexReyes03` | Caso en una frase, integrantes, diagrama de la sección 3 y repo (PRs con aprobación, CI con 3 checks). | Contexto, sección 7 |
| 1 | 2.5 | `@AlexReyes03` | Registro → correo de verificación → inicio de sesión → cerrar y reabrir la app (restaura sesión) → «¿Olvidaste tu contraseña?». Activar biometría en Perfil y desbloquear. | F1, O1 |
| 2 | 2.5 | `@Jafetvu` | Entrenamientos y Comidas: crear, ver, editar y borrar. Con la cuenta B, mostrar que no ve los datos de A (lista vacía). | F2, S4 |
| 3 | 3 | `@MiguelSP040` | «Agregar alimento» → búsqueda USDA. Luego entrenamiento en curso → «Finalizar» → agregar ubicación; apagar el GPS y elegir zona manual. | F3, P2 |
| 4 | 2.5 | `@M4ltin12` | Progreso → nueva medición con foto (cámara y galería) → comparar fotos. Inicio → «Mostrar mis pasos». | P1, O5 |
| 5 | 2 | `@Loreley100` | Compartir el resumen de una sesión y «Exportar mis datos» en Perfil. Aviso de privacidad. | O10, O7, S6 |
| 6 | 3 | `@danielita05` | Perfil → «Recordatorio diario» en sus 3 estados. Modo avión: banner «Sin conexión» y «Reintentar». Pantalla sin backend: error y «Reintentar». | P3, F6, F7, S1–S5 |
| 7 | 1 | `@AlexReyes03` | Cierre: versión instalada, APK/AAB firmados y expediente de distribución (#343), reporte de pruebas (#342), bitácora de IA. | Sección 6, H5, IA |

**Tiempos:** quien llegue a su minuto final cierra con una frase y pasa. Ensayar una vez completo con cronómetro antes del día.

**Después de la demo** viene la parte individual (5 min por persona): explicar su código y hacer un cambio pequeño en vivo. Cada quien debe tener su archivo abierto y la app corriendo con hot reload.

> **Nota sobre la tabla de responsables del README:** Jafet no aparece. Aquí se le asigna F2 y S4 (sus PRs: #85, #96, #146, #149, #218). Conviene agregarlo al README antes de la defensa.

## 2. Datos de demo

Prepararlos **el día anterior** y respaldar la base.

| Qué | Cómo | Para qué bloque |
| --- | --- | --- |
| Cuenta A (con datos) | Correo verificado. 3–4 sesiones en distintos días, 1 sesión con ubicación, comidas de hoy, 3 mediciones con 2 fotos. | 2, 3, 4, 5, 6 |
| Cuenta B (vacía) | Correo verificado, sin datos. | 2 (aislamiento) y estados vacíos |
| Correo nuevo para el registro en vivo | Un correo al que tengamos acceso en el teléfono. | 1 |
| 1 rutina en la cuenta A | La app no tiene editor de rutinas: crearla con Prisma Studio (tecla `P` del panel `pnpm dev`) o con Swagger en `/api/docs` (solo fuera de producción). | 1, 2 |
| Catálogo de ejercicios | `pnpm --dir fit_track_api prisma:seed` (idempotente). | 3 |
| Respaldo | `pnpm --dir fit_track_api db:backup` (crea el dump en `fit_track_api/backups/`). Para volver: `pnpm --dir fit_track_api db:restore` (pide confirmación, AUD-17). | Plan B |
| Permisos | Antes de empezar, desinstalar y reinstalar la app (o borrar permisos en Ajustes) para que el diálogo del sistema aparezca en vivo. | 3, 4, 6 |
| Evidencias | Capturas de los 3 estados por permiso y del manifiesto fusionado (#344), abiertas en la laptop. | Preguntas |

## 3. Arquitectura

```text
 App Flutter (fit_track_360/lib)                         Nube y terceros
 ┌───────────────────────────────────────────┐
 │ Vista (features/*/presentation/*_page)    │
 │   ↓ escucha                               │
 │ ViewModel (ChangeNotifier + AsyncState)   │
 │   ↓ interfaz de dominio                   │
 │ Repositorio (features/*/data/*_api*.dart) │──HTTPS*──► API NestJS (fit_track_api/src)
 │   ↓                                       │            FirebaseAuthGuard → Controller
 │ Servicios del dispositivo (core/*):       │            → Service → Prisma → PostgreSQL
 │  ReminderService, BiometricService,       │            ├─► USDA FoodData Central (5 s)
 │  TrackerLocationProvider, StepsSensor,    │            └─► Firebase Admin (verifica token,
 │  ConnectivityService                      │                 revoca sesión, envía push FCM)
 └───────────────────────────────────────────┘
        │ correo/contraseña, Google, ID token
        └──────────────────────────────────────────────► Firebase Auth
```

`*` En desarrollo la app llama al API por HTTP en la red local. Ver riesgo R1.

- Carpetas por funcionalidad: `features/{auth,home,workouts,meals,exercises,progress,routines,notifications,settings}` con `data/domain/presentation`.
- Estados de carga: `AsyncState<T>` sellado (`fit_track_360/lib/core/async_state.dart:26`) y vista común `AsyncStateView` (`core/widgets/remote_state_views.dart:249`).
- Cada capacidad detrás de una interfaz que se sustituye por una falsa en pruebas: `ReminderService` (`core/notifications/reminder_service.dart:8`), `BiometricService`, `TrackerLocationProvider`, `StepsSensor`, `ExportSharer`.

## 4. Checklist de lo que pide el enunciado

Estado: ✅ en `main` y demostrable · ⚠️ en `main` con un hueco (ver sección 6) · 🔄 en PR abierto.

### Requisitos funcionales

| ID | Qué mostrar | Dónde está | Estado |
| --- | --- | --- | --- |
| F1 | Registro, login, logout, restauración, recuperación | `features/auth/data/firebase_auth_service.dart:102` (registro), `:180` (login), `:547` (recuperación), `:559` (logout); `features/auth/presentation/splash_page.dart:28`; `app/router.dart:241`; API `fit_track_api/src/auth/auth.controller.ts:31,51,90` | ✅ |
| F2 | CRUD de entrenamientos, comidas, mediciones, rutinas y fotos del usuario | `fit_track_api/src/workouts/workouts.controller.ts:41` (`@UseGuards`), `workouts.service.ts:91` (`where: { id, userId }`); igual en `meals/`, `progress/`, `routines/`, `photos/` | ✅ |
| F3 | Búsqueda USDA vía proxy; sin USDA abre captura manual | API `fit_track_api/src/foods/usda-food.service.ts:53-79` (llave de `.env`, timeout 5 s, 503); app `features/meals/data/foods_api_repository.dart:21,34` | ✅ |
| F4 | 6 pestañas + Perfil con privacidad y permisos | `features/home/presentation/app_shell_page.dart:21-50`; `features/settings/presentation/profile_page.dart:603` | ✅ |
| F5 | Validación en cliente y en servidor | Cliente `features/auth/domain/auth_validators.dart:8`, `features/progress/domain/body_weight_validation.dart`, `features/meals/domain/meal_item_input.dart`; servidor `fit_track_api/src/app.setup.ts:49-53` (`whitelist`, `forbidNonWhitelisted`) y DTOs (p. ej. `progress/dto/create-body-metric.dto.ts:21-74`) | ✅ |
| F6 | Cargando, datos, error y vacío | `core/async_state.dart:26`; `core/widgets/remote_state_views.dart:59,129,200,249` | ✅ |
| F7 | Modo avión: aviso y «Reintentar» | `core/network/connectivity_service.dart:13`; `core/widgets/offline_banner.dart:92-95` | ✅ |

### Seguridad

| ID | Qué decir | Dónde está | Estado |
| --- | --- | --- | --- |
| S1 | La app no guarda tokens propios. El ID token lo entrega el SDK de Firebase; lo propio va en `flutter_secure_storage`. Sin backup ni transferencia de datos. | `core/session_storage.dart:142,165`; `android/app/src/main/AndroidManifest.xml:22-24` | ⚠️ R7 |
| S2 | Android release bloquea texto plano: la excepción solo existe en debug para `10.0.2.2`, `localhost` y `127.0.0.1`. | `android/app/src/debug/res/xml/network_security_config.xml` | ⚠️ R1 |
| S3 | `.env`, `key.properties`, `*.jks`, `env/*.json` fuera del repo; solo ejemplos. | `.gitignore`, `fit_track_api/.env.example`, `fit_track_360/env/example.json` | ✅ |
| S4 | Todo endpoint privado pasa por `FirebaseAuthGuard`; cada consulta filtra por `userId`; un id ajeno da 404. | `fit_track_api/src/auth/firebase-auth.guard.ts:35-70`; `photos/photos.service.ts:110`; `storage/storage.service.ts:36-56` | ✅ |
| S5 | Errores traducidos sin detalles técnicos; Swagger apagado en producción; `mock` rechazado en producción. | `common/filters/http-exception.filter.ts:75`; `app.setup.ts:74-77`; `config/env.ts:40-56` | ✅ |
| S6 | Aviso de privacidad en la app (versión 2) con consentimiento al registrarse; exportar y borrar cuenta. Inventario por capacidad en `docs/permisos.md`. | `features/settings/presentation/privacy_notice_page.dart:32`; `fit_track_api/src/privacy/privacy.controller.ts:161,176`; `docs/copy/aviso-privacidad.md` | ✅ |
| S7 | Entradas validadas (F5) y respuestas del API validadas al parsear (USDA, perfil). | `foods/usda-food.service.ts`; `features/meals/data/foods_api_repository.dart:15-16` | ✅ |
| S8 | Paquetes con publisher verificado y versión registrada; dependencias sin uso eliminadas (AUD-18). | `docs/permisos.md` (tabla de paquetes); PR #312 | ✅ |

### Capacidades del dispositivo

| ID | Qué mostrar | Dónde está | Estado |
| --- | --- | --- | --- |
| P1 | Foto con cámara o galería, reducida (`maxWidth` 1280, `imageQuality`), subida con acceso solo del dueño; el API la reencoda con `sharp` y quita EXIF. | `features/progress/presentation/progress_photo_page.dart:63,128,150-151,282`; `fit_track_api/src/photos/photos.service.ts:50-63` | ✅ (fotos en disco del servidor, R1) |
| P2 | Ubicación aproximada al finalizar; GPS apagado → zona manual. | `features/workouts/data/geolocator_tracker_location_provider.dart:10-25`; `presentation/widgets/tracker_location_section.dart`; manifiesto sin `ACCESS_FINE_LOCATION` | ⚠️ R4 |
| P3 | Recordatorio diario local con permiso al activarlo, 3 estados e interruptor en Perfil. | `core/notifications/local_reminder_service.dart:101-118,206-218`; `features/settings/presentation/profile_view_model.dart:72-73,310-353`; `profile_page.dart:603-632` | ⚠️ R3 |
| O1 | Biometría para activar el desbloqueo; se oculta si no hay hardware. | `core/security/local_biometric_service.dart:18`; `profile_page.dart` (`biometric-switch`) | ✅ |
| O5 | Pasos del día en Inicio. | `features/home/data/pedometer_steps_sensor.dart`; `steps_baseline_store.dart` | ✅ |
| O7 | Elegir contacto y enviar por `wa.me`/`sms:` | No existe en el código (no hay `url_launcher`). | ⚠️ R2 |
| O10 | Compartir resumen de sesión y exportación JSON. | `features/workouts/data/share_plus_workout_summary_sharer.dart`; `features/settings/data/share_plus_export_sharer.dart:10` | ✅ |
| (O6) | Push FCM por evento en la nube (nuevo inicio de sesión, cambio de contraseña), por usuario. | `fit_track_api/src/notifications/notification-events.service.ts:108,176`; `auth/auth.service.ts:181,192` | ✅ (no declarado, R2) |

### Otros puntos del enunciado

| Punto | Qué mostrar | Dónde está | Estado |
| --- | --- | --- | --- |
| API de terceros | USDA FoodData Central (F3). | Ver F3 | ✅ |
| Servicio en la nube | Firebase Auth y Firebase Cloud Messaging (proyecto `fittrack360-98c44`). API y PostgreSQL corren en Docker local. | `fit_track_api/src/auth/firebase-admin.verifier.ts:27-46` | ⚠️ R1 |
| Permisos en 3 estados | Concedido / denegado / denegado permanentemente con «Abrir ajustes». | P3: `local_reminder_service.dart:110-117`; P1: `progress_photo_page.dart:282`; `core/widgets/permission_denied_notice.dart:17`; evidencias en #344 | 🔄 #344 |
| Pruebas | 8 unitarias, 4 de widget, 1 de integración con un comando. | `fit_track_360/test/`, `fit_track_api/test/`; reporte en #342 | ⚠️ R5 |
| Distribución | AAB/APK firmados, versión SemVer, 3 modos. | `fit_track_360/docs/android-release.md`; expediente en #343 | 🔄 #343 |
| IA nivel 4 | Bitácora con una fila por tarea. | `docs/ia/bitacora.md` | ✅ |

## 5. Plan B

| Falla | Qué hacemos |
| --- | --- |
| La red de la escuela no deja que el iPhone vea la Mac | Hotspot de un teléfono para la Mac y el iPhone, y panel con `API_BIND_ADDRESS=0.0.0.0 pnpm dev`. Si tampoco, usar el simulador de iOS o el emulador de Android en la Mac (van por loopback y no necesitan la red local). |
| No hay internet | Firebase Auth y USDA necesitan internet. Iniciar sesión **antes** de la clase con ambas cuentas y no cerrar sesión: el SDK restaura la sesión. Si USDA no responde, se muestra la captura manual (es parte de F3, se explica así). |
| El API o Postgres se caen | Las pantallas muestran lo cargado con «No se pudo actualizar» o el error con «Reintentar» (es F6: se aprovecha). Reiniciar la fila API del panel. Si la base se dañó: `pnpm --dir fit_track_api db:restore`. |
| Un permiso ya quedó concedido y no aparece el diálogo | Mostrar la captura del estado y la prueba de widget del estado (`test/features/settings/profile_page_test.dart:283-325` para P3). |
| Falla todo | Video de la demo completa grabado el día anterior en el teléfono. |

## 6. Riesgos conocidos al 2026-12-03

Resolver o preparar la respuesta **antes** de la defensa.

| # | Riesgo | Qué hacer |
| --- | --- | --- |
| R1 | **Nube y HTTPS.** El API y PostgreSQL no están desplegados; corren en Docker local y la app les habla por HTTP en la red local. Las fotos se guardan en el disco del API (`UPLOAD_DIR`, decisión I-03 de `docs/specs/03-integraciones.md`). La «Nube / hosting» de `docs/estado.md` sigue «pendiente de votación». Una APK de release no puede hablar con un API `http://` (Android bloquea texto plano fuera de debug). | Decidir hoy: desplegar el API con HTTPS o defender que la nube es Firebase (Auth + FCM) y mostrar que release bloquea texto plano. No decir que «todo está en la nube». |
| R2 | **Optativas.** Se declararon O1 (2) + O5 (2) + O7 (1) + O10 (1) = 6, el mínimo para 6 integrantes. O7 no está implementada, así que hoy son 5. El push por evento (O6, 2 puntos) sí existe pero no está declarado. | Implementar O7 (selector del sistema + `url_launcher`) o preguntar al docente si acepta O6. |
| R3 | **P3.** No hay diálogo previo al permiso: la explicación es el subtítulo del interruptor («Te pediremos permiso al activarlo»). El aviso de «denegado» promete «te lo mostraremos al abrirla», pero no hay aviso dentro de la app: `NotificationRemindersService` del API no tiene cron ni endpoint que lo llame. | Agregar el diálogo previo y ajustar el texto (o conectar el servicio). Revisar si #344 lo cubre. |
| R4 | **P2.** `GeolocatorTrackerLocationProvider` devuelve `null` para GPS apagado, denegado y denegado permanentemente: no distingue los 3 estados ni ofrece «Abrir ajustes». | Revisar si #344 lo cubre. |
| R5 | **Prueba de integración.** No hay `fit_track_360/integration_test/`. Las e2e del API sí existen (`fit_track_api/test/e2e/`). | La agrega #342. |
| R6 | **Autoría vs. tabla.** El código de P2 (`geolocator_tracker_location_provider.dart`) y O5 (`pedometer_steps_sensor.dart`) entró en PRs de Alex (#187, #188); el de O1 (`local_biometric_service.dart`) en el #144 de Daniela. | Cada quien domina el archivo de su capacidad y cita también sus propios PRs (Miguel: #153 USDA, #156 fotos privadas; Martin: #89 selector de fotos). |
| R7 | **S1 en Android.** El SDK de Firebase Auth guarda su sesión en el almacenamiento privado de la app, no en Keystore. | Respuesta en la sección 7 (Seguridad). |
| R8 | Versión `0.1.0+1` en `pubspec.yaml`. | La sube #343. |

## 7. Preguntas probables del docente

Respuestas de una o dos frases. Rutas relativas a `fit_track_360/lib/` o a `fit_track_api/src/`.

### Autenticación (F1)

| Pregunta | Respuesta corta | Código |
| --- | --- | --- |
| ¿Dónde se guardan las contraseñas? | En Firebase Auth. Nuestro API no recibe ni guarda contraseñas. | `features/auth/data/firebase_auth_service.dart:180` |
| ¿Cómo sabe el API quién soy? | La app manda el ID token de Firebase como `Bearer`. El guard lo verifica con `firebase-admin` (firma, vigencia y si fue revocado) y busca al usuario por `firebaseUid`. | `auth/firebase-auth.guard.ts:35-70`; `auth/firebase-admin.verifier.ts:30` |
| ¿Qué pasa si el token vence? | Ante un 401 la app pide un token nuevo una vez y reintenta. Solo cierra sesión si Firebase dice que la sesión ya no vale; un fallo de red no la cierra (AUD-04). | `core/network/api_client.dart:108-130`; `core/session_storage.dart:142` |
| ¿Cómo se restaura la sesión? | El SDK de Firebase la conserva. El splash lee el token y el router decide entre `/app`, verificar correo o `/login`. | `features/auth/presentation/splash_page.dart:28`; `app/router.dart:53-70` |
| ¿Se puede entrar sin verificar el correo? | No. El API exige `email_verified` al registrar y al vincular (AUD-02); el router manda a «Verifica tu correo». | `auth/auth.service.ts:35` |
| ¿Qué hace el logout? | Revoca los refresh tokens del usuario en Firebase desde el API y luego cierra la sesión local, aunque la llamada falle. | `firebase_auth_service.dart:559-572`; `auth/firebase-admin.verifier.ts:58-61` |

### Datos y reglas (F2, S4)

| Pregunta | Respuesta corta | Código |
| --- | --- | --- |
| ¿Cómo evitan que vea datos de otro? | El `userId` sale del token, nunca del cuerpo. Cada consulta filtra por `{ id, userId }`; si no es tuyo responde 404, no 403, para no revelar que existe. | `workouts/workouts.service.ts:91`; `photos/photos.service.ts:110` |
| ¿Dónde están las «reglas» si no usan Firestore? | En el API: guard en cada controller privado + filtro por dueño en cada servicio, con pruebas de aislamiento. | `fit_track_api/test/integration/w11-isolation.e2e.spec.ts`, `w12-isolation.e2e.spec.ts` |
| ¿Por qué UUID y no enteros? | Para que no se puedan adivinar ids (IDOR). | `docs/specs/05-datos.md` (M-01) |

### API de terceros (F3)

| Pregunta | Respuesta corta | Código |
| --- | --- | --- |
| ¿Dónde está la llave de USDA? | Solo en el `.env` del API; la app nunca la ve porque llama a nuestro proxy. | `foods/usda-food.service.ts:53-61` |
| ¿Y si USDA no responde? | Timeout de 5 s en el API y en la app; el API responde 503 y la app abre la captura manual. | `foods/usda-food.service.ts:64-79`; `features/meals/data/foods_api_repository.dart:21,34` |
| ¿Hay límite de uso? | Sí, 30 búsquedas por minuto por usuario (AUD-03). | `common/rate-limit/rate-limit.config.ts:31` |

### Seguridad (S1–S8)

| Pregunta | Respuesta corta | Código |
| --- | --- | --- |
| ¿Dónde está el token en el teléfono? | No lo guardamos nosotros: lo maneja el SDK de Firebase (en iOS, Keychain; en Android, almacenamiento privado de la app). Lo que guardamos (registro pendiente, línea base de pasos) va en `flutter_secure_storage`. Backup y transferencia desactivados. | `core/session_storage.dart:111,142`; `AndroidManifest.xml:22-24` |
| ¿Hay tráfico en texto plano? | Solo en debug hacia el emulador y localhost. Release lo bloquea. | `android/app/src/debug/res/xml/network_security_config.xml` |
| ¿Por qué `firebase_options.dart` está en el repo? | Son identificadores públicos del cliente, no secretos; la protección está en el API y en las reglas por usuario. Las credenciales de servicio solo están en `.env`. | `fit_track_api/.env.example` |
| ¿Qué ve el usuario si algo falla? | Un mensaje en español sin detalles técnicos. | `common/filters/http-exception.filter.ts:75` |
| ¿Cómo frenan abusos? | Rate limiting por IP y por usuario (AUD-03) y timeout global de peticiones. | `common/rate-limit/rate-limit.config.ts:27-32`; `gateway/request-timeout.middleware.ts:3` |

### Permisos y capacidades (P1–P3, optativas)

| Pregunta | Respuesta corta | Código |
| --- | --- | --- |
| ¿Cuándo piden cada permiso? | Justo antes de la acción: cámara al tocar «Agregar foto», ubicación al finalizar, notificaciones al activar el recordatorio, pasos al tocar «Mostrar mis pasos». Nunca al abrir la app. | `progress_photo_page.dart:128`; `local_reminder_service.dart:170` (iOS sin pedir al iniciar) |
| ¿Qué pasa si lo niego para siempre? | Se explica y aparece «Abrir ajustes» (`openAppSettings`). | `profile_view_model.dart:344-351`; `progress_photo_page.dart:282` |
| ¿Por qué no `ACCESS_FINE_LOCATION`? | Basta con la zona del gimnasio; además se quita del manifiesto fusionado con `tools:node="remove"`. | `android/app/src/main/AndroidManifest.xml:6-10` |
| ¿Por qué no `SCHEDULE_EXACT_ALARM`? | El recordatorio usa programación inexacta; no necesita la hora exacta. | `local_reminder_service.dart:214` |
| ¿Cómo prueban sin el dispositivo? | Cada capacidad está detrás de una interfaz y en las pruebas se usa una falsa. | `core/notifications/reminder_service.dart:8`; `test/features/settings/fakes.dart` |

### Pruebas, release e IA

| Pregunta | Respuesta corta | Código |
| --- | --- | --- |
| ¿Cómo corren las pruebas? | `flutter test` en `fit_track_360/` y `pnpm --filter fit_track_api test` en la raíz. CI corre Backend, Backend e2e y Frontend en cada PR. | `.github/workflows/ci.yml` |
| ¿Cómo evitan estilos o textos fuera de norma? | Dos «sensores» que fallan si alguien agrega un color fijo o un texto fuera del glosario. | `test/design_system/hardcoded_style_guard_test.dart`; `test/copy/copy_guard_test.dart` |
| ¿Dónde está el keystore? | Fuera del repo; la release falla si falta `key.properties` en vez de firmar con debug. | `fit_track_360/docs/android-release.md` |
| ¿Cómo usaron la IA? | Nivel 4 con bitácora: una fila por tarea con el prompt resumido, archivos y qué se corrigió a mano. Nunca credenciales ni datos reales. | `docs/ia/bitacora.md` |

## 8. Antes de entrar

- [ ] `git pull` de `main` en la laptop de la demo y `pnpm install`.
- [ ] Panel `pnpm dev` con Postgres, migraciones y API en verde; `GET /api/v1/health` responde `"db": "up"`.
- [ ] App instalada en el teléfono de la demo con la versión de entrega y permisos reiniciados.
- [ ] Ambas cuentas con sesión iniciada; respaldo de la base hecho.
- [ ] Cada integrante con su archivo abierto y probado su cambio en vivo una vez.
- [ ] Video de respaldo y capturas de permisos a la mano.
- [ ] Teléfono con brillo alto, «No molestar» activo y batería > 80 %.
