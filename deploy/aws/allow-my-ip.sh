#!/usr/bin/env bash
# Deja el puerto 22 del security group abierto solo para la IP pública actual
# de esta computadora (/32). Quita cualquier otra regla de SSH. Córrelo cuando
# cambie tu IP (otra red, reinicio del módem) y SSH deje de conectar.
source "$(dirname "$0")/lib.sh"
require_aws
SG_ID="$(sg_id)"
[ -n "$SG_ID" ] || fail "No existe el security group $SG_NAME. Corre provision.sh."
IP="$(my_ip)"
[[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "No se pudo obtener tu IP pública."

OLD="$(aws ec2 describe-security-groups --group-ids "$SG_ID" \
  --query 'SecurityGroups[0].IpPermissions[?FromPort==`22`].IpRanges[].CidrIp' --output text)"
for cidr in $OLD; do
  [ "$cidr" = "$IP/32" ] && continue
  log "Quitando SSH para $cidr"
  aws ec2 revoke-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 22 --cidr "$cidr" >/dev/null
done
if ! grep -qx "$IP/32" <<<"$(tr '\t' '\n' <<<"$OLD")"; then
  log "Permitiendo SSH solo desde $IP/32"
  aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --ip-permissions \
    "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$IP/32,Description=SSH-admin}]" >/dev/null
else
  log "SSH ya permitido solo desde $IP/32"
fi
