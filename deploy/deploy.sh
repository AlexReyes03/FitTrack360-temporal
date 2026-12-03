#!/usr/bin/env bash
# Despliega la API en la instancia EC2 (NUBE-01).
#
# 1. Construye en la Mac las imágenes linux/amd64 (runtime y migrate) a partir
#    de `git archive HEAD:fit_track_api`: solo archivos versionados, así nunca
#    viaja un .env ni algo sin commitear.
# 2. Las sube por SSH (docker save | docker load); la t3.micro no compila.
# 3. Copia el compose, el Caddyfile y los scripts de respaldo a /opt/fittrack.
# 4. docker compose up -d: corre migraciones + seed y arranca API y Caddy.
# 5. Programa el respaldo diario y comprueba https://<dominio>/api/v1/health.
#
# Requisitos: deploy/aws/provision.sh ya corrido y /opt/fittrack/.env subido
# con deploy/push-secrets.sh.
source "$(dirname "$0")/aws/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HERE="$ROOT/deploy"
require_aws
command -v docker >/dev/null || fail "Necesitas Docker en esta computadora."

ALLOC_ID="$(eip_alloc)"; [ -n "$ALLOC_ID" ] || fail "No hay IP elástica. Corre deploy/aws/provision.sh."
IP="$(eip_ip "$ALLOC_ID")"
DOMAIN="$(domain_for_ip "$IP")"
# shellcheck disable=SC2046
SSH=(ssh $(ssh_opts) "$SSH_USER@$IP")
# shellcheck disable=SC2046
SCP=(scp $(ssh_opts))

SHA="$(git -C "$ROOT" rev-parse --short HEAD)"
if [ -n "$(git -C "$ROOT" status --porcelain -- fit_track_api)" ]; then
  log "Aviso: fit_track_api tiene cambios sin commitear; se despliega solo HEAD ($SHA)."
fi

log "Esperando a que la instancia termine su arranque inicial (cloud-init)"
for _ in $(seq 1 30); do "${SSH[@]}" true 2>/dev/null && break; sleep 5; done
"${SSH[@]}" "cloud-init status --wait >/dev/null; docker compose version >/dev/null" ||
  fail "La instancia no tiene Docker listo. Revisa /var/log/cloud-init-output.log."
"${SSH[@]}" "test -f $REMOTE_DIR/.env" ||
  fail "Falta $REMOTE_DIR/.env en el servidor. Corre deploy/push-secrets.sh primero."

log "Construyendo imágenes linux/amd64 de $SHA"
CTX="$(mktemp -t fittrack-ctx)"
trap 'rm -f "$CTX"' EXIT
git -C "$ROOT" archive --format=tar HEAD:fit_track_api > "$CTX"
docker build --platform linux/amd64 --target migrate -t "fittrack-api-migrate:$SHA" - < "$CTX"
docker build --platform linux/amd64 --target runtime -t "fittrack-api:$SHA" - < "$CTX"

log "Subiendo imágenes a la instancia (docker save | docker load)"
docker save "fittrack-api:$SHA" "fittrack-api-migrate:$SHA" | gzip -1 |
  "${SSH[@]}" "gunzip | docker load >/dev/null && docker tag fittrack-api:$SHA fittrack-api:current && docker tag fittrack-api-migrate:$SHA fittrack-api-migrate:current"

log "Copiando compose, Caddyfile y scripts de respaldo"
"${SCP[@]}" "$HERE/docker-compose.prod.yml" "$SSH_USER@$IP:$REMOTE_DIR/docker-compose.yml"
"${SCP[@]}" "$HERE/Caddyfile" "$SSH_USER@$IP:$REMOTE_DIR/Caddyfile"
"${SCP[@]}" "$HERE/server/backup.sh" "$HERE/server/restore.sh" "$SSH_USER@$IP:$REMOTE_DIR/bin/"
"${SSH[@]}" "chmod 750 $REMOTE_DIR/bin/*.sh && echo $SHA > $REMOTE_DIR/RELEASE"

log "Levantando servicios (migraciones + seed + API + Caddy)"
"${SSH[@]}" "cd $REMOTE_DIR && docker compose up -d --remove-orphans && docker compose ps --format 'table {{.Service}}\t{{.Status}}'"
"${SSH[@]}" "cd $REMOTE_DIR && docker compose logs --no-color --tail 5 migrate"

log "Programando respaldo diario (09:30 UTC = 03:30 CDMX)"
"${SSH[@]}" "echo '30 9 * * * ubuntu $REMOTE_DIR/bin/backup.sh >> $REMOTE_DIR/backups/backup.log 2>&1' | sudo tee /etc/cron.d/fittrack-backup >/dev/null && sudo chmod 644 /etc/cron.d/fittrack-backup"

log "Limpiando imágenes viejas en el servidor"
"${SSH[@]}" "docker image prune -f >/dev/null; docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^fittrack-api(-migrate)?:' | grep -v -e ':current\$' -e ':$SHA\$' | xargs -r docker rmi >/dev/null 2>&1 || true"

log "Comprobando https://$DOMAIN/api/v1/health"
for _ in $(seq 1 40); do
  if BODY="$(curl -fsS --max-time 5 "https://$DOMAIN/api/v1/health" 2>/dev/null)"; then
    echo "$BODY"
    log "Desplegado $SHA en https://$DOMAIN"
    exit 0
  fi
  sleep 5
done
fail "No respondió https://$DOMAIN/api/v1/health. Revisa: ${SSH[*]} 'cd $REMOTE_DIR && docker compose logs --tail 80'"
