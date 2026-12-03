# Glosario y reglas de copy — FitTrack360 (es-MX)

> **Issue:** UX-05 (#225) · **Estado:** vigente desde la fase A.
>
> **Alcance:** todo texto que ve la persona usuaria en `fit_track_360/` (pantallas, diálogos, avisos, notificaciones y errores) y los mensajes del API que pueden llegar a la app.
>
> **Relacionado:** `docs/copy/auth-strings.md` (textos oficiales de autenticación), `fit_track_360/docs/design-system.md` (componentes) y la decisión C-06 de `docs/specs/06-convenciones.md`.

Los términos se eligieron según el uso mayoritario que ya tiene la app y lo que pide #225. Cuando una pantalla no coincide con este documento, se corrige la pantalla.

## 1. Tono y estilo

| Regla | Sí | No |
| --- | --- | --- |
| Trato de **tú**, en imperativo amable. | «Ingresa tu peso», «Revisa los datos» | «Ingrese su peso», «Indique…» |
| Lenguaje sin género cuando se habla de la persona. | «Te damos la bienvenida», «Qué gusto verte de nuevo» | «Bienvenido de vuelta», «Hola, bienvenido» |
| **Mayúscula inicial** solo en la primera palabra (y nombres propios) en títulos, botones, pestañas y etiquetas. | «Agregar comida», «Nueva medición» | «Agregar Comida», «NUEVA MEDICIÓN» |
| Acentos y eñes siempre, también en mayúsculas. | «Sesión», «Contraseña», «Último» | «Sesion», «Contrasena», «Ultimo» |
| Preguntas y exclamaciones con signo de apertura. | «¿Olvidaste tu contraseña?» | «Olvidaste tu contraseña?» |
| Puntos suspensivos con el carácter `…` (U+2026). | «Guardando…» | «Guardando...» |
| Oraciones completas (mensajes, descripciones, errores) terminan en punto. Títulos, botones, etiquetas y chips no llevan punto. | «No se pudo guardar la comida.» | «No se pudo guardar la comida» |
| Placeholders cortos: un solo ejemplo que quepa completo en el campo. | «Ej. Gimnasio Norte», «Ej. En ayunas» | «Ej. Gimnasio Norte, Parque Central, …» |
| Un mensaje no pide algo que la app no permite hacer. | «Esta rutina no tiene ejercicios, así que no se puede iniciar.» | «Agrega al menos uno para iniciar.» (no hay editor de rutinas) |
| Nada de textos internos en la UI: ids, números de issue, nombres de campo, códigos de error ni texto en inglés. | «Foto de progreso guardada.» | «Foto de progreso guardada (abc123)», «(#122)», «measuredAt…» |
| Marca: **FitTrack360**, sin espacio. | | «Fit Track 360» |

## 2. Términos canónicos

| Concepto | Término canónico | Evitar | Notas |
| --- | --- | --- | --- |
| Sección y pestaña de actividad física | **Entrenamientos** | «Entrenos», «Workouts» | El título de la pantalla, los accesos y el nombre accesible de la pestaña usan el mismo término. **Excepción (QA-13, #337):** la etiqueta visible de la barra inferior dice «Entrenos» porque con 6 pestañas «Entrenamientos» no cabe; el lector de pantalla y el tooltip dicen «Entrenamientos» (`tooltip` de `GlassNavDestination`). |
| Una actividad registrada (con fecha, series y duración) | **sesión** dentro de Entrenamientos; **sesión de entrenamiento** fuera de esa sección (Inicio, Perfil, notificaciones, texto para compartir) | «entreno», «workout» | «Sesión» sola fuera de Entrenamientos se confunde con la sesión de la cuenta. |
| Empezar una sesión | **Iniciar entrenamiento** | «Iniciar sesión», «Entrenar ahora» | «Iniciar sesión» queda reservado para la cuenta. Lo usan el botón de Entrenamientos, el del detalle de rutina y el título del selector de ejercicio. **Excepción (QA-13):** la tarjeta de acceso rápido de Inicio conserva «Entrenar ahora» porque comparte renglón con «Rutinas» y «Iniciar entrenamiento» no cabe en un iPhone SE con texto al 1.3x. |
| Pantalla de registro en vivo | **Entrenamiento en curso** | «Tracker», «Sesión activa» | El acceso del Inicio se llama «Registrar entrenamiento». En espacios reducidos (chip) se abrevia «En curso». |
| Terminar la sesión en vivo | **Finalizar entrenamiento** | «Finalizar sesión», «Terminar» | |
| Plantilla de ejercicios | **rutina** | «plan», «template» | |
| Ejercicio del catálogo | **ejercicio**; el listado es el **catálogo de ejercicios** | «exercise» | Los nombres de ejercicios van en español (issue de Ejercicios). Al mostrarlos llevan inicial en mayúscula con `exerciseDisplayName` (`lib/features/exercises/presentation/exercise_display_name.dart`); el dato guardado no cambia. |
| Fila de peso × repeticiones | **serie** | «set» | Botón: «Agregar serie». |
| Repeticiones | Etiqueta: **Repeticiones**. En resúmenes compactos: «3 × 10 reps» | «Reps» como etiqueta de campo | |
| Registro de peso y medidas corporales | **medición** («Nueva medición», «Guardar medición») | «check-in», «Check-in» | La sección se llama **Progreso**. |
| Foto ligada al progreso | **foto de progreso** | «Foto progreso», «progress photo» | |
| Registro de alimentos | **comida** (desayuno, comida, cena, colación) | «meal», «ingesta» | |
| Alimento buscado o agregado a una comida | **alimento** | «food», «producto» | |
| Macronutrientes | **Proteína**, **Carbohidratos**, **Grasa**; abreviaturas solo en espacios muy reducidos: **P**, **C**, **G** | «Carbs», «Grasas», «Prot.» | Porcentaje corporal: **Grasa corporal**. |
| Energía | **kcal** («Meta de calorías» como etiqueta) | «Cal», «calorías» con número | |
| Pasos | **pasos** | «steps» | |
| Avisos de la app | **Notificaciones** (sección) y **aviso** (cada elemento) | «Alertas», «Notificación eliminada» | Tipos: «Inicio de sesión», «Contraseña», «Recordatorio» y «Aviso general» (`SYSTEM` del API y tipos desconocidos). Al deslizar: «Aviso eliminado.». |
| Cuenta | **Iniciar sesión**, **Crear cuenta**, **Cerrar sesión**, **Correo electrónico**, **Contraseña**, **Usuario**, **Nombre** | «Ingresar», «Entrar», «Salir», «Registrarse», «Correo» como etiqueta | Textos completos en `auth-strings.md`. |
| Acciones | **Agregar**, **Guardar**, **Eliminar**, **Editar**, **Cancelar**, **Reintentar**, **Compartir** | «Añadir», «Borrar», «Quitar», «Volver a intentar» | En diálogos destructivos el título es una pregunta: «¿Eliminar esta comida?», «¿Eliminar este alimento?», «¿Eliminar tu cuenta?» + «Eliminar» / «Cancelar». |
| Perfil y preferencias | **Perfil** (pantalla), **Preferencias** (bloque), **Unidades** | «Ajustes», «Settings» | |

## 3. Formatos (es-MX)

La fuente única es `AppFormat` (`fit_track_360/lib/core/format/app_format.dart`). Las conversiones kg/lb y km/mi son de `MeasurementUnits` (#240).

| Dato | Formato | Ejemplo |
| --- | --- | --- |
| Números | Coma para miles, punto decimal, hasta 1 decimal y sin ceros sobrantes. También en contadores y mensajes de validación. | `8,450`, `60`, `60.5`, `1,324 resultados`, `De 0 a 1,000 kg` |
| Negativos y diferencias | Signo menos tipográfico `−` (U+2212, `AppFormat.minus`), nunca el guion. Las diferencias llevan `+` o `−`; el cero va sin signo ni decimal (`AppFormat.signedNumber`, `MeasurementUnits.formatWeightDelta`). | `+0.4 kg`, `−7.3 lb`, `0 lb` |
| Cantidades con sustantivo | Singular solo con 1, con `AppFormat.count` (series: `AppFormat.sets`). | `1 serie`, `2 series`, `0 series` |
| Progreso hacia una meta | `actual / meta unidad` | `8,450 / 10,000 pasos` |
| Lo que falta | Nunca «Restan 0» ni negativos. | `Restan 1,700 kcal`, `Meta alcanzada`, `Excedes la meta por 250 kcal` |
| Unidades | Espacio entre número y unidad, unidad en minúsculas y sin punto. Porcentaje pegado. | `70.5 kg`, `155.4 lb`, `120 g`, `2,150 kcal`, `3.11 km`, `45 min`, `90 s`, `18%` |
| Duración | Minutos hasta 59; después horas y minutos, sin «0 min». | `45 min`, `1 h`, `1 h 5 min` |
| Etiqueta de campo con unidad | `Etiqueta (unidad)` | `Peso (kg)`, `Grasa (g)` |
| Fecha corta (año en curso o contexto que ya lo dice) | `d mmm` | `19 abr` |
| Fecha larga | `d mmm aaaa` | `19 abr 2026` |
| Fecha numérica | `dd/MM/aaaa`, solo en campos de captura. | `19/04/2026` |
| Hora | 24 h, `H:mm` (igual que los pickers de #224). | `7:05`, `18:30` |
| Fecha y hora | `d mmm aaaa, H:mm` (`AppFormat.dateTime`; también en el detalle de sesión). | `19 abr 2026, 7:05` |
| Tiempo relativo | Por día calendario: `Hoy`, `Ayer`, `Hace N días` (hasta 7); después, la fecha larga. | `Hace 3 días` |
| Rangos de tiempo (chips) | Palabras, no siglas en inglés. | `7 días`, `30 días`, `90 días`, `1 año` (no «7d», «1y») |

## 4. Mensajes de error

1. **Nunca** se muestra el texto crudo de Firebase (`e.message`) ni del backend. Cada error se mapea por código o status HTTP a un mensaje en español; si no hay uno específico, se usa el genérico.
2. Forma: qué pasó + qué hacer, en tú, con punto final. Ej.: «No se pudo conectar. Revisa tu conexión e inténtalo de nuevo.»
3. Se prefiere «No se pudo…» para fallos técnicos y «No pudimos…» para acciones de la persona (iniciar sesión, crear la cuenta), como en `auth-strings.md`.
4. Si la app ya redirige (p. ej. sesión expirada → inicio de sesión), no se muestra además un error.

Mapeo central en la app (`apiErrorMessage` / `userFacingApiMessage` en `features/auth/data/auth_api.dart`):

| Status | Mensaje |
| --- | --- |
| Sin red o respuesta ilegible | No se pudo conectar. Revisa tu conexión e inténtalo de nuevo. |
| 400 / 422 | Revisa los datos e inténtalo de nuevo. |
| 401 | Tu sesión expiró. Vuelve a iniciar sesión. |
| 403 | No tienes permiso para hacer esto. |
| 404 | No encontramos lo que buscas. |
| 408 | La solicitud tardó demasiado. Inténtalo de nuevo. |
| 409 | Ya existe un registro con esos datos. |
| 413 | El archivo es demasiado grande. |
| 415 | El formato del archivo no es compatible. |
| 429 | Hiciste demasiados intentos. Espera un momento e inténtalo de nuevo. |
| 5xx | El servicio no está disponible por ahora. Inténtalo más tarde. |
| Otro | Algo salió mal. Inténtalo de nuevo. |

El mensaje del backend solo se conserva cuando ya es una oración en español pensada para la UI (empieza con mayúscula, sin nombres de campo en camelCase ni textos por defecto de Nest en inglés). El texto crudo queda en `AuthApiException.serverMessage` únicamente para clasificar el error (`classifyAuthApiFailure`).

En el API, `HttpExceptionFilter` traduce los textos por defecto de Nest y class-validator («Not Found», «Forbidden resource», «Cannot GET …», «property x should not exist», «Too Many Requests») y los mensajes de dominio se escriben en español con acentos.

## 5. Sensor

`fit_track_360/test/copy/copy_guard_test.dart` cuenta en los strings de `lib/` las palabras comunes sin acento, las preguntas sin «¿» y los «...». Funciona como trinquete: la línea base solo puede bajar. Quien corrija copy baja el número en el mismo PR.

Desde QA-13 (#337) también prohíbe los términos ya corregidos («Entrenos», «Entrenar ahora», «Notificación eliminada», «Fit Track 360»), salvo las excepciones documentadas en §2 (`_avoidedTermExceptions`), y revisa que `Info.plist` y `AndroidManifest.xml` muestren la marca «FitTrack360».
