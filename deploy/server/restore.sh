#!/usr/bin/env bash
# Restaura un respaldo de Postgres desde S3 (NUBE-01). Corre en el servidor.
#
# Uso:
#   /opt/fittrack/bin/restore.sh --list            # respaldos disponibles
#   /opt/fittrack/bin/restore.sh latest            # el más reciente
#   /opt/fittrack/bin/restore.sh fittrack_db-20261204T093000Z.dump
#
# Detiene la API, reemplaza el contenido de la base (pg_restore --clean) y la
# vuelve a levantar. Pide confirmación. Antes saca un respaldo de seguridad.
set -euo pipefail
export PATH="/snap/bin:/usr/local/bin:/usr/bin:/bin"
DIR=/opt/fittrack
cd "$DIR"
env_value() { sed -n "s/^$1=//p" "$DIR/.env" | head -1 | tr -d '"'; }
BUCKET="$(env_value S3_BUCKET)"
PG_USER="$(env_value POSTGRES_USER)"; PG_USER="${PG_USER:-fittrack}"
PG_DB="$(env_value POSTGRES_DB)"; PG_DB="${PG_DB:-fittrack_db}"
TARGET="${1:-}"

if [ -z "$TARGET" ] || [ "$TARGET" = "--list" ]; then
  aws s3 ls "s3://$BUCKET/backups/"
  [ -z "$TARGET" ] && echo "Indica un archivo o 'latest'." >&2
  exit 0
fi
if [ "$TARGET" = "latest" ]; then
  TARGET="$(aws s3 ls "s3://$BUCKET/backups/" | awk '{print $4}' | grep '\.dump$' | sort | tail -1)"
  [ -n "$TARGET" ] || { echo "No hay respaldos en S3." >&2; exit 1; }
fi
[[ "$TARGET" =~ ^fittrack_db-[0-9TZ]+\.dump$ ]] || { echo "Nombre de respaldo no válido: $TARGET" >&2; exit 1; }

read -r -p "Se reemplazará la base $PG_DB con $TARGET. Escribe RESTAURAR: " answer
[ "$answer" = "RESTAURAR" ] || { echo "Cancelado."; exit 1; }

"$DIR/bin/backup.sh"
umask 077
LOCAL="$DIR/backups/restore-$TARGET"
aws s3 cp "s3://$BUCKET/backups/$TARGET" "$LOCAL" --only-show-errors
docker compose stop api
docker compose exec -T postgres pg_restore -U "$PG_USER" -d "$PG_DB" --clean --if-exists --no-owner --single-transaction < "$LOCAL"
docker compose up -d api
rm -f "$LOCAL"
echo "Restaurado $TARGET."
