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
