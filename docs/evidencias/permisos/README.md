# Evidencia de permisos (H6)

Capturas de los tres estados de cada permiso, enlazadas desde la columna «Evidencia» de [`docs/permisos.md`](../../permisos.md).

## Convención de nombres

`<plataforma>-<capacidad>-<permiso>-<n>-<estado>.png`, por ejemplo `android-p2-ubicacion-3-denegado-permanente.png`. El número sigue el orden del flujo: `0` pantalla previa, `1` diálogo del sistema, `2` denegado, `3` denegado permanentemente, `4` «Abrir ajustes», `5` concedido. `iphone-` para el dispositivo físico, `simulador-` para el simulador de iOS.

## Lo que ya está (emulador Android, Pixel API 36, APK release)

- P1 cámara: pantalla previa, diálogo, denegado, denegado permanentemente, «Abrir ajustes», concedido (cámara abierta y foto guardada) y galería sin permiso.
- P2 ubicación: pantalla previa, diálogo (solo «aproximada»), denegado, denegado permanentemente, «Abrir ajustes», concedido, GPS apagado y sus ajustes, sin señal y zona manual.
- `android-manifiesto-release-aapt.txt`: permisos del manifiesto fusionado del APK de release.

El estado permanente en Android se obtuvo negando dos veces desde la app (flujo real). `pm set-permission-flags … user-fixed` deja el sistema en «negado para siempre», pero `permission_handler` lo reporta como «denegado» en la primera solicitud porque no tiene registro de una negativa previa.

## Guía para el iPhone (P1 y P2 obligatorios)

Antes de empezar:

1. Instala la app de release o de perfil en el iPhone con el API en la LAN (`--dart-define=API_BASE_URL=http://<IP de la laptop>:3000`).
2. Para repetir un estado desde cero: borra la app y vuelve a instalarla (iOS solo pregunta una vez por permiso). Para el estado «permanente» basta con negar una vez: iOS ya no vuelve a preguntar.
3. Captura con botón lateral + subir volumen. Guarda cada imagen aquí con el nombre indicado.

### Red local (primera apertura)

| Paso | Qué tocar | Qué capturar | Nombre |
| --- | --- | --- | --- |
| 1 | Abre la app recién instalada e inicia sesión. | Diálogo «… quiere buscar y conectarse a dispositivos de tu red local» con el texto en español. | `iphone-red-local-1-dialogo-sistema.png` |
| 2 | Toca «No permitir». Desliza para refrescar Inicio. | Aviso «No se pudo conectar…» con «Reintentar». | `iphone-red-local-2-denegado.png` |
| 3 | Ajustes → FitTrack360 → activa «Red local». Vuelve a la app y desliza. | Inicio con datos. | `iphone-red-local-3-concedido.png` |

### P1 cámara (Inicio → «Foto de progreso» → «Agregar foto» → «Cámara»)

| Paso | Qué tocar | Qué capturar | Nombre |
| --- | --- | --- | --- |
| 1 | «Cámara». | Pantalla previa «¿Usar la cámara?». | `iphone-p1-camara-0-pantalla-previa.png` |
| 2 | «Continuar». | Diálogo del sistema con el texto de `NSCameraUsageDescription`. | `iphone-p1-camara-1-dialogo-sistema.png` |
| 3 | «No permitir». | Aviso «Permiso de cámara denegado». En iOS ya es el estado permanente: debe decir «El sistema ya no pregunta…» con «Abrir ajustes» y «Elegir de la galería». | `iphone-p1-camara-3-denegado-permanente.png` |
| 4 | «Abrir ajustes». | Ajustes de FitTrack360 con el interruptor Cámara. | `iphone-p1-camara-4-abrir-ajustes.png` |
| 5 | Activa Cámara, vuelve a la app y repite «Agregar foto» → «Cámara». Toma la foto. | Cámara abierta y luego «Foto guardada». | `iphone-p1-camara-5-concedido.png` |
| 6 | «Agregar otra foto» → «Galería». | Selector de fotos del sistema (sin diálogo de permiso). | `iphone-p1-galeria-selector.png` |

El estado «denegado sin permanente» no existe en iOS para la cámara: tras la primera negativa el sistema ya no pregunta. Anótalo así en el reporte de pruebas.

### P2 ubicación (Entrenamientos → «Iniciar entrenamiento» → elige un ejercicio → baja a «Ubicación de entrenamiento»)

| Paso | Qué tocar | Qué capturar | Nombre |
| --- | --- | --- | --- |
| 1 | «Usar ubicación actual». | Pantalla previa «¿Usar tu ubicación?». | `iphone-p2-ubicacion-0-pantalla-previa.png` |
| 2 | «Continuar». | Diálogo del sistema con el texto de `NSLocationWhenInUseUsageDescription`. | `iphone-p2-ubicacion-1-dialogo-sistema.png` |
| 3 | «No permitir». | Aviso «Permiso de ubicación denegado» con «Abrir ajustes» y «Escribir la zona» (permanente en iOS). | `iphone-p2-ubicacion-3-denegado-permanente.png` |
| 4 | «Abrir ajustes» → Ubicación → «Al usar la app» y desactiva «Ubicación exacta». Vuelve. | Ajustes con la ubicación aproximada. | `iphone-p2-ubicacion-4-abrir-ajustes.png` |
| 5 | «Usar ubicación actual». | «Ubicación aproximada: …» y «Quitar ubicación». | `iphone-p2-ubicacion-5-concedido.png` |
| 6 | Centro de control no basta: Ajustes → Privacidad y seguridad → Localización → apaga. Vuelve y toca «Usar ubicación actual». | Aviso «Ubicación apagada» con «Activar ubicación». Vuelve a encender la localización al terminar. | `iphone-p2-gps-apagado.png` |
| 7 | «Escribir la zona» y escribe «Gimnasio Norte». | Zona manual escrita. | `iphone-p2-alternativa-zona-manual.png` |

Al terminar, cambia en `docs/permisos.md` la celda de P1 y P2 a «Físico: ✓» y enlaza estas capturas.

### Opcional en el iPhone (P3, O1, O5)

- P3: Perfil → «Recordatorio diario» → pantalla previa «¿Permitir notificaciones?» → «Continuar» → «No permitir». Captura el interruptor «Activo solo dentro de la app» con «Abrir ajustes» (`iphone-p3-*.png`). Después de las 20:00, abre la app: Inicio muestra «Recordatorio diario».
- O1: Perfil → «Confirmar con biometría» → pantalla previa → Face ID. Si niegas Face ID, la fila queda «No disponible» con «Abrir ajustes».
- O5: Inicio → «Mostrar mis pasos» → diálogo de Movimiento y actividad física.
