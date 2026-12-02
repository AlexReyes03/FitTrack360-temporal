<p align="center">
  <a href="http://nestjs.com/" target="blank"><img src="https://nestjs.com/img/logo-small.svg" width="120" alt="Nest Logo" /></a>
</p>

[circleci-image]: https://img.shields.io/circleci/build/github/nestjs/nest/master?token=abc123def456
[circleci-url]: https://circleci.com/gh/nestjs/nest

  <p align="center">A progressive <a href="http://nodejs.org" target="_blank">Node.js</a> framework for building efficient and scalable server-side applications.</p>
    <p align="center">
<a href="https://www.npmjs.com/~nestjscore" target="_blank"><img src="https://img.shields.io/npm/v/@nestjs/core.svg" alt="NPM Version" /></a>
<a href="https://www.npmjs.com/~nestjscore" target="_blank"><img src="https://img.shields.io/npm/l/@nestjs/core.svg" alt="Package License" /></a>
<a href="https://www.npmjs.com/~nestjscore" target="_blank"><img src="https://img.shields.io/npm/dm/@nestjs/common.svg" alt="NPM Downloads" /></a>
<a href="https://circleci.com/gh/nestjs/nest" target="_blank"><img src="https://img.shields.io/circleci/build/github/nestjs/nest/master" alt="CircleCI" /></a>
<a href="https://discord.gg/G7Qnnhy" target="_blank"><img src="https://img.shields.io/badge/discord-online-brightgreen.svg" alt="Discord"/></a>
<a href="https://opencollective.com/nest#backer" target="_blank"><img src="https://opencollective.com/nest/backers/badge.svg" alt="Backers on Open Collective" /></a>
<a href="https://opencollective.com/nest#sponsor" target="_blank"><img src="https://opencollective.com/nest/sponsors/badge.svg" alt="Sponsors on Open Collective" /></a>
  <a href="https://paypal.me/kamilmysliwiec" target="_blank"><img src="https://img.shields.io/badge/Donate-PayPal-ff3f59.svg" alt="Donate us"/></a>
    <a href="https://opencollective.com/nest#sponsor"  target="_blank"><img src="https://img.shields.io/badge/Support%20us-Open%20Collective-41B883.svg" alt="Support us"></a>
  <a href="https://twitter.com/nestframework" target="_blank"><img src="https://img.shields.io/twitter/follow/nestframework.svg?style=social&label=Follow" alt="Follow us on Twitter"></a>
