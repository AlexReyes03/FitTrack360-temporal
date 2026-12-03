# Despliegue en AWS — FitTrack360 (NUBE-01, #347)

La API NestJS y Postgres corren en una instancia EC2 del **AWS Academy Learner Lab** (us-east-1) con Docker Compose. Caddy termina **HTTPS** con un certificado de Let's Encrypt y las fotos se guardan en un **bucket S3 privado**. Todo se crea y se opera con los scripts de `deploy/`.

- **URL de la API:** `https://184-196-120-221.sslip.io` (salud: `https://184-196-120-221.sslip.io/api/v1/health`)
- **App de release:** `fit_track_360/env/prod.json` apunta a esa URL.

## 1. Arquitectura

```mermaid
flowchart LR
  App["App Flutter (release)"] -->|"HTTPS 443"| Caddy
  subgraph EC2["EC2 t3.micro · Ubuntu 24.04 · IP elástica"]
    Caddy["Caddy 2<br/>Let's Encrypt"] -->|"HTTP interno :3000"| API["API NestJS<br/>(usuario node, solo lectura)"]
    API -->|"red interna Docker"| PG[("Postgres 16<br/>volumen pgdata")]
    Migrate["migrate<br/>(una vez por despliegue)"] --> PG
  end
  API -->|"rol LabRole (IMDSv2)"| S3[("S3 privado<br/>users/&lt;userId&gt;/…<br/>backups/…")]
  API -->|"ID token"| Firebase["Firebase Auth / FCM"]
  API --> USDA["USDA FoodData Central"]
```

| Pieza | Decisión | Por qué |
| --- | --- | --- |
| Cómputo | EC2 `t3.micro` (1 GB RAM + 2 GB de swap), créditos de CPU `standard` | Lo más barato que permite el Learner Lab; `standard` evita cobros por ráfagas. |
| Sistema | Ubuntu 24.04 LTS (AMI de Canonical vía SSM) | Trae Docker y Compose v2 en apt y `unattended-upgrades` de serie. |
| Contenedores | `deploy/docker-compose.prod.yml`: `postgres`, `migrate`, `api`, `caddy` | El mismo Dockerfile del repo; las imágenes se construyen en la Mac (`linux/amd64`) porque la t3.micro no alcanza para compilar. |
| HTTPS | Caddy + Let's Encrypt sobre `<ip-con-guiones>.sslip.io` | No hay dominio propio; sslip.io resuelve el nombre a la IP y Let's Encrypt emite un certificado válido (no autofirmado). Caddy lo renueva solo. |
| IP | IP elástica | La URL y el APK de release no cambian cuando el laboratorio detiene y vuelve a encender la instancia. Cuesta lo mismo encendida o apagada (ver costos). |
| Archivos | S3 con `STORAGE_DRIVER=s3` | Bucket privado, cifrado, sin acceso público. El teléfono nunca ve el bucket: la API comprueba el dueño y transmite el archivo. |
| Credenciales AWS | `LabInstanceProfile` (rol `LabRole`) | No hay llaves de AWS en archivos; el SDK las toma del metadata de la instancia (IMDSv2, `hop limit 2` para que lleguen al contenedor). |
| Logs y monitoreo | `docker compose logs` y `/api/v1/health` | Sin CloudWatch de pago. Logs rotados por Docker (3 × 10 MB por contenedor). |

### Almacenamiento seleccionable (I-03)

`StorageService` (en `fit_track_api/src/storage/`) delega en un driver según `STORAGE_DRIVER`:

| `STORAGE_DRIVER` | Driver | Uso |
| --- | --- | --- |
| vacío o `local` | `LocalStorageDriver`: disco en `UPLOAD_DIR/<userId>/` | Desarrollo, CI y pruebas. No cambia nada para el equipo. |
| `s3` | `S3StorageDriver`: `s3://S3_BUCKET/[S3_PREFIX]users/<userId>/<fileId>` | Producción. Requiere `S3_BUCKET` (la API no arranca sin él). |

