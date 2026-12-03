# Formulario de Seguridad de los datos (Google Play) — FitTrack360 1.0.0

> Respuestas para Play Console → **Contenido de la app → Seguridad de los datos**. Se derivaron del código de `main`, del manifiesto fusionado del APK release ([artefactos.md](artefactos.md#permisos-del-manifiesto-fusionado-apk-release)), de [`docs/permisos.md`](../permisos.md) y del aviso de privacidad que sirve el API (`GET /api/v1/privacy/notice`, versión 2, [`docs/copy/aviso-privacidad.md`](../copy/aviso-privacidad.md)).
>
> Si cambia un permiso, un SDK o lo que se sube al servidor, este formulario, `docs/permisos.md` y la [política de privacidad](politica-privacidad.md) se actualizan en el mismo PR.

## Criterios usados

- **Recopilar** = el dato sale del teléfono hacia el API de FitTrack360 o hacia Firebase. Lo que solo se procesa en el dispositivo (pasos del día, resultado de la biometría) **no** se declara, según la guía de Google.
- **Compartir** = entregarlo a un tercero. Firebase (Google) actúa como **proveedor de servicios** que procesa datos en nombre del equipo, así que no cuenta como compartir. El texto que la persona escribe al buscar un alimento se reenvía a USDA FoodData Central desde el API, sin identificador de la persona: tampoco cuenta.
- **Obligatorio u opcional** = si la persona puede usar la app sin darlo.

## Sección 1 · Recopilación y seguridad

| Pregunta | Respuesta | Justificación |
| --- | --- | --- |
| ¿La app recopila o comparte alguno de los tipos de datos requeridos? | **Sí** | Cuenta, registros de entrenamiento, comidas, medidas y fotos. |
| ¿Todos los datos de usuario se encriptan en tránsito? | **Sí** | La release no permite texto plano: `network_security_config` con `cleartextTrafficPermitted` existe solo en `src/debug`, y `scripts/release-android.mjs` rechaza un `API_BASE_URL` sin `https` (S2). Firebase usa TLS. |
| ¿Ofreces una forma de solicitar que se borren los datos? | **Sí** | Perfil → «Eliminar mi cuenta» (`DELETE /api/v1/users/me`) borra perfil, registros y fotos y pide a Firebase borrar la identidad. Fuera de la app: [página de eliminación de cuenta](politica-privacidad.md#páginas-listas-para-publicar). |
| URL para solicitar la eliminación de la cuenta | `https://alexreyes03.github.io/FitTrack360-temporal/distribucion/sitio/eliminar-cuenta.html` (propuesta) | Play la exige a toda app que permite crear cuentas. |
| ¿Se pueden borrar algunos datos sin borrar la cuenta? | **Sí** | Cada sesión, comida, alimento, medición, foto y aviso se puede eliminar por separado. |
| ¿La app sigue la política de Familias? | No aplica | Público objetivo de 18 años o más. |
| ¿Revisión de seguridad independiente (MASA)? | No | Opcional; no se solicitó. |

## Sección 2 · Tipos de datos

| Categoría → tipo | ¿Se recopila? | ¿Se comparte? | ¿Efímero? | Obligatorio / opcional | Finalidades (Play) | Origen en la app |
| --- | --- | --- | --- | --- | --- | --- |
| Información personal → **Nombre** | Sí | No | No | Obligatorio | Funcionalidad de la app · Administración de la cuenta | `displayName` al crear la cuenta |
| Información personal → **Dirección de correo electrónico** | Sí | No | No | Obligatorio | Funcionalidad de la app · Administración de la cuenta | Firebase Auth y `User.email` |
| Información personal → **ID de usuario** | Sí | No | No | Obligatorio | Funcionalidad de la app · Administración de la cuenta | `username` y UID de Firebase |
| Salud y fitness → **Información de fitness** | Sí | No | No | Opcional | Funcionalidad de la app | Sesiones, series, rutinas (`WorkoutSession`, `WorkoutSet`, `Routine`) |
| Salud y fitness → **Información de salud** | Sí | No | No | Opcional | Funcionalidad de la app | Peso, grasa corporal y cintura (`BodyMetric`); comidas con calorías y macros (`MealLog`, `MealItem`); metas nutricionales. Se declara como salud por prudencia: son datos sensibles según la LFPDPPP |
| Fotos y videos → **Fotos** | Sí | No | No | Opcional | Funcionalidad de la app | Fotos de progreso y de comida (P1), reducidas en el cliente y sin EXIF en el servidor |
| Ubicación → **Ubicación aproximada** | Sí | No | No | Opcional | Funcionalidad de la app | P2: coordenadas de baja precisión (`ACCESS_COARSE_LOCATION`, `LocationAccuracy.low`) guardadas como texto en la sesión de entrenamiento, solo si la persona toca «Agregar ubicación» |
| Ubicación → Ubicación precisa | **No** | — | — | — | — | No se declara `ACCESS_FINE_LOCATION` |
| Actividad en la app → **Otro contenido generado por el usuario** | Sí | No | No | Opcional | Funcionalidad de la app | Notas de sesiones y nombres de alimentos capturados a mano |
| Actividad en la app → Búsquedas en la app | No | — | — | — | — | El texto de búsqueda de alimentos se reenvía a USDA y no se guarda |
| ID de dispositivo u otros → **ID de dispositivo u otros** | Sí | No | No | Opcional | Funcionalidad de la app | Token de Firebase Cloud Messaging (`DeviceToken`), solo si la persona activa las notificaciones; se revoca al cerrar sesión |
| Información de la app y rendimiento (fallos, diagnóstico) | **No** | — | — | — | — | No hay Crashlytics, Analytics ni otro SDK de telemetría |
| Información financiera, mensajes, contactos, audio, archivos, calendario, historial web | **No** | — | — | — | — | O7 (contactos) no guarda ni sube el número; la exportación de datos la comparte la persona con la hoja del sistema |

### Lo que no se declara y por qué

| Dato o permiso | Motivo |
| --- | --- |
| Pasos del día (`ACTIVITY_RECOGNITION`, O5) | Se calculan y se guardan solo en el teléfono (`flutter_secure_storage`); no se suben. |
| Biometría (`USE_BIOMETRIC`, O1) | La huella o el rostro nunca salen del sistema operativo; la app solo recibe éxito o fallo. |
| Cámara (`CAMERA`) | Aparece en el manifiesto fusionado por un plugin; la foto resultante ya está declarada en «Fotos». |
| Dirección IP y agente de usuario | Los ve Firebase Auth para autenticar y protegerse de abuso, y el API para el límite de peticiones (sin guardarlos). Google no los cuenta como tipo de dato de este formulario. |

## Coherencia con los demás documentos

| Fuente | Qué dice | Formulario |
| --- | --- | --- |
| `docs/permisos.md` · P1 | Foto ligada al registro, subida con acceso solo del dueño, sin EXIF | Fotos: recopiladas, opcional |
| `docs/permisos.md` · P2 | `ACCESS_COARSE_LOCATION`, sin `FINE`; se guarda en la sesión y se borra con ella | Ubicación aproximada: recopilada, opcional |
| `docs/permisos.md` · P3 | Hora y preferencia del recordatorio; interruptor en Perfil | Preferencias en `UserSettings` (parte de la cuenta); token FCM en «ID de dispositivo» |
| `docs/permisos.md` · O1, O5, O10 | Sin datos fuera del dispositivo; la exportación no deja copia | No se declaran |
| Aviso de privacidad v2 (API) | Cuenta, registros, fotos sin EXIF, Firebase, exportar y eliminar | Nombre, correo, ID, fitness, salud, fotos; eliminación: sí |
| Permisos prohibidos (enunciado 4.4) | Ninguno en el manifiesto fusionado | Sin contactos, SMS, almacenamiento amplio ni ID de publicidad |

**Diferencia detectada:** el aviso simplificado v2 no menciona la ubicación aproximada ni el token de notificaciones, que sí aparecen aquí y en la [política de privacidad](politica-privacidad.md). Se recomienda agregarlos en una versión 3 del aviso (cambio del API con nueva aceptación); queda anotado en [README.md](README.md#pendientes-humanos).

## Vista previa para la ficha

Así se resume en la ficha pública:

- **No se comparten datos con terceros.**
- **Datos recopilados:** información personal, salud y fitness, fotos, ubicación aproximada, actividad en la app e ID de dispositivo.
- **Los datos se encriptan en tránsito.**
- **Puedes solicitar que se borren los datos.**
