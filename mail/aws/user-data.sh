#!/bin/bash
# user-data.sh - Pegar en EC2 > Lanzar instancia > Detalles avanzados > Datos de usuario.
# AMI: Amazon Linux 2023. Se ejecuta UNA vez, como root, en el primer arranque.
# Log: /var/log/almitel-user-data.log
set -euxo pipefail
exec > >(tee /var/log/almitel-user-data.log) 2>&1

# 1. Docker (y que arranque solo en cada reinicio)
dnf install -y docker
systemctl enable --now docker

# 2. Plugin "docker compose" (Amazon Linux no lo trae empaquetado)
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-$(uname -m)" \
     -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
docker compose version

# 3. Script de despliegue
mkdir -p /opt/mail
cat > /opt/mail/desplegar.sh <<'DESPLEGAR'
#!/usr/bin/env bash
# desplegar.sh - Se ejecuta EN LA EC2 (como root). Lo instala user-data en /opt/mail/desplegar.sh.
# Descarga de SSM la configuración y el certificado y (re)arranca el correo.
# Volver a ejecutarlo tras cambiar algo en SSM:   sudo /opt/mail/desplegar.sh
set -euo pipefail
PREFIX="/almitel/mail"
DIR="/opt/mail"

# Región en la que está la instancia (servicio de metadatos IMDSv2)
TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
REGION=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region)

get() { aws ssm get-parameter --region "$REGION" --name "$PREFIX/$1" --with-decryption \
          --query Parameter.Value --output text; }

mkdir -p "$DIR/certs" "$DIR/docker-data/dms/config"
cd "$DIR"
echo ">> Descargando configuración de SSM ($REGION)"
get docker-compose.yml > docker-compose.yml
get mailserver.env     > mailserver.env
get mail.crt           > certs/mail.crt
( umask 077; get mail.key > certs/mail.key )
chmod 644 certs/mail.crt; chmod 600 certs/mail.key
echo "CERT_DIR=./certs" > .env          # el compose lee aquí los certificados

echo ">> Arrancando el correo"
docker compose pull
docker compose up -d
docker compose ps
DESPLEGAR
chmod 700 /opt/mail/desplegar.sh

# 4. Primer despliegue
/opt/mail/desplegar.sh