Ambos cumplen el mismo contrato y lo prueban las mismas pruebas (`fit_track_api/test/storage/s3-storage.driver.spec.ts`, con un S3 en memoria): el dueño lee y borra; otro usuario recibe **404** (no 403, para no filtrar existencia); los ids con otra forma responden 404 sin consultar S3; la cancelación de cuenta (ARCO) borra todo `users/<userId>/` al confirmar y nada si se revierte. Cada objeto se sube con `ServerSideEncryption: AES256`.

## 2. Seguridad

| Requisito | Cómo se cumple |
| --- | --- |
| Solo 80/443 públicos | Security group `ft360-api-sg`: 80 y 443 desde `0.0.0.0/0` y `::/0`. El 80 solo sirve el reto ACME y redirige a HTTPS. |
| SSH limitado | Puerto 22 solo desde la IP pública de quien administra (`/32`). `deploy/aws/allow-my-ip.sh` cambia la regla cuando cambia tu IP. SSH solo con llave (`PasswordAuthentication no`, `PermitRootLogin no`). |
| Postgres sin puerto público | El servicio `postgres` no publica puertos: solo lo ve la red interna de Docker. |
| API sin puerto público | Tampoco publica puertos; solo Caddy le habla. |
| Secretos fuera del repo | `/opt/fittrack/.env` (`chmod 600`, dueño `ubuntu`) lo genera `deploy/push-secrets.sh`. En el repo solo está la plantilla `deploy/production.env.example`. La contraseña de Postgres es aleatoria (`openssl rand -hex 24`). Las imágenes se construyen con `git archive`, así que ningún `.env` entra al contexto de Docker. |
| Usuario no root | La API corre como `node` con sistema de archivos de solo lectura, `cap_drop: ALL` y `no-new-privileges`. Caddy solo conserva `NET_BIND_SERVICE`. En el host se administra con `ubuntu` (sudo), nunca con root. |
| Actualizaciones automáticas | `unattended-upgrades` aplica parches de seguridad a diario y reinicia si hace falta a las 09:00 UTC (03:00 en CDMX). Los contenedores tienen `restart: unless-stopped`. |
| Disco cifrado | Volumen EBS gp3 cifrado. |
| S3 privado | Block Public Access (las 4 opciones), `BucketOwnerEnforced` (sin ACL), cifrado SSE-S3 por defecto y política que rechaza peticiones sin TLS. Sin versionado. |
| Metadata de la instancia | IMDSv2 obligatorio (`HttpTokens=required`). |
| Cabeceras | Helmet en la API (CSP, `nosniff`, etc.) y en Caddy: HSTS (1 año), `nosniff`, `Referrer-Policy: no-referrer`, sin `Server`. Swagger está apagado con `NODE_ENV=production` y Caddy además responde 404 en `/api/docs`. |
| CORS | `CORS_ORIGINS=https://<dominio>`. La app móvil no envía `Origin`, así que no le afecta; ningún sitio web ajeno puede llamar a la API desde un navegador. |
| IP real de clientes | `TRUST_PROXY=1` (un salto: Caddy) para que el límite de peticiones por IP (A-08) vea la IP del cliente y no la de Caddy. |
| Firebase en modo seguro | `FIREBASE_AUTH_MODE=admin`; `mock` está prohibido con `NODE_ENV=production` (AUD-01). |

## 3. Recursos en AWS

Todos llevan la etiqueta `Project=FitTrack360`; los scripts los buscan por esa etiqueta y no tocan nada más de la cuenta (en la misma cuenta hay recursos de otra materia).

