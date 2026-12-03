# Documento de permisos — FitTrack360

> **Estado:** borrador (semana 8). Se completa hacia la semana 14 (H6).
> **Fuente de columnas:** enunciado del proyecto integrador, sección 4.5.
> **Reglas que aplican a cada fila:** enunciado, sección 4.2 (mínimo privilegio, solicitud en contexto, tres estados, degradación funcional, servicios del sistema, textos en español, datos y privacidad, transparencia en uso, prueba en dispositivo físico para P1 y P2).

## Capacidades elegidas

| Tipo | Capacidades | Puntos |
| --- | --- | --- |
| Base obligatoria | P1, P2, P3 | No suma |
| Optativas anunciadas | O1 (2) + O5 (2) + O7 (1) + O10 (1) | **6** (mínimo para equipo de 6) |

Las optativas se pueden cambiar solo hasta H3 y avisándolo en el PR de este documento.

## Tabla de permisos

| Capacidad | Permiso Android (tipo) | Clave iOS | Historia de usuario | Momento de la solicitud | Si se niega | Dato, finalidad y retención | Evidencia (3 estados) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **P1** Cámara / galería | Ninguno declarado: `image_picker` abre la cámara con el intent del sistema y la galería con el selector de fotos (Android 13+). **Sin** permisos de almacenamiento. Si algún plugin agrega `CAMERA` al manifiesto fusionado, pasa a ser de ejecución y se manejan sus tres estados | `NSCameraUsageDescription` · `NSPhotoLibraryUsageDescription` | Como usuario quiero tomar o elegir una foto de mi progreso corporal o de mi comida para comparar mi avance con el tiempo. | Al tocar «Agregar foto» en Progreso o en el registro de una comida, después de una pantalla previa que explica el uso. | Puede elegir una foto de la galería en lugar de la cámara, o guardar el registro sin foto. | Foto reducida antes de subir (`maxWidth` / `imageQuality`); se asocia solo a ese registro de progreso o comida; se sube a la nube con acceso solo del dueño y el servidor elimina EXIF/GPS. Se conserva mientras exista el registro; se borra al eliminar el registro o la cuenta. | Pendiente (dispositivo físico) |
| **P2** Ubicación en primer plano | `ACCESS_COARSE_LOCATION` (ejecución). Sin `ACCESS_FINE_LOCATION` | `NSLocationWhenInUseUsageDescription` | Como usuario quiero registrar en qué gimnasio o zona entrené al cerrar mi sesión para ver dónde entreno más. | Al tocar «Agregar ubicación» al cerrar una sesión de entrenamiento. | Elige la zona de una lista manual. Si el GPS está apagado se avisa y se ofrece la misma lista. | Coordenadas aproximadas; ubicar la sesión de entrenamiento; se guardan solo en esa sesión y se borran con ella o con la cuenta. | Pendiente (dispositivo físico) |
| **P3** Notificaciones | `POST_NOTIFICATIONS` (ejecución, Android 13+). Sin `SCHEDULE_EXACT_ALARM` (programación inexacta) | Solicitud de autorización en ejecución | Como usuario quiero un recordatorio para entrenar o registrar mi comida y no perder la constancia. | Al activar el recordatorio en Ajustes, con explicación previa. | La app sigue funcionando; el recordatorio se muestra dentro de la app al abrirla. Si las notificaciones están apagadas en el sistema, se informa y se ofrece abrir ajustes. | Hora del recordatorio y preferencia activado/desactivado; programar el aviso local; se conserva hasta que el usuario la cambie o borre la cuenta. Interruptor en Ajustes para desactivarla. | Pendiente |
| **O1** Biometría | `USE_BIOMETRIC` (instalación) | `NSFaceIDUsageDescription` | Como usuario quiero desbloquear mi sesión o confirmar una acción sensible (por ejemplo, borrar mi cuenta) con mi huella o rostro para proteger mis datos. | Al activar «Desbloqueo con biometría» en Ajustes o al confirmar la acción sensible. | Usa su contraseña como alternativa. Si el dispositivo no tiene biometría, la opción se oculta. | Ningún dato biométrico sale del dispositivo; la app solo recibe éxito o fallo del sistema. Se guarda la preferencia activado/desactivado hasta que el usuario la cambie. | Pendiente |
| **O5** Pasos del día | `ACTIVITY_RECOGNITION` (ejecución) | `NSMotionUsageDescription` | Como usuario quiero ver mis pasos del día en el resumen del Home junto con mi entrenamiento y mis macros. | Al tocar «Mostrar mis pasos» en el Home, con explicación previa en la tarjeta. Si el permiso ya estaba concedido, los pasos se leen al abrir Inicio sin volver a preguntar. | La tarjeta de pasos queda «No disponible» con «Reintentar»; si el sistema ya no vuelve a preguntar, ofrece «Abrir ajustes» (se puede activar después desde Ajustes). El resto del dashboard sigue. | Conteo de pasos del día en el dispositivo (sin API). Para obtenerlo se guarda en el teléfono la primera lectura de cada día (fecha, acumulado y hora); se reemplaza al cambiar de día o tras un reinicio. Si se sube a la nube y cuánto se conserva: **por definir con el equipo**. | Integrado en Home (W12-09); evidencia en dispositivo: Pendiente |
| **O7** Contacto y mensaje | Sin permiso: selector de contactos del sistema (`ACTION_PICK` sobre `CommonDataKinds.Phone` en Android 9–16; selector de contactos del sistema en Android 17+). **Sin** `READ_CONTACTS` ni `CALL_PHONE`: el manifiesto los quita con `tools:node="remove"` por si un plugin los agrega. `<queries>` para `sms:`, `tel:` y `https://wa.me/` | Sin clave de uso (`CNContactPickerViewController` no pide acceso a Contactos). `LSApplicationQueriesSchemes`: `sms`, `tel` | Como usuario quiero enviar mi progreso a un amigo o entrenador por WhatsApp o SMS para que me acompañe. | Al tocar «Enviar a un contacto» en Progreso y luego «Elegir contacto». La pantalla explica antes para qué se usa el número. | No hay permiso que negar. Si cancela el selector, el contacto no tiene teléfono o el selector no abre, escribe el número a mano (sin lada se usa +52). Si no hay WhatsApp o SMS, se avisa y se ofrece «Compartir» (O10). | Nombre y teléfono del contacto elegido, solo en memoria mientras la pantalla está abierta; se usan para abrir `https://wa.me/`, `sms:` o `tel:` con el resumen del progreso. No se guardan ni se suben. La persona confirma el envío o la llamada en la app del sistema. | Sin permisos que capturar. Flujo en simulador iPhone 17 Pro (iOS 26.5) en `docs/evidencias/o7/`; manifiesto fusionado del APK de release en `docs/evidencias/o7/android-manifiesto-permisos.txt`. Emulador Android y dispositivo físico: Pendiente |
| **O10** Compartir | Sin permisos | Sin clave | Como usuario quiero compartir el resumen de mi sesión o de mi día con la hoja de compartir del sistema. | Al tocar «Compartir resumen» (pendiente) o «Exportar mis datos» en Perfil (integrado en W12-20). | No aplica (no hay permiso que negar). Si la hoja no abre, la exportación se muestra en un diálogo para copiarla. | Texto o imagen del resumen generado en el momento; no se guarda una copia extra. La exportación viaja como archivo JSON sin secretos, escrito por el plugin en la caché temporal de la app. | Sin permisos que capturar; evidencia en dispositivo: Pendiente |

