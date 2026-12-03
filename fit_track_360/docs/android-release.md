# Build de release de Android

Cómo firmar y generar el AAB de FitTrack360 para Play Store (AUD-13, issue #273).

## Qué cambió y por qué

| Tema | Decisión |
| --- | --- |
| Firma | `release` se firma con la clave de subida (upload key) leída de `android/key.properties`. Ese archivo y los `.jks`/`.keystore` están en `.gitignore`. |
| Sin `key.properties` | La build release **falla** con un mensaje claro en vez de firmarse en silencio con la clave de debug (Play rechaza ese AAB y el error se notaría tarde). Para pruebas locales o CI se puede pedir la firma de debug de forma explícita (ver abajo). |
| `allowBackup` | `android:allowBackup="false"` y `android:fullBackupContent="false"`: los tokens de sesión y los datos locales no entran en las copias de seguridad (Android ≤ 11). |
| `dataExtractionRules` | En Android 12+ `allowBackup="false"` ya no bloquea la transferencia dispositivo a dispositivo. `res/xml/data_extraction_rules.xml` excluye todos los dominios de la copia en la nube y de la transferencia. Al migrar de teléfono el usuario vuelve a iniciar sesión, que es lo esperado para una app con datos de salud. |
| `INTERNET` | Declarado en el manifest principal. Antes solo estaba en el de debug y en release llegaba de rebote por los plugins. |

## 1. Crear el keystore (una sola vez)

Lo genera quien publica la app. `keytool` viene con el JDK (Android Studio trae uno en `"/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"`).

```bash
mkdir -p ~/keys
keytool -genkeypair -v \
  -keystore ~/keys/fittrack360-upload.jks \
  -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

`keytool` pide las contraseñas y los datos del certificado. Guarda el `.jks` y las contraseñas en un gestor de contraseñas: si se pierden, hay que pedir a Google un reseteo de la upload key.

**El keystore va fuera del repo** (por ejemplo `~/keys/`). Nunca lo pegues dentro de `fit_track_360/`, aunque `.gitignore` lo excluya.

## 2. Crear `android/key.properties`

```bash
cd fit_track_360/android
cp key.properties.example key.properties
```

Rellena `storePassword`, `keyPassword`, `keyAlias` (`upload`) y `storeFile` con la ruta absoluta al `.jks` (una ruta relativa se resuelve desde `android/app/`). Comprueba que git no lo ve:

```bash
git status --short android/   # key.properties no debe aparecer
```

## 3. Construir el AAB

```bash
cd fit_track_360
flutter build appbundle --release --dart-define-from-file=env/<entorno>.json
```

Salida: `build/app/outputs/bundle/release/app-release.aab`. Para comprobar con qué clave se firmó:

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

El certificado debe ser el tuyo (`CN=...` que pusiste), no `CN=Android Debug`.

## 4. Build de entrega con hashes (script)

Para una entrega usa el script de la raíz, que además verifica la firma, calcula SHA-256 y actualiza `docs/distribucion/artefactos.md`:

```bash
cp fit_track_360/env/release.example.json fit_track_360/env/release.json   # URL HTTPS real del API
node scripts/release-android.mjs
```

Detalle en [`docs/distribucion/README.md`](../../docs/distribucion/README.md#cómo-se-generan-los-artefactos).

## Release sin keystore (solo pruebas)

Sin `key.properties`, `flutter build apk|appbundle --release` y `flutter run --release` fallan en `:app:checkReleaseSigning`. Para probar el modo release en local o en CI, pídelo explícitamente:

```bash
flutter build appbundle --release --android-project-arg=ft360.allowDebugSigning=true
# o
FT360_ALLOW_DEBUG_SIGNING=true flutter run --release
```

Ese artefacto va firmado con la clave de debug y **no sirve para Play Store**. Las builds `debug` y `profile` no cambian.
