# contact

O7, contacto y comunicación (#348): enviar el resumen del progreso a un contacto por WhatsApp, SMS o llamada, sin `READ_CONTACTS` ni `CALL_PHONE`. Reglas y elección de paquetes en `docs/permisos.md` (fila y nota de O7).

- `domain/`: `PhoneNumber` (normaliza números de México a +52 y acepta otras ladas en E.164), `contactUri` (`https://wa.me/`, `sms:`, `tel:`) y las interfaces de los servicios del dispositivo: `ContactPicker`, `ContactLauncher` y `MessageSharer`.
- `data/`: `SystemContactPickerService` (`system_contact_picker`: `ACTION_PICK` en Android, `CNContactPickerViewController` en iOS), `UrlContactLauncher` (`url_launcher`) y `SharePlusMessageSharer` (O10, `share_plus`).
- `presentation/`: `SendToContactViewModel` y `SendToContactPage` en `/app/progreso/enviar`. Progreso pasa el resumen del rango elegido (`progressShareMessage`) como `extra`.

Degradación: si se cancela el selector, el contacto no tiene teléfono o el selector no abre, se escribe el número a mano. Si no hay WhatsApp, SMS o teléfono, se avisa y se ofrece «Compartir». El número solo vive en el ViewModel mientras la pantalla está abierta; no se guarda ni se sube.
