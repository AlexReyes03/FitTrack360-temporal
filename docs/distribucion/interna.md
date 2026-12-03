# Distribución interna — APK firmado en un dispositivo limpio

> Modo 1 de 3 (enunciado, sección 6): «instalación del APK en un dispositivo limpio, con el hash y la versión registrados, o Firebase App Distribution». FitTrack360 cubre la primera vía y deja documentada la segunda.

## A. Instalación directa del APK (vía principal)

### Qué se distribuye

El **APK universal** de [artefactos.md](artefactos.md): un solo archivo para cualquier teléfono Android 7.0 (API 24) o superior, firmado con la upload key. Su SHA-256 está en la tabla y en `SHA256SUMS`, junto al APK en `../fittrack360-release/<versión>/`, fuera del repositorio. El APK **no** se sube al repositorio ni a un sitio público.

### Antes de entregarlo

1. Generar los artefactos con `node scripts/release-android.mjs` sobre el commit de `main` que se entrega (ver [README.md](README.md#cómo-se-generan-los-artefactos)). El script ya comprueba la firma, que no sea la clave de debug y que la versión del APK coincida con `pubspec.yaml`.
2. Confirmar que `API_BASE_URL` de la tabla es la de `fit_track_360/env/prod.json` (la API en AWS, ver [`docs/despliegue.md`](../despliegue.md)). El script avisa si la URL es un marcador o una red local.
3. Compartir el APK por un canal privado del equipo (USB, Drive del equipo o Classroom) junto con su SHA-256.

### Instalación en un dispositivo limpio

«Limpio» = un teléfono que nunca tuvo FitTrack360 (o restablecido de fábrica), para comprobar que el APK se instala y arranca solo, sin datos ni sesiones previas.

1. **Comprobar el hash** antes de instalar. En la computadora:

   ```bash
   shasum -a 256 fittrack360-<versión>.apk     # macOS / Linux
   certutil -hashfile fittrack360-<versión>.apk SHA256   # Windows
   ```

   O, ya copiado en el teléfono: `adb shell sha256sum /sdcard/Download/fittrack360-<versión>.apk`. El valor debe ser **idéntico** al de [artefactos.md](artefactos.md). Si no coincide, no se instala.
2. **Comprobar la firma** (opcional, recomendado): `apksigner verify --print-certs fittrack360-<versión>.apk` debe mostrar el mismo SHA-256 de certificado de la tabla.
3. **Instalar**:
   - Por cable: `adb install fittrack360-<versión>.apk`.
   - Sin cable: copiar el APK a *Descargas*, abrirlo desde *Archivos*, permitir **Instalar apps desconocidas** solo para esa app cuando Android lo pida, e instalar. Al terminar, volver a desactivar ese permiso.
4. **Comprobar la versión** en el teléfono: *Ajustes → Apps → FitTrack360 → Detalles de la app* muestra «versión 1.0.0». Por cable: `adb shell dumpsys package com.example.fit_track_360 | grep -E "versionName|versionCode"` debe mostrar `versionName=1.0.0` y `versionCode` igual al build.
5. **Prueba de humo** (2 min): la app abre en «Inicia sesión», se puede crear cuenta o iniciar sesión, Inicio carga el resumen, y al activar el modo avión aparece el aviso «Sin conexión» con «Reintentar».
6. **Registrar** la instalación en la tabla de abajo (y su captura en `capturas/evidencia/`).

### Registro de instalaciones

| Fecha | Dispositivo (Android) | Versión | SHA-256 del APK verificado | Resultado | Responsable |
| --- | --- | --- | --- | --- | --- |
| 3 dic 2026 | Emulador Pixel (API 36), arranque `-read-only` sin FitTrack360 previo | 1.0.0 (2) | Sí, contra `SHA256SUMS` de la corrida de prueba | Instala y abre en «Inicia sesión»; `dumpsys` confirma `versionName=1.0.0`, `versionCode=2`. Sin API real (URL marcador), no se probó el inicio de sesión. Captura: [`capturas/evidencia/release-1.0.0+2-emulador-api36.png`](capturas/evidencia/release-1.0.0+2-emulador-api36.png) | Equipo (prueba del script, REL-01) |
| _pendiente_ | Teléfono físico restablecido | 1.0.0 (2) | | | |

La fila del teléfono físico se llena con la build final (API HTTPS real) antes de la defensa: es la evidencia que pide el enunciado.

### Actualizaciones

Una versión nueva se instala encima solo si está **firmada con la misma clave** y su `versionCode` es **mayor**. Por eso el build nunca se reutiliza ([versionamiento](../planeacion/versionamiento.md)). Una build de debug (otra firma) no se puede instalar encima de la release: hay que desinstalarla antes, y eso borra la sesión guardada.

## B. Firebase App Distribution (alternativa documentada)

El proyecto ya usa Firebase (`fittrack360-98c44`), así que App Distribution no requiere servicios nuevos. **No se configuró** porque crear grupos de testers y enviar invitaciones lo debe hacer quien administra el proyecto de Firebase.

1. Firebase Console → **App Distribution** → elegir la app Android `com.example.fit_track_360` → *Get started*.
2. Crear el grupo de testers `equipo-fittrack360` (integrantes y docente) en *Testers & Groups*.
3. Subir el **APK** (el AAB solo se acepta si el proyecto está vinculado a Google Play) desde la consola, o con la CLI:

   ```bash
   firebase appdistribution:distribute ../fittrack360-release/1.0.0+2/fittrack360-1.0.0+2.apk \
     --app <mobilesdk_app_id de google-services.json> \
     --groups equipo-fittrack360 \
     --release-notes "FitTrack360 1.0.0 (build 2). SHA-256: <hash de artefactos.md>"
   ```

4. Cada tester recibe un correo, acepta la invitación, instala la app **Firebase App Tester** y desde ahí instala FitTrack360. App Distribution conserva el historial de versiones y quién instaló cada una.
5. Registrar la versión y el hash en la tabla de instalaciones como en la vía A.

Ventajas frente a la vía A: invitaciones por correo, avisos de versión nueva y registro de instalaciones. Desventaja: los testers necesitan una cuenta de Google y la app App Tester.