## Permisos que no usamos (sección 4.4)

| Permiso o práctica | Motivo |
| --- | --- |
| `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `MANAGE_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` | Prohibidos; P1 usa el selector de fotos del sistema |
| `READ_CONTACTS` | Prohibido; O7 usa el selector de contactos del sistema |
| `READ_SMS`, `SEND_SMS`, `READ_CALL_LOG`, `CALL_PHONE` | Prohibidos; O7 abre `sms:` o `wa.me` y el usuario confirma |
| `ACCESS_FINE_LOCATION` | No se justifica: la zona del gimnasio basta con ubicación aproximada |
| `ACCESS_BACKGROUND_LOCATION` | No elegimos O12 |
| `SCHEDULE_EXACT_ALARM` | El recordatorio usa programación inexacta |
| IDFA / App Tracking Transparency, SDK de anuncios | Prohibidos; no se usan |

## Paquetes

Las versiones se verifican en pub.dev **al integrar cada paquete** (versión vigente, publisher verificado, soporte Android e iOS) y se registran aquí.

| Capacidad | Paquete | Versión | Publisher verificado | Android / iOS |
| --- | --- | --- | --- | --- |
| P1 | `image_picker` | 1.2.4 | Sí (flutter.dev) | Android / iOS |
| P2 | `geolocator` | 14.0.1 | Sí (baseflow.com) | Android / iOS (manifiesto e Info.plist declarados en W11-07; evidencia en dispositivo: Pendiente) |
| P3 | `flutter_local_notifications` + `timezone` + `flutter_timezone` | 23.0.0 + 0.11.2 + 5.1.1 | Sí (dexterx.dev, labs.dart.dev, wolverinebeach.net) | Android / iOS (evidencia en dispositivo: Pendiente) |
| Tres estados | `permission_handler` | 13.0.2 | Sí (baseflow.com) | Android / iOS |
| O1 | `local_auth` | 3.0.2 | Sí (flutter.dev) | Android / iOS (evidencia en dispositivo: Pendiente) |
| O5 | `pedometer` | 4.2.0 | Sí (cachet.dk) | Android / iOS (manifiesto e Info.plist declarados en W11-07; evidencia en dispositivo: Pendiente) |
| O7 | `url_launcher` + `system_contact_picker` | 6.3.3 + 0.0.4 | Sí (flutter.dev, syedmubashirali.com) | Android / iOS (manifiesto fusionado del APK de release sin `READ_CONTACTS` ni `CALL_PHONE`, revisado con `apkanalyzer`; evidencia en dispositivo: Pendiente) |
| O10 | `share_plus` | 12.0.2 | Sí (fluttercommunity.dev) | Android / iOS (evidencia en dispositivo: Pendiente) |

Notas de P3 y O1: `timezone` no detecta la zona del dispositivo, por eso se usa `flutter_timezone` para programar el aviso diario en hora local. El aviso es inexacto (`inexactAllowWhileIdle`) y usa un único id. En iOS, la autorización se pide con `flutter_local_notifications`; una negativa se trata como denegada permanentemente, porque iOS ya no vuelve a mostrar el diálogo. `local_auth` exige `FlutterFragmentActivity` en `MainActivity`.

Nota de O5: en iOS no se usa `permission_handler` para Motion, porque sin los macros `PERMISSION_SENSORS` en el Podfile (que el equipo no versiona) responde siempre denegado de forma permanente. Al tocar «Mostrar mis pasos», escuchar el stream de `pedometer` muestra el diálogo de `NSMotionUsageDescription`; un error del stream se trata como negado y se ofrece abrir Ajustes. En Android se pide `ACTIVITY_RECOGNITION` con `permission_handler`. El podómetro cuenta desde el último reinicio del teléfono, así que los pasos del día se calculan contra la primera lectura del día, guardada con `flutter_secure_storage` (ya era dependencia). Los pasos dados antes de esa primera lectura no se pueden recuperar; por eso la tarjeta dice «Contados desde las HH:MM de hoy».

Nota de O7: integrado en Progreso → «Enviar a un contacto» (`lib/features/contact/`). Selector elegido el 2026-12-03 en pub.dev: `system_contact_picker` 0.0.4 (publisher verificado syedmubashirali.com, 160/160 puntos, Android e iOS, sin permisos declarados). En Android 9–16 abre `Intent.ACTION_PICK` sobre `CommonDataKinds.Phone.CONTENT_URI` y solo lee la fila que la persona eligió (permiso temporal de esa URI); en Android 17+ usa el selector de contactos del sistema; en iOS, `CNContactPickerViewController`, que no pide acceso a Contactos. Se descartaron `flutter_native_contact_picker` 0.0.13 (sin publisher verificado), `fluttercontactpicker` 5.0.0 y `fluttercontactpicker_plus` 5.1.1 (declaran `READ_CONTACTS` en su manifiesto) y un MethodChannel propio (más código nativo que mantener para el mismo resultado). Como es 0.0.x de un solo autor, la restricción `^0.0.4` no acepta versiones 0.0.5+ sin revisarlas, y una prueba (`contact_permissions_manifest_test.dart`) exige que el manifiesto siga quitando `READ_CONTACTS` y `CALL_PHONE`. WhatsApp se abre con `LaunchMode.externalNonBrowserApplication`: si no está instalado, `launchUrl` devuelve `false` y la app lo avisa en lugar de abrir la página de `wa.me`. `url_launcher` no estaba en el proyecto (solo sus implementaciones de escritorio y web como dependencias transitivas).

Nota de O10: integrado en Perfil → «Exportar mis datos» (W12-20). El JSON de `GET /users/me/export` se comparte como archivo `fittrack360-export-AAAA-MM-DD.json` con `XFile.fromData`; el plugin lo escribe en la caché temporal de la app y Android lo expone con el `FileProvider` que declara el propio plugin, así que no hay cambios de manifiesto, `Info.plist` ni permisos. Se usa 12.0.2 y no la 13.x (vigente: 13.3.1) porque `share_plus` 13 exige `win32` 6 y choca con `flutter_secure_storage` 9 (que fija `win32` 5); subirlo queda fuera de este issue. Si el plugin falla, la app muestra el JSON en un diálogo para copiarlo. Requisitos verificados: iOS ≥ 12 (proyecto: 15), AGP ≥ 8.12.1 (proyecto: 9.5.0), Kotlin 2.2 (proyecto: 2.4.0).

## Pendientes antes de H6

- [ ] Capturas de los tres estados (concedido, denegado, denegado permanentemente) por permiso.
- [ ] Prueba en dispositivo físico de P1 y P2.
- [ ] Revisar el `AndroidManifest.xml` fusionado del APK de release y el `Info.plist`.
- [ ] Textos de propósito finales en `Info.plist` y en las pantallas previas.
- [ ] Definir si los pasos (O5) se suben a la nube y su retención.
- [ ] Llenar la tabla de paquetes.
