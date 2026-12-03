# Distribución — FitTrack360 1.0.0

Expediente del hito **H7** (enunciado, sección 6): AAB y APK firmados con SemVer + build y los tres modos de distribución. Issue: REL-01 (#343).

## Resumen

| Requisito del enunciado | Estado | Documento |
| --- | --- | --- |
| AAB y APK de release **firmados**, SemVer + build, keystore y contraseñas fuera del repo | `1.0.0+2`, firmados con la upload key; SHA-256 y certificado registrados | [artefactos.md](artefactos.md) |
| **Interna:** APK en dispositivo limpio con hash y versión registrados, o Firebase App Distribution | Procedimiento, registro de instalaciones (emulador limpio hecho; teléfono físico pendiente con la build final) y App Distribution documentado | [interna.md](interna.md) |
| **Privada:** pista interna o cerrada de Google Play, o procedimiento documentado | Sin cuenta de Play: procedimiento completo (paquete, firma de Play, acceso para revisión, prueba interna y cerrada) | [privada.md](privada.md) |
| **Pública:** ficha, descripción, ícono, capturas, clasificación, Seguridad de los datos y URL de privacidad | Expediente listo para enviar | [ficha-play.md](ficha-play.md) · [clasificacion-contenido.md](clasificacion-contenido.md) · [seguridad-datos.md](seguridad-datos.md) · [politica-privacidad.md](politica-privacidad.md) |
| **iOS y AppGallery** documentados | Requisitos, bloqueos y procedimiento | [ios.md](ios.md) · [appgallery.md](appgallery.md) |
| Versionamiento | SemVer + build, ramas `release/`, etiqueta `v1.0.0`, CHANGELOG | [versionamiento](../planeacion/versionamiento.md) · [CHANGELOG](../../CHANGELOG.md) |

## Contenido de la carpeta

| Ruta | Qué es |
| --- | --- |
| `artefactos.md` | **Generado** por el script: versión, commit, SHA-256, certificado y permisos del APK. |
| `interna.md`, `privada.md` | Modos interno y privado. |
| `ficha-play.md`, `clasificacion-contenido.md`, `seguridad-datos.md`, `politica-privacidad.md` | Modo público (Google Play). |
| `ios.md`, `appgallery.md` | Otras tiendas. |
| `graficos/` | Ícono 512×512 y gráfico de funciones 1024×500. |
| `capturas/` | Capturas originales, capturas de la ficha y evidencia de instalación ([cómo se tomaron](capturas/README.md)). |
| `sitio/` | Política de privacidad y página de eliminación de cuenta en HTML, para GitHub Pages. |

## Cómo se generan los artefactos

La URL del API sale de una sola fuente: `fit_track_360/env/prod.json`, la de la nube (NUBE-01, [`docs/despliegue.md`](../despliegue.md#7-app-de-release)). Está versionada porque la URL es pública, y el script rechaza un entorno versionado con claves que no sean `API_BASE_URL`/`apiBaseUrl`. Otro archivo solo con `--env <archivo>`.

Requisitos: `fit_track_360/android/key.properties` apuntando a la upload key (guía en [`fit_track_360/docs/android-release.md`](../../fit_track_360/docs/android-release.md)), Flutter 3.47.7 (por `mise` si está instalado), JDK y Android SDK build-tools.

```bash
node scripts/release-android.mjs   # o: pnpm release:android
```

El script (`scripts/release-android.mjs`, con pruebas en `scripts/__tests__/release-android.test.mjs`):

1. Comprueba que `key.properties` exista y **no** esté versionado, que la versión de `pubspec.yaml` sea `X.Y.Z+N` y que `API_BASE_URL` use `https` (la release no admite texto plano). Toma el client ID web de Google de `google-services.json`.
2. Ejecuta `flutter build appbundle` y `flutter build apk` en modo release con `--obfuscate --split-debug-info` y `--dart-define-from-file`.
3. Copia `fittrack360-<versión>.aab`, `.apk`, `mapping.txt` y los símbolos a `../fittrack360-release/<versión>/`, **fuera del repo**.
4. Verifica el APK con `apksigner` (firma v2/v3 válida y que no sea la clave de debug) y el AAB con `jarsigner` y `keytool`; exige que ambos tengan el mismo certificado y que el APK diga la misma versión que `pubspec.yaml` (`aapt2 dump badging`).
5. Calcula SHA-256, escribe `SHA256SUMS` y regenera [artefactos.md](artefactos.md) con el commit, la fecha, Flutter, la URL del API, el certificado y los permisos del manifiesto fusionado.

**Reproducibilidad:** dos corridas sobre el mismo código de la app (3 dic 2026, una antes y otra después de commitear los documentos) dieron los mismos SHA-256 para el AAB y el APK; cambiar solo documentación no cambia los artefactos.

Para entregar: correrlo **sobre el commit de `main`** que se va a etiquetar, con el árbol limpio, y subir `artefactos.md` en un PR corto. La tabla se regenera así en cada entrega; su fila «Commit» dice de qué commit de `main` salieron los artefactos.

## Ícono y nombre de la app

El ícono **no** es el de Flutter por defecto: desde #95 la app usa el emblema de marca (mancuerna dentro de anillos plateados sobre `bg.deep #07080C`), coherente con el design system Liquid Glass oscuro con acento blanco/plata. Los íconos de Android (incluido el adaptativo) e iOS se generan de forma reproducible con `flutter_launcher_icons` desde `fit_track_360/assets/brand/` (configuración en `pubspec.yaml`):

```bash
cd fit_track_360 && dart run flutter_launcher_icons
```

El ícono de la tienda (`graficos/icono-512.png`) sale del mismo arte con `python3 scripts/store-assets.py`. El nombre visible es **FitTrack360** en Android (`android:label`) e iOS (`CFBundleDisplayName`).

## Pendientes humanos

Cosas que este PR no puede hacer porque requieren cuentas, decisiones o credenciales del equipo:

- [ ] **API en la nube con HTTPS** (blocker «Destino en la nube» de `docs/estado.md`). Sin él, la build de release no puede iniciar sesión. Después, volver a correr el script con la URL real.
- [ ] Correr `node scripts/release-android.mjs` sobre `main` tras fusionar, subir `artefactos.md` y crear la etiqueta `v1.0.0`.
- [ ] Instalar el APK final en un **teléfono físico limpio** y llenar su fila en [interna.md](interna.md#registro-de-instalaciones).
- [ ] Elegir el **paquete definitivo** (`mx.edu.utez.fittrack360` propuesto) y registrarlo en Firebase antes de cualquier subida a una tienda ([privada.md](privada.md#1-antes-de-la-primera-subida)).
- [ ] **Correo de contacto** del equipo para la ficha y las páginas de `sitio/`.
- [ ] Activar **GitHub Pages** (`main` → `/docs`) para publicar la política ([politica-privacidad.md](politica-privacidad.md)).
- [ ] Aviso de privacidad v3 en el API con ubicación aproximada y token de notificaciones ([seguridad-datos.md](seguridad-datos.md#coherencia-con-los-demás-documentos)).
- [ ] Si se publica en iOS: Sign in with Apple u ocultar Google en iOS ([ios.md](ios.md)).
