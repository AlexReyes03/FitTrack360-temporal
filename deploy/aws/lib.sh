#!/usr/bin/env bash
# Configuración común de los scripts de AWS (NUBE-01). Se carga con `source`.
# Los recursos se buscan por etiqueta (Project=FitTrack360), no por IDs
# guardados: así cualquier integrante con acceso al laboratorio puede correr
# los scripts y obtiene los mismos recursos.
set -euo pipefail

export AWS_PROFILE="${AWS_PROFILE:-academy}"
export AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_PAGER=""

PROJECT_TAG="FitTrack360"
NAME_PREFIX="ft360"
INSTANCE_NAME="${NAME_PREFIX}-api"
SG_NAME="${NAME_PREFIX}-api-sg"
KEY_NAME="${NAME_PREFIX}-deploy"
KEY_PATH="${KEY_PATH:-$HOME/keys/${KEY_NAME}.pem}"
INSTANCE_TYPE="${INSTANCE_TYPE:-t3.micro}"
VOLUME_GB="${VOLUME_GB:-20}"
INSTANCE_PROFILE="LabInstanceProfile"
SSH_USER="ubuntu"
REMOTE_DIR="/opt/fittrack"
# Ubuntu 24.04 LTS amd64 publicada por Canonical (parámetro público de SSM).
AMI_PARAMETER="/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*" >&2; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

tag_spec() {
  # tag_spec <tipo> <nombre>
  printf 'ResourceType=%s,Tags=[{Key=Project,Value=%s},{Key=Name,Value=%s}]' \
    "$1" "$PROJECT_TAG" "$2"
}

require_aws() {
  command -v aws >/dev/null || fail "Instala la CLI de AWS (brew install awscli)."
  aws sts get-caller-identity --query Arn --output text >/dev/null 2>&1 ||
    fail "Las credenciales del perfil '$AWS_PROFILE' no sirven. Copia las de AWS Details del Learner Lab a ~/.aws/credentials."
}

my_ip() { curl -fsS https://checkip.amazonaws.com | tr -d '[:space:]'; }

# ID de la instancia del proyecto que no esté terminada (vacío si no hay).
instance_id() {
  aws ec2 describe-instances \
    --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=tag:Name,Values=$INSTANCE_NAME" \
      "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[0].InstanceId' --output text | awk '{print $1}' | sed 's/^None$//'
}

instance_state() {
  aws ec2 describe-instances --instance-ids "$1" \
    --query 'Reservations[0].Instances[0].State.Name' --output text
}

sg_id() {
  aws ec2 describe-security-groups \
    --filters "Name=group-name,Values=$SG_NAME" "Name=tag:Project,Values=$PROJECT_TAG" \
    --query 'SecurityGroups[0].GroupId' --output text | sed 's/^None$//'
}

eip_alloc() {
  aws ec2 describe-addresses \
    --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=tag:Name,Values=${NAME_PREFIX}-api-eip" \
    --query 'Addresses[0].AllocationId' --output text | sed 's/^None$//'
}

eip_ip() {
  aws ec2 describe-addresses --allocation-ids "$1" --query 'Addresses[0].PublicIp' --output text
}

bucket_name() {
  # El bucket lleva un sufijo aleatorio; se encuentra por su etiqueta.
  local name
  for name in $(aws s3api list-buckets --prefix "${NAME_PREFIX}-files-" --query 'Buckets[].Name' --output text); do
    if aws s3api get-bucket-tagging --bucket "$name" --query "TagSet[?Key=='Project'].Value" --output text 2>/dev/null | grep -qx "$PROJECT_TAG"; then
      echo "$name"; return
    fi
  done
}

# 3.85.10.20 -> 3-85-10-20.sslip.io (Let's Encrypt emite para este nombre).
domain_for_ip() { echo "${1//./-}.sslip.io"; }

ssh_opts() {
  echo "-i $KEY_PATH -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10"
}
