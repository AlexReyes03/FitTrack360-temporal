# URL de la política de privacidad y de eliminación de cuenta

Google Play, App Store y AppGallery piden **una URL pública, activa, sin inicio de sesión y que no sea un PDF** con la política de privacidad. Play pide además una URL donde se pueda **solicitar la eliminación de la cuenta** sin reinstalar la app.

## Páginas listas para publicar

| Página | Archivo | Contenido |
| --- | --- | --- |
| Política de privacidad (integral) | [`sitio/privacidad.html`](sitio/privacidad.html) | Responsable, datos, finalidades, datos sensibles, encargados, conservación, derechos ARCO, seguridad, menores y cambios. Coherente con el aviso simplificado v2 del API y con [seguridad-datos.md](seguridad-datos.md). |
| Eliminación de cuenta | [`sitio/eliminar-cuenta.html`](sitio/eliminar-cuenta.html) | Pasos en la app, solicitud sin la app, qué se borra y qué se conserva. |

Son HTML estático sin scripts, sin cookies ni recursos externos, con los colores del design system.

## Opciones evaluadas

| Opción | URL resultante | Ventajas | Contras | Decisión |
| --- | --- | --- | --- | --- |
| **GitHub Pages** desde `main` → `/docs` | `https://alexreyes03.github.io/FitTrack360-temporal/distribucion/sitio/privacidad.html` | Gratis, HTTPS, no depende de que el API esté desplegado, versionada con el código y revisada por PR. El repo ya es público. | Publica también los Markdown de `docs/` (ya son públicos en GitHub). Si el repo cambia de dueño o de nombre, cambia la URL. | **Recomendada para la entrega** |
| Ruta pública del API (`GET /api/v1/privacy/notice`) | `https://<dominio-del-api>/api/v1/privacy/notice` | Es la fuente del aviso que acepta la app. | Hoy devuelve **JSON**, no una página legible; las tiendas lo rechazan. Además el API aún no tiene destino en la nube (`docs/estado.md`). | Alternativa futura: agregar una ruta HTML (`/privacidad`) que renderice las mismas secciones cuando el API esté desplegado. |
| Documento de Google Docs o PDF | — | Rápido. | Un PDF no se acepta y un Doc no está bajo control de versiones. | Descartada |

### Cómo publicar con GitHub Pages (lo hace quien administra el repo)

1. En GitHub: **Settings → Pages → Build and deployment → Source: Deploy from a branch**, rama `main`, carpeta **`/docs`** → *Save*.
2. `docs/.nojekyll` (ya versionado) evita que Jekyll procese los Markdown: los HTML se sirven tal cual.
3. Esperar el primer despliegue (pestaña *Actions → pages build and deployment*) y abrir las dos URLs en una ventana privada para confirmar que cargan sin sesión.
4. Pegar las URLs en Play Console (**Política de la app → Política de privacidad** y **Seguridad de los datos → Eliminación de datos**), en App Store Connect (**App Privacy → Privacy Policy URL**) y en AppGallery Connect.

URLs finales:

- Política: `https://alexreyes03.github.io/FitTrack360-temporal/distribucion/sitio/privacidad.html`
- Eliminación de cuenta: `https://alexreyes03.github.io/FitTrack360-temporal/distribucion/sitio/eliminar-cuenta.html`

## Antes de publicar

- [ ] Sustituir «[correo de contacto del equipo, pendiente]» en las dos páginas por un correo del equipo que alguien revise (no uno personal de un integrante).
- [ ] Si cambia el aviso del API (`fit_track_api/src/privacy/privacy.service.ts`), actualizar `privacidad.html` y su número de versión en el mismo PR.
- [ ] Si el equipo publica el aviso v3 con ubicación y token de notificaciones (ver [seguridad-datos.md](seguridad-datos.md#coherencia-con-los-demás-documentos)), actualizar la línea «Corresponde al aviso … versión 2».
