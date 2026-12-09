# Documento de permisos — FitTrack360

> **Estado:** H6 (PERM-01, #344). Auditado contra el código y contra el manifiesto fusionado del APK de release el 2026-12-03.
> **Fuente de columnas:** enunciado del proyecto integrador, sección 4.5.
> **Reglas que aplican a cada fila:** enunciado, sección 4.2 (mínimo privilegio, solicitud en contexto, tres estados, degradación funcional, servicios del sistema, textos en español, datos y privacidad, transparencia en uso, prueba en dispositivo físico para P1 y P2).
> **Evidencia:** `docs/evidencias/permisos/` (capturas y guía para el iPhone en su `README.md`).

## Capacidades elegidas

| Tipo | Capacidades | Puntos |
| --- | --- | --- |
| Base obligatoria | P1, P2, P3 | No suma |
| Optativas | O1 (2) + O5 (2) + O7 (1) + O10 (1) | **6** (mínimo para equipo de 6) |

## Cómo se pide cada permiso (reglas 2 y 3)

Todas las capacidades con permiso de ejecución siguen el mismo flujo (`lib/core/permissions/`):

1. **Nunca al abrir la app.** Se pide al tocar la acción que lo necesita.
2. **Pantalla previa** (`showPermissionRationaleDialog`) con tres renglones: «Qué usamos», «Para qué» y «Si no lo permites». Botones «Continuar» y «Ahora no». Con «Ahora no» no se llama al sistema. Los textos viven en `PermissionRationales` y coinciden con esta tabla.
3. Si el permiso ya está concedido, no se repite la pantalla previa. Si el sistema ya lo negó para siempre (iOS tras la primera negativa; Android tras la segunda), no se muestra el diálogo del sistema: la app explica cómo activarlo y ofrece **«Abrir ajustes»** (`openAppSettings()` de `permission_handler`, o `Geolocator.openAppSettings()`).
4. Cada estado tiene una alternativa que deja la app usable (columna «Si se niega»).

Al volver de los ajustes del sistema, Perfil e Inicio vuelven a leer el permiso de notificaciones (`didChangeAppLifecycleState`).

## Tabla de permisos

| Capacidad | Permiso Android (tipo) | Clave iOS | Historia de usuario | Momento de la solicitud | Si se niega | Dato, finalidad y retención | Evidencia (3 estados) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **P1** Cámara | `CAMERA` (ejecución). Se declara porque `image_picker` abre la cámara con el intent del sistema y Android rechaza ese intent si la app declara `CAMERA` sin tenerla concedida; por eso se pide antes. | `NSCameraUsageDescription` | Como usuario quiero tomar una foto de mi progreso corporal para comparar mi avance con el tiempo. | Al tocar «Agregar foto» → «Cámara» en Foto de progreso o en la medición de Progreso, después de la pantalla previa «¿Usar la cámara?». | **Denegado:** aviso «Permiso de cámara denegado» con «Elegir de la galería» y «Reintentar con la cámara». **Permanente:** explica que el sistema ya no pregunta y ofrece «Abrir ajustes» y la galería. Siempre se puede guardar la medición sin foto. | Foto reducida antes de subir (`maxWidth: 1280`, `imageQuality: 70`); se asocia solo a esa foto de progreso o medición; se sube al API con acceso solo del dueño y el servidor elimina EXIF/GPS. Se conserva mientras exista el registro; se borra al eliminarlo o al eliminar la cuenta. | Android: [previa](evidencias/permisos/android-p1-camara-0-pantalla-previa.png) · [diálogo](evidencias/permisos/android-p1-camara-1-dialogo-sistema.png) · [denegado](evidencias/permisos/android-p1-camara-2-denegado.png) · [permanente](evidencias/permisos/android-p1-camara-3-denegado-permanente.png) · [Abrir ajustes](evidencias/permisos/android-p1-camara-4-abrir-ajustes.png) · [concedido](evidencias/permisos/android-p1-camara-5-concedido-camara-abierta.png) · [foto guardada](evidencias/permisos/android-p1-camara-6-concedido-foto-guardada.png). Pruebas: `progress_photo_page_test.dart`, `progress_shell_page_test.dart`, `permission_flow_test.dart`. **Simulador: pendiente de captura (sin cámara en el simulador) · Físico: pendiente de captura** (guía en el README). |
| **P1** Galería | Ninguno: Android 13+ usa el selector de fotos del sistema (`useAndroidPhotoPicker`). **Sin** permisos de almacenamiento ni `READ_MEDIA_*`. | `NSPhotoLibraryUsageDescription` (se declara porque la API de fotos está enlazada; `image_picker` usa `PHPickerViewController`, que no pide permiso) | La misma de P1. | Al tocar «Galería». | No hay permiso que negar; si la persona cierra el selector no pasa nada. | La foto elegida, igual que con la cámara. | [Selector del sistema sin permiso](evidencias/permisos/android-p1-galeria-selector-sistema-sin-permiso.png). |
| **P2** Ubicación en primer plano | `ACCESS_COARSE_LOCATION` (ejecución). `ACCESS_FINE_LOCATION` quitado del manifiesto fusionado con `tools:node="remove"`. | `NSLocationWhenInUseUsageDescription` | Como usuario quiero registrar en qué gimnasio o zona entrené para ver dónde entreno más. | Al tocar «Usar ubicación actual» en la sección «Ubicación de entrenamiento» de Entrenamiento en curso, después de la pantalla previa «¿Usar tu ubicación?». Una sola lectura de precisión baja (`LocationAccuracy.low`, 8 s; si no hay señal, la última posición conocida del sistema). | **Denegado:** aviso con «Escribir la zona» y «Reintentar». **Permanente:** explica que el sistema ya no pregunta y ofrece «Abrir ajustes» y «Escribir la zona». **GPS apagado (regla 5):** aviso «Ubicación apagada» con «Activar ubicación» (`Geolocator.openLocationSettings()`) y «Escribir la zona». **Sin señal:** «Sin ubicación» con «Reintentar». Siempre se puede guardar la sesión sin ubicación. | Coordenadas aproximadas (4 decimales) en el campo `location` de esa sesión de entrenamiento; ubicar la sesión. Se conservan mientras exista la sesión y se borran con ella o con la cuenta. «Quitar ubicación» la elimina antes de guardar (regla 8). | Android: [previa](evidencias/permisos/android-p2-ubicacion-0-pantalla-previa.png) · [diálogo (solo aproximada)](evidencias/permisos/android-p2-ubicacion-1-dialogo-sistema.png) · [denegado](evidencias/permisos/android-p2-ubicacion-2-denegado.png) · [permanente](evidencias/permisos/android-p2-ubicacion-3-denegado-permanente.png) · [Abrir ajustes](evidencias/permisos/android-p2-ubicacion-4-abrir-ajustes.png) · [concedido](evidencias/permisos/android-p2-ubicacion-5-concedido.png) · [GPS apagado](evidencias/permisos/android-p2-gps-apagado-1-aviso.png) · [ajustes de ubicación](evidencias/permisos/android-p2-gps-apagado-2-ajustes-ubicacion.png) · [sin señal](evidencias/permisos/android-p2-ubicacion-sin-senal.png) · [zona manual](evidencias/permisos/android-p2-alternativa-zona-manual.png). Pruebas: `tracker_session_page_test.dart` (grupo P2), `tracker_view_model_test.dart`. **Simulador: pendiente de captura · Físico: pendiente de captura** (guía en el README). |
| **P3** Notificaciones | `POST_NOTIFICATIONS` (ejecución, Android 13+). `RECEIVE_BOOT_COMPLETED` (instalación) para reprogramar el aviso tras reiniciar. Sin `SCHEDULE_EXACT_ALARM` (programación inexacta). | Autorización de `UNUserNotificationCenter` en ejecución (no lleva clave). `UIBackgroundModes: remote-notification` para push. | Como usuario quiero un recordatorio diario para entrenar o registrar mi comida y no perder la constancia. | Al activar «Recordatorio diario» en Perfil, después de la pantalla previa «¿Permitir notificaciones?». | El recordatorio **queda activo dentro de la app**: si se abre la app a partir de las 20:00, Inicio muestra el aviso «Recordatorio diario» (con «Abrir ajustes» si el sistema ya no pregunta). **Regla 5:** si las notificaciones se apagan en el sistema, Perfil lo detecta al abrir o al volver a primer plano, el interruptor dice «Activo solo dentro de la app» y ofrece «Abrir ajustes» o «Permitir notificaciones». Al volver con permiso, el aviso se programa solo. | Hora del recordatorio (20:00 local) y preferencia `notificationsEnabled`; programar el aviso local (id fijo 360). Se conserva hasta que se apaga el interruptor o se elimina la cuenta. El interruptor en Perfil lo desactiva (regla 8). Al quedar programado o cancelado, Perfil lo confirma con un aviso efímero («Recordatorio diario activado a las 20:00.» / «Recordatorio diario desactivado.»); si el sistema no programa el aviso, el interruptor vuelve a apagado, se guarda así y se explica. | Pruebas: `profile_page_test.dart` (grupo P3: previa, concedido, «Ahora no», denegado, permanente, apagado en el sistema y regreso de ajustes), `home_shell_page_test.dart` (recordatorio dentro de la app), `local_reminder_service_test.dart`. Capturas: **Emulador y simulador: pendientes** (guía en el README). |
| **iOS** Red local | No aplica (Android usa `INTERNET`). | `NSLocalNetworkUsageDescription` | Como usuario quiero que la app guarde y cargue mis datos desde el servidor del equipo en la red wifi. | iOS lo pide la primera vez que la app abre una conexión a una IP de la red local (el API en la LAN de la demostración). | **Concedido:** la app funciona. **Denegado / permanente** (iOS no vuelve a preguntar; se cambia en Ajustes → FitTrack360 → Red local): las llamadas al API fallan y la app muestra el aviso «No se pudo conectar…» con «Reintentar» y conserva lo ya cargado; el inicio de sesión de Firebase sigue funcionando porque va por internet. | No se guarda ningún dato: solo permite conectarse al API. **Deja de aplicar** con el API en la nube: la build con `--dart-define-from-file=env/prod.json` (HTTPS en AWS, NUBE-01 #351) habla con un dominio público, e iOS solo pide Red local para direcciones de la LAN, así que el diálogo ya no aparece. Sigue aplicando en las builds que apuntan al API en la laptop (`http://<IP de la LAN>:3000`). La clave se conserva porque esas builds se usan en la demostración y en las pruebas en el iPhone. | **Físico: pendiente de captura** (el simulador no muestra este diálogo; guía en el README). |
| **O1** Biometría | `USE_BIOMETRIC` (instalación). `USE_FINGERPRINT` (instalación) lo agrega `androidx.biometric` para Android 6 a 8.1 (`minSdk` 24); se conserva justificado. | `NSFaceIDUsageDescription` | Como usuario quiero confirmar con mi huella o rostro una acción sensible, como eliminar mi cuenta, para proteger mis datos. | Al activar «Confirmar con biometría» en Perfil (pantalla previa «¿Usar tu huella o rostro?») y, ya activa, al confirmar «Eliminar mi cuenta». | **Sin sensor:** la opción se oculta y se confirma con el diálogo de la app. **Sin registro o Face ID negado (permanente en iOS):** la fila aparece deshabilitada con la explicación y «Abrir ajustes». **Fallo o cancelación:** no se activa / la cuenta no se elimina; se puede reintentar. | Ningún dato biométrico sale del dispositivo; la app solo recibe éxito o fallo. Se guarda la preferencia `biometricEnabled` hasta que se cambie. | Pruebas: `profile_page_test.dart` (grupo O1), `local_biometric_service_test.dart`. Capturas: pendientes (guía en el README). |
| **O5** Pasos del día | `ACTIVITY_RECOGNITION` (ejecución) | `NSMotionUsageDescription` | Como usuario quiero ver mis pasos del día en el resumen de Inicio junto con mi entrenamiento y mis macros. | Al tocar «Mostrar mis pasos» en la tarjeta de pasos de Inicio; la tarjeta es la pantalla previa (qué se lee, que se queda en el dispositivo y que el resto de Inicio sigue igual si no se permite). Si ya estaba concedido, se leen al abrir Inicio sin preguntar. | **Denegado:** «No disponible» con «Reintentar». **Permanente:** «Abrir ajustes». El resto del dashboard sigue. | Conteo de pasos del día en el dispositivo; **no se sube al API**. Para calcularlo se guarda en el teléfono la primera lectura del día (fecha, acumulado y hora); se reemplaza al cambiar de día o tras un reinicio. La tarjeta indica «Contados desde las HH:MM de hoy» mientras lee (regla 8). | Pruebas: `pedometer_steps_sensor_test.dart`, `home_dashboard_view_model_test.dart`. Capturas: pendientes (guía en el README). |
| **O7** Contacto y mensaje | Sin permiso: selector de contactos del sistema (`ACTION_PICK` sobre `CommonDataKinds.Phone` en Android 9–16; selector de contactos del sistema en Android 17+). **Sin** `READ_CONTACTS` ni `CALL_PHONE`: el manifiesto los quita con `tools:node="remove"` por si un plugin los agrega. `<queries>` para `sms:`, `tel:` y `https://wa.me/` | Sin clave de uso (`CNContactPickerViewController` no pide acceso a Contactos). `LSApplicationQueriesSchemes`: `sms`, `tel` | Como usuario quiero enviar mi progreso a un amigo o entrenador por WhatsApp o SMS para que me acompañe. | Al tocar «Enviar a un contacto» en Progreso y luego «Elegir contacto». La pantalla explica antes para qué se usa el número. | No hay permiso que negar. Si cancela el selector, el contacto no tiene teléfono o el selector no abre, escribe el número a mano (sin lada se usa +52). Si no hay WhatsApp o SMS, se avisa y se ofrece «Compartir» (O10). | Nombre y teléfono del contacto elegido, solo en memoria mientras la pantalla está abierta; se usan para abrir `https://wa.me/`, `sms:` o `tel:` con el resumen del progreso. No se guardan ni se suben. La persona confirma el envío o la llamada en la app del sistema. | Sin permisos que capturar. Flujo en simulador iPhone 17 Pro (iOS 26.5) en `docs/evidencias/o7/`; manifiesto fusionado del APK de release en `docs/evidencias/o7/android-manifiesto-permisos.txt`. Emulador Android y dispositivo físico: Pendiente |
| **O10** Compartir | Sin permisos | Sin clave | Como usuario quiero compartir el resumen de mi sesión o exportar mis datos con la hoja de compartir del sistema. | Al tocar «Compartir» en el detalle de una sesión o «Exportar mis datos» en Perfil. | No aplica. Si la hoja no abre, la exportación se muestra en un diálogo para copiarla. | Texto del resumen o JSON de la exportación generado en el momento; el plugin escribe el archivo en la caché temporal de la app. | Pruebas: `profile_page_test.dart`, `workout_detail_view_model_test.dart`. |

## Manifiesto fusionado del APK de release (regla 1)

Revisado con `aapt dump permissions` y `apkanalyzer manifest print` (build-tools 36.0.0) sobre `flutter build apk --release --android-project-arg=ft360.allowDebugSigning=true`. Salida completa: [`android-manifiesto-release-aapt.txt`](evidencias/permisos/android-manifiesto-release-aapt.txt). `minSdk` 24, `targetSdk` 36.

| Permiso en el APK | Quién lo agrega | Tipo | Decisión |
| --- | --- | --- | --- |
| `INTERNET` | App | Instalación | Se usa: API y Firebase. |
| `CAMERA` | App | Ejecución | Se usa: P1. |
| `ACCESS_COARSE_LOCATION` | App | Ejecución | Se usa: P2. |
| `POST_NOTIFICATIONS` | App | Ejecución | Se usa: P3. |
| `RECEIVE_BOOT_COMPLETED` | App | Instalación | Se usa: reprogramar el recordatorio tras reiniciar. |
| `USE_BIOMETRIC` | App | Instalación | Se usa: O1. |
| `ACTIVITY_RECOGNITION` | App | Ejecución | Se usa: O5. |
| `ACCESS_NETWORK_STATE` | `connectivity_plus` | Instalación | Se usa: aviso «Sin conexión». |
| `WAKE_LOCK` | `firebase_messaging` | Instalación | Justificado: entrega de push FCM con la pantalla apagada. |
| `com.google.android.c2dm.permission.RECEIVE` | `firebase-messaging` | Instalación | Justificado: recibir push FCM. |
| `USE_FINGERPRINT` | `androidx.biometric` | Instalación | Justificado: biometría en Android 6 a 8.1 (`minSdk` 24). |
| `READ_GSERVICES` | `com.google.android.recaptcha` (dependencia de `firebase_auth`) | Instalación | Justificado: protección contra abuso del inicio de sesión de Firebase; no da acceso a datos de la persona. |
| `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | `androidx.core` | Firma (propio de la app) | Justificado: protege receptores internos; no lo ve la persona. |
| `ACCESS_FINE_LOCATION` | `geolocator` | Ejecución | **Quitado** con `tools:node="remove"`: la zona basta con ubicación aproximada. |
| `VIBRATE` | `flutter_local_notifications` | Instalación | **Quitado** con `tools:node="remove"` (#344): el recordatorio usa la vibración por defecto del canal. |
| `READ_CONTACTS`, `CALL_PHONE` | Ningún plugin los agrega hoy | Ejecución | **Quitados** con `tools:node="remove"` por prevención (O7, #348): el selector de contactos del sistema y `url_launcher` no los necesitan. |

No aparece ningún permiso prohibido de la sección 4.4 (almacenamiento, `READ_MEDIA_*`, contactos, SMS, llamadas, `SYSTEM_ALERT_WINDOW`, `QUERY_ALL_PACKAGES`, ubicación en segundo plano).

**Nota de prueba (Android):** con `adb shell pm set-permission-flags … user-fixed` el sistema queda «negado para siempre», pero `permission_handler` 13 decide «permanente» con su propio registro de negativas previas, así que la primera solicitud tras ese comando todavía llega como «denegado». Para la evidencia se negó dos veces desde la app, que es el flujo real.

## Info.plist (iOS)

| Clave | Texto (resumen) | Uso |
| --- | --- | --- |
| `NSCameraUsageDescription` | Solo al tocar «Cámara» para una foto de progreso; se reduce y solo tú la ves. | P1 |
| `NSPhotoLibraryUsageDescription` | Solo al tocar «Galería»; solo se sube la foto elegida. | P1 (PHPicker no pide permiso, la clave se exige por la API enlazada) |
| `NSLocationWhenInUseUsageDescription` | Ubicación aproximada solo al tocar «Usar ubicación actual»; alternativa: escribir la zona. | P2 |
| `NSFaceIDUsageDescription` | Confirmar que eres tú antes de eliminar tu cuenta; tu rostro no sale del dispositivo. | O1 |
| `NSMotionUsageDescription` | Pasos del día en Inicio; se quedan en el dispositivo. | O5 |
| `NSLocalNetworkUsageDescription` | Conectarse al servidor de la app en tu wifi; no busca otros dispositivos. | API en la LAN (release) |
| `LSApplicationQueriesSchemes`: `sms`, `tel` | — | O7: saber si hay app de Mensajes o Teléfono antes de abrir `sms:` o `tel:` |
| `UIBackgroundModes: remote-notification` | — | Push (P3) |

No hay claves sin uso. `permission_handler_apple` se compila por Swift Package Manager y activa cada permiso según las claves de `Info.plist`, así que no hace falta definir macros en el `Podfile`. El nombre que muestran los diálogos del sistema en iOS sale de `CFBundleName` y lo corrige #343.

## Permisos que no usamos (sección 4.4)

| Permiso o práctica | Motivo |
| --- | --- |
| `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `MANAGE_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` | Prohibidos; P1 usa el selector de fotos del sistema |
| `READ_CONTACTS` | Prohibido; O7 usa el selector de contactos del sistema |
| `READ_SMS`, `SEND_SMS`, `READ_CALL_LOG`, `CALL_PHONE` | Prohibidos; O7 abre `sms:` o `wa.me` y el usuario confirma |
| `ACCESS_FINE_LOCATION` | No se justifica: la zona del gimnasio basta con ubicación aproximada (quitado del manifiesto fusionado) |
| `ACCESS_BACKGROUND_LOCATION` | No elegimos O12 |
| `SCHEDULE_EXACT_ALARM` | El recordatorio usa programación inexacta |
| IDFA / App Tracking Transparency, SDK de anuncios | Prohibidos; no se usan |

## Paquetes

Versiones verificadas en pub.dev el 2026-12-03 (versión usada = la del `pubspec.lock`).

| Capacidad | Paquete | Versión usada | Vigente en pub.dev | Publisher verificado | Android / iOS |
| --- | --- | --- | --- | --- | --- |
| P1 | `image_picker` | 1.2.4 | 1.2.4 | flutter.dev | Sí / Sí |
| P2 | `geolocator` | 14.0.1 | 14.1.2 | baseflow.com | Sí / Sí |
| P3 | `flutter_local_notifications` | 23.0.4 | 23.0.4 | dexterx.dev | Sí / Sí |
| P3 | `timezone` + `flutter_timezone` | 0.11.2 + 5.1.1 | 0.11.2 + 5.1.1 | tools.dart.dev, wolverinebeach.net | Sí / Sí |
| P3 (push) | `firebase_messaging` | 17.1.0 | 17.1.0 | firebase.google.com | Sí / Sí |
| Tres estados | `permission_handler` | 13.0.2 | 13.0.2 | baseflow.com | Sí / Sí |
| O1 | `local_auth` | 3.0.2 | 3.0.2 | flutter.dev | Sí / Sí |
| O5 | `pedometer` | 4.2.0 | 4.2.0 | cachet.dk | Sí / Sí |
| O7 | `url_launcher` + `system_contact_picker` | 6.3.3 + 0.0.4 | 6.3.3 + 0.0.4 | flutter.dev, syedmubashirali.com | Sí / Sí |
| O10 | `share_plus` | 12.0.2 | 13.3.1 | fluttercommunity.dev | Sí / Sí |

- `geolocator` se queda en 14.0.x: desde 14.0.3 depende de `geolocator_linux` → `dbus` ^0.7, que choca con `connectivity_plus` 7.3 (`nm` → `dbus` ^0.8). No afecta Android ni iOS.
- `share_plus` se queda en 12.0.2: la 13 exige `win32` 6 y choca con `flutter_secure_storage` 9 (`win32` 5).

Notas de P3 y O1: `timezone` no detecta la zona del dispositivo, por eso se usa `flutter_timezone` para programar el aviso diario en hora local. El aviso es inexacto (`inexactAllowWhileIdle`) y usa un único id. En iOS, la autorización se pide con `flutter_local_notifications`; una negativa se trata como denegada permanentemente, porque iOS ya no vuelve a mostrar el diálogo. `local_auth` exige `FlutterFragmentActivity` en `MainActivity`.

Nota de O5: en iOS el permiso de Motion se dispara al escuchar el stream de `pedometer`; un error del stream se trata como negado para siempre y se ofrece abrir Ajustes. En Android se pide `ACTIVITY_RECOGNITION` con `permission_handler`. El podómetro cuenta desde el último reinicio del teléfono, así que los pasos del día se calculan contra la primera lectura del día, guardada con `flutter_secure_storage`.

Nota de O7: integrado en Progreso → «Enviar a un contacto» (`lib/features/contact/`). Selector elegido el 2026-12-03 en pub.dev: `system_contact_picker` 0.0.4 (publisher verificado syedmubashirali.com, 160/160 puntos, Android e iOS, sin permisos declarados). En Android 9–16 abre `Intent.ACTION_PICK` sobre `CommonDataKinds.Phone.CONTENT_URI` y solo lee la fila que la persona eligió (permiso temporal de esa URI); en Android 17+ usa el selector de contactos del sistema; en iOS, `CNContactPickerViewController`, que no pide acceso a Contactos. Se descartaron `flutter_native_contact_picker` 0.0.13 (sin publisher verificado), `fluttercontactpicker` 5.0.0 y `fluttercontactpicker_plus` 5.1.1 (declaran `READ_CONTACTS` en su manifiesto) y un MethodChannel propio (más código nativo que mantener para el mismo resultado). Como es 0.0.x de un solo autor, la restricción `^0.0.4` no acepta versiones 0.0.5+ sin revisarlas, y una prueba (`contact_permissions_manifest_test.dart`) exige que el manifiesto siga quitando `READ_CONTACTS` y `CALL_PHONE`. WhatsApp se abre con `LaunchMode.externalNonBrowserApplication`: si no está instalado, `launchUrl` devuelve `false` y la app lo avisa en lugar de abrir la página de `wa.me`. `url_launcher` no estaba en el proyecto (solo sus implementaciones de escritorio y web como dependencias transitivas).

Nota de O10: integrado en Perfil → «Exportar mis datos» (W12-20). El JSON de `GET /users/me/export` se comparte como archivo `fittrack360-export-AAAA-MM-DD.json` con `XFile.fromData`; el plugin lo escribe en la caché temporal de la app y Android lo expone con el `FileProvider` que declara el propio plugin, así que no hay cambios de manifiesto, `Info.plist` ni permisos. Se usa 12.0.2 y no la 13.x (vigente: 13.3.1) porque `share_plus` 13 exige `win32` 6 y choca con `flutter_secure_storage` 9 (que fija `win32` 5); subirlo queda fuera de este issue. Si el plugin falla, la app muestra el JSON en un diálogo para copiarlo. Requisitos verificados: iOS ≥ 12 (proyecto: 15), AGP ≥ 8.12.1 (proyecto: 9.5.0), Kotlin 2.2 (proyecto: 2.4.0).

## Pendientes

- [ ] Capturas en el iPhone físico de P1 y P2 (y Red local) siguiendo `docs/evidencias/permisos/README.md`.
- [ ] Capturas de P3, O1 y O5 en emulador y simulador.
