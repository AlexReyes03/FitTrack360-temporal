# Reporte de pruebas — FitTrack360 (H5)

> **Hito:** H5, «Reporte de pruebas (unitarias, widget, integración) y builds debug/release diagnosticadas» (sección 8 del enunciado).
> **Corrida:** 2026-12-03, sobre `main` en `84f9577` (#341) más los cambios de este PR (QA-15, #342): `integration_test/`, los scripts `pnpm test*` y este documento. No se cambió código de `lib/` ni de `src/`.
> **Responsable de la corrida:** Daniela Carrate.
> Todos los números de este documento salen de corridas reales de esa fecha. Si vuelves a correr las pruebas, actualiza las cifras y el commit.

## Contenido

1. [Resumen](#1-resumen)
2. [Estrategia](#2-estrategia)
3. [Cómo correr las pruebas](#3-cómo-correr-las-pruebas)
4. [Inventario y resultados](#4-inventario-y-resultados)
5. [Cobertura](#5-cobertura)
6. [Prueba de integración de Flutter](#6-prueba-de-integración-de-flutter)
7. [Builds diagnosticadas](#7-builds-diagnosticadas)
8. [Trazabilidad: requisito → pruebas](#8-trazabilidad-requisito--pruebas)
9. [Mínimos del enunciado (8 unitarias, 4 de widget, 1 de integración)](#9-mínimos-del-enunciado)
10. [QA manual en el simulador](#10-qa-manual-en-el-simulador)
11. [Limitaciones y pendientes](#11-limitaciones-y-pendientes)

## 1. Resumen

| Suite | Comando | Resultado | Tiempo | Cobertura de líneas |
| --- | --- | --- | --- | --- |
| Flutter: unitarias y de widget | `flutter test --coverage` | **1891 aprobadas, 0 fallidas, 0 omitidas** (201 archivos) | 94 s | **94.2 %** (11,473 / 12,175) |
| Flutter: integración en simulador | `pnpm test:integration -- --device <id>` | **1 de 1 aprobada** en el iPhone 17 Pro (iOS 26.5) | 11–15 s de prueba; ~100 s con la compilación | No aplica |
| API: unitarias y HTTP (Jest) | `pnpm --dir fit_track_api run test:cov` | **683 aprobadas, 3 omitidas, 0 fallidas** (61 suites) | 11 s | **94.4 %** (sentencias 94.1 %, ramas 80.2 %, funciones 95.8 %) |
| API: e2e con PostgreSQL real | `pnpm --dir fit_track_api run test:e2e` | **8 de 8 aprobadas** (2 suites) | 2.5 s | No se mide |
| API: suite que requiere PostgreSQL | `TEST_DATABASE_URL=… pnpm --dir fit_track_api test -- notification-reminders.postgres` | **3 de 3 aprobadas** (son las 3 omitidas de la fila de Jest) | 0.5 s | No se mide |
| Scripts del monorepo (`node:test`) | `pnpm run test:scripts` | **46 de 46 aprobadas** (9 nuevas de este PR) | 0.3 s | No se mide |
| Análisis estático | `flutter analyze` | **No issues found** | 14 s | No aplica |

Builds (detalle en la sección 7): APK debug, APK y AAB release, y debug de iOS sin firma.

| Build | Resultado | Tamaño |
| --- | --- | --- |
| APK debug | Correcta (137 s) | 171.4 MB |
| APK release sin `key.properties` | **Falla a propósito** en `:app:checkReleaseSigning` (AUD-13) | — |
| APK release, firma de debug solo para diagnóstico | Correcta (388 s) | 65.5 MB |
| AAB release, firma de debug solo para diagnóstico | Correcta (18 s, reutiliza la compilación anterior) | 64.0 MB |
| iOS debug sin firma (`--no-codesign`) | Correcta (87 s) | 146 MB (`Runner.app`) |

### Entorno de la corrida

| Herramienta | Versión |
| --- | --- |
| macOS / Xcode | 27.2 / 27.2 (27B52) |
| Flutter / Dart | 3.47.7 local (3.47.5 en CI, `ci.yml`) · Dart 3.13.5 |
| Node / pnpm | 22.23.1 local (24.11.1 en CI) · pnpm 12.3.4 |
| PostgreSQL | 16.15 (`postgres:16-alpine`, contenedor temporal `ft360-qa15-postgres` en `127.0.0.1:5465`, ya borrado) |
| Android | SDK android-37, build-tools 36.0.0, OpenJDK 21.0.2 |
| Simulador | iPhone 17 Pro, iOS 26.5 (`E327951C-0FA2-47EF-9ED5-68879EF36682`) |

Las variables del API para Jest son las mismas de CI (`FIREBASE_AUTH_MODE=mock`, `FIREBASE_MESSAGING_MODE=mock`, `USDA_FDC_API_KEY` vacío). Para la corrida unitaria se apuntó `DATABASE_URL` a un puerto sin servidor, igual que en CI, donde la suite unitaria no tiene base de datos.

## 2. Estrategia

La pirámide tiene una base ancha de pruebas rápidas sin red y pocas pruebas lentas de punta a punta. Arriba de todo está la QA manual en el simulador, que encuentra lo que las pruebas automáticas no ven (layout, copy, accesibilidad, gestos).

```
                 QA manual en simulador (QA6, QA7)          ← sección 10
            Integración Flutter: app + API + PostgreSQL       ← 1 prueba, simulador
         e2e del API: AppModule completo + PostgreSQL real    ← 8 pruebas, CI
     HTTP del API: supertest + Prisma en memoria (148 pruebas) ← CI
  Widget (Flutter): pantallas con repositorios falsos        ← CI
Unitarias: dominio, validadores, ViewModels, servicios Nest  ← CI
+ sensores (trinquetes) de diseño y copy                     ← CI
```

| Capa | Qué se prueba | Dobles de prueba | Dónde |
| --- | --- | --- | --- |
| Unitarias (Flutter) | Modelos de dominio, validadores de formularios, formatos es-MX (`AppFormat`), unidades kg/lb, ViewModels (`ChangeNotifier`) y repositorios HTTP (parseo, errores, sesión expirada) | `http.Client` falso (`MockClient`), repositorios y servicios falsos (`SessionStorage`, `ConnectivityService`, `ReminderService`, `BiometricService`…) | `fit_track_360/test/**` (`test(...)`) |
| Widget (Flutter) | Pantallas en sus estados cargando / datos / error / vacío, validación en pantalla, navegación del router y del shell, diálogos, permisos denegados, semántica para lector de pantalla | Los mismos dobles inyectados por constructor | `fit_track_360/test/**` (`testWidgets(...)`) |
| Sensores (trinquetes) | Sin colores, tamaños ni espaciados escritos a mano fuera de los tokens del design system; copy según `docs/copy/glosario.md` | Escaneo del código de `lib/` | `test/design_system/hardcoded_style_guard_test.dart`, `test/design_system/*_ds_guard_test.dart`, `test/copy/copy_guard_test.dart` |
| Unitarias (API) | Servicios de NestJS, reglas de dominio, configuración por ambiente, middlewares, filtro de errores, esquema de Prisma y migraciones | Prisma, Firebase Admin y USDA falsos (`test/support/`) | `fit_track_api/test/<área>/*.spec.ts` |
| HTTP (API) | Controladores + guard + `ValidationPipe` + filtro de errores por HTTP, con aislamiento por dueño (S4), cotas, paginación y rate limiting | Prisma en memoria (`test/support/in-memory-query.ts`), tokens `mock:<uid>:<correo>` | `fit_track_api/test/**/*.e2e.spec.ts` (corren con la suite unitaria) |
| e2e (API) | `AppModule` completo contra PostgreSQL real: health con BD, registro, exportación sin secretos y borrado de cuenta (AUD-16) | Solo Firebase en modo mock | `fit_track_api/test/e2e/*.e2e-spec.ts` |
| Integración (Flutter) | La app completa (router, shell, pantallas, `ApiClient`) en un simulador contra el API real y PostgreSQL | Sesión de Firebase con token mock y push sin FCM | `fit_track_360/integration_test/` |

Reglas que sostienen la estrategia:

- **Cada capacidad del dispositivo vive detrás de un servicio** (`BiometricService`, `ReminderService`, `ConnectivityService`, `TrackerLocationProvider`, `StepsSensor`, `WorkoutSummarySharer`, `FcmMessagingGateway`) para sustituirla por un doble en las pruebas (sección 5 del enunciado).
- **Regla de defectos** (`docs/specs/06-convenciones.md`, C-05): todo bug corregido trae la prueba que lo reproduce. Por eso hay archivos con el nombre de la QA que los originó (`qa11_*`, `qa13_*`, `qa14_*`).
- **CI** (`.github/workflows/ci.yml`) corre en cada PR tres jobs obligatorios: *Backend* (lint, formato, typecheck, build, Jest, scripts), *Backend e2e* (PostgreSQL 16 como servicio, migraciones y e2e) y *Frontend* (formato, `dart analyze --fatal-infos --fatal-warnings` y `flutter test`). La prueba de integración de Flutter no corre en CI porque necesita un simulador o emulador.

## 3. Cómo correr las pruebas

Desde la raíz del monorepo (con Flutter en el `PATH`; en este equipo, anteponiendo `mise exec --`):

| Qué | Comando |
| --- | --- |
| Unitarias y de widget de Flutter + unitarias y HTTP del API (un solo comando) | `pnpm test` |
| Solo Flutter | `pnpm test:app` (equivale a `cd fit_track_360 && flutter test`) |
| Solo API | `pnpm test:api` |
| Cobertura de Flutter | `cd fit_track_360 && flutter test --coverage` → `coverage/lcov.info` |
| Cobertura del API | `pnpm --dir fit_track_api run test:cov` → `fit_track_api/coverage/` |
| e2e del API | PostgreSQL con migraciones (`prisma migrate deploy`) y `DATABASE_URL` apuntando a él; luego `pnpm --dir fit_track_api run test:e2e` |
| Suite de recordatorios contra PostgreSQL | `TEST_DATABASE_URL=<url> pnpm --dir fit_track_api test -- notification-reminders.postgres` |
| Integración de Flutter (un solo comando) | `pnpm test:integration -- --device <id>` (sección 6) |
| Scripts del monorepo | `pnpm run test:scripts` |

`pnpm test` se verificó completo en esta corrida: Jest 683 aprobadas + 3 omitidas y Flutter `+1891: All tests passed!`, 483 s en total (Flutter tardó más que en la corrida con cobertura porque la máquina estaba compilando en paralelo).

Para el e2e local se usó un contenedor propio en otro puerto, sin tocar el PostgreSQL del panel `pnpm dev` (5432):

```bash
docker run -d --name ft360-qa15-postgres -e POSTGRES_USER=fittrack -e POSTGRES_PASSWORD=fittrack \
  -e POSTGRES_DB=fittrack_e2e -p 127.0.0.1:5465:5432 postgres:16-alpine
export DATABASE_URL=postgresql://fittrack:fittrack@127.0.0.1:5465/fittrack_e2e \
  FIREBASE_AUTH_MODE=mock FIREBASE_MESSAGING_MODE=mock USDA_FDC_API_KEY=
pnpm --dir fit_track_api exec prisma migrate deploy
pnpm --dir fit_track_api run test:e2e
docker rm -f ft360-qa15-postgres
```

## 4. Inventario y resultados

### 4.1 Flutter (`fit_track_360/test/`)

201 archivos de prueba. En el código hay 857 declaraciones `testWidgets` y 967 `test`; algunas pruebas se generan en ciclos (por ejemplo, un caso por pantalla o por código HTTP), por eso en la corrida se ejecutan **1891**.

| Área | Archivos | `testWidgets` | `test` | Qué cubre |
| --- | --- | --- | --- | --- |
| `app/` | 9 | 26 | 8 | Router (redirecciones por sesión y correo sin verificar, rutas públicas, 6 ramas del shell), invalidación de sesión, avisos push en primer plano y deep links |
| `core/` | 15 | 29 | 110 | `AsyncState`, `ApiClient` (renovación del token ante 401, subida de fotos), formatos es-MX, unidades, recordatorios locales, biometría, banner sin conexión, aviso de permiso denegado, vistas de estado remoto |
| `design_system/` | 20 | 92 | 39 | Componentes del DS, tokens, plantillas, semántica (QA11, QA14) y trinquetes de estilo |
| `copy/` | 2 | 3 | 16 | Trinquete de copy y formatos de la QA7 (QA-13) |
| `features/auth` | 21 | 63 | 121 | Login, registro, verificación de correo, recuperación, Google, identidad huérfana, cierre de sesión, splash |
| `features/exercises` | 10 | 52 | 42 | Catálogo, filtros, paginación, detalle y media |
| `features/home` | 24 | 109 | 48 | Inicio, shell, barra inferior, badge, accesos rápidos, pasos (O5) |
| `features/meals` | 10 | 81 | 85 | Comidas, búsqueda USDA, captura manual, validación de macros, edición y borrado |
| `features/notifications` | 12 | 37 | 137 | Centro de avisos, filtros, push (FCM), deep links, tokens de dispositivo |
| `features/progress` | 18 | 81 | 83 | Check-in, cotas, fotos (P1), comparación, gráfica, rangos, unidades |
| `features/routines` | 8 | 51 | 30 | Rutinas, detalle e inicio de sesión desde rutina |
| `features/settings` | 13 | 106 | 104 | Perfil, metas, unidades, recordatorio (P3), biometría (O1), aviso de privacidad, exportar y eliminar cuenta |
| `features/ux` | 1 | 6 | 0 | Cierre de las issues madre de UX |
| `features/workouts` | 38 | 121 | 144 | Historial paginado, tracker, ubicación (P2), cotas, registro pasado, edición, detalle, compartir (O10) |
| **Total** | **201** | **857** | **967** | **1891 ejecutadas** |

Resultado: `01:26 +1891: All tests passed!` (94.15 s reales con `--coverage`).

### 4.2 API (`fit_track_api/test/`)

Jest en modo ESM (`--experimental-vm-modules`). La suite por defecto toma `*.spec.ts`, así que también corre los `*.e2e.spec.ts` (HTTP con supertest y Prisma en memoria). Los `test/e2e/*.e2e-spec.ts` (con guion) solo corren con `test:e2e` y necesitan PostgreSQL.

| Área | Suites | Pruebas | De ellas, por HTTP (supertest) |
| --- | --- | --- | --- |
| `auth` | 7 | 68 | 5 |
| `bootstrap` | 2 | 17 | 0 |
| `common` | 2 | 20 | 1 |
| `config` | 2 | 51 | 0 |
| `dashboard` | 2 | 31 | 9 |
| `exercises` | 2 | 16 | 0 |
| `foods` (USDA) | 2 | 14 | 5 |
| `gateway` (request id, timeout) | 2 | 45 | 0 |
| `health` | 2 | 15 | 10 |
| `integration` (flujos W11/W12, aislamiento S4, paginación) | 5 | 24 | 24 |
| `meals` | 1 | 22 | 0 |
| `notifications` | 10 | 84 | 27 |
| `photos` | 1 | 5 | 0 |
| `prisma` (esquema, cascadas, seed) | 4 | 26 | 0 |
| `privacy` | 3 | 19 | 4 |
| `progress` | 1 | 17 | 17 |
| `rate-limit` | 3 | 18 | 5 |
| `routines` | 1 | 9 | 0 |
| `static` (media de ejercicios) | 1 | 29 | 0 |
| `storage` (descargas) | 2 | 23 | 3 |
| `users` | 2 | 61 | 27 |
| `workouts` | 3 | 68 | 11 |
| raíz (`app.controller.spec.ts`) | 1 | 1 | 0 |
| **Total** | **61** (1 omitida) | **683 aprobadas + 3 omitidas** | **148** |

La suite omitida es `notifications/notification-reminders.postgres.spec.ts`: se activa solo con `TEST_DATABASE_URL` (como en CI, donde no hay base en ese job). Se corrió aparte contra el PostgreSQL temporal: **3 de 3 aprobadas** (dos procesos del job de recordatorios a la vez no duplican avisos, AUD-10).

**e2e con PostgreSQL real** (`test:e2e`): `app.e2e-spec.ts` (1) y `cuenta.e2e-spec.ts` (4: health con `db: "up"`, token válido sin perfil → 401, registro + consulta + exportación sin `firebaseUid` ni secretos, borrado de cuenta e invalidación del token). **8 de 8 aprobadas** en 2.46 s tras `prisma migrate deploy`.

### 4.3 Sensores de diseño y copy

| Sensor | Qué bloquea | Estado |
| --- | --- | --- |
| `test/design_system/hardcoded_style_guard_test.dart` | Colores, tipografías, radios y espaciados escritos a mano en `lib/` | Línea base 0/0/0/0, en verde |
| `test/design_system/{meals_routines,progress,workouts}_ds_guard_test.dart` | Componentes fuera del DS en esas features | En verde |
| `test/copy/copy_guard_test.dart` | Términos prohibidos por el glosario (inglés, sin acentos, sinónimos no canónicos) | En verde |

Son trinquetes: la línea base solo puede bajar.

## 5. Cobertura

### 5.1 Flutter (`flutter test --coverage`)

Total: **94.23 %** de líneas (11,473 de 12,175) en 213 archivos de `lib/`.

| Área de `lib/` | Archivos | Líneas | Cubiertas | % |
| --- | --- | --- | --- | --- |
| `app/` | 3 | 224 | 195 | 87.1 |
| `core/` | 15 | 704 | 595 | 84.5 |
| `design_system/` | 17 | 472 | 462 | 97.9 |
| `features/auth` | 22 | 1,217 | 1,120 | 92.0 |
| `features/exercises` | 11 | 621 | 611 | 98.4 |
| `features/home` | 21 | 1,158 | 1,132 | 97.8 |
| `features/meals` | 19 | 940 | 914 | 97.2 |
| `features/notifications` | 15 | 1,072 | 1,018 | 95.0 |
| `features/progress` | 25 | 1,544 | 1,471 | 95.3 |
| `features/routines` | 10 | 444 | 419 | 94.4 |
| `features/settings` | 17 | 1,060 | 1,025 | 96.7 |
| `features/workouts` | 38 | 2,719 | 2,511 | 92.4 |

**Huecos y por qué:**

- `core/notifications/fcm_messaging_gateway.dart` (22 %) y `core/session_storage.dart` (41.5 %): son los envoltorios directos de `firebase_messaging` y `firebase_auth`. Necesitan Firebase inicializado en un dispositivo, así que en las pruebas se sustituyen por dobles (`FcmMessagingGateway`, `SessionStorage`). Su comportamiento real se verificó en la QA manual (sección 10).
- `core/async_state.dart` (54 %): lo que falta son `==`, `hashCode` y `toString` de las cuatro variantes; `when`, `maybeWhen` y el `switch` exhaustivo sí están cubiertos.
- `app/` (87 %): `app.dart` crea el cliente HTTP real y el coordinador de push cuando no se inyectan; las pruebas siempre inyectan dobles.
- `lcov` solo cuenta los archivos que alguna prueba carga. Quedan fuera 14 archivos de `lib/`: `main.dart` y `firebase_options.dart` (arranque con Firebase), 10 interfaces abstractas de dominio (por ejemplo `BiometricService`, `ReminderService`, `WorkoutsRepository`) y 2 de constantes o reexportación (`tokens.dart`, `app_colors.dart`). Ninguno tiene lógica que probar.

### 5.2 API (`jest --coverage`, solo la suite unitaria y HTTP)

Total: **94.06 %** sentencias · **80.24 %** ramas · **95.83 %** funciones · **94.43 %** líneas.

| Carpeta de `src/` | Líneas % | Ramas % |
| --- | --- | --- |
| `auth` | 89.6 | 74.8 |
| `common/filters` | 83.5 | 80.0 |
| `common/rate-limit` | 96.3 | 92.6 |
| `config` | 100 | 100 |
| `dashboard` | 95.5 | 88.4 |
| `exercises` | 100 | 81.4 |
| `foods` | 79.7 | 78.1 |
| `gateway` | 92.9 | 93.9 |
| `health` | 76.9 | 78.9 |
| `meals` | 93.5 | 77.2 |
| `notifications` | 98.9 | 83.2 |
| `photos` | 86.8 | 74.2 |
| `prisma` | 50.0 | 100 |
| `privacy` | 95.7 | 74.2 |
| `progress` | 90.5 | 76.8 |
| `routines` | 98.0 | 75.7 |
| `storage` | 90.9 | 68.3 |
| `users` | 93.8 | 80.6 |
| `workouts` | 96.2 | 79.8 |

(Las subcarpetas `dto/` y `domain/` están entre 98 % y 100 % de líneas.)

**Huecos y por qué:**

- `foods/usda-http.client.ts` (31 % de líneas): es el `fetch` real a USDA. Las pruebas inyectan un `UsdaHttpClient` falso para simular la falla de red, el corte a los 5 s, la falta de llave y la lista vacía; el servicio que decide qué hacer con cada caso (`usda-food.service.ts`) está al 88.5 %.
- `health/prisma-database.probe.ts` (14 %) y `prisma/prisma.service.ts` (33 %): abren la conexión real a PostgreSQL. Se ejercitan en el e2e (`health confirma la conexión real con la base de datos`), que no entra en este número.
- `auth/firebase-admin.verifier.ts` (72.5 %): las ramas que faltan llaman al Admin SDK real (revocación de tokens). En CI el API corre con el verifier mock. En la QA6 y la QA7 el API corrió en modo `admin` con Firebase real, pero sin credenciales de Admin y con la consulta de revocación desactivada en un parche local, así que **la revocación no se ha probado de punta a punta**.
- Ramas de los DTO (50–79 %): son los decoradores de `class-validator` y Swagger, que Istanbul cuenta como ramas; la validación en sí se prueba por HTTP (400 con mensajes en español).

## 6. Prueba de integración de Flutter

**Archivo:** `fit_track_360/integration_test/flujo_comidas_test.dart` (paquete `integration_test` del SDK).

**Flujo (historia 3 del PRD, `docs/specs/02-prd.md`):**

1. Registra un perfil en el API (`POST /api/v1/auth/register`) con un token `mock:<uid>:<correo>` único por corrida.
2. Abre la app completa (`FitTrackApp`) con esa sesión guardada: el splash entra directo al shell (**F1**, restauración de sesión).
3. Comidas carga del API y muestra «Aún no registras comidas hoy» (**F6**, estado vacío).
4. «Agregar alimento» → «Captura manual» (sin llave de USDA, como el fallback del riesgo R-01). Con macros de 155 g en una porción de 100 g la app muestra el error y **no envía nada al API** (**F5**).
5. Corrige la proteína y agrega: el alimento aparece en la lista y el API lo devuelve en `GET /api/v1/meals` (**F2**, alta y consulta).
6. Menú «⋮» → «Eliminar» → «¿Eliminar este alimento?» → «Eliminar»: desaparece de la lista y del API (**F2**, baja).
7. Al final borra el perfil con `DELETE /api/v1/users/me`.

**Qué es real y qué es doble:** la app, el router, las pantallas, `ApiClient`, el API de NestJS y PostgreSQL son reales. Solo se sustituyen la sesión de Firebase Auth (el API corre con `FIREBASE_AUTH_MODE=mock`, que el API rechaza con `NODE_ENV=production`, AUD-01) y el push de FCM/APNs, que el simulador no tiene. El inicio de sesión con Firebase real (contraseña, verificación de correo, Google) queda cubierto por las pruebas de widget de `features/auth` y por la QA manual.

**Cómo correrla (un solo comando):**

```bash
# iOS (simulador encendido)
pnpm test:integration -- --device E327951C-0FA2-47EF-9ED5-68879EF36682
# Emulador de Android: el host se ve como 10.0.2.2
pnpm test:integration -- --device emulator-5554 --api-host 10.0.2.2
```

`scripts/test-integration.mjs` hace todo y limpia aunque falle:

1. Levanta `postgres:16-alpine` como `ft360-it-postgres-<pid>` en `127.0.0.1:5466` (configurable con `--db-port`), con `--rm` y sin volumen.
2. `prisma generate`, `prisma migrate deploy` y `nest build`.
3. Arranca el API en el puerto 3016 (`--api-port`) con auth mock, push deshabilitado y USDA sin llave, y espera `GET /api/v1/health`.
4. `flutter test integration_test -d <id> --dart-define=API_BASE_URL=http://<host>:<puerto>`.
5. Detiene el API y borra el contenedor y la carpeta temporal de subidas.

Rechaza los puertos 3000 y 5432 para no chocar con el panel `pnpm dev`. Sus partes puras tienen pruebas en `scripts/__tests__/test-integration.test.mjs`.

**Resultados (2026-12-03, iPhone 17 Pro, iOS 26.5):**

| Corrida | Cómo | Compilación Xcode | Prueba | Resultado |
| --- | --- | --- | --- | --- |
| 1 | API y PostgreSQL levantados a mano (puertos 3015 y 5465) | 101.6 s (primera) | — | **Falló** (no completó). La validación y el alta sí pasaron, pero el toque al menú «⋮» no llegó al botón: `flutter_test` avisó que el punto caía en el `AbsorbPointer` de la transición de regreso de «Agregar alimento». Se agregó una espera a que terminen las transiciones antes de tocar |
| 2 | Igual, con la corrección | 44.2 s | 15 s | **Aprobada** (+1) |
| 3 | Igual, para comprobar que es estable | 54.4 s | 11 s | **Aprobada** (+1). En la base solo quedaron el perfil y la comida de la corrida 1, que no llegó a su limpieza |
| 4 | `pnpm test:integration -- --device E327951C-…` (script completo, puertos 3016 y 5466) | 41.0 s | 10 s | **Aprobada** (+1). 78.7 s en total con PostgreSQL, migraciones (18) y build del API. Al terminar no quedó ningún contenedor `ft360-it-*` y el puerto 3016 quedó libre |
| 5 | `pnpm test:integration -- --device dispositivo-inexistente` (camino de error) | — | — | Falla como se espera («No supported devices found…», código 1) y **aun así** detiene el API y borra el contenedor |

## 7. Builds diagnosticadas

Corridas el 2026-12-03 en `fit_track_360/` con `--dart-define-from-file=env/example.json` (`API_BASE_URL=http://10.0.2.2:3000`). Versión del `pubspec.yaml`: `0.1.0+1`. Los artefactos no se suben al repo y se borraron al terminar; la versión, la firma real y la distribución son de H7 (#343).

| # | Comando | Resultado | Tiempo | Artefacto |
| --- | --- | --- | --- | --- |
| 1 | `flutter build apk --debug` | Correcta | 137 s | `app-debug.apk`, 171.4 MB, SHA-256 `050c8cfb…6b8d3` |
| 2 | `flutter build apk --release` (sin `android/key.properties`) | **Falla, como se diseñó** | 213 s | — |
| 3 | `flutter build apk --release --android-project-arg=ft360.allowDebugSigning=true` | Correcta | 388 s | `app-release.apk`, 65.5 MB, SHA-256 `7171e48b…4df10` |
| 4 | `flutter build appbundle --release --android-project-arg=ft360.allowDebugSigning=true` | Correcta | 18 s | `app-release.aab`, 64.0 MB, SHA-256 `81a2dca4…9c60` |
| 5 | `flutter build ios --debug --no-codesign` | Correcta | 87 s (Xcode 73 s) | `Runner.app`, 146 MB |

> **Firma de las builds 3 y 4:** `ft360.allowDebugSigning=true` se usó **solo para diagnosticar** que el modo release compila, sin el keystore de subida (que no debe estar en el equipo de pruebas ni en el repo). `apksigner verify --print-certs` confirma `CN=Android Debug`. Esos artefactos **no sirven para distribuir**; la firma con la upload key está documentada en `fit_track_360/docs/android-release.md`.

### Lo que se revisó del APK de release

| Revisión | Resultado |
| --- | --- |
| Paquete y versión (`aapt2 dump badging`) | `com.example.fit_track_360`, `versionName 0.1.0`, `versionCode 1`, `minSdk 24`, `targetSdk 36`, `compileSdk 37` |
| ABIs | `arm64-v8a`, `armeabi-v7a`, `x86_64`. El APK universal lleva las tres copias de `libflutter.so` y `libapp.so` (≈ 62 MB de los 65.5); el AAB deja que Play entregue solo la del dispositivo |
| `allowBackup` | `false` en el manifiesto fusionado (AUD-13) |
| Texto plano (S2) | El manifiesto de release no declara `networkSecurityConfig` ni `usesCleartextTraffic`: el texto plano queda bloqueado (Android 9+). La excepción para `10.0.2.2`, `localhost` y `127.0.0.1` solo existe en `src/debug/` |
| `debuggable` | Ausente en release |
| Permisos del manifiesto fusionado | `INTERNET`, `CAMERA`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `USE_BIOMETRIC`, `USE_FINGERPRINT`, `ACTIVITY_RECOGNITION`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `VIBRATE`, `c2dm.permission.RECEIVE`, `READ_GSERVICES` y el permiso interno `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. Ninguno de la lista prohibida (4.4). La revisión fila por fila contra `docs/permisos.md` es de H6 (#344) |
| iOS (`Runner.app/Info.plist`) | `com.example.fitTrack360`, `0.1.0` (1), iOS mínimo 15.0, sin excepciones de ATS (`NSAppTransportSecurity` no existe) |

### Advertencias y qué se hizo

| Advertencia | Dónde | Diagnóstico | Estado |
| --- | --- | --- | --- |
| `checkReleaseSigning`: falta `android/key.properties` | Release sin keystore | Es la protección de AUD-13 (#287): sin la upload key la build falla en vez de firmar en silencio con la clave de debug | **Resuelta por diseño.** Para distribuir se crea `key.properties` fuera de git (`docs/android-release.md`) |
| «Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP): pedometer, share_plus» | Todas las builds de Android | Esos plugins aún aplican KGP; una versión futura de Flutter dejará de compilarlos | **Abierta, sin impacto hoy.** Revisar versiones nuevas de `pedometer` y `share_plus` antes de subir de Flutter |
| `source value 8 is obsolete` / `target value 8 is obsolete` | Compilación Java de dos plugins | Los plugins compilan con nivel Java 8; JDK 21 avisa que se retirará | **Abierta, ajena al proyecto** (código de terceros en `~/.pub-cache`) |
| «uses or overrides a deprecated API» | `flutter_local_notifications` 23.0.0 y `geolocator_android` 5.2.1 | APIs de Android deprecadas dentro de los plugins | **Abierta, ajena al proyecto** |
| «Expected to find fonts for (MaterialIcons, packages/cupertino_icons/CupertinoIcons), but found (MaterialIcons)» | Release de Android (tree shaking de íconos) | Hay código alcanzable con `IconData` de `CupertinoIcons` y la app no depende de `cupertino_icons`. `lib/` no usa ningún `CupertinoIcons`; la referencia viene del framework o de un plugin. En la QA7 no se vio ningún ícono vacío | **Abierta, riesgo bajo.** Si aparece un ícono vacío, agregar `cupertino_icons` |
| «The following plugins do not support Swift Package Manager for ios: flutter_secure_storage» | iOS | El plugin se integra con CocoaPods; Flutter avisa que en el futuro SPM será obligatorio | **Abierta, sin impacto hoy** |
| Efecto secundario: `pod install` reescribe `ios/Runner.xcodeproj/project.pbxproj` (+123/−8 líneas), agrega Pods al `Runner.xcworkspace` y crea `ios/Podfile.lock` y carpetas `swiftpm/` | iOS (build y prueba de integración) | Como `flutter_secure_storage` no soporta SPM, Flutter integra CocoaPods al compilar | **Mitigada:** esos cambios no se commitean; se revirtieron con `git checkout` al terminar. Conviene decidir en el equipo si `Podfile.lock` se versiona |
| «Building for device with codesigning disabled» | iOS debug | Esperado con `--no-codesign`: la build se diagnostica, pero para instalar en un iPhone hay que firmar con un equipo de Apple | **Esperada** |
| `env/example.json` apunta a `http://10.0.2.2:3000` | Release | En release el texto plano está bloqueado, así que un release con ese archivo no llega al API. Es correcto para S2: el release se construye con el `env/<entorno>.json` del API con HTTPS | **Esperada**; el archivo de producción es de H7 (#343) |

## 8. Trazabilidad: requisito → pruebas

Rutas relativas a `fit_track_360/test/` (Flutter) y `fit_track_api/test/` (API). «QA» remite a la sección 10.

### Requisitos funcionales

| ID | Requisito | Flutter | API | Integración / QA |
| --- | --- | --- | --- | --- |
| F1 | Registro, inicio y cierre de sesión, restauración y recuperación de contraseña | `features/auth/login_page_test.dart`, `register_page_test.dart`, `splash_page_test.dart`, `logout_service_test.dart`, `forgot_password_page_test.dart`, `email_verification_page_test.dart`, `firebase_auth_service_*_test.dart`; `app/router_redirect_test.dart`, `app/app_session_invalidation_test.dart`; `core/network/api_client_test.dart` (renovación ante 401, AUD-04) | `auth/auth.service.spec.ts`, `auth/firebase-auth.guard.spec.ts`, `auth/auth.e2e.spec.ts`, `e2e/cuenta.e2e-spec.ts` | Integración: restauración de sesión. QA6 y QA7: registro, verificación, login, recuperación y cierre con Firebase real |
| F2 | 2+ entidades con CRUD en la nube, una del usuario | `features/workouts/workouts_api_*_test.dart`, `workouts_repository_impl_test.dart`; `features/meals/data/data_test.dart` (`MealsApiRepository`: GET, POST, PATCH, DELETE); `features/progress/progress_metrics_api_test.dart`, `progress_photos_api_test.dart`; `features/routines/routines_api_test.dart` | `workouts/workouts.service.spec.ts`, `meals/meals.service.spec.ts`, `routines/routines.service.spec.ts`, `integration/w11-flow.e2e.spec.ts`, `integration/w12-flow.e2e.spec.ts`, `progress/progress.e2e.spec.ts` | Integración: alta, consulta y baja de una comida. QA7: CRUD de sesiones, comidas y mediciones |
| F3 | API de terceros detrás de un servicio, con timeout, errores y credencial fuera del repo | `features/meals/data/data_test.dart` (`FoodsApiRepository`: 4xx/5xx y timeout → `FoodSearchUnavailable`, sesión expirada), `features/meals/presentation/food_search_ds_test.dart` | `foods/usda-food.service.spec.ts`, `foods/foods.e2e.spec.ts` (sin sesión, sin API key), `gateway/request-timeout.middleware.spec.ts` | QA7: USDA sin llave → aviso y «Captura manual» |
| F4 | 6+ pantallas con navegación coherente; perfil con privacidad y permisos | `app/app_shell_router_test.dart` (6 ramas del shell), `features/home/home_shell_navigation_test.dart`, `features/settings/profile_page_test.dart`, `features/settings/privacy_notice_page_test.dart` | No aplica | QA7: recorrido completo de las pestañas |
| F5 | Validación en cliente y reglas equivalentes en el servidor | `features/auth/auth_validators_test.dart`, `features/meals/domain/meal_item_input_test.dart`, `features/meals/presentation/meal_forms_validation_test.dart`, `features/progress/body_weight_validation_test.dart`, `progress_checkin_limits_test.dart`, `features/workouts/presentation/workout_limits_test.dart` | `workouts/training-limits.spec.ts`, `workouts/training-limits.e2e.spec.ts` (AUD-08), `bootstrap/app.setup.spec.ts` (`ValidationPipe` global), `common/http-exception.filter.spec.ts` (mensajes en español) | Integración: macros mayores que la porción no se envían |
| F6 | Cargando, datos, error y vacío en cada pantalla remota | `core/widgets/remote_state_views_test.dart`, `features/workouts/workouts_page_remote_states_test.dart`, `features/notifications/notifications_page_states_test.dart`, `features/exercises/exercises_page_test.dart`, `features/meals/presentation/meals_page_test.dart`, `features/progress/progress_page_test.dart` | No aplica | Integración: estado vacío de Comidas. QA7: sin backend, cada pestaña conserva datos y avisa |
| F7 | Detectar sin conexión, avisar y reintentar sin cerrarse | `core/widgets/offline_banner_test.dart` (aparece sin red, desaparece al volver, «Reintentar» no tumba la app) | No aplica | Pendiente de evidencia en modo avión (sección 11) |

### Seguridad

| ID | Requisito | Pruebas | Comentario |
| --- | --- | --- | --- |
| S1 | Token solo en almacenamiento seguro | `features/auth/email_verification_view_model_test.dart` (la espera de reenvío se guarda en `flutter_secure_storage`, QA-11) | El ID token lo guarda el SDK de Firebase Auth en el Keychain / Keystore; `FirebaseSessionStorage.saveTokens` no lo duplica. El único uso de `SharedPreferences` es la línea base de pasos (`steps_baseline_store_test.dart`), que no es sensible. No hay prueba automática del Keychain: se revisó en código |
| S2 | Solo HTTPS | Sin prueba automática | Revisión de configuración: el texto plano solo se permite en el *flavor* debug de Android para `10.0.2.2`, `localhost` y `127.0.0.1` (`android/app/src/debug/res/xml/network_security_config.xml`); release no tiene excepciones. `Info.plist` no declara excepciones de ATS. Ver también la sección 7 |
| S3 | Cero secretos en el repo; configuración por ambiente | `config/env.spec.ts` (variables por ambiente, mensajes sin secretos) | `git ls-files` no contiene `.env`, `key.properties`, `.jks` ni `.keystore`. Sí se versionan `google-services.json` y `GoogleService-Info.plist`: son configuración pública de cliente de Firebase, no credenciales. La build release falla sin `key.properties` (sección 7) |
| S4 | Reglas por identidad, privilegio mínimo y probadas | `app/router_guard_contract_test.dart` | `integration/w11-isolation.e2e.spec.ts`, `integration/w12-isolation.e2e.spec.ts` (otro usuario → 404), `notifications/notifications-s4.e2e.spec.ts`, `storage/storage-download.e2e.spec.ts`, `photos/photos.service.spec.ts` (foto de otro usuario → 404), `auth/firebase-auth.guard.spec.ts` |
| S5 | Logs sin datos personales; release sin mensajes técnicos | `features/auth/api_error_message_test.dart`, `features/auth/auth_error_messages_test.dart` (la app nunca muestra el texto crudo del API) | `common/http-exception.filter.spec.ts` (mensaje genérico para errores no HTTP), `bootstrap/app.setup.spec.ts` (Swagger no se monta en producción), `config/env.spec.ts` (mock prohibido en producción). No hay prueba automática de que los logs omitan datos personales |
| S6 | Inventario de datos, mínimo necesario, aviso de privacidad | `features/settings/privacy_notice_page_test.dart`, `privacy_notice_view_model_test.dart`, `privacy_consent_status_test.dart`, `privacy_api_repository_test.dart` | `privacy/privacy.service.spec.ts`, `privacy/account-deletion.e2e.spec.ts`, `e2e/cuenta.e2e-spec.ts` (exportación sin `firebaseUid`; borrado de cuenta) |
| S7 | Validación de entradas y de respuestas de la API | Repositorios con respuestas inválidas: `features/meals/data/data_test.dart` («una página sin sobre válido es un error de red»), `core/network/api_client_test.dart` | `bootstrap/app.setup.spec.ts` (`ValidationPipe` con whitelist), `common/http-exception.filter.spec.ts` (errores de whitelist traducidos), `photos/photos.service.spec.ts` (datos inválidos y MIME falso), `foods/usda-food.service.spec.ts` (USDA sin alimentos, sin llave, caída o timeout) |
| S8 | Dependencias vigentes y de publisher verificado | Sin prueba automática | `docs/permisos.md` (sección Paquetes) registra versión y publisher. AUD-18 (#278) quitó dependencias sin uso. `flutter pub get` informa 45 paquetes con versiones más nuevas fuera de las restricciones actuales |

### Capacidades del dispositivo

| ID | Capacidad | Pruebas | Estados probados (automático) |
| --- | --- | --- | --- |
| P1 | Cámara o galería | `features/progress/progress_photo_page_test.dart`, `photo_source_sheet_shell_test.dart`, `core/network/api_client_upload_test.dart`, `core/widgets/permission_denied_notice_test.dart`; API `photos/photos.service.spec.ts` (reencodado y sin EXIF), `storage/storage-download.e2e.spec.ts` | Denegado → `PermissionDeniedNotice`; denegado permanentemente → abrir Ajustes |
| P2 | Ubicación en primer plano | `features/workouts/presentation/tracker_view_model_test.dart` («P2 degrada a zona manual si GPS falla»), `tracker_location_section_test.dart`, `features/workouts/tracker_page_test.dart`, `tracker_session_page_test.dart` | Falla de GPS → zona manual. **Falta** una prueba de los tres estados del permiso en `GeolocatorTrackerLocationProvider` |
| P3 | Notificaciones | `core/notifications/local_reminder_service_test.dart`, `features/settings/profile_view_model_test.dart` (interruptor del recordatorio); API `notifications/notification-reminders.service.spec.ts`, `notification-reminders.postgres.spec.ts` | Concedido, denegado permanentemente, abrir Ajustes; recordatorio sin duplicados (AUD-10) |
| O1 | Biometría | `core/security/local_biometric_service_test.dart`, `features/settings/profile_page_test.dart` Disponible, sin hardware, sin biometría registrada, error del sistema; autenticación cancelada o fallida |
| O5 | Pasos del día | `features/home/pedometer_steps_sensor_test.dart`, `steps_baseline_store_test.dart` | Denegado, denegado permanentemente (pide ir a Ajustes), sensor con error |
| O7 | Contacto y mensaje | **Sin pruebas**: no está implementada en este commit (no hay `url_launcher` en `pubspec.yaml`; `docs/permisos.md` la marca «Pendiente») | — |
| O10 | Compartir | `features/workouts/workout_share_text_test.dart`, `workout_summary_test.dart` | Texto del resumen con y sin ejercicios |

La evidencia en dispositivo físico de los tres estados de cada permiso (regla 9 de la sección 4.2) corresponde a H6 y a `docs/permisos.md` (#344).

## 9. Mínimos del enunciado

La sección 5 pide 8 unitarias, 4 de widget (una de permiso denegado y una con estados de carga y error) y 1 de integración, ejecutables con un solo comando. Selección representativa (hay muchas más):

| Tipo | Prueba | Archivo |
| --- | --- | --- |
| Unitaria | ViewModels de login, registro y recuperación: verificación pendiente, errores de Google traducidos y errores por campo | `features/auth/auth_view_models_test.dart` |
| Unitaria | `AsyncState`: los cuatro casos y `switch` exhaustivo | `core/async_state_test.dart` |
| Unitaria | Cotas de series, peso (kg y lb) y notas, iguales a las del API | `features/workouts/presentation/workout_limits_test.dart` |
| Unitaria | Cálculo de macros de una comida y resumen diario | `features/meals/domain/nutrition_test.dart` |
| Unitaria | Validación de la captura de un alimento (macros vs. porción) | `features/meals/domain/meal_item_input_test.dart` |
| Unitaria | Estados del permiso de notificaciones (concedido / denegado permanentemente / Ajustes) | `core/notifications/local_reminder_service_test.dart` |
| Unitaria | Errores del repositorio de alimentos (HTTP, timeout, sesión expirada) | `features/meals/data/data_test.dart` |
| Unitaria | `ApiClient`: renueva el token ante 401 y solo cierra sesión si Firebase lo invalida | `core/network/api_client_test.dart` |
| Widget | Pantalla con permiso de cámara denegado y denegado permanentemente | `features/progress/progress_photo_page_test.dart` |
| Widget | Estados cargando, error y vacío del historial | `features/workouts/workouts_page_remote_states_test.dart` |
| Widget | Validación del formulario de login | `features/auth/login_page_test.dart` |
| Widget | Banner sin conexión con «Reintentar» | `core/widgets/offline_banner_test.dart` |
| Integración | Sesión restaurada → Comidas: captura validada, alta en el API y baja | `integration_test/flujo_comidas_test.dart` |

Comandos únicos: `pnpm test` (unitarias y de widget de Flutter más las del API) y `pnpm test:integration -- --device <id>` (integración; necesita un simulador o emulador, por eso va aparte).

## 10. QA manual en el simulador

Rondas en el simulador iPhone 17 Pro (la del 30 de noviembre, la QA6 y la QA7, con Orca CLI). La issue #342 menciona «QA1–QA8»: en el repo y en GitHub solo hay registro de las rondas de esta tabla. Las anteriores a la QA6 no tienen número ni reporte propio; quedaron en `docs/ia/bitacora.md` y en sus issues. QA6 y QA7 usaron un backend local en `:3001` con PostgreSQL temporal y Firebase Auth real (reportes completos fuera del repo; los hallazgos quedaron en las issues). Cada hallazgo se convirtió en issue y se cerró con un PR que trae su prueba (regla C-05).

| Fecha | Ronda | Base | Hallazgos | Issues → PRs |
| --- | --- | --- | --- | --- |
| 2026-11-24 | Auditoría UX/UI | `main` | Consistencia visual y de experiencia entre vistas | #221–#233 y #240 (olas UX) |
| 2026-11-30 | QA de la build integrada | Ramas UX integradas en local | Gesto de borde, registro pasado vacío, macros, estilo glass, encabezados, textos en inglés, identidad huérfana, contador de Perfil, navegación desde notificaciones | QA-01 #281 → #292 · QA-02 #282 → #291 · QA-03 #283 → #289 · QA-04 #284 → #335 · QA-05 #285 → #290 · QA-06 #293 → #297 · QA-07 #294 → #295 y #296 · QA-08 #306 → #308 |
| 2026-11-30 | Auditoría de calidad y seguridad (código) | `main` | 20 hallazgos de backend, release y docs | AUD-01…AUD-19 y AUD-14b (tabla abajo) |
| 2026-12-01 | QA6 | `main` 702cd8e + 13 PRs abiertos integrados en local | 16 (1 alta, 5 medias): 2 de integración entre PRs, navegación desde un aviso, borrador de Perfil, tarjeta de Inicio, cotas, sin red, verificación de correo, formatos, accesibilidad | H-03 y H-11 → QA-09 #319 → #321; H-05 → QA-10 #320 → #322; H-07, H-08, H-10, H-12–H-16 → QA-11 #323 → #324; H-06 y H-09 se corrigieron en #310 (AUD-08, cotas de cintura y del peso en lb); H-01 y H-02 eran choques entre PRs abiertos (#310 con #296, #317 con #318) y se resolvieron al fusionarlos |
| 2026-12-03 | QA7 (final) | `main` 08cac6a (#335); `flutter test` +1837 | 19 (2 medias, 17 bajas). Confirmó corregidos 12 hallazgos de la QA6 (H-03 y H-05 a H-15); lo que quedó de H-04, H-11 y H-16 pasó a sus hallazgos H-04 y H-19 | QA-12 #336 → #341 (comportamiento y layout) · QA-13 #337 → #339 (copy y formatos) · QA-14 #338 → #340 (accesibilidad y orden del catálogo) |

Auditoría de calidad y seguridad (2026-11-30), todas cerradas:

| Issue | Tema | PR |
| --- | --- | --- |
| AUD-01 #261 | Rechazar `FIREBASE_AUTH_MODE=mock` en producción | #298 |
| AUD-02 #262 | Exigir `email_verified` al vincular cuentas | #305 |
| AUD-03 #263 | Rate limiting en auth, alimentos y subidas | #300 |
| AUD-04 #264 | No cerrar sesión si la renovación falla por red | #286 |
| AUD-05 #265 | La serie de progreso devolvía las métricas más antiguas | #307 |
| AUD-06 #266 | Validar el dueño de `photoId` en comidas | #303 |
| AUD-07 #267 | Paginar historiales y acotar el resumen nutricional | #311 |
| AUD-08 #268 | Cotas máximas en series y entrenamientos | #310 |
| AUD-09 #269 | Regla de cambio de dueño de tokens push | #315 |
| AUD-10 #270 | Recordatorios por día local sin duplicados | #318 |
| AUD-11 #271 | Timeout de peticiones | #309 |
| AUD-12 #272 | Errores P2025/P2002 de Prisma a 404/409 | #302 |
| AUD-13 #273 | Build release de Android (firma, `allowBackup`, `INTERNET`) | #287 |
| AUD-14 #274 / AUD-14b #301 | Swagger oculto en producción; Postgres y API del panel cerrados a la red | #299 / #304 |
| AUD-15 #275 | Documentación de auth con Firebase y código muerto | #317 |
| AUD-16 #276 | Pruebas de privacidad, guard de Firebase y e2e en CI | #313 |
| AUD-17 #277 | Confirmación en `restore-postgres` | #316 |
| AUD-18 #278 | Dependencias sin uso | #312 |
| AUD-19 #279 | Descargas de storage como adjunto | #314 |

Lo que la QA manual no pudo probar en el simulador: el banner «Sin conexión» (depende de la interfaz de red del dispositivo), el sensor de pasos y APNs (el simulador no los tiene).

## 11. Limitaciones y pendientes

- **Evidencia en dispositivo físico** de P1 y P2 y de los tres estados de cada permiso: es parte de H6 (`docs/permisos.md`, #344). Este reporte cubre las pruebas automáticas y la QA en simulador.
- **F7 en modo avión:** el banner tiene pruebas de widget, pero falta la demostración en un dispositivo con la red apagada.
- **P2:** falta una prueba unitaria de los estados concedido / denegado / denegado permanentemente de `GeolocatorTrackerLocationProvider`.
- **O7** no está implementada en este commit, así que no tiene pruebas.
- **S1, S2, S8 y los logs de S5** se verificaron por revisión de código y configuración, no con pruebas automáticas.
- **Revocación de tokens** (`verifyIdToken(token, true)` y `revokeRefreshTokens` en modo `admin`): sin credenciales de Admin en el equipo de pruebas no se ha probado de punta a punta (sección 5.2).
- **Para H6 (#344):** el manifiesto fusionado de release declara `CAMERA` (desde `android/app/src/main/AndroidManifest.xml`) y `USE_FINGERPRINT` (de `androidx.biometric` 1.1.0, que trae `local_auth`), mientras que `docs/permisos.md` dice que P1 no declara permisos. Hay que conciliarlo en la revisión del manifiesto.
- La prueba de integración no hace el login con Firebase real (necesitaría una cuenta con correo verificado y credenciales en el equipo de pruebas); usa la sesión mock del API.
- La cobertura del API es la de la suite unitaria y HTTP; el e2e con PostgreSQL no se suma.
- CI usa Flutter 3.47.5 y Node 24.11.1; esta corrida local usó Flutter 3.47.7 y Node 22.23.1. Los resultados de CI de este PR están en sus checks.
