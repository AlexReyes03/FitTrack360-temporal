# Artefactos de release — FitTrack360 1.0.0+2

> **Archivo generado** por `node scripts/release-android.mjs` (REL-01, #343). No lo edites a mano: vuelve a correr el script. Cómo se usa: [README.md](README.md#cómo-se-generan-los-artefactos).

## Build

| Campo | Valor |
| --- | --- |
| Versión (SemVer + build) | `1.0.0+2` |
| `versionName` / `versionCode` (APK) | `1.0.0` / `2` |
| Paquete (`applicationId`) | `com.example.fit_track_360` · Google Play no acepta paquetes `com.example`: cambiarlo antes de subir el AAB (ver [privada.md](privada.md#1-antes-de-la-primera-subida)) |
| `minSdk` / `targetSdk` | 24 / 36 |
| Commit | `b6824d2d1788d88294427edd7d5acb583be8fe3b` (`main`, tras #357; árbol limpio) |
| Fecha de la build | 3 dic 2026, 4:54 p.m. (hora del centro de México) |
| Flutter / Dart | 3.47.7 / 3.13.5 |
| `API_BASE_URL` | `https://184-196-120-221.sslip.io` |
| Ofuscación | `--obfuscate --split-debug-info` (símbolos en `simbolos/` junto a los artefactos, fuera del repo) |
| Carpeta de salida | `../fittrack360-release/1.0.0+2/` (fuera del repo) |

## Artefactos y SHA-256

| Artefacto | Archivo | Tamaño | SHA-256 |
| --- | --- | --- | --- |
| AAB (Google Play) | `fittrack360-1.0.0+2.aab` | 57.0 MB (59,782,300 bytes) | `a80bc5acf15f5f1b5a1d5ec4c86013c3f65ffa4f42c63d191bb2722b8480208c` |
| APK universal (instalación directa) | `fittrack360-1.0.0+2.apk` | 58.2 MB (61,034,473 bytes) | `308f748f424029f63983e9986e93c8bc942d5d3f78f607a5cabb96847d8bd574` |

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
- `android.permission.WAKE_LOCK`
- `com.example.fit_track_360.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`
- `com.google.android.c2dm.permission.RECEIVE`
- `com.google.android.providers.gsf.permission.READ_GSERVICES`