| Recurso | Nombre | ID |
| --- | --- | --- |
| Instancia EC2 | `ft360-api` (t3.micro, disco gp3 20 GB cifrado) | `i-077b3bc693848b0d9` |
| IP elástica | `ft360-api-eip` → `184.196.120.221` | `eipalloc-0665da644850a0a51` |
| Security group | `ft360-api-sg` | `sg-0ded74fa21b25793a` |
| Bucket S3 | `ft360-files-a61a41b3` | — |
| Key pair | `ft360-deploy` (llave en `~/keys/ft360-deploy.pem`, `chmod 400`, de Daniela) | — |
| Rol | `LabInstanceProfile` / `LabRole` (lo da el laboratorio; no se puede crear otro) | — |

## 4. Costos

Precios on-demand de us-east-1 (diciembre 2026). El Learner Lab descuenta todo de su crédito: **no asumas capa gratuita** en esa cuenta.

| Concepto | Por hora | Por mes (24/7) | Cuándo cobra |
| --- | --- | --- | --- |
| EC2 `t3.micro` | 0.0104 USD | 7.59 USD | Solo encendida. |
| EBS gp3 20 GB | 0.0022 USD | 1.60 USD | Siempre, encendida o apagada. |
| IPv4 pública (IP elástica) | 0.005 USD | 3.65 USD | **Siempre.** Desde febrero de 2024 AWS cobra toda IPv4 pública, asociada o no, encendida o apagada. |
| S3 (fotos + respaldos, < 1 GB) | ≈ 0 | < 0.05 USD | Por GB guardado y por petición. Los respaldos se borran a los 14 días. |
| Transferencia de salida | 0 | 0 | Los primeros 100 GB al mes son gratis. |
| **Total encendida** | **≈ 0.018 USD** | **≈ 12.9 USD** | |
| **Total apagada** | **≈ 0.0072 USD** | **≈ 5.3 USD** | EBS + IP elástica. |

Con el uso real del laboratorio (la sesión detiene la instancia; unas 4 h encendida al día) el gasto ronda **6.5 USD al mes**. No se usa NAT Gateway, balanceador, RDS ni CloudWatch de pago.

Qué cubriría la capa gratuita en una cuenta normal de AWS de menos de 12 meses: 750 h de `t3.micro`, 30 GB de EBS, 5 GB de S3 y 750 h de IPv4 pública. Es decir, en una cuenta propia nueva esta arquitectura costaría 0 USD al mes.

### Apagar todo

| Qué quieres | Comando | Qué deja de cobrar |
| --- | --- | --- |
| Pausar (entre demos) | `deploy/aws/stop.sh` | EC2. Siguen EBS e IP elástica (≈ 0.0072 USD/h). |
| Soltar la IP después de la entrega | `deploy/aws/teardown.sh --eip-only` | IP elástica. **La URL cambia** y el APK de release deja de funcionar. |
| Borrar todo (excepto fotos y respaldos) | `deploy/aws/teardown.sh` | IP, EC2, EBS, security group y key pair. |
| Borrar todo, incluido S3 | `deploy/aws/teardown.sh --bucket` | Todo. Las fotos y respaldos se pierden. |

`teardown.sh` pide escribir `BORRAR` antes de hacer algo.

## 5. Desplegar desde cero

Requisitos en la Mac: Docker Desktop, la CLI de AWS (`brew install awscli`), y las credenciales del laboratorio.

1. **Credenciales.** En AWS Academy: *Start Lab* → *AWS Details* → *AWS CLI: Show*. Copia el bloque en `~/.aws/credentials` con el encabezado `[academy]` (no `[default]`) y comprueba:
   ```bash
   aws sts get-caller-identity --profile academy
   ```
   Las credenciales caducan con la sesión (4 h): repite este paso en cada sesión.
2. **Infraestructura** (idempotente; si ya existe, la reutiliza):
   ```bash
   deploy/aws/provision.sh
   ```
3. **Secretos** (los toma de tu `fit_track_api/.env` sin mostrarlos):
   ```bash
   deploy/push-secrets.sh
   ```
4. **Despliegue** (construye, sube imágenes, migra, siembra y arranca):
   ```bash
   deploy/deploy.sh
   ```
