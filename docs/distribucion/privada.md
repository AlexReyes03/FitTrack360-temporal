# Distribución privada — pistas de prueba de Google Play

> Modo 2 de 3 (enunciado, sección 6): «pista de pruebas internas o cerradas de Google Play si hay cuenta disponible; si no, se documenta el procedimiento». **El equipo no tiene cuenta de desarrollador de Google Play**, así que aquí queda el procedimiento completo, verificado contra los artefactos de [artefactos.md](artefactos.md). No se creó ninguna cuenta ni se subió nada.

## Requisitos de la cuenta

| Requisito | Detalle |
| --- | --- |
| Cuenta de Google Play Console | Pago único de 25 USD y verificación de identidad (cuenta personal) o D-U-N-S (organización). |
| Cuentas personales nuevas | Para pasar a **producción**, Google exige antes una **prueba cerrada con al menos 12 testers que la mantengan activa 14 días seguidos**. La prueba interna no tiene ese requisito. Las cifras cambian con el tiempo: confirmarlas en la consola al crear la cuenta. |
| Dispositivo Android | La consola pide verificar un teléfono Android real de quien administra la cuenta. |

## 1. Antes de la primera subida

Estos cambios se hacen **una sola vez** y en un PR propio, porque el paquete queda fijo para siempre en cuanto se sube el primer AAB.

1. **Nombre de paquete definitivo.** Play rechaza `com.example.*`, que es el `applicationId` actual. Propuesta: `mx.edu.utez.fittrack360`.
   - Cambiar `applicationId` en `fit_track_360/android/app/build.gradle.kts` (el `namespace` de Kotlin puede quedarse igual).
   - En Firebase Console → *Configuración del proyecto* → **Agregar app Android** con el paquete nuevo y las huellas SHA-1 y SHA-256 del certificado de [artefactos.md](artefactos.md#certificado-de-firma-upload-key) (Google Sign-In las necesita).
   - Descargar el nuevo `google-services.json` y reemplazar el de `android/app/`. El script de release toma de ahí el client ID web.
   - En iOS el equivalente es el *bundle identifier* (`com.example.fitTrack360`), ver [ios.md](ios.md).
   - Volver a correr `node scripts/release-android.mjs`: la tabla deja de mostrar la advertencia de `com.example`.
2. **API en la nube con HTTPS**: ya desplegada (NUBE-01, [`docs/despliegue.md`](../despliegue.md)); su URL vive solo en `fit_track_360/env/prod.json`, que el script de release usa por defecto.
3. **Política de privacidad publicada** ([politica-privacidad.md](politica-privacidad.md)).

## 2. Crear la app y completar «Contenido de la app»

1. Play Console → **Crear app**: nombre «FitTrack360: gym y nutrición», idioma predeterminado español (Latinoamérica), App, Gratis; aceptar las declaraciones.
2. **Panel → Configura tu app**, completar con los documentos de esta carpeta:

| Sección de la consola | Fuente |
| --- | --- |
| Política de privacidad | [politica-privacidad.md](politica-privacidad.md) |
| Acceso a la app | [Sección 4](#4-acceso-a-la-app-para-la-revisión) |
| Anuncios | No contiene anuncios |
| Clasificación del contenido | [clasificacion-contenido.md](clasificacion-contenido.md) |
| Público objetivo | 18 años o más |
| Seguridad de los datos | [seguridad-datos.md](seguridad-datos.md) |
| Apps de salud | [clasificacion-contenido.md](clasificacion-contenido.md#declaración-de-apps-de-salud) |
| Ficha principal de la tienda | [ficha-play.md](ficha-play.md) |

## 3. Firma de apps de Google Play

Play App Signing está activo por defecto y es obligatorio para AAB:

- El equipo firma el AAB con la **upload key** (`~/keys/fittrack360-upload.jks`, fuera del repo; guía en [`fit_track_360/docs/android-release.md`](../../fit_track_360/docs/android-release.md)).
- Google genera y guarda la **clave de firma de la app** y vuelve a firmar los APK que entrega a los teléfonos.
- Después de la primera subida, en *Configuración → Integridad de la app → Firma de apps* aparecen las huellas de la **clave de firma de la app**. Hay que **agregarlas también en Firebase** (SHA-1 y SHA-256); si no, Google Sign-In falla en las instalaciones que vienen de Play aunque funcione con el APK directo.
- Si se pierde la upload key, se pide a Google un reseteo desde esa misma pantalla; la clave de firma de la app no se pierde.

## 4. Acceso a la app para la revisión

Toda la app requiere sesión, así que en *Contenido de la app → Acceso a la app* se declara «Toda la funcionalidad o parte de ella está restringida» y se da una cuenta de prueba:

- Crear la cuenta justo antes de enviar, con correo ya verificado y algunos registros de ejemplo (entrenamientos, comidas, mediciones).
- Escribir el correo y la contraseña **solo en Play Console**; nunca en el repositorio, en la bitácora ni en una herramienta de IA.
- Indicar en las instrucciones: «Inicia sesión con la cuenta de prueba. Los permisos de cámara, ubicación, notificaciones y actividad física se piden al usar cada función y la app sigue funcionando si se niegan».

## 5. Prueba interna (hasta 100 testers, sin revisión completa)

1. **Pruebas → Prueba interna → Testers**: crear la lista «Equipo FitTrack360» con los correos de Google de integrantes y docente.
2. **Crear versión** → subir `fittrack360-<versión>.aab` desde `../fittrack360-release/<versión>/`. La consola muestra versión `1.0.0 (2)`: debe coincidir con [artefactos.md](artefactos.md).
3. **Notas de la versión** (es-419):

   ```text
   Primera versión de FitTrack360: entrenamientos con rutinas y cronómetro, registro de comidas con calorías y macros, mediciones y fotos de progreso, catálogo de ejercicios, recordatorios y privacidad (exportar y eliminar tu cuenta).
   ```

4. Revisar advertencias (permisos, nivel de API objetivo) → **Guardar → Revisar versión → Iniciar lanzamiento en prueba interna**.
5. Copiar el **enlace de participación** (*Testers → Cómo se unen los testers*) y enviarlo al grupo. Cada tester lo abre con su cuenta de Google, acepta y descarga FitTrack360 desde Play en minutos.
6. Registrar en [interna.md](interna.md#registro-de-instalaciones) al menos una instalación desde Play (versión mostrada en la ficha de Play del teléfono).

## 6. Prueba cerrada (requisito para producción)

1. **Pruebas → Prueba cerrada → Crear pista** «Alfa», con una lista de **12 o más** testers (por ejemplo, el equipo y compañeros del grupo).
2. Promover la misma versión desde la prueba interna (*Promover versión → Prueba cerrada*), sin volver a compilar.
3. Esta pista **sí pasa revisión** de Google (horas a algunos días).
4. Mantener a los 12 testers dentro 14 días seguidos; después se habilita **Solicitar acceso a producción**, donde Google pregunta cómo se probó la app.

## 7. Versiones siguientes

- Subir el número de build en `pubspec.yaml` (nunca repetirlo, aunque la versión anterior se haya rechazado) y volver a correr el script.
- Subir el AAB nuevo a la pista interna y promoverlo; Play rechaza un `versionCode` que ya existe.
