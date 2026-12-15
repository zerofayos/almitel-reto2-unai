#!/usr/bin/env bash
# subir_a_ssm.sh (FTP) - Sube el FTPS a SSM Parameter Store. En CloudShell o Git Bash, desde unai/ftp/aws/
# Uso:  REGION=us-east-1 ./subir_a_ssm.sh
#   /almitel/ftp/Dockerfile, vsftpd.conf, entrypoint.sh, docker-compose.yml, desplegar.sh, ftp.crt  -> String
#   /almitel/ftp/ftp.key, usuarios                                                                   -> SecureString
set -euo pipefail
export MSYS_NO_PATHCONV=1
REGION="${REGION:?Define REGION, p. ej. REGION=us-east-1}"
PREFIX="/almitel/ftp"
CRT="../../ca/pki/ftp.crt"; KEY="../../ca/pki/ftp.key"; USU="../docker-data/usuarios"

for f in ../Dockerfile ../vsftpd.conf ../entrypoint.sh ../docker-compose.yml desplegar.sh "$CRT" "$KEY" "$USU"; do
  [ -f "$f" ] || { echo "Falta $f"; exit 1; }
done
[ -s "$USU" ] || { echo "No hay usuarios: ejecuta antes ../crear_usuario.sh <usuario>"; exit 1; }
if openssl x509 -in "$CRT" -noout -ext subjectAltName | grep -qiE "localhost|127\.0\.0\.1"; then
  echo "ERROR: ftp.crt lleva localhost en el SAN"; exit 1; fi
[ "$(openssl x509 -in "$CRT" -noout -pubkey)" = "$(openssl pkey -in "$KEY" -pubout)" ] || { echo "ERROR: ftp.key no corresponde a ftp.crt"; exit 1; }

put() {
  local size; size=$(wc -c < "$3")
  [ "$size" -le 4096 ] || { echo "ERROR: $1 ocupa $size bytes (máx. 4096)"; exit 1; }
  aws ssm put-parameter --region "$REGION" --name "$PREFIX/$1" --type "$2" --value "file://$3" --overwrite > /dev/null
  echo "  ok  $PREFIX/$1  ($2, $size bytes)"
}
echo ">> Subiendo FTPS a SSM ($REGION)"
put Dockerfile         String       ../Dockerfile
put vsftpd.conf        String       ../vsftpd.conf
put entrypoint.sh      String       ../entrypoint.sh
put docker-compose.yml String       ../docker-compose.yml
put desplegar.sh       String       desplegar.sh
put ftp.crt            String       "$CRT"
put ftp.key            SecureString "$KEY"
put usuarios           SecureString "$USU"