5. **Comprobar:**
   ```bash
   curl https://184-196-120-221.sslip.io/api/v1/health
   # {"status":"ok","db":"up"}
   ```

Para desplegar una versión nueva basta con commitear y repetir el paso 4. `deploy.sh` usa `HEAD` (avisa si hay cambios sin commitear en `fit_track_api/`). Cada despliegue corre `prisma migrate deploy` y el seed idempotente del catálogo en el servicio `migrate` antes de arrancar la API; si una migración falla, la API anterior no se reemplaza.

## 6. Volver a levantar todo cuando el laboratorio se reinicia

La sesión del Learner Lab dura 4 h y al terminar **detiene** la instancia. El disco, la IP elástica, el bucket y el certificado se conservan.

1. AWS Academy → *Start Lab* y espera el punto verde.
2. Copia las credenciales nuevas a `~/.aws/credentials` `[academy]`.
3. Corre:
   ```bash
   deploy/aws/start.sh
   ```
   Enciende la instancia, actualiza la regla SSH con tu IP actual y espera a que `https://184-196-120-221.sslip.io/api/v1/health` responda. Los contenedores arrancan solos.

No hace falta volver a correr `deploy.sh` ni `push-secrets.sh`. La app de release sigue funcionando porque la URL no cambia.

## 7. App de release

`fit_track_360/env/prod.json` define `API_BASE_URL` (y `apiBaseUrl`) con la URL HTTPS. Una prueba (`test/core/config/prod_env_test.dart`) falla si deja de ser HTTPS.

```bash
cd fit_track_360
# APK / AAB de release firmados (ver docs/android-release.md)
flutter build apk --release --dart-define-from-file=env/prod.json
flutter build appbundle --release --dart-define-from-file=env/prod.json
# Probar en un teléfono conectado
flutter run --release --dart-define-from-file=env/prod.json
```

Si usas Google Sign-In, agrega `--dart-define=GOOGLE_WEB_CLIENT_ID=...` como en desarrollo. La release no permite HTTP en claro (el `network_security_config` con `cleartextTrafficPermitted` solo existe en `src/debug`).

## 8. Respaldos y restauración

- **Automático:** cron diario a las 09:30 UTC (03:30 CDMX) en `/etc/cron.d/fittrack-backup` → `/opt/fittrack/bin/backup.sh`. Hace `pg_dump -Fc`, lo sube a `s3://ft360-files-a61a41b3/backups/` cifrado y deja los 3 más recientes en `/opt/fittrack/backups/`. S3 los borra a los 14 días. Bitácora: `/opt/fittrack/backups/backup.log`.
- **Manual:**
  ```bash
  ssh -i ~/keys/ft360-deploy.pem ubuntu@184.196.120.221 /opt/fittrack/bin/backup.sh
  ```
- **Restaurar** (pide escribir `RESTAURAR`, saca antes un respaldo de seguridad, detiene la API, `pg_restore --clean --single-transaction` y la levanta de nuevo):
  ```bash
  ssh -t -i ~/keys/ft360-deploy.pem ubuntu@184.196.120.221
  /opt/fittrack/bin/restore.sh --list
  /opt/fittrack/bin/restore.sh latest        # o el nombre de un archivo
  ```

Las fotos ya están en S3 y no dependen de la instancia; el respaldo cubre la base de datos.

## 9. Monitoreo y logs

Desde la Mac (`SSH="ssh -i ~/keys/ft360-deploy.pem ubuntu@184.196.120.221"`):

| Qué | Comando |
| --- | --- |
| Salud pública | `curl https://184-196-120-221.sslip.io/api/v1/health` |
| Estado de los contenedores | `$SSH 'cd /opt/fittrack && docker compose ps'` |
| Logs de la API | `$SSH 'cd /opt/fittrack && docker compose logs --tail 100 -f api'` |
| Logs de Caddy (certificados, peticiones) | `$SSH 'cd /opt/fittrack && docker compose logs --tail 100 caddy'` |
| Resultado de migraciones | `$SSH 'cd /opt/fittrack && docker compose logs migrate'` |
| Memoria y CPU | `$SSH 'docker stats --no-stream && free -m'` |
| Versión desplegada | `$SSH 'cat /opt/fittrack/RELEASE'` (commit corto) |
| Arranque inicial | `$SSH 'sudo tail -50 /var/log/cloud-init-output.log'` |

