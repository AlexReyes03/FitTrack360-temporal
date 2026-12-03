#!/usr/bin/env bash
# Detiene la instancia para no gastar crédito (los datos de Postgres y los
# certificados quedan en el disco EBS). La IP elástica se conserva y sigue
# cobrando ~0.005 USD/h aunque la instancia esté apagada.
source "$(dirname "$0")/lib.sh"
require_aws
INSTANCE_ID="$(instance_id)"
[ -n "$INSTANCE_ID" ] || fail "No hay instancia $INSTANCE_NAME."
log "Deteniendo $INSTANCE_ID"
aws ec2 stop-instances --instance-ids "$INSTANCE_ID" >/dev/null
aws ec2 wait instance-stopped --instance-ids "$INSTANCE_ID"
log "Detenida."
