# Ficha de Google Play — FitTrack360 1.0.0

> Textos y recursos listos para pegar en Play Console → **Presencia en la tienda → Ficha principal de la tienda**. Idioma predeterminado: **español (Latinoamérica) – es-419**. Los límites de caracteres se comprobaron contando caracteres Unicode (los acentos cuentan como uno).

## Datos de la app

| Campo de Play Console | Valor |
| --- | --- |
| Nombre de la app (título) | `FitTrack360: gym y nutrición` — **28/30** |
| App o juego | App |
| Gratis o pagada | Gratis (sin compras dentro de la app) |
| Categoría | **Salud y bienestar** |
| Etiquetas sugeridas | Fitness, Seguimiento del entrenamiento, Nutrición, Control de peso |
| Correo de contacto | Correo del equipo (pendiente; ver [README.md](README.md#pendientes-humanos)) |
| Sitio web | `https://github.com/AlexReyes03/FitTrack360-temporal` |
| Política de privacidad | Ver [politica-privacidad.md](politica-privacidad.md) (URL propuesta en GitHub Pages) |
| Contiene anuncios | No |

## Descripción breve (80 máx.)

```text
Registra tus entrenamientos, comidas y progreso, y aprende la técnica correcta.
```

**79/80** caracteres.

## Descripción completa (4000 máx.)

**2,150/4,000** caracteres. Sin emojis, mayúsculas sostenidas solo en los encabezados de sección, sin promesas de salud ni comparaciones con otras apps (política de metadatos de Google Play).

```text
FitTrack360 reúne en un solo lugar lo que necesitas para ser constante: tus entrenamientos, lo que comes y cómo cambia tu cuerpo con el tiempo.

ENTRENAMIENTOS
• Registra cada sesión con sus series, peso, repeticiones y duración.
• Crea rutinas y empieza un entrenamiento guiado con cronómetro y descanso entre series.
• ¿Entrenaste sin el teléfono? Registra la sesión después con su fecha y hora.
• Si quieres, guarda la zona aproximada donde entrenaste; si no, escríbela a mano.

ALIMENTACIÓN
• Anota desayuno, comida, cena y colaciones con sus calorías y macronutrientes.
• Busca alimentos en la base de datos FoodData Central del USDA o captúralos a mano.
• Compara lo que llevas del día con tus metas de calorías, proteína, carbohidratos y grasa.

PROGRESO
• Registra tu peso, porcentaje de grasa corporal y cintura.
• Mira tu evolución en gráficas de 7, 30 y 90 días o de un año.
• Agrega fotos de progreso; antes de guardarlas les quitamos los datos ocultos, como el lugar donde se tomaron.
• Consulta tus pasos del día, contados en tu teléfono.

GUÍA DE EJERCICIOS
• Más de 1,300 ejercicios con imagen, músculo objetivo, equipo y pasos de ejecución.
• Filtra por zona del cuerpo, equipo o músculo.

RECORDATORIOS Y AVISOS
• Activa un recordatorio diario para entrenar o registrar tus comidas, y apágalo cuando quieras desde Perfil.
• Recibe avisos de seguridad, como un inicio de sesión nuevo en tu cuenta.

TU PRIVACIDAD
• Pedimos cada permiso solo cuando usas la función que lo necesita y explicamos para qué es. Si lo niegas, la app sigue funcionando.
• Tu sesión se guarda en el almacenamiento seguro del teléfono y toda la comunicación viaja cifrada.
• Puedes desbloquear la app con tu huella o tu rostro.
• En Perfil puedes exportar todos tus datos o eliminar tu cuenta con todos tus registros y fotos.
• No mostramos anuncios ni vendemos tus datos.

FitTrack360 registra información para ayudarte a dar seguimiento a tus hábitos. No sustituye la atención médica ni nutricional: consulta a un profesional antes de cambiar tu dieta o tu rutina.

FitTrack360 es un proyecto integrador de la Universidad Tecnológica Emiliano Zapata (UTEZ).
```

Cada afirmación corresponde a algo que existe en `main`: rutinas y entrenamiento en curso (Entrenamientos), registro de sesión pasada, ubicación aproximada opcional (P2), búsqueda USDA por el proxy del API, mediciones y fotos sin EXIF (P1), pasos del día en el dispositivo (O5), catálogo de 1,324 ejercicios, recordatorio diario (P3), avisos `NEW_LOGIN`, biometría (O1), exportar y eliminar cuenta (Perfil).

## Recursos gráficos

| Recurso | Requisito de Play | Archivo | Cumple |
| --- | --- | --- | --- |
| Ícono de la app | PNG de 32 bits, 512×512, ≤ 1 MB | [`graficos/icono-512.png`](graficos/icono-512.png) | 512×512, mismo arte que el ícono del launcher |
| Gráfico de funciones | JPEG o PNG de 24 bits sin alfa, 1024×500 | [`graficos/grafico-funciones.png`](graficos/grafico-funciones.png) | 1024×500, RGB |
| Capturas de teléfono | 2 a 8; PNG o JPEG; lado corto ≥ 320 px, lado largo ≤ 3840 px y ≤ 2× el corto | [`capturas/play/`](capturas/play/) (8) | 1080×1920 (9:16) |
| Capturas de tableta 7" y 10" | Opcionales | — | No se publican: la app está diseñada para teléfono |
| Video promocional | Opcional (YouTube) | — | No aplica |

<p>
  <img src="graficos/icono-512.png" alt="Ícono de FitTrack360" width="96">
  <img src="graficos/grafico-funciones.png" alt="Gráfico de funciones de FitTrack360" width="400">
</p>

### Orden y textos de las capturas

| # | Archivo | Título | Subtítulo |
| --- | --- | --- | --- |
| 1 | `01-inicio.png` | Tu día en un vistazo | Calorías, macros y tu último entrenamiento. |
| 2 | `02-entrenos.png` | Registra cada entrenamiento | Historial con series, duración y notas. |
| 3 | `03-tracker.png` | Entrena con guía | Rutinas, cronómetro y descanso entre series. |
| 4 | `04-comidas.png` | Controla lo que comes | Calorías y macros de cada comida. |
| 5 | `05-progreso.png` | Mide tu progreso | Peso, medidas y fotos a lo largo del tiempo. |
| 6 | `06-ejercicio.png` | Técnica de cada ejercicio | Más de 1,300 ejercicios con imagen y pasos. |
| 7 | `07-perfil.png` | Tus metas, a tu medida | Metas diarias, unidades y privacidad. |
| 8 | `08-login.png` | Tu cuenta, protegida | Inicio de sesión seguro y datos solo tuyos. |

<p>
  <img src="capturas/play/01-inicio.png" alt="Inicio" width="180">
  <img src="capturas/play/03-tracker.png" alt="Entrenamiento en curso" width="180">
  <img src="capturas/play/04-comidas.png" alt="Comidas de hoy" width="180">
  <img src="capturas/play/05-progreso.png" alt="Progreso" width="180">
</p>

Cómo se tomaron y cómo regenerarlas: [capturas/README.md](capturas/README.md).

## Otras secciones de «Contenido de la app»

| Declaración | Respuesta | Documento |
| --- | --- | --- |
| Política de privacidad | URL pública (GitHub Pages) | [politica-privacidad.md](politica-privacidad.md) |
| Anuncios | La app **no** contiene anuncios | — |
| Acceso a la app | Toda la funcionalidad requiere iniciar sesión. Se da a revisión una cuenta de prueba con correo verificado y datos de ejemplo (crearla justo antes de enviar; no se versiona su contraseña) | [privada.md](privada.md#4-acceso-a-la-app-para-la-revisión) |
| Clasificación del contenido | Cuestionario IARC | [clasificacion-contenido.md](clasificacion-contenido.md) |
| Público objetivo | **18 años o más** | [clasificacion-contenido.md](clasificacion-contenido.md#público-objetivo) |
| Seguridad de los datos | Formulario completo | [seguridad-datos.md](seguridad-datos.md) |
| Apps de salud | Actividad física y fitness · Nutrición y control de peso. No es un dispositivo médico | [clasificacion-contenido.md](clasificacion-contenido.md#declaración-de-apps-de-salud) |
| Eliminación de cuenta | En la app (Perfil → «Eliminar mi cuenta») y página web pública | [politica-privacidad.md](politica-privacidad.md#páginas-listas-para-publicar) |
| Apps gubernamentales, financieras, de noticias, VPN | No aplica | — |
| ID de publicidad | No se usa (sin SDK de anuncios ni de analítica) | — |
