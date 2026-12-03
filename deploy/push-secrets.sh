#!/usr/bin/env bash
# Genera y sube /opt/fittrack/.env al servidor sin mostrar ningún valor.
#
# Toma de tu fit_track_api/.env local SOLO estas variables:
#   FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY,
#   FIREBASE_MESSAGING_MODE, USDA_FDC_API_KEY
# y las combina con los valores de producción: contraseña aleatoria de
# Postgres (se conserva si ya existe en el servidor), DATABASE_URL interna,
# DOMAIN y CORS con la IP elástica, y STORAGE_DRIVER=s3 con el bucket.
#
# Uso (desde la raíz del repo):
#   deploy/push-secrets.sh                  # secretos reales (los corre quien tiene el .env)
#   deploy/push-secrets.sh --sin-firebase   # placeholders de .env.example: la API
#                                           # arranca y /health responde, pero el login no
#   ENV_FILE=/otra/ruta/.env deploy/push-secrets.sh
source "$(dirname "$0")/aws/lib.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="real"
[ "${1:-}" = "--sin-firebase" ] && MODE="placeholder"
SOURCE_FILE="${ENV_FILE:-$ROOT/fit_track_api/.env}"
[ "$MODE" = "placeholder" ] && SOURCE_FILE="$ROOT/fit_track_api/.env.example"
[ -f "$SOURCE_FILE" ] || fail "No existe $SOURCE_FILE"

require_aws
ALLOC_ID="$(eip_alloc)"; [ -n "$ALLOC_ID" ] || fail "No hay IP elástica. Corre deploy/aws/provision.sh."
IP="$(eip_ip "$ALLOC_ID")"
DOMAIN="$(domain_for_ip "$IP")"
BUCKET="$(bucket_name)"; [ -n "$BUCKET" ] || fail "No hay bucket del proyecto. Corre deploy/aws/provision.sh."
[ -f "$KEY_PATH" ] || fail "Falta la llave SSH $KEY_PATH."
# shellcheck disable=SC2046
SSH=(ssh $(ssh_opts) "$SSH_USER@$IP")

umask 077
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