Los logs de la API no incluyen tokens ni datos personales (S5).

## 10. Verificación del despliegue (2026-12-03)

| Prueba | Resultado |
| --- | --- |
| `curl https://184-196-120-221.sslip.io/api/v1/health` | `{"status":"ok","db":"up"}` |
| Certificado | Emisor Let's Encrypt (`YE2`), `CN=184-196-120-221.sslip.io`, vence el 3 mar 2027 (Caddy lo renueva solo). |
| `http://…/api/v1/health` | `308` a `https://…` |
| Cabeceras | HSTS, `nosniff`, `Referrer-Policy: no-referrer`, CSP de Helmet; sin `Server` ni `X-Powered-By`. |
| `/api/docs` | `404` |
| `/api/v1/storage/files/<id>` y `/api/v1/exercises` sin token | `401 UNAUTHORIZED` |
| Puertos 3000 y 5432 desde internet | Cerrados |
| Bucket por URL pública (`https://ft360-files-a61a41b3.s3.amazonaws.com/`) | `403` |
| Driver S3 dentro del contenedor de la API con el rol del laboratorio | Guarda, lee, otro usuario recibe 404, borra. |
| `backup.sh` y `restore.sh latest` | Respaldo en S3 y restauración completa; la API vuelve con `db: up`. |
| `stop.sh` y `start.sh` | La API vuelve a responder por HTTPS en ~30 s tras encender, con la misma URL. |
| Memoria en reposo | API 71 MB, Postgres 31 MB, Caddy 13 MB; 64 MB de swap en uso. |
| Contenedor de la API | Corre como `uid=1000(node)`. |

Pendiente: registro, inicio de sesión y subida de una foto desde la app de release, que necesitan los secretos reales de Firebase (`deploy/push-secrets.sh`).

## 11. Problemas comunes

| Síntoma | Causa probable | Solución |
| --- | --- | --- |
| `The security token included in the request is expired` | Credenciales de una sesión anterior | Copia las nuevas de *AWS Details* a `[academy]`. |
| `ssh: connect ... Operation timed out` | Cambió tu IP pública | `deploy/aws/allow-my-ip.sh` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | La instancia se recreó con la misma IP elástica | `ssh-keygen -R 184.196.120.221` |
| `curl` da error de certificado los primeros minutos | Caddy aún pide el certificado | Espera 1–2 min; revisa `docker compose logs caddy`. Let's Encrypt limita los certificados por semana por dominio registrado y sslip.io es compartido: si se topa el límite, Caddy reintenta solo. |
| `/health` responde `"db":"down"` | Postgres no arrancó o está lleno el disco | `docker compose logs postgres`, `df -h`. |
| La API se reinicia en bucle | Falta una variable obligatoria o es inválida | `docker compose logs api` muestra «Falta la variable de entorno obligatoria: …». Corrige con `push-secrets.sh`. |
| Login falla con 401/503 y en logs aparece Firebase | Se subieron los placeholders (`--sin-firebase`) | Corre `deploy/push-secrets.sh` con tu `.env` real. |
| Subir una foto da 500 y en logs `AccessDenied` | El rol del laboratorio cambió o el bucket no coincide | Revisa `S3_BUCKET` y que la instancia tenga `LabInstanceProfile`. |
| `deploy.sh` se queda en «Construyendo» | La primera build `linux/amd64` en una Mac Apple Silicon tarda (emulación) | Las siguientes usan caché. |
| `exec format error` en la instancia | Imagen construida para arm64 | `deploy.sh` siempre pasa `--platform linux/amd64`; no construyas a mano sin ese flag. |
