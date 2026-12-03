# Capturas de la ficha

| Carpeta | Contenido |
| --- | --- |
| `originales/` | Capturas sin editar del emulador Android (1080×2400), la fuente de todo lo demás. |
| `play/` | Capturas de la ficha (1080×1920, 9:16) con título; las genera `scripts/store-assets.py`. |
| `evidencia/` | Evidencia de instalación de los artefactos de release ([interna.md](../interna.md#registro-de-instalaciones)). |

## Cómo se tomaron (3 dic 2026)

- **App:** commit de la rama `release/rel01-v1-distribucion` (base `main` en `84f9577`), build de debug **sin** la cinta «DEBUG» (`debugShowCheckedModeBanner: false` aplicado solo en local y revertido antes de commitear).
- **Dispositivo:** emulador Android `Flutter_Pixel_API36` (1080×2400, 420 dpi) arrancado con `-read-only` para no tocar el AVD del equipo, con la barra de estado en modo demo (9:41, batería llena, Wi-Fi, sin notificaciones):

  ```bash
  adb shell settings put global sysui_demo_allowed 1
  adb shell am broadcast -a com.android.systemui.demo -e command enter
  adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0941
  adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false
  adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false
  adb exec-out screencap -p > originales/01-inicio.png
  ```

- **Backend:** API de `main` en un puerto propio con un Postgres temporal (catálogo de 1,324 ejercicios del seed) y el **emulador local de Firebase Authentication** (`firebase emulators:start --only auth`), para no crear cuentas en el proyecto real de Firebase. La app se apuntó a ese emulador solo en local (`useAuthEmulator`), sin commitear.
- **Datos:** cuenta ficticia «Mariana López» (`mariana@fittrack360.invalid`, dominio reservado que no existe) con 2 rutinas, 10 sesiones en 3 semanas, 3 comidas del día, 6 mediciones semanales y 3 avisos. **No hay datos personales reales** en ninguna captura.
- Todo lo temporal (contenedor, API, emulador de Auth, emulador Android) se borró al terminar.

## Regenerar las capturas de la ficha

```bash
python3 -m pip install Pillow   # una vez
python3 scripts/store-assets.py
```

El script usa Roboto (la tipografía de la app en Android, tomada del SDK de Flutter) y los colores del design system. Para cambiar el orden o los títulos, edita `CAPTIONS` en el script; para cambiar una pantalla, reemplaza su archivo en `originales/` con el mismo nombre.
