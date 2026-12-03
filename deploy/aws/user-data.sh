#!/bin/bash
# Arranque inicial de la instancia (cloud-init, una sola vez). Lo pasa
# provision.sh como user-data. Deja el servidor listo para recibir el
# despliegue: Docker, swap, actualizaciones automáticas de seguridad,
# SSH solo con llave y la CLI de AWS para los respaldos.
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

# 1. Swap de 2 GB: t3.micro tiene 1 GB de RAM.
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
  echo 'vm.swappiness=10' > /etc/sysctl.d/99-fittrack-swap.conf
  sysctl --system
fi

# 2. Paquetes: Docker + Compose v2 de Ubuntu, actualizaciones automáticas.
apt-get update
apt-get install -y docker.io docker-compose-v2 unattended-upgrades cron gzip
systemctl enable --now docker cron
usermod -aG docker ubuntu

# Logs de contenedores acotados (sin CloudWatch: se leen con docker logs).
cat > /etc/docker/daemon.json <<'JSON'
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
JSON
systemctl restart docker

# 3. Actualizaciones de seguridad automáticas (reinicio a las 09:00 UTC = 03:00 CDMX).
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'CONF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
CONF
cat > /etc/apt/apt.conf.d/52fittrack-unattended <<'CONF'
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-Time "09:00";
CONF

# 4. SSH: solo llave, sin root.
cat > /etc/ssh/sshd_config.d/60-fittrack.conf <<'CONF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
CONF
systemctl reload ssh || systemctl reload sshd || true

# 5. CLI de AWS para subir respaldos a S3 (usa el rol LabRole de la instancia).
snap install aws-cli --classic

# 6. Carpeta de la app, del usuario ubuntu (no root).
mkdir -p /opt/fittrack/bin /opt/fittrack/backups
chown -R ubuntu:ubuntu /opt/fittrack
chmod 750 /opt/fittrack