# Copia VARIABLE=valor tal cual (incluye valores entre comillas de varias líneas).
extract() {
  awk -v key="$1" '
    !open && index($0, key "=") == 1 {
      print; v = substr($0, length(key) + 2)
      if (v ~ /^"/ && !(length(v) > 1 && v ~ /"[[:space:]]*$/)) open = 1
      next
    }
    open { print; if ($0 ~ /"[[:space:]]*$/) open = 0 }
  ' "$SOURCE_FILE"
}

# La contraseña de Postgres se conserva si el servidor ya tiene una: el
# volumen de datos se inicializó con ella.
PG_PASSWORD="$("${SSH[@]}" "sed -n 's/^POSTGRES_PASSWORD=//p' $REMOTE_DIR/.env 2>/dev/null" || true)"
if [ -z "$PG_PASSWORD" ]; then
  PG_PASSWORD="$(openssl rand -hex 24)"
  log "Contraseña de Postgres nueva (aleatoria)"
else
  log "Se conserva la contraseña de Postgres del servidor"
fi

{
  echo "# Generado por deploy/push-secrets.sh el $(date -u +%FT%TZ). No editar a mano."
  echo "DOMAIN=$DOMAIN"
  echo "POSTGRES_USER=fittrack"
  echo "POSTGRES_DB=fittrack_db"
  echo "POSTGRES_PASSWORD=$PG_PASSWORD"
  echo "DATABASE_URL=postgresql://fittrack:$PG_PASSWORD@postgres:5432/fittrack_db"
  echo "CORS_ORIGINS=https://$DOMAIN"
  echo "REQUEST_TIMEOUT_MS=30000"
  echo "STORAGE_DRIVER=s3"
  echo "S3_BUCKET=$BUCKET"
  echo "AWS_REGION=$AWS_REGION"
  echo "FIREBASE_AUTH_MODE=admin"
  for key in FIREBASE_PROJECT_ID FIREBASE_CLIENT_EMAIL FIREBASE_PRIVATE_KEY FIREBASE_MESSAGING_MODE USDA_FDC_API_KEY; do
    extract "$key"
  done
} > "$TMP"

# Cuenta de servicio en JSON (Firebase consola > Cuentas de servicio > Generar
# nueva clave privada). Si se pasa SA_JSON=/ruta/clave.json, sus valores
# reemplazan a los del .env. Nunca se imprimen.
if [ -n "${SA_JSON:-}" ]; then
  [ -f "$SA_JSON" ] || fail "No existe SA_JSON=$SA_JSON."
  sed -i.bak -E '/^FIREBASE_(PROJECT_ID|CLIENT_EMAIL|PRIVATE_KEY)=/d' "$TMP" && rm -f "$TMP.bak"
  python3 -I - "$SA_JSON" >> "$TMP" <<'PY' || fail "SA_JSON no es una clave de cuenta de servicio válida."
import json, sys
d = json.load(open(sys.argv[1]))
assert d.get("type") == "service_account"
key = d["private_key"].replace("\n", "\\n")
print("FIREBASE_PROJECT_ID=" + d["project_id"])
print("FIREBASE_CLIENT_EMAIL=" + d["client_email"])
print('FIREBASE_PRIVATE_KEY="' + key + '"')
PY
  log "Credenciales de Firebase Admin tomadas de la cuenta de servicio (SA_JSON)"
fi

# FIREBASE_PROJECT_ID no es secreto: si el .env local no lo trae (la API local
# lo hereda de .env.example), se toma de la plantilla versionada.
if ! grep -Eq '^FIREBASE_PROJECT_ID=.+' "$TMP"; then
  EXAMPLE_ID="$(grep -E '^FIREBASE_PROJECT_ID=.+' "$ROOT/fit_track_api/.env.example" | tail -1 | cut -d= -f2-)"
  if [ -n "$EXAMPLE_ID" ]; then
    sed -i.bak '/^FIREBASE_PROJECT_ID=/d' "$TMP" && rm -f "$TMP.bak"
    echo "FIREBASE_PROJECT_ID=$EXAMPLE_ID" >> "$TMP"
    log "FIREBASE_PROJECT_ID tomado de fit_track_api/.env.example ($EXAMPLE_ID)"
  fi
fi

# Comprobaciones sin imprimir valores.
for key in FIREBASE_PROJECT_ID FIREBASE_CLIENT_EMAIL FIREBASE_PRIVATE_KEY; do
  grep -Eq "^$key=.+" "$TMP" || fail "$key no está en $SOURCE_FILE."
done
if [ "$MODE" = "real" ]; then
  grep -q 'xxxxx@' "$TMP" && fail "FIREBASE_CLIENT_EMAIL parece el placeholder de .env.example."
  grep -Eq '^USDA_FDC_API_KEY=.+' "$TMP" || log "Aviso: USDA_FDC_API_KEY vacía; la búsqueda de alimentos responderá 503 y la app abrirá captura manual."
fi
if grep -Eq '^FIREBASE_MESSAGING_MODE=[[:space:]]*"?mock' "$TMP"; then
  fail "FIREBASE_MESSAGING_MODE=mock no se permite en producción; usa admin, disabled o vacío."
fi

log "Subiendo $REMOTE_DIR/.env (chmod 600) a $IP"
"${SSH[@]}" "umask 077 && cat > $REMOTE_DIR/.env.new && chmod 600 $REMOTE_DIR/.env.new && mv $REMOTE_DIR/.env.new $REMOTE_DIR/.env" < "$TMP"
log "Variables escritas: $(sed -n 's/^\([A-Z0-9_]*\)=.*/\1/p' "$TMP" | tr '\n' ' ')"

if "${SSH[@]}" "test -f $REMOTE_DIR/docker-compose.yml"; then
  log "Reiniciando la API con los valores nuevos"
  "${SSH[@]}" "cd $REMOTE_DIR && docker compose up -d --no-deps --force-recreate api >/dev/null 2>&1"
  for _ in $(seq 1 30); do
    if BODY="$(curl -fsS --max-time 5 "https://$DOMAIN/api/v1/health" 2>/dev/null)"; then
      log "Health: $BODY"; exit 0
    fi
    sleep 4
  done
  fail "La API no respondió tras reiniciar. Revisa: ssh -i $KEY_PATH $SSH_USER@$IP 'cd $REMOTE_DIR && docker compose logs --tail 80 api'"
else
  log "Aún no hay despliegue; corre deploy/deploy.sh."
fi
