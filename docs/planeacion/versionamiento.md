# Estrategia de versionamiento — FitTrack360

Complementa la sección [Versionamiento](contexto-carpeta.md#versionamiento) (flujo de ramas, PR y commits) con las reglas de **versión de la app** y de **liberación**. Se agregó en REL-01 (#343) para la entrega 1.0.0 (hito H7).

## 1. Versión de la app: SemVer + número de build

La versión vive en un solo lugar, `fit_track_360/pubspec.yaml`:

```yaml
version: 1.0.0+2
#        │ │ │ └─ build: versionCode (Android) y CFBundleVersion (iOS)
#        │ │ └─── PATCH
#        │ └───── MINOR
#        └─────── MAJOR → MAJOR.MINOR.PATCH = versionName / CFBundleShortVersionString
```

| Parte | Cuándo sube | Ejemplos en FitTrack360 |
| --- | --- | --- |
| **MAJOR** | Cambio que obliga a actualizar o rompe la compatibilidad con el API publicado o con los datos guardados (nuevo prefijo `/api/v2`, migración de sesión que cierra la sesión de todos). | `2.0.0` |
| **MINOR** | Función nueva compatible (una capacidad optativa, una pantalla, un campo opcional). | `1.1.0`: Sign in with Apple |
| **PATCH** | Corrección sin función nueva (bug, copy, accesibilidad, dependencias). | `1.0.1` |
| **Build** | **Cada artefacto que sale del equipo** (APK interno, AAB a Play, IPA a TestFlight), aunque la versión SemVer no cambie. Es un entero que **solo crece y nunca se reutiliza**, ni siquiera si la tienda rechazó el build anterior. | `1.0.0+2` → `1.0.0+3` (recompilar con otra URL del API) |

- Antes de 1.0.0 la app estuvo en `0.1.0+1` (desarrollo, sin artefactos distribuidos). **1.0.0 es la primera versión de entrega**; su build es `2` para que sea mayor que el de desarrollo.
- Android exige `versionCode` creciente para instalar encima y Play rechaza uno repetido; iOS exige `CFBundleVersion` creciente por versión. Un solo contador para ambas plataformas evita confusiones.
- El API (`fit_track_api`) versiona su contrato con el prefijo `/api/v1`; un cambio incompatible del contrato es un MAJOR de la app y un `/api/v2` del API.
- Una versión preliminar se marca con sufijo SemVer en la etiqueta, no en `pubspec.yaml` (p. ej. `v1.1.0-rc.1`).

## 2. Ramas de liberación

Además de `feat/`, `fix/`, `docs/` y `chore/`, se usa **`release/<issue>-<descripción>`** para el PR que sube la versión, actualiza `CHANGELOG.md` y el expediente de `docs/distribucion/`. Sigue el mismo flujo: PR a `main`, revisión de al menos un par, *Squash and merge*.

## 3. Cómo se libera una versión

1. PR `release/...` con: versión nueva en `pubspec.yaml`, sección nueva en [`CHANGELOG.md`](../../CHANGELOG.md) y documentos de `docs/distribucion/` al día.
2. Tras fusionar, sobre el commit de `main`, quien tiene la upload key corre:

   ```bash
   node scripts/release-android.mjs          # o: pnpm release:android
   ```

   El script construye AAB y APK firmados, verifica la firma, calcula SHA-256 y regenera `docs/distribucion/artefactos.md` con el commit usado. Ese archivo se sube en un PR `docs/...` corto.
3. Se crea la **etiqueta anotada** sobre el commit de `main` que se compiló y se publica (una etiqueta no es un push a `main`, así que Husky la permite):

   ```bash
   git tag -a v1.0.0 <commit-de-main> -m "FitTrack360 1.0.0 (build 2)"
   git push origin v1.0.0
   ```

4. Opcional: un *GitHub Release* desde la etiqueta con las notas del CHANGELOG y los SHA-256. Los binarios no se adjuntan mientras el repo sea público: se distribuyen por los canales de [`docs/distribucion/`](../distribucion/README.md).

## 4. Qué nunca se versiona

`android/key.properties`, el keystore (`*.jks`, `*.keystore`), `fit_track_360/env/*.json` salvo los `*.example.json`, `fit_track_api/.env` y los artefactos (`*.aab`, `*.apk`, `*.ipa`, símbolos de `--split-debug-info`). Los artefactos se guardan fuera del repo en `../fittrack360-release/<versión>/`.
