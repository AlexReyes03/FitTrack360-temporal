#!/usr/bin/env bash
# Respaldo de Postgres a S3 (NUBE-01). Corre en el servidor: cron diario
# (/etc/cron.d/fittrack-backup) o a mano: /opt/fittrack/bin/backup.sh
#
# pg_dump en formato custom (-Fc, comprimido) -> s3://<bucket>/backups/.
# El bucket borra los respaldos a los 14 días (regla de ciclo de vida).
# Se guardan además los 3 más recientes en /opt/fittrack/backups.
set -euo pipefail
export PATH="/snap/bin:/usr/local/bin:/usr/bin:/bin"
DIR=/opt/fittrack
cd "$DIR"
env_value() { sed -n "s/^$1=//p" "$DIR/.env" | head -1 | tr -d '"'; }
BUCKET="$(env_value S3_BUCKET)"
PG_USER="$(env_value POSTGRES_USER)"; PG_USER="${PG_USER:-fittrack}"
PG_DB="$(env_value POSTGRES_DB)"; PG_DB="${PG_DB:-fittrack_db}"
[ -n "$BUCKET" ] || { echo "S3_BUCKET vacío en $DIR/.env" >&2; exit 1; }

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
FILE="$DIR/backups/fittrack_db-$STAMP.dump"
umask 077
docker compose exec -T postgres pg_dump -U "$PG_USER" -d "$PG_DB" -Fc > "$FILE"
[ -s "$FILE" ] || { echo "El respaldo quedó vacío" >&2; rm -f "$FILE"; exit 1; }
aws s3 cp "$FILE" "s3://$BUCKET/backups/$(basename "$FILE")" --sse AES256 --only-show-errors
ls -1t "$DIR"/backups/*.dump | tail -n +4 | xargs -r rm -f
echo "$(date -u +%FT%TZ) respaldo OK: s3://$BUCKET/backups/$(basename "$FILE") ($(stat -c %s "$FILE") bytes)"
