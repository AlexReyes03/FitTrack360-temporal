# Huawei AppGallery (documentado)

> El enunciado pide **documentar** AppGallery (sección 6). No se creó cuenta ni se subió nada.

## Qué cambia en teléfonos Huawei sin Google Mobile Services (GMS)

Los teléfonos Huawei recientes usan HMS (Huawei Mobile Services) en lugar de los servicios de Google. FitTrack360 depende de Firebase, así que conviene saber qué funciona:

| Función | Sin GMS | Motivo |
| --- | --- | --- |
| Registro e inicio de sesión con correo y contraseña | Funciona | El SDK de Firebase Authentication no requiere Play Services para correo y contraseña (sí para teléfono y reCAPTCHA, que no se usan). Probarlo en un Huawei antes de publicar. |
| «Continuar con Google» | **No funciona** | `google_sign_in` necesita Google Play Services. Mostrar un mensaje claro o ocultar el botón cuando no haya GMS. |
| Recordatorio local (P3) | Funciona | `flutter_local_notifications` usa el sistema. |
| Notificaciones push remotas (FCM) | **No funcionan** | FCM requiere GMS. Alternativa: Huawei Push Kit, que implica integrar `huawei_push` y un segundo canal en el API. |
| Cámara, galería, ubicación, biometría, pasos, compartir | Funcionan | Son APIs del sistema Android (el selector de fotos y la ubicación aproximada no dependen de GMS en este flujo; `geolocator` usa `LocationManager` si no hay Fused Location). |

Para la versión 1.0.0 se recomienda publicar el mismo artefacto y documentar estas dos limitaciones en la ficha, en lugar de mantener una variante con HMS.

## Requisitos

| Requisito | Detalle |
| --- | --- |
| Cuenta de HUAWEI Developer | Gratuita, con verificación de identidad (individual o empresa). |
| Paquete | Mismo cambio que en Play: AppGallery tampoco acepta `com.example.*` ([privada.md](privada.md#1-antes-de-la-primera-subida)). |
| Artefacto | AAB o APK firmado. Con AAB se activa obligatoriamente **App Signing** de AppGallery (Huawei guarda la clave de firma), igual que en Play. |
| Política de privacidad | URL de [politica-privacidad.md](politica-privacidad.md). |
| Clasificación | Cuestionario propio de AppGallery; con las respuestas de [clasificacion-contenido.md](clasificacion-contenido.md) queda en **3+**, aunque por los datos de salud se puede declarar **16+** o **18+** para alinearla con el público objetivo de Play. |

## Procedimiento

1. [developer.huawei.com](https://developer.huawei.com) → registrar y verificar la cuenta.
2. **AppGallery Connect → Mis apps → Nueva app**: Android, nombre «FitTrack360», paquete definitivo, idioma español (Latinoamérica), categoría **Salud y bienestar**.
3. *Información de la app*: descripción breve y completa de [ficha-play.md](ficha-play.md) (AppGallery acepta las mismas longitudes de 80 y 4,000 caracteres), ícono 216×216 (se genera desde `graficos/icono-512.png`) y de 3 a 5 capturas de [`capturas/play/`](capturas/play/) (AppGallery admite 1080×1920).
4. *Privacidad*: URL de la política y declaración de permisos sensibles: `CAMERA`, `ACCESS_COARSE_LOCATION`, `ACTIVITY_RECOGNITION`, `POST_NOTIFICATIONS`, `USE_BIOMETRIC`, con la misma justificación de [`docs/permisos.md`](../permisos.md).
5. *Versión → Paquete de software*: subir `fittrack360-<versión>.aab` (o el `.apk`) y aceptar App Signing.
6. *Clasificación por edad*, países (México) y precio (gratis).
7. **Prueba abierta o cerrada** (opcional): *Pruebas → Prueba cerrada*, con una lista de hasta 2,000 cuentas HUAWEI ID; equivale a la prueba interna de Play.
8. **Enviar para revisión** (de 1 a 5 días hábiles). Huawei revisa la app en dispositivos sin GMS: hay que indicar en las notas para el revisor la cuenta de prueba y que Google Sign-In y push no están disponibles en HMS.
