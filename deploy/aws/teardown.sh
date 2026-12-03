#!/usr/bin/env bash
# Borra TODO lo de FitTrack360 en AWS después de la entrega: libera la IP
# elástica, termina la instancia (y su disco), borra el security group, el
# key pair y, con --bucket, vacía y borra el bucket S3 (fotos y respaldos).
# Solo toca recursos con la etiqueta Project=FitTrack360.
#
# Uso: deploy/aws/teardown.sh [--eip-only] [--bucket]
#   --eip-only  solo libera la IP elástica (deja de cobrar ~3.6 USD/mes);
#               la URL HTTPS cambia y el APK de release deja de apuntar a ella.
source "$(dirname "$0")/lib.sh"
require_aws
EIP_ONLY=false; WITH_BUCKET=false
for arg in "$@"; do
  case "$arg" in
    --eip-only) EIP_ONLY=true ;;
    --bucket) WITH_BUCKET=true ;;
    *) fail "Opción desconocida: $arg" ;;
  esac
done

read -r -p "Esto borra recursos de FitTrack360 en AWS. Escribe BORRAR para seguir: " answer
[ "$answer" = "BORRAR" ] || fail "Cancelado."

ALLOC_ID="$(eip_alloc)"
if [ -n "$ALLOC_ID" ]; then
  ASSOC="$(aws ec2 describe-addresses --allocation-ids "$ALLOC_ID" --query 'Addresses[0].AssociationId' --output text)"
  [ "$ASSOC" != "None" ] && aws ec2 disassociate-address --association-id "$ASSOC"
  aws ec2 release-address --allocation-id "$ALLOC_ID"
  log "IP elástica liberada ($ALLOC_ID)"
fi
$EIP_ONLY && exit 0

INSTANCE_ID="$(instance_id)"
if [ -n "$INSTANCE_ID" ]; then
  aws ec2 terminate-instances --instance-ids "$INSTANCE_ID" >/dev/null
  aws ec2 wait instance-terminated --instance-ids "$INSTANCE_ID"
  log "Instancia terminada ($INSTANCE_ID)"
fi
SG_ID="$(sg_id)"
[ -n "$SG_ID" ] && aws ec2 delete-security-group --group-id "$SG_ID" && log "Security group borrado ($SG_ID)"
if aws ec2 describe-key-pairs --key-names "$KEY_NAME" >/dev/null 2>&1; then
  aws ec2 delete-key-pair --key-name "$KEY_NAME"
  log "Key pair borrado ($KEY_NAME). La llave local $KEY_PATH ya no sirve."
fi
if $WITH_BUCKET; then
  BUCKET="$(bucket_name)"
  if [ -n "$BUCKET" ]; then
    aws s3 rm "s3://$BUCKET" --recursive >/dev/null
    aws s3api delete-bucket --bucket "$BUCKET"
    log "Bucket borrado ($BUCKET)"
  fi
else
  log "El bucket se conservó (usa --bucket para borrarlo con sus fotos y respaldos)."
fi
