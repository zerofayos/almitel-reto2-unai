#!/usr/bin/env bash
# actualizar_usuarios.sh - En ☁️ CLOUDSHELL, desde ftp/aws/. Sube SOLO ../docker-data/usuarios (hashes) a SSM
# y vuelve a desplegar el FTPS con abrir_ftp.sh. Sirve para dar de alta usuarios o cambiar contraseñas
# sin volver a subir la clave privada ftp.key.   Antes, en 🖥️ GIT BASH: ../crear_usuario.sh <usuario>
set -euo pipefail
export AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""   # sin paginador (si no, se para en ":")
USU="../docker-data/usuarios"
[ -s "$USU" ] || { echo "Falta $USU"; exit 1; }
echo ">> Usuarios que se suben: $(cut -d: -f1 "$USU" | tr '\n' ' ')"
aws ssm put-parameter --name /almitel/ftp/usuarios --type SecureString --value "file://$USU" --overwrite > /dev/null
echo "   ok /almitel/ftp/usuarios (SecureString)"
./abrir_ftp.sh
