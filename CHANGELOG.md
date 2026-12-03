# Changelog

Cambios relevantes de la app FitTrack360 por versión. Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/); versiones según [SemVer + build](docs/planeacion/versionamiento.md).

## [1.0.0] (build 2) — 2026-12-03

Primera versión de entrega (hito H7). Artefactos, hashes y certificado: [`docs/distribucion/artefactos.md`](docs/distribucion/artefactos.md).

### Funciones

- **Cuenta (F1):** registro con aviso de privacidad y verificación de correo, inicio de sesión con correo o Google, restauración de sesión, recuperación de contraseña y cierre de sesión con Firebase Authentication.
- **Entrenamientos:** historial de sesiones con series, registro de sesiones pasadas, rutinas y entrenamiento en curso con cronómetro y descanso entre series.
- **Alimentación:** comidas del día con calorías y macronutrientes, búsqueda de alimentos en USDA FoodData Central (proxy del API) o captura manual, metas diarias.
- **Progreso:** mediciones de peso, grasa corporal y cintura con gráficas de 7, 30 y 90 días y un año; fotos de progreso.
- **Catálogo de ejercicios:** 1,324 ejercicios con imagen, filtros y pasos.
- **Inicio:** resumen del día, accesos rápidos y pasos del día.
- **Perfil:** metas, unidades kg/lb y km/mi, recordatorio diario, desbloqueo con biometría, aviso de privacidad, exportar datos y eliminar la cuenta.
- **Avisos:** bandeja de notificaciones (recordatorios, inicio de sesión nuevo, avisos generales) y push con Firebase Cloud Messaging.

### Capacidades del dispositivo

- P1 cámara o galería (foto reducida, sin EXIF en el servidor), P2 ubicación aproximada en primer plano, P3 notificaciones.
- Optativas: O1 biometría, O5 pasos del día, O10 compartir la exportación de datos.

### Seguridad y privacidad

- Sesión en almacenamiento seguro, tráfico solo HTTPS en release, sin copias de seguridad de datos de la app, reglas de acceso por dueño (404 ante recursos ajenos), limitación de peticiones, logs sin datos personales.
- Release firmada con upload key, ofuscada (`--obfuscate --split-debug-info`) y con el manifiesto fusionado revisado.

### Distribución

- Expediente de los tres modos en [`docs/distribucion/`](docs/distribucion/README.md): APK interno con hash, procedimiento de pruebas de Google Play, ficha pública, clasificación de contenido, Seguridad de los datos y política de privacidad; iOS y AppGallery documentados.

## [0.1.0] (build 1)

Versión de desarrollo; no se distribuyó.

[1.0.0]: https://github.com/AlexReyes03/FitTrack360-temporal/releases/tag/v1.0.0
