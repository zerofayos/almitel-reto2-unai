#!/usr/bin/env bash
# desplegar.sh (FTP) - Se ejecuta EN LA EC2 como root. Baja el FTPS de SSM y lo (re)arranca.
set -euo pipefail
PREFIX="/almitel/ftp"; DIR="/opt/ftp"; PASV_IP="10.0.2.25"
TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
REGION=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region)
get() { aws ssm get-parameter --region "$REGION" --name "$PREFIX/$1" --with-decryption --query Parameter.Value --output text; }

mkdir -p "$DIR/certs" "$DIR/docker-data"; cd "$DIR"
for f in Dockerfile vsftpd.conf entrypoint.sh docker-compose.yml; do get "$f" > "$f"; done
get ftp.crt > certs/ftp.crt
( umask 077; get ftp.key > certs/ftp.key; get usuarios > docker-data/usuarios )
chmod 644 certs/ftp.crt
printf 'PASV_ADDRESS=%s\nCERT_DIR=./certs\n' "$PASV_IP" > .env
# Amazon Linux no trae buildx (lo necesita "compose build"): se construye con el constructor clásico
DOCKER_BUILDKIT=0 docker build -q -t almitel-ftps:1 .
# --force-recreate: entrypoint.sh solo aplica los usuarios al ARRANCAR; sin esto, compose no reinicia
# el contenedor si solo cambia el contenido de docker-data/usuarios (contraseñas nuevas no se aplicarían)
docker compose up -d --force-recreate
docker compose ps
