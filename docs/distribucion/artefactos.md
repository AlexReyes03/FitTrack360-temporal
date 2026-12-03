# Artefactos de release — FitTrack360 1.0.0+2

> **Archivo generado** por `node scripts/release-android.mjs` (REL-01, #343). No lo edites a mano: vuelve a correr el script. Cómo se usa: [README.md](README.md#cómo-se-generan-los-artefactos).

## Build

| Campo | Valor |
| --- | --- |
| Versión (SemVer + build) | `1.0.0+2` |
| `versionName` / `versionCode` (APK) | `1.0.0` / `2` |
| Paquete (`applicationId`) | `com.example.fit_track_360` · Google Play no acepta paquetes `com.example`: cambiarlo antes de subir el AAB (ver [privada.md](privada.md#1-antes-de-la-primera-subida)) |
| `minSdk` / `targetSdk` | 24 / 36 |
| Commit | `c31eff9162f9ba37240aad028df8427287c1b75d` (rama `release/rel01-v1-distribucion`) |
| Fecha de la build | 3 dic 2026, 3:05 p.m. (hora del centro de México) |
| Flutter / Dart | 3.47.7 / 3.13.5 |
| `API_BASE_URL` | `https://api.fittrack360.invalid` · **marcador de prueba, no apto para distribuir**: el destino en la nube aún no está decidido (ver `docs/estado.md`). Antes de entregar, vuelve a correr el script con la URL HTTPS real. |
| Ofuscación | `--obfuscate --split-debug-info` (símbolos en `simbolos/` junto a los artefactos, fuera del repo) |
| Carpeta de salida | `../fittrack360-release/1.0.0+2/` (fuera del repo) |

## Artefactos y SHA-256

| Artefacto | Archivo | Tamaño | SHA-256 |
| --- | --- | --- | --- |
| AAB (Google Play) | `fittrack360-1.0.0+2.aab` | 56.8 MB (59,552,698 bytes) | `d33e93d6d4cca520d7daa77a84eac6822ab89502d659934cb3bebb5667330eb2` |
| APK universal (instalación directa) | `fittrack360-1.0.0+2.apk` | 58.0 MB (60,819,809 bytes) | `f274b24f63449b0b342b463d61b701d3580713c58cb59ea5c5b2a622d956e316` |

Comprobar un archivo descargado (debe imprimir el mismo hash):

```bash
shasum -a 256 fittrack360-1.0.0+2.apk
# o, en la carpeta de salida:
shasum -a 256 -c SHA256SUMS
```

## Certificado de firma (upload key)

| Campo | Valor |
| --- | --- |
| Titular (DN) | `CN=FitTrack360, OU=Desarrollo Movil, O=UTEZ, L=Emiliano Zapata, ST=Morelos, C=MX` |
| SHA-256 | `88:26:3E:4A:20:A1:A7:90:10:70:12:EC:3E:9D:19:77:1D:0A:C4:A2:36:11:F0:DB:F6:3A:63:23:F4:91:CA:BC` |
| SHA-1 | `E6:FF:80:43:9C:66:05:7B:6E:84:21:C2:80:2D:00:68:85:49:86:1D` |
| Esquemas del APK (`apksigner`) | v1: no · v2: sí · v3: no |
| AAB (`jarsigner -verify` + `keytool -printcert`) | Verificado; mismo certificado que el APK |

Las huellas son públicas (van dentro de cada APK). Sirven para registrar la app en Firebase (Google Sign-In) y para comprobar que una instalación viene de este equipo. El keystore y sus contraseñas **no** están en el repositorio.

## Permisos del manifiesto fusionado (APK release)

Leídos del APK con `aapt2 dump badging`; deben coincidir con `docs/permisos.md` y con [seguridad-datos.md](seguridad-datos.md).

- `android.permission.ACCESS_COARSE_LOCATION`
- `android.permission.ACCESS_NETWORK_STATE`
- `android.permission.ACTIVITY_RECOGNITION`
- `android.permission.CAMERA`
- `android.permission.INTERNET`
- `android.permission.POST_NOTIFICATIONS`
- `android.permission.RECEIVE_BOOT_COMPLETED`
- `android.permission.USE_BIOMETRIC`
- `android.permission.USE_FINGERPRINT`
- `android.permission.VIBRATE`
- `android.permission.WAKE_LOCK`
- `com.example.fit_track_360.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`
- `com.google.android.c2dm.permission.RECEIVE`
- `com.google.android.providers.gsf.permission.READ_GSERVICES`
