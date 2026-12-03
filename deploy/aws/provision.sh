#!/usr/bin/env bash
# Crea (o reutiliza) la infraestructura de FitTrack360 en el Learner Lab:
# key pair, security group, bucket S3 privado, instancia EC2 e IP elástica.
# Es idempotente: si un recurso con la etiqueta Project=FitTrack360 ya existe,
# lo reutiliza. No toca recursos sin esa etiqueta.
#
# Uso: deploy/aws/provision.sh
source "$(dirname "$0")/lib.sh"
require_aws
HERE="$(cd "$(dirname "$0")" && pwd)"

# --- Key pair -------------------------------------------------------------
if aws ec2 describe-key-pairs --key-names "$KEY_NAME" >/dev/null 2>&1; then
  [ -f "$KEY_PATH" ] || fail "El key pair $KEY_NAME existe en AWS pero no está $KEY_PATH. Pide la llave a quien lo creó o borra el key pair."
  log "Key pair $KEY_NAME ya existe ($KEY_PATH)"
else
  log "Creando key pair $KEY_NAME en $KEY_PATH"
  mkdir -p "$(dirname "$KEY_PATH")"
  chmod 700 "$(dirname "$KEY_PATH")"
  umask 077
  aws ec2 create-key-pair --key-name "$KEY_NAME" --key-type ed25519 \
    --tag-specifications "$(tag_spec key-pair "$KEY_NAME")" \
    --query KeyMaterial --output text > "$KEY_PATH"
  chmod 400 "$KEY_PATH"
fi

# --- Security group -------------------------------------------------------
VPC_ID="$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)"
SG_ID="$(sg_id)"
if [ -z "$SG_ID" ]; then
  log "Creando security group $SG_NAME"
  SG_ID="$(aws ec2 create-security-group --group-name "$SG_NAME" \
    --description "FitTrack360 API: 80/443 publicos, 22 solo admin" --vpc-id "$VPC_ID" \
    --tag-specifications "$(tag_spec security-group "$SG_NAME")" \
    --query GroupId --output text)"
  aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --ip-permissions \
    'IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0,Description=HTTP-ACME-redirect}],Ipv6Ranges=[{CidrIpv6=::/0}]' \
    'IpProtocol=tcp,FromPort=443,ToPort=443,IpRanges=[{CidrIp=0.0.0.0/0,Description=HTTPS}],Ipv6Ranges=[{CidrIpv6=::/0}]' >/dev/null
  "$HERE/allow-my-ip.sh"
else
  log "Security group $SG_NAME ya existe ($SG_ID)"
fi

# --- Bucket S3 privado ----------------------------------------------------
BUCKET="$(bucket_name)"
if [ -z "$BUCKET" ]; then
  BUCKET="${NAME_PREFIX}-files-$(openssl rand -hex 4)"
  log "Creando bucket privado $BUCKET"
  aws s3api create-bucket --bucket "$BUCKET" --object-ownership BucketOwnerEnforced >/dev/null
  aws s3api put-bucket-tagging --bucket "$BUCKET" \
    --tagging "TagSet=[{Key=Project,Value=$PROJECT_TAG},{Key=Name,Value=${NAME_PREFIX}-files}]"
else
  log "Bucket $BUCKET ya existe; se reaplica su configuración"
fi
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'
# Respaldos: se borran a los 14 días. Subidas multiparte abandonadas: 1 día.
aws s3api put-bucket-lifecycle-configuration --bucket "$BUCKET" --lifecycle-configuration '{
  "Rules": [
    {"ID":"respaldos-14-dias","Status":"Enabled","Filter":{"Prefix":"backups/"},"Expiration":{"Days":14}},
    {"ID":"multiparte-abandonada","Status":"Enabled","Filter":{"Prefix":""},"AbortIncompleteMultipartUpload":{"DaysAfterInitiation":1}}
  ]}' >/dev/null
# Solo TLS: cualquier petición sin HTTPS se rechaza.
aws s3api put-bucket-policy --bucket "$BUCKET" --policy "{
  \"Version\":\"2012-10-17\",
  \"Statement\":[{\"Sid\":\"SoloTLS\",\"Effect\":\"Deny\",\"Principal\":\"*\",\"Action\":\"s3:*\",
    \"Resource\":[\"arn:aws:s3:::$BUCKET\",\"arn:aws:s3:::$BUCKET/*\"],
    \"Condition\":{\"Bool\":{\"aws:SecureTransport\":\"false\"}}}]}"

# --- Instancia EC2 --------------------------------------------------------
INSTANCE_ID="$(instance_id)"
if [ -z "$INSTANCE_ID" ]; then
  AMI_ID="$(aws ssm get-parameter --name "$AMI_PARAMETER" --query Parameter.Value --output text)"
  log "Creando instancia $INSTANCE_TYPE con Ubuntu 24.04 ($AMI_ID)"
  INSTANCE_ID="$(aws ec2 run-instances \
    --image-id "$AMI_ID" --instance-type "$INSTANCE_TYPE" --count 1 \
    --key-name "$KEY_NAME" --security-group-ids "$SG_ID" \
    --iam-instance-profile "Name=$INSTANCE_PROFILE" \
    --credit-specification CpuCredits=standard \
    --metadata-options HttpTokens=required,HttpPutResponseHopLimit=2,HttpEndpoint=enabled \
    --block-device-mappings "[{\"DeviceName\":\"/dev/sda1\",\"Ebs\":{\"VolumeSize\":$VOLUME_GB,\"VolumeType\":\"gp3\",\"Encrypted\":true,\"DeleteOnTermination\":true}}]" \
    --user-data "fileb://$HERE/user-data.sh" \
    --tag-specifications "$(tag_spec instance "$INSTANCE_NAME")" "$(tag_spec volume "${INSTANCE_NAME}-disk")" \
    --query 'Instances[0].InstanceId' --output text)"
  aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
else
  log "Instancia $INSTANCE_NAME ya existe ($INSTANCE_ID)"
fi

# --- IP elástica ----------------------------------------------------------
ALLOC_ID="$(eip_alloc)"
if [ -z "$ALLOC_ID" ]; then
  log "Reservando IP elástica"
  ALLOC_ID="$(aws ec2 allocate-address --domain vpc \
    --tag-specifications "$(tag_spec elastic-ip "${NAME_PREFIX}-api-eip")" \
    --query AllocationId --output text)"
fi
ASSOCIATED="$(aws ec2 describe-addresses --allocation-ids "$ALLOC_ID" --query 'Addresses[0].InstanceId' --output text)"
if [ "$ASSOCIATED" != "$INSTANCE_ID" ]; then
  [ "$(instance_state "$INSTANCE_ID")" = "running" ] || aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
  aws ec2 associate-address --allocation-id "$ALLOC_ID" --instance-id "$INSTANCE_ID" >/dev/null
fi
IP="$(eip_ip "$ALLOC_ID")"

cat <<SUMMARY

Recursos de FitTrack360 (Project=$PROJECT_TAG):
  Instancia:       $INSTANCE_ID ($INSTANCE_TYPE)
  IP elástica:     $IP ($ALLOC_ID)
  Security group:  $SG_ID
  Bucket S3:       $BUCKET
  Key pair:        $KEY_NAME -> $KEY_PATH
  Dominio HTTPS:   https://$(domain_for_ip "$IP")

Siguiente paso: deploy/deploy.sh
SUMMARY