</p>
  <!--[![Backers on Open Collective](https://opencollective.com/nest/backers/badge.svg)](https://opencollective.com/nest#backer)
  [![Sponsors on Open Collective](https://opencollective.com/nest/sponsors/badge.svg)](https://opencollective.com/nest#sponsor)-->

## Description

[Nest](https://github.com/nestjs/nest) framework TypeScript starter repository.

## Base de datos y Seed

```bash
# Ejecutar migraciones
$ pnpm run prisma:migrate

# Ejecutar seed de ejercicios
$ pnpm run prisma:seed
```

> **Nota (W11-02 / W12-14):** El script `prisma/seed.ts` carga de forma idempotente el catálogo completo de `seed/exercises.es.json` (1 324 ejercicios) y falla si el conteo no coincide. La media se sirve en `/static/exercises/images` y `/static/exercises/videos`.

## Respaldo y restauración (PostgreSQL)

Por defecto los scripts apuntan al mismo Postgres y a la misma base que el panel `pnpm dev`: el contenedor `fittrack-postgres` y la base de `DATABASE_URL` (`fittrack` en `.env.example`). Leen `fit_track_api/.env` igual que el panel; las variables del shell tienen prioridad.

```bash
# Crear un dump custom en backups/ (carpeta ignorada por git)
pnpm run db:backup

# Ver qué se restauraría y dónde, sin modificar nada (sin terminal interactiva)
pnpm run db:restore -- backups/fittrack-YYYYMMDD-HHMMSS.dump

# Restaurar de verdad
pnpm run db:restore -- backups/fittrack-YYYYMMDD-HHMMSS.dump --yes
```

Antes de restaurar, `db:restore` muestra el servidor, la base y el usuario de destino, y de dónde salió cada valor; nunca muestra la contraseña. `pg_restore --clean --if-exists` borra y recrea las tablas del dump, así que el script exige una de estas dos confirmaciones:

- `--yes` (o `-y`), o
- en una terminal interactiva, escribir el nombre exacto de la base cuando lo pide.

Sin `--yes` y sin terminal (CI, tuberías) solo explica qué haría, no modifica nada y termina con código 1. Si `DATABASE_URL` apunta a un host que no es local, el script lo avisa: siempre actúa sobre el Postgres de Docker indicado, nunca sobre ese host.

| Opción | Uso |
| --- | --- |
| `--container <nombre>` | Otro contenedor de Postgres (también `POSTGRES_CONTAINER`). Por defecto, `fittrack-postgres`. |
| `--compose` | Usa el servicio `postgres` del `docker-compose.yml` de esta carpeta. El compose crea la base `fittrack_db`, así que define `POSTGRES_DB=fittrack_db` (o un `DATABASE_URL` que termine en `/fittrack_db`) o pasa `--db fittrack_db`. |
| `--db <base>` | Base destino. Prioridad: `--db`, `POSTGRES_DB`, la base de `DATABASE_URL` y, por último, `fittrack`. El usuario sigue la misma regla con `POSTGRES_USER`. |

También hay wrappers `scripts/backup-postgres.sh|.ps1` y `scripts/restore-postgres.sh|.ps1`, que aceptan las mismas opciones.

## Project setup

```bash
$ pnpm install
```

## Compile and run the project

```bash
# development
$ pnpm run start

# watch mode
$ pnpm run start:dev

# production mode
$ pnpm run start:prod
```

## Run tests

```bash
# unit tests
$ pnpm run test

# e2e tests
$ pnpm run test:e2e

# test coverage
$ pnpm run test:cov
```

## Deployment

When you're ready to deploy your NestJS application to production, there are some key steps you can take to ensure it runs as efficiently as possible. Check out the [deployment documentation](https://docs.nestjs.com/deployment) for more information.

If you are looking for a cloud-based platform to deploy your NestJS application, check out [Mau](https://mau.nestjs.com), our official platform for deploying NestJS applications on AWS. Mau makes deployment straightforward and fast, requiring just a few simple steps:

```bash
$ pnpm install -g @nestjs/mau
$ mau deploy
```

With Mau, you can deploy your application in just a few clicks, allowing you to focus on building features rather than managing infrastructure.

## Observability

In production applications, observability is essential for understanding how your system behaves, detecting issues early, and maintaining reliable performance.

[NestJS Observe](https://observe.nestjs.com) automatically instruments your NestJS application, giving you deep visibility into your system with minimal setup:

- **Distributed tracing:** Follow requests across services and understand how they flow through your system.
- **Waterfall analysis:** Visualize request execution and identify slow operations, bottlenecks, and unexpected delays.
- **Performance analysis:** Analyze application performance in real time and quickly pinpoint areas that need optimization.
- **Metrics:** Track key application and infrastructure metrics to understand system health and performance trends.
- **Logging:** Centralize and correlate logs with traces and other telemetry to make debugging easier.
- **Error tracking:** Detect errors quickly and investigate their root causes with the surrounding context.
- **SLA monitoring:** Track service-level objectives and identify when your application is approaching or exceeding defined thresholds.
- **Alarms and alerts:** Set up alerts for critical errors, performance degradation, SLA violations, and other anomalies so your team can react quickly.

## Resources

Check out a few resources that may come in handy when working with NestJS:

- Visit the [NestJS Documentation](https://docs.nestjs.com) to learn more about the framework.
- For questions and support, please visit our [Discord channel](https://discord.gg/G7Qnnhy).
- To dive deeper and get more hands-on experience, check out our official video [courses](https://courses.nestjs.com/).
- Deploy your application to AWS with the help of [NestJS Mau](https://mau.nestjs.com) in just a few clicks.
- Auto-instrument your application with [NestJS Observer](https://observer.nestjs.com). Distributed tracing, metrics, and logging made easy. Error tracking and performance monitoring for your NestJS applications.
- Visualize your application graph and interact with the NestJS application in real-time using [NestJS Devtools](https://devtools.nestjs.com).
- Need help with your project (part-time to full-time)? Check out our official [enterprise support](https://enterprise.nestjs.com).
- To stay in the loop and get updates, follow us on [X](https://x.com/nestframework) and [LinkedIn](https://linkedin.com/company/nestjs).
- Looking for a job, or have a job to offer? Check out our official [Jobs board](https://jobs.nestjs.com).

## Support

Nest is an MIT-licensed open source project. It can grow thanks to the sponsors and support by the amazing backers. If you'd like to join them, please [read more here](https://docs.nestjs.com/support).

## Stay in touch

- Author - [Kamil Myśliwiec](https://twitter.com/kammysliwiec)
- Website - [https://nestjs.com](https://nestjs.com/)
- Twitter - [@nestframework](https://twitter.com/nestframework)

## License

Nest is [MIT licensed](https://github.com/nestjs/nest/blob/master/LICENSE).

## Docker

Desde `fit_track_api/`, un solo compose levanta Postgres, el API y Mailpit. El compose no
trae contraseña por defecto: define `POSTGRES_PASSWORD` en el shell o en `fit_track_api/.env`
(compose lee ese archivo para interpolar). Sin ella, `docker compose up` termina con
`required variable POSTGRES_PASSWORD is missing a value: Define POSTGRES_PASSWORD`.

```bash
# en fit_track_api/.env: POSTGRES_PASSWORD=<una contraseña local>
docker compose up -d
```

Con el compose, la `DATABASE_URL` del host (Prisma, `pnpm start:dev`) queda
`postgresql://fittrack:<POSTGRES_PASSWORD>@localhost:5432/fittrack_db`.

Todos los puertos se publican solo en `127.0.0.1`, así que nadie en la misma red WiFi puede
conectarse a Postgres, al API ni a Mailpit:

| Servicio     | Puerto en el host                               | Uso                   |
| ------------ | ----------------------------------------------- | --------------------- |
| API          | `127.0.0.1:3000` (`API_BIND_ADDRESS` lo cambia) | HTTP                  |
| Postgres     | `127.0.0.1:5432`                                | Base de datos         |
| Mailpit SMTP | `127.0.0.1:1025`                                | Correo local, sin TLS |
| Mailpit UI   | `127.0.0.1:8025`                                | http://localhost:8025 |

El emulador de Android (`10.0.2.2`), el simulador de iOS (`localhost`) y un teléfono Android con
`adb reverse tcp:3000 tcp:3000` llegan al host por loopback, así que siguen funcionando.

**Excepción: teléfono físico por WiFi (iPhone o Android sin `adb reverse`).** El teléfono entra por
la IP LAN de la Mac/PC, que no escucha con el binding por defecto. Solo mientras pruebas, publica el
API en todas las interfaces y apúntale con esa IP:

```bash
API_BIND_ADDRESS=0.0.0.0 docker compose up -d api
flutter run -d <udid> --dart-define=API_BASE_URL=http://<IP LAN>:3000
```

Postgres y Mailpit siguen en `127.0.0.1` aunque cambies `API_BIND_ADDRESS`. Cuando termines,
vuelve a levantar el API sin la variable.

La imagen del API corre con `NODE_ENV=production`, así que dentro de Docker Swagger no se monta
(`/api/docs` responde 404). Para consultarlo, corre el API con `pnpm start:dev`.

El servicio `api` habla con Postgres por el hostname `postgres` y con Mailpit por `mailpit`. Esas direcciones solo existen dentro de la red del compose. Postgres usa `pg_isready` y el API sondea `GET /api/v1/health` como healthcheck.

## Auth (Firebase), correo local y archivos

Identidad con **Firebase Auth**; dominio en PostgreSQL. Prefijo `api/v1`:

- `POST /auth/register` y `POST /auth/session` con Bearer = ID token de Firebase.
- `POST /auth/logout` revoca refresh tokens en Firebase Admin (opcional si hay red).
- `GET /users/me` y storage con el mismo Bearer.
- Variables: `FIREBASE_AUTH_MODE`, `FIREBASE_PROJECT_ID`, credenciales de service account (ver `.env.example` y `docs/task-planning/firebase-auth-manual-checklist.md`).
- Tests/CI: `FIREBASE_AUTH_MODE=mock` y tokens `mock:<uid>:<email>`. Con `NODE_ENV=production` la API no arranca si `FIREBASE_AUTH_MODE` o `FIREBASE_MESSAGING_MODE` valen `mock` (sin importar mayúsculas ni espacios; AUD-01).
- Push FCM: `FIREBASE_MESSAGING_MODE` (`admin`, `mock` o `disabled`; vacío hereda `FIREBASE_AUTH_MODE`). `NotificationsModule` exporta `NotificationPushService` y `PUSH_MESSAGING_CLIENT`.

Mailpit sigue disponible para SMTP local; el reset de contraseña lo envía Firebase.

Los archivos se guardan en `UPLOAD_DIR` (por defecto `./uploads`, ignorado por git).
Cada usuario solo puede leer o borrar sus propios archivos; un id ajeno responde 404.

## Puerto y URL base

El API usa un solo puerto de desarrollo: `PORT=3000` (ver `.env.example`). `src/config/port.ts`
lo valida al arrancar: si `PORT` no es un entero entre 1 y 65535, el proceso termina con un
mensaje en vez de quedar escuchando en otro lado.

| Cómo corre el API                          | URL desde la Mac/PC     | URL desde la app                                                                      |
| ------------------------------------------ | ----------------------- | ------------------------------------------------------------------------------------- |
| `pnpm start:dev`                           | `http://localhost:3000` | Emulador Android: `http://10.0.2.2:3000` (default de Flutter)                         |
| Docker desde `pnpm dev` (`127.0.0.1:PORT`) | `http://localhost:3000` | Teléfono físico: el panel aplica `adb reverse tcp:3000` y usa `http://localhost:3000` |
| `docker compose up -d` (`127.0.0.1:3000`)  | `http://localhost:3000` | Igual que arriba: emulador `10.0.2.2:3000`, teléfono con `adb reverse tcp:3000`       |

El compose publica el puerto 3000 fijo (en `127.0.0.1` o en `API_BIND_ADDRESS`) y pasa `PORT` al contenedor, así que con el compose deja
`PORT=3000`: otro valor haría que el API escuche en un puerto que el compose no publica. El panel
y el compose usan el mismo puerto del host; no levantes los dos a la vez.

Si cambias `PORT` (fuera del compose), pásalo también a Flutter con `--dart-define=API_BASE_URL=http://<host>:<PORT>`
o en `fit_track_360/env/local.json`. Swagger queda en `/api/docs` (solo si `NODE_ENV` no es
`production`) y los endpoints en `/api/v1`.
