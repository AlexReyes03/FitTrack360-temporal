# ARQUITECTURA · Decisiones de Sistema y Aislamiento · FitTrack360

## 1. Propósito

Este documento establece la arquitectura global del sistema FitTrack360, detallando la interacción entre la aplicación móvil, los componentes del backend, la capa de persistencia y los servicios externos. Asimismo, define las directrices de escalabilidad y las políticas de aislamiento para salvaguardar la privacidad de los usuarios y la integridad de los datos de entrenamiento y nutrición.

---

## 2. Tabla de decisiones de sistema

| # | Decisión | Alternativa descartada | Por qué | Fecha |
| :--- | :--- | :--- | :--- | :--- |
| **A-01** | **Monorepo gestionado con pnpm workspaces:** Consolidar cliente móvil (`fit_track_360`) y backend (`fit_track_api`) en un único repositorio Git. | Repositorios separados (multirepo) para frontend y backend. | Simplifica la orquestación local con Docker, unifica los contratos de API y evita discrepancias de versionado durante el ciclo de desarrollo acelerado del cuatrimestre. | 2026-10-22 |
| **A-02** | **Comunicación estrictamente REST sobre HTTPS:** Toda interacción cliente-servidor se realiza mediante endpoints HTTP stateless con autenticación Bearer (ID token de Firebase Auth, un JWT firmado por Google; I-05). | Arquitectura orientada a eventos con WebSockets o GraphQL. | La naturaleza de la aplicación (registro de sesiones de ejercicio, consulta de catálogo y comidas) no demanda suscripciones bidireccionales continuas; REST ofrece mayor simplicidad, cacheabilidad y menor consumo de batería en el móvil. | 2026-10-22 |
| **A-03** | **Aislamiento por identidad con respuesta 404 (Regla S4):** Toda consulta a un recurso que pertenezca a otro usuario responde `404 Not Found` en lugar de `403 Forbidden`. | Devolver código de error `403 Forbidden` ante intentos de acceso no autorizados. | Responder `403` revela a un atacante que el recurso existe en la base de datos (fuga de metadatos); responder `404` oculta totalmente la existencia del registro ajeno. | 2026-10-22 |
| **A-05** | **Borrado de fotos con metadatos primero:** eliminar la fila antes del archivo; la ausencia del archivo es idempotente. Un fallo de almacenamiento posterior puede dejar un archivo sin referencia que requiere limpieza operativa. | Eliminar el archivo antes de la fila. | Una falla de PostgreSQL conserva íntegra la foto visible en lugar de dejar una referencia a un archivo inexistente. | 2026-11-22 |
| **A-04** | **Sanitización de imágenes en el servidor:** Las fotos de progreso corporal y comidas subidas por el usuario son procesadas con la biblioteca `sharp` para eliminar metadatos EXIF y coordenadas GPS antes de almacenarlas. | Guardar las imágenes directamente en el sistema de archivos tal como llegan desde el dispositivo móvil. | Protege la privacidad física del usuario eliminando la ubicación geográfica exacta donde se tomó la fotografía y reduce el tamaño de almacenamiento en disco. | 2026-10-22 |
| **A-06** | **Edición de sesiones con ejercicios del catálogo:** el formulario usa identificadores del catálogo y muestra el descanso de preferencias como referencia temporal, sin guardarlo en la sesión. | Nombre libre o descanso por serie sin modelo persistente. | Respeta la clave foránea existente y evita simular persistencia de un dato que el contrato aún no soporta. | 2026-11-22 |
| **A-07** | **Unidades kg/lb y km/mi solo en presentación (UX-14):** el API guarda siempre kg y km; la app convierte al mostrar y al capturar con el value object `MeasurementUnits` (`core/units`). La preferencia se lee de `GET /users/me` una vez por sesión (`UnitsPreference`) y Perfil publica cada cambio guardado; los ViewModels la escuchan. Captura: kg escritos con 2 decimales, lb convertidas a kg **sin redondeo** (un solo redondeo, el de presentación: 180 lb → 81.6 kg, no 81.7) y km con 3; vista: peso con 1 decimal y distancia con 2, redondeo «mitad lejos de cero». Volumen = Σ (peso mostrado de cada serie × reps), así cuadra con las series (100 kg × 8 → 220.5 lb × 8 = 1764 lb). | Guardar en la unidad elegida o convertir en el backend. | Un solo sistema de medida en la base evita mezclar históricos al cambiar la preferencia, y la precisión de captura hace que el valor guardado vuelva a mostrarse igual. | 2026-11-30 |
| **A-08** | **Límite de peticiones con `@nestjs/throttler` (AUD-03):** guard global (`APP_GUARD`) por IP con 300 peticiones/min, límites más estrictos por IP en `/auth/*` (`/auth/register` 10/min, resto 20/min) y límites por usuario autenticado en `GET /foods/search` (30/min) y en las subidas `POST /storage/files` y `POST /photos` (20 cada 10 min). El 429 sale con el formato estándar (`TOO_MANY_REQUESTS`). Todo se ajusta con variables `RATE_LIMIT_*`; `TRUST_PROXY` decide si `req.ip` se toma de `X-Forwarded-For`. | Sin límite, o un solo límite global por IP; leer el usuario del token sin verificar en el guard global; `trust proxy = true`. | `/auth/register` responde 409/201 según el username (enumeración); `/foods` gasta una sola cuota de USDA compartida, por eso se limita por usuario y no por IP (una red escolar comparte IP). El guard global corre antes que `JwtAuthGuard`, así que el límite por usuario lo aplica un segundo guard en el handler, después de autenticar. `trust proxy = true` dejaría que el cliente eligiera su IP. | 2026-12-01 |
| **A-09** | **Timeout de peticiones sin cancelar el handler (AUD-11):** `createRequestTimeoutMiddleware` responde `408 REQUEST_TIMEOUT` si la petición no termina en `REQUEST_TIMEOUT_MS` (30 000 ms por defecto), pero el handler sigue ejecutándose. No hay doble respuesta: el temporizador no escribe si ya hay `headersSent` y la respuesta tardía la descarta `HttpExceptionFilter`. `REQUEST_TIMEOUT_MS` debe ser un entero de milisegundos sin unidades; `validateEnv` rechaza al arrancar `30s`, `0`, decimales o texto. | Cancelar el handler con `AbortSignal` o exigir una clave de idempotencia (`Idempotency-Key`) en los POST de creación. | Express no puede abortar una promesa en curso y Prisma no recibe señales de cancelación; propagar un `AbortSignal` a cada servicio es un cambio transversal. La idempotencia cambia el contrato de todos los POST y de la app. Con 30 s de límite y consultas de milisegundos, un POST que termine después del 408 es improbable; queda documentado como limitación. | 2026-12-01 |
| **A-10** | **Cotas máximas de entrenamientos y métricas (AUD-08):** una sola fuente, `src/common/validation/training-limits.ts`, fija los máximos de los DTO: serie con `weight` ≤ 1000 kg, `reps` ≤ 1000 y `order` ≤ 10 000; sesión con ≤ 10 000 series, `notes` ≤ 1000 y `location` ≤ 120 caracteres; rutina con ≤ 100 ejercicios, `position` ≤ 1000, ≤ 100 series y ≤ 1000 repeticiones objetivo; métrica corporal con `weightKg` ≤ 500 kg, `bodyFatPercent` ≤ 100 y `waistCm` ≤ 300 cm; identificadores ≤ 64 caracteres. El máximo de series es ejercicios × series de la rutina más grande, así iniciarla siempre cabe. Fuera de rango responde 400 `VALIDATION_ERROR`. La app usa los mismos máximos (`WorkoutLimits`, `BodyWeightLimits`) con error por campo; en lb se compara el valor ya convertido y redondeado que se envía. | Sin cota superior; o reducir los máximos de rutinas. | Sin cota, `reps = 2^31` desbordaba el `INT` de Postgres (500) y un peso enorme daba un volumen `Infinity` que JSON serializa como `null`. Con estas cotas el volumen máximo de una sesión es 1e10, finito; `roundVolume` además satura datos previos a las cotas. Los máximos de rutinas ya estaban publicados y la app no crea rutinas, así que se conservan. | 2026-12-01 |
| **A-11** | **Historiales paginados y resumen acotado (AUD-07, #267):** `GET /api/v1/workouts` y `GET /api/v1/meals` usan la misma paginación que `GET /exercises`: `page` (desde 1) y `pageSize` (20 por defecto, máximo 100; más responde 400 `VALIDATION_ERROR`, no se recorta) y el sobre `{ items, total, page, pageSize }`. Orden estable `startedAt desc, id desc` (comidas: `eatenAt desc, id desc`) y rango opcional `from`/`to` (ISO 8601, inclusivo; `from > to` → 400). Cada sesión de la página conserva `comparison` y `lastMarks`, calculados con una sola consulta acotada a la página + 1000 sesiones previas. `GET /meals/summary` rechaza rangos de más de 366 días con 400 («El rango del resumen no puede superar 366 días»). En la app, el historial de Entrenamientos carga por páginas (`WorkoutHistoryViewModel`: scroll al final o «Cargar más», pull-to-refresh vuelve a la página 1); Comidas pide solo el día local (`from`/`to`); el detalle pide solo la sesión anterior (`pageSize=1&to=`); el tracker usa las 100 sesiones más recientes para sus referencias. | Devolver el historial completo; conservar el array y mandar los metadatos en headers; recortar `pageSize` en silencio; paginación por cursor. | El historial crecía sin límite con meses de uso. Mismo contrato que `exercises` para que cliente y Swagger no tengan dos formas de paginar; un 400 explícito evita que el cliente crea haber recibido todo. Offset basta para el volumen esperado; el cliente descarta ids repetidos si una sesión nueva desplaza la página. | 2026-12-01 |
| **A-12** | **Sin autenticación ni correo propios en el API (AUD-15):** Firebase Auth guarda las contraseñas, emite y renueva los tokens y envía los correos de verificación y de recuperación. El API solo verifica el ID token y guarda el perfil. Se eliminaron `User.passwordHash`, los modelos `RefreshToken` y `PasswordResetCode` (migración `20261201150000_drop_native_auth_leftovers`), `MailModule`/`MailService` con Nodemailer y Mailpit del compose. Si en el futuro el producto necesita correo propio (por ejemplo, resúmenes), se agrega con su propia decisión y proveedor. | Conservar las tablas, la columna y el `MailModule` sin uso «por si acaso». | Nada los leía ni los escribía desde AUTH-01: confundían a quien revisa la seguridad (parecían controles activos) y había que mantenerlos. Las tablas solo guardaban hashes ya inservibles, así que no había datos que conservar. | 2026-12-01 |
| **A-13** | **Recordatorios en el día local del usuario (AUD-10, #270):** `UserSettings.utcOffsetMinutes` (entero de -720 a 840, null si no se conoce) guarda el desfase UTC del dispositivo. Es el mismo valor que Inicio manda al dashboard. La app lo envía con `PATCH /users/me` (`preferences.utcOffsetMinutes`) solo cuando cambia: al cargar el perfil en Inicio y al volver a primer plano (viajes y horario de verano). El job de recordatorios calcula "hoy" con `resolveDay` de `dashboard/domain/day-summary.ts`, la misma función del dashboard; sin desfase usa UTC. La deduplicación usa la columna `Notification.dedupeKey` (`<categoría>:<día local>`) con índice único `(userId, type, dedupeKey)`. Si dos ejecuciones crean el mismo recordatorio, la segunda recibe `P2002` y lo cuenta como ya enviado, sin push ni advertencia. La migración copia la clave de `metadata` a una sola fila por grupo para poder crear el índice aunque ya haya duplicados. | Zona IANA (necesita un plugin nativo nuevo); guardar el desfase al consultar el dashboard (un GET con efectos); seguir con "consultar y luego crear" o con un candado en memoria (no cubre dos instancias). | El dashboard y los recordatorios usan la misma regla. En UTC-6, una sesión a las 19:00 cuenta para ese día local y no para el siguiente. Solo PostgreSQL garantiza la deduplicación entre procesos. El desfase basta para México, sin horario de verano desde 2022, y se corrige solo al volver a la app. | 2026-12-01 |
| **A-14** | **Descargas del almacenamiento genérico siempre como adjunto (AUD-19):** `GET /storage/files/:id` responde con `Content-Disposition: attachment` (nombre saneado: sin rutas ni controles, máximo 150 caracteres, `filename` ASCII de respaldo y `filename*` UTF-8 según RFC 6266/5987), `X-Content-Type-Options: nosniff` y `Content-Security-Policy: default-src 'none'; sandbox`. Solo se conserva el `Content-Type` de tipos pasivos (JPEG, PNG, WebP, GIF, HEIC/HEIF, PDF, texto plano y CSV); cualquier otro (HTML, SVG, XML, JS…) sale como `application/octet-stream`. La subida no tiene lista de tipos permitidos. | Lista de tipos permitidos en `POST /storage/files` validada por el `mimetype` del cliente; re-codificar con `sharp` como `photos`. | El `mimetype` lo declara el cliente y se falsifica sin esfuerzo: una lista basada en él da una seguridad aparente; validar de verdad exige leer los bytes por tipo, y `photos` ya lo hace con `sharp` para el único flujo que la app usa (la app no descarga de `/storage/files`). Al servir como adjunto, sin sniffing y con tipos activos degradados, un archivo hostil no se renderiza en el origen de la API sea cual sea su tipo, y el almacenamiento sigue siendo genérico. Si algún día se comparten archivos, se reevalúa la lista con validación por contenido. | 2026-12-01 |
| **A-15** | **Despliegue en AWS EC2 con Compose, Caddy y S3 (NUBE-01, #347):** la API y Postgres corren en una EC2 `t3.micro` del Learner Lab con `deploy/docker-compose.prod.yml`; Caddy termina HTTPS con Let's Encrypt sobre `<ip>.sslip.io` con IP elástica; solo 80/443 son públicos y SSH queda limitado a la IP de quien administra; las fotos van a un bucket S3 privado (`STORAGE_DRIVER=s3`) con el rol `LabRole` de la instancia. Detalle en `docs/despliegue.md`. | PaaS (Render/Railway) con Postgres administrado; RDS + ALB; URLs prefirmadas de S3 hacia el teléfono. | El enunciado pide servicios en la nube y la cuenta disponible es AWS Academy. Una sola instancia con el mismo Dockerfile del repo es lo más barato (RDS, ALB y NAT no caben en el crédito) y reproducible con scripts. La API sigue siendo el único camino a los archivos: comprueba el dueño y responde 404 a ajenos, igual que en local; el bucket nunca se expone. | 2026-12-03 |

---

## 3. Cómo se compone el sistema

El sistema está articulado en componentes especializados desacoplados según el siguiente diagrama:

```mermaid
flowchart TD
  Client["App Móvil Flutter (fit_track_360)"]
  Gateway["API Gateway, Pipes y Guards (NestJS)"]
  Services["Servicios de Dominio (NestJS Services)"]
  PrismaORM["Prisma ORM y Capa de Repositorios"]
  Database[("Base de Datos PostgreSQL")]
  UsdaAPI["API Externa USDA FoodData Central"]
  StaticServer["Servidor de Medios Estáticos (Gym Visual)"]
  FileStorage["Almacenamiento de Archivos (S3 en producción, disco local en desarrollo)"]

  Client -->|"HTTPS / JWT"| Gateway
  Gateway --> Services
  Services --> PrismaORM
  PrismaORM --> Database
  Services -->|"Proxy HTTP (5s timeout)"| UsdaAPI
  Services --> StaticServer
  Services --> FileStorage
```

### Descripción de componentes (8 nodos)
1. **App Móvil Flutter (`fit_track_360`):** Cliente para Android e iOS desarrollado en Flutter que proporciona la interfaz de usuario bajo Atomic Design y orquesta la lógica de presentación con MVVM.
2. **API Gateway, Pipes y Guards (NestJS):** Punto de entrada del backend que gestiona el enrutamiento `/api/v1`, valida DTOs de entrada con `class-validator`, aplica limitación de tasa (*rate limit*) y verifica ID tokens de Firebase Auth con `FirebaseAuthGuard` (exportado también como `JwtAuthGuard`).
3. **Servicios de Dominio (NestJS Services):** Módulos que encapsulan las reglas de negocio para autenticación, gestión de entrenamientos, conteo de macronutrientes y proxies a servicios externos.
4. **Prisma ORM y Capa de Repositorios:** Abstracción tipada para la construcción de consultas SQL seguras con protección automática contra inyecciones SQL y soporte para migraciones versionadas.
5. **Base de Datos PostgreSQL:** Motor de base de datos relacional que garantiza persistencia transaccional (ACID) para usuarios, historiales de ejercicio, métricas corporales y catálogo base.
6. **API Externa USDA FoodData Central:** Proveedor externo de datos nutricionales consumido de forma controlada a través de un proxy para búsqueda de alimentos en inglés.
7. **Servidor de Medios Estáticos (Gym Visual):** Módulo `@nestjs/serve-static` encargado de servir eficientemente las 1324 imágenes y GIFs de ejercicios en modo solo lectura.
8. **Almacenamiento de Archivos:** `StorageService` delega según `STORAGE_DRIVER` en `LocalStorageDriver` (disco en `UPLOAD_DIR`, desarrollo y CI) o `S3StorageDriver` (bucket S3 privado y cifrado, producción; A-15). Resguarda las fotos privadas de progreso y comidas bajo `users/<userId>/`.

---

## 4. Cómo escala el sistema

### Cuellos de botella potenciales y soluciones
1. **Consultas sobre el catálogo de ejercicios (1324 registros):**
   - *Solución:* Implementación de paginación mediante `take` y `skip` en el endpoint `GET /api/v1/exercises`, acompañada de filtros indexados sobre `bodyPart`, `equipment` y `target`. En el cliente, la app mantiene en memoria local la lista precargada durante la sesión activa.
2. **Historiales de entrenamientos y comidas (crecen con el uso):**
   - *Solución:* `GET /api/v1/workouts` y `GET /api/v1/meals` paginan igual que `exercises` (máximo 100 por página) y aceptan `from`/`to`; `GET /api/v1/meals/summary` admite como máximo 366 días (decisión A-11).
3. **Consumo de medios estáticos (GIFs animados de ejercicios):**
   - *Solución:* Los archivos se encuentran optimizados a 180x180 px (~100 KB por GIF). Para un volumen de usuarios mayor, la carpeta `public/exercises/` puede montarse detrás de un reverse proxy (como NGINX o Caddy) o delegarse a una red de distribución de contenidos (CDN) como Cloudflare sin alterar el código de la API.
4. **Consultas a la API de USDA FDC:**
   - *Solución:* El endpoint `GET /api/v1/foods/search` cuenta con *throttling* por usuario (30 búsquedas por minuto, decisión A-08) para prevenir abusos de cuota. Además, los alimentos consultados que se asignan a un registro de comida (`MealItem`) se copian íntegramente en la base de datos PostgreSQL, evitando consultas recurrentes a USDA para mostrar el historial pasado del usuario.

### Qué NO se optimiza prematuramente
- No se implementa una capa de caché distribuida en memoria (como Redis) ni replicación maestro-esclavo de PostgreSQL para la versión inicial, priorizando la simplicidad operativa y la confiabilidad del monorepo en un único nodo Docker.

---

## 5. Cómo se aísla el sistema (Seguridad y Privacidad)

### Autenticación y Autorización
- **Firebase Auth (ID token):**
  - Flutter inicia sesión con Firebase Auth; el SDK renueva el ID token.
  - Nest verifica el Bearer con `firebase-admin` y resuelve `User` por `firebaseUid`.
  - `POST /auth/register` crea el perfil en PostgreSQL; `POST /auth/session` lo resuelve tras login.
  - Logout: `signOut` en Flutter y, si hay red, `POST /auth/logout` revoca refresh tokens en Firebase Admin.
  - Recuperación de contraseña: la app llama `sendPasswordResetEmail` y Firebase envía el enlace. El API no guarda contraseñas, no emite tokens y no envía correo (A-12).
- **Autorización por propiedad (`userId`):**
  - Todas las consultas de lectura, actualización y borrado en `WorkoutSession`, `MealLog`, `BodyMetric` y `Photo` incluyen obligatoriamente el predicado `where: { id, userId: req.user.id }`.
  - Si un usuario solicita un identificador que no le pertenece, el servicio lanza un `NotFoundException` (Regla S4), asegurando que un atacante no pueda inferir la existencia de registros de otros usuarios.

### Limitación de peticiones (rate limiting, A-08)
- **Dónde vive:** `fit_track_api/src/common/rate-limit/` (`rate-limit.config.ts` lee los límites; `rate-limit.module.ts` define los throttlers, guards y decoradores). El almacenamiento es en memoria del proceso: con varias réplicas cada una cuenta aparte y habría que pasar a un storage compartido (Redis).
- **Dos fases del pipeline:** Nest ejecuta los guards globales antes que `@UseGuards(JwtAuthGuard)`, así que el guard global no conoce `req.user`. Por eso hay dos throttlers con nombre:
  - `default` (por IP): lo aplica el `APP_GUARD` en todas las rutas; se salta si la petición ya trae `req.user`.
  - `user` (por usuario): lo aplica `UserThrottlerGuard`, declarado en el handler después de `JwtAuthGuard`; se salta si no hay `req.user`.
  - El tracker es común: `user:<id>` cuando hay usuario autenticado y `ip:<ip>` (IPv6 agrupada en /64) cuando no.
- **Límites por defecto** (ventana de 60 s salvo subidas):

| Ruta | Tracker | Límite | Variable | Motivo |
| :--- | :--- | :--- | :--- | :--- |
| Toda la API | IP | 300 / 60 s | `RATE_LIMIT_GLOBAL`, `RATE_LIMIT_TTL_SECONDS` | Inicio hace varias peticiones al abrir y varios alumnos pueden compartir la IP de la red escolar; 300 deja margen y frena scripts. |
| `POST /auth/register` | IP | 10 / 60 s | `RATE_LIMIT_AUTH_REGISTER` | Responde 409/201 según el username: frena la enumeración sin bloquear un grupo registrándose a la vez. |
| `POST /auth/session`, `/auth/logout`, `/auth/password-changed` | IP | 20 / 60 s | `RATE_LIMIT_AUTH` | Se llaman una vez por login o arranque; verifican tokens con Firebase. |
| `GET /foods/search` | usuario | 30 / 60 s | `RATE_LIMIT_FOODS_PER_USER` | Una sola key de USDA para todos; la app ya hace debounce al escribir. Por usuario para que uno no agote la cuota de los demás. |
| `POST /storage/files`, `POST /photos` | usuario | 20 / 600 s | `RATE_LIMIT_UPLOADS_PER_USER`, `RATE_LIMIT_UPLOADS_TTL_SECONDS` | Hasta 10 MB por archivo y procesamiento con `sharp`; el uso normal es de pocas fotos por sesión. |

- **Respuesta 429:** `{ code: "TOO_MANY_REQUESTS", message: "Demasiadas solicitudes, espera un momento", requestId }` con cabecera `Retry-After` (segundos). Las respuestas permitidas llevan `X-RateLimit-Limit/Remaining/Reset` (con sufijo `-user` en el límite por usuario).
- **IP detrás de proxy (`TRUST_PROXY`):** por defecto vacío, Express no confía en `X-Forwarded-For` y `req.ip` es la IP del socket (despliegue directo y desarrollo local). Si el API queda detrás de un balanceador o reverse proxy, se configura el número de saltos (`TRUST_PROXY=1`) o las subredes del proxy; si no, todos los clientes compartirían la IP del proxy y un solo cupo. `TRUST_PROXY=true` se rechaza al arrancar porque cualquier cliente podría falsificar su IP y evadir el límite.
- **Pruebas:** `fit_track_api/test/rate-limit/` (Supertest con la app Nest). En Jest, `@nestjs/throttler` (CommonJS) se carga con `test/support/nestjs-throttler.ts`, porque el runtime de Jest no puede hacer `require` de `@nestjs/common` (ESM). En producción Node 22 lo resuelve solo.

### Timeout de peticiones (A-09)
- **Dónde vive:** `fit_track_api/src/gateway/request-timeout.middleware.ts`, registrado en `app.setup.ts` después de `requestIdMiddleware`.
- **Valor:** `REQUEST_TIMEOUT_MS`, entero de milisegundos sin unidades (por defecto `30000`, máximo `2147483647`, el límite de `setTimeout`). Se interpreta con `Number`, no con `parseInt`: `30s` no son 30 ms. Vacío usa el valor por defecto; `30s`, `0`, `-5`, `1.5` o `abc` hacen fallar el arranque con `REQUEST_TIMEOUT_MS inválido: "<valor>"…`, igual que `PORT` y `RATE_LIMIT_*`. Si el middleware se crea sin pasar por `validateEnv`, un valor inválido usa el valor por defecto.
- **Respuesta 408:** `{ code: "REQUEST_TIMEOUT", message: "La solicitud excedió el tiempo máximo de espera", requestId }`.
- **Limitación: el handler no se cancela.** El 408 solo responde al cliente; el handler sigue y sus escrituras se aplican (un `POST` lento puede guardarse después del 408 y, si el cliente reintenta, duplicarse). No se usa idempotencia por ahora (ver A-09). Si en el futuro hay POST que se acerquen al límite, la solución es una clave de idempotencia en esos endpoints.
- **Sin doble respuesta:** el temporizador se cancela con `finish`/`close` y no escribe si `res.headersSent`; cuando el handler responde tarde, Express falla al escribir sobre la respuesta ya enviada y `HttpExceptionFilter` lo ignora porque `headersSent` es `true`.
- **Pruebas:** `fit_track_api/test/gateway/request-timeout.middleware.spec.ts` (timers falsos de Jest para el 408 y el parseo; pila real de Nest para la respuesta tardía) y `test/config/env.spec.ts` (validación al arrancar).

### Protección de secretos y variables de entorno
- Los secretos (`DATABASE_URL`, `FIREBASE_PRIVATE_KEY` / service account, `USDA_FDC_API_KEY`) residen exclusivamente en variables de entorno o archivos locales no versionados.
- El cliente móvil Flutter no guarda secretos de backend; la sesión la mantiene Firebase Auth (ID token en memoria del SDK).

### Privacidad y Cumplimiento Normativo (LFPDPPP y Derechos ARCO)
- **Consentimiento informado:** Se registra en la base de datos la fecha y hora exacta (`privacyConsentAt`) y la versión aceptada (`privacyNoticeVersion`) al momento de crear la cuenta.
- **Derecho de Acceso (Exportación):** Endpoint `GET /api/v1/users/me/export` que genera un archivo JSON con toda la información histórica, médica y nutricional acumulada por el usuario.
- **Derecho de Cancelación (Borrado en cascada):** Endpoint `DELETE /api/v1/users/me` que elimina definitivamente al usuario y borra recursivamente mediante cascada sus sesiones de entrenamiento, registros de comidas, métricas y archivos físicos del sistema de almacenamiento. Si Firebase no logra borrar la identidad después de eliminar los datos, responde 202 `{ identityDeletion: 'pending' }` y la identidad se reintenta en su siguiente `POST /auth/session`. Mientras tanto puede recrear su perfil con un consentimiento nuevo (ver I-12 y M-10).
- **Deslinde de responsabilidad:** Toda vista de nutrición y entrenamiento incluye la notificación legal de que FitTrack360 es una herramienta de registro de actividad y no emite prescripciones médicas ni dietoterapéuticas.
