#!/usr/bin/env bash
# Vuelve a levantar todo después de que el Learner Lab se reinicia (la sesión
# dura 4 h y al terminar detiene la instancia). Pasos previos: «Start Lab» en
# AWS Academy y copiar las credenciales nuevas a ~/.aws/credentials [academy].
#
# Enciende la instancia, actualiza la regla SSH con tu IP y espera a que
# https://<ip>.sslip.io/api/v1/health responda. Los contenedores tienen
# restart: unless-stopped, así que arrancan solos con Docker.
source "$(dirname "$0")/lib.sh"
require_aws
INSTANCE_ID="$(instance_id)"
[ -n "$INSTANCE_ID" ] || fail "No hay instancia $INSTANCE_NAME. Corre provision.sh y deploy.sh."
STATE="$(instance_state "$INSTANCE_ID")"
if [ "$STATE" = "stopping" ]; then aws ec2 wait instance-stopped --instance-ids "$INSTANCE_ID"; STATE=stopped; fi
if [ "$STATE" != "running" ]; then
  log "Encendiendo $INSTANCE_ID"
  aws ec2 start-instances --instance-ids "$INSTANCE_ID" >/dev/null
  aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
fi
"$(dirname "$0")/allow-my-ip.sh"
ALLOC_ID="$(eip_alloc)"
[ -n "$ALLOC_ID" ] || fail "No hay IP elástica del proyecto. Corre provision.sh."
DOMAIN="$(domain_for_ip "$(eip_ip "$ALLOC_ID")")"
log "Esperando https://$DOMAIN/api/v1/health (hasta 5 min)"
for _ in $(seq 1 60); do
  if BODY="$(curl -fsS --max-time 5 "https://$DOMAIN/api/v1/health" 2>/dev/null)"; then
    echo "$BODY"
    log "Listo: https://$DOMAIN"
    exit 0
  fi
  sleep 5
done
fail "La API no respondió. Revisa: ssh -i $KEY_PATH $SSH_USER@$(eip_ip "$ALLOC_ID") 'cd $REMOTE_DIR && docker compose ps && docker compose logs --tail 50 api'"
