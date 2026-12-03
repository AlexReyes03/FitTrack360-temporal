# Clasificación del contenido, público objetivo y declaración de salud — FitTrack360 1.0.0

> Play Console → **Contenido de la app**. El cuestionario lo administra la coalición internacional IARC y genera la clasificación de cada región (ESRB, PEGI, USK, ClassInd, etc.). Las respuestas se razonan contra lo que hace la app en `main`.

## Cuestionario IARC

**Correo para el certificado:** el de contacto del equipo. **Categoría:** «Todos los demás tipos de apps» (no es juego, red social, mensajería, navegador ni tienda).

| Sección | Pregunta (resumen) | Respuesta | Razón |
| --- | --- | --- | --- |
| Violencia | ¿Muestra violencia, sangre o muerte, realista o caricaturesca? | No | Solo hay ilustraciones anatómicas de ejercicios. |
| Miedo | ¿Contenido que pueda asustar a niños? | No | — |
| Sexualidad | ¿Desnudos, contenido sexual o insinuante? | No | Las ilustraciones muestran músculos sobre figuras con ropa deportiva; las fotos de progreso son privadas y solo las ve su dueño. |
| Lenguaje | ¿Groserías o lenguaje vulgar? | No | Textos revisados con el glosario de copy. |
| Sustancias controladas | ¿Referencias a drogas, alcohol o tabaco? | No | El registro de comidas permite escribir cualquier alimento, pero la app no muestra ni promueve alcohol ni tabaco. |
| Apuestas | ¿Apuestas simuladas o con dinero real? | No | — |
| Humor crudo | ¿Humor escatológico o de mal gusto? | No | — |
| Interacción entre usuarios | ¿Los usuarios pueden comunicarse o intercambiar contenido entre sí dentro de la app? | No | No hay chat, perfiles públicos, comentarios ni feed. Compartir la exportación usa la hoja del sistema y sale de la app. |
| Ubicación | ¿Comparte la ubicación del usuario con otros usuarios? | No | La ubicación aproximada (opcional) solo se guarda en la sesión de su dueño. |
| Compras | ¿Compras digitales dentro de la app? | No | — |
| Internet sin restricciones | ¿Navegador o acceso libre a la web? | No | La app no tiene navegador ni vistas web; solo habla con el API de FitTrack360 y con Firebase. |
| Contenido generado por usuarios | ¿Muestra a otros contenido creado por usuarios? | No | Las notas y fotos son privadas. |

**Resultado esperado:** IARC 3+ · ESRB Everyone (E) · PEGI 3 · USK 0 · ClassInd L (Brasil) · equivalente «Todo público» en México. El certificado lo emite IARC al enviar el cuestionario; se guarda la captura del resultado en `capturas/evidencia/` cuando se haga con la cuenta real.

## Público objetivo

| Campo | Respuesta | Razón |
| --- | --- | --- |
| Grupos de edad | **18 años o más** | La app trata datos de salud (peso, composición corporal, alimentación) y la LFPDPPP exige el consentimiento de madre, padre o tutor para menores; la app no tiene ese flujo. Así no aplica la política de Familias. |
| ¿Atrae a niños? | No | Lenguaje, diseño y capturas son de una app de seguimiento para personas adultas. |
| Ficha | Sin personajes, sin lenguaje infantil | — |

## Declaración de apps de salud

Play pide declarar las funciones de salud de la app.

| Pregunta | Respuesta |
| --- | --- |
| Funciones de salud | **Actividad física y fitness** (registro de entrenamientos, rutinas, pasos) · **Nutrición y control de peso** (comidas, calorías, macros, peso y medidas) |
| ¿Es un dispositivo médico o hace diagnóstico o tratamiento? | No. La app y la ficha dicen que «no sustituye la atención médica ni nutricional». |
| ¿Usa Health Connect? | No |
| ¿Requiere aprobación regulatoria (COFEPRIS, FDA, CE)? | No: no hace afirmaciones médicas. |
| ¿Investigación con personas? | No |
