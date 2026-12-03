# iOS — App Store y TestFlight (documentado)

> El enunciado pide **documentar** iOS (sección 6). El plan maestro (1.7) fija que no se exige IPA. No se creó cuenta ni se subió nada. La app ya corre en iPhone físico y en el simulador con la misma base de código; aquí está lo necesario para publicarla.

## Estado del proyecto iOS

| Elemento | Valor actual | Para publicar |
| --- | --- | --- |
| Bundle ID | `com.example.fitTrack360` | Cambiar a uno propio (p. ej. `mx.edu.utez.fittrack360`), registrarlo en Apple Developer y agregar la app iOS en Firebase con ese ID (nuevo `GoogleService-Info.plist`). |
| Nombre visible | `FitTrack360` (`CFBundleDisplayName`) | Listo |
| Versión / build | `$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)` → `1.0.0` / `2` desde `pubspec.yaml` | Listo; mismo esquema que Android ([versionamiento](../planeacion/versionamiento.md)) |
| iOS mínimo | 15.0 | Listo |
| Ícono | `AppIcon.appiconset` generado con `flutter_launcher_icons` desde `assets/brand/icon-ios.png` (1024×1024 sin alfa) | Listo |
| Textos de propósito (`Info.plist`) | Cámara, fotos, ubicación en uso, movimiento y Face ID, en español y específicos | Listo (los revisa #344) |
| Equipo de firma | `DEVELOPMENT_TEAM` local de quien compila (no se versiona) | Usar el equipo de la cuenta de pago |

## Requisitos de Apple que afectan a FitTrack360

| Requisito | Situación | Acción |
| --- | --- | --- |
| **Apple Developer Program** | Sin cuenta | 99 USD al año. La cuenta gratuita solo instala en dispositivos propios y no da acceso a TestFlight. |
| **Guía 4.8 · Inicio de sesión con terceros** | La app ofrece «Continuar con Google» | Apple exige ofrecer además **Sign in with Apple** (u otro servicio equivalente que limite los datos a nombre y correo y permita ocultar el correo). Opciones: agregar Sign in with Apple con Firebase Auth (`sign_in_with_apple` + proveedor Apple en Firebase), u ocultar el botón de Google en iOS. **Bloquea la revisión** si no se resuelve. |
| **Guía 5.1.1(v) · Eliminar cuenta en la app** | Perfil → «Eliminar mi cuenta» | Cumple |
| **Privacidad (etiquetas «App Privacy»)** | — | Mismo inventario que [seguridad-datos.md](seguridad-datos.md): *Contact Info* (nombre, correo), *Health & Fitness* (salud y fitness), *User Content* (fotos, otro contenido), *Location* (aproximada), *Identifiers* (User ID, Device ID por el token de notificaciones). Todo «Linked to the user», **no** usado para rastreo, finalidad *App Functionality*. |
| **App Tracking Transparency** | No se rastrea ni hay IDFA | No se agrega `NSUserTrackingUsageDescription` (prohibido por el enunciado 4.4). |
| **Privacy manifest** (`PrivacyInfo.xcprivacy`) | Los plugins de Firebase y Flutter traen el suyo | Revisar el informe de privacidad del archivo en Xcode (*Product → Archive → Generate Privacy Report*) antes de subir. |
| **Cifrado de exportación** | Solo HTTPS del sistema | Agregar `ITSAppUsesNonExemptEncryption = NO` en `Info.plist` para que TestFlight no pregunte en cada build. |
| **Notificaciones push** | P3 local funciona; push remoto (FCM) requiere APNs | Capability *Push Notifications* + llave APNs (`.p8`) cargada en Firebase → *Cloud Messaging*. |
| **Política de privacidad** | Lista para publicar | URL de [politica-privacidad.md](politica-privacidad.md). |
| **Clasificación por edad** | — | Cuestionario de App Store Connect con las mismas respuestas que IARC ([clasificacion-contenido.md](clasificacion-contenido.md)): resultado esperado **4+**. |

## Procedimiento

### 1. Preparar

1. En [developer.apple.com](https://developer.apple.com) → *Certificates, Identifiers & Profiles* → registrar el Bundle ID con las capabilities *Push Notifications* y *Sign in with Apple*.
2. En App Store Connect → **Mis apps → +** → nueva app iOS: nombre «FitTrack360», idioma principal Español (México), Bundle ID anterior, SKU `fittrack360`.
3. En Xcode (`fit_track_360/ios/Runner.xcworkspace`) → *Signing & Capabilities*: equipo de la cuenta, firma automática.

### 2. Compilar y subir

```bash
cd fit_track_360
flutter build ipa --release --obfuscate --split-debug-info=../../fittrack360-release/1.0.0+2/simbolos-ios \
  --dart-define-from-file=env/release.json
```

Genera `build/ios/ipa/*.ipa` y el archivo `.xcarchive`. Subirlo con **Transporter** (Mac App Store) o desde Xcode → *Window → Organizer → Distribute App → App Store Connect*. Guardar el SHA-256 del `.ipa` igual que en Android (`shasum -a 256`).

### 3. TestFlight

| Tipo | Quién | Revisión | Límite |
| --- | --- | --- | --- |
| **Interno** | Miembros del equipo en App Store Connect (rol *Developer* o superior) | No | 100 personas |
| **Externo** | Cualquiera con correo o enlace público (docente, compañeros) | Sí, *Beta App Review* (normalmente < 48 h) | 10,000 personas |

1. Cuando el build termina de procesarse, en *TestFlight* completar «Qué probar» con el mismo texto de las notas de Android y la información de cumplimiento de exportación.
2. Crear el grupo interno «Equipo» y agregar a los integrantes; reciben un correo y lo instalan con la app **TestFlight**.
3. Para el docente, crear un grupo externo, enviar a *Beta App Review* con la cuenta de prueba ([privada.md](privada.md#4-acceso-a-la-app-para-la-revisión)) y compartir el enlace público.
4. Cada build de TestFlight caduca a los 90 días.

### 4. App Store (pública)

1. *Información de la app*: categoría **Salud y forma física** (secundaria: Estilo de vida), URL de privacidad, clasificación por edad.
2. *Precios y disponibilidad*: gratis, México (y los países que se elijan).
3. Versión 1.0.0: subtítulo (30 caracteres) `Gym, comidas y progreso` (23), texto promocional, la descripción de [ficha-play.md](ficha-play.md) y palabras clave (100 caracteres) `entrenamiento,gimnasio,rutinas,dieta,calorías,macros,peso,progreso,ejercicios,fitness,nutrición` (95).
4. **Capturas**: App Store exige las de iPhone de 6.9" (1320×2868 o 1290×2796). Se toman en el simulador iPhone 17 Pro Max con el mismo procedimiento de [capturas/README.md](capturas/README.md) y `xcrun simctl io booted screenshot`.
5. *Información para la revisión*: cuenta de prueba y nota sobre los permisos.
6. **Enviar para revisión** con publicación manual, para coordinarla con la defensa.
