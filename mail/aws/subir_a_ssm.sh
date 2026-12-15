#!/usr/bin/env bash
# subir_a_ssm.sh - Sube la configuración y el certificado del correo a SSM Parameter Store.
# Se ejecuta en TU PC (Git Bash con AWS CLI) o en AWS CloudShell, desde unai/mail/aws/
# Uso:  REGION=us-east-1 ./subir_a_ssm.sh
#
# Qué sube (prefijo /almitel/mail/):
#   docker-compose.yml  String        (no es secreto)
#   mailserver.env      String        (no es secreto, sin comentarios para que quepa en 4 KB)
#   mail.crt            String        (certificado público)
#   mail.key            SecureString  (clave privada -> cifrada con KMS)
# La ca.key NUNCA se sube: la EC2 no necesita firmar nada.
set -euo pipefail
export MSYS_NO_PATHCONV=1   # Git Bash: que no convierta "/almitel/..." en C:/Program Files/...

REGION="${REGION:?Define REGION, p. ej. REGION=us-east-1}"
PREFIX="/almitel/mail"
COMPOSE="../docker-compose.yml"
ENVF="../mailserver.env"
CRT="../../ca/pki/mail.crt"
KEY="../../ca/pki/mail.key"

for f in "$COMPOSE" "$ENVF" "$CRT" "$KEY"; do
  [ -f "$f" ] || { echo "Falta $f"; exit 1; }
done

# Seguridad: no subir un certificado de pruebas locales
if openssl x509 -in "$CRT" -noout -ext subjectAltName | grep -qiE "localhost|127\.0\.0\.1"; then
  echo "ERROR: mail.crt lleva localhost en el SAN. Regenera sin SAN_LOCAL: ./crear_ca.sh zerofayos.internal"
  exit 1
fi
# La clave tiene que corresponder al certificado
if [ "$(openssl x509 -in "$CRT" -noout -pubkey)" != "$(openssl pkey -in "$KEY" -pubout)" ]; then
  echo "ERROR: mail.key no corresponde a mail.crt"; exit 1
fi

TMP="$(mktemp -d ./.tmp_ssm.XXXX)"; trap 'rm -rf "$TMP"' EXIT
grep -vE '^[[:space:]]*(#|$)' "$ENVF" > "$TMP/mailserver.env"   # quita comentarios y líneas vacías

put() {  # put <nombre> <tipo> <fichero>
  local size; size=$(wc -c < "$3")
  if [ "$size" -gt 4096 ]; then echo "ERROR: $1 ocupa $size bytes (máx. 4096)"; exit 1; fi
  aws ssm put-parameter --region "$REGION" --name "$PREFIX/$1" --type "$2" \
      --value "file://$3" --overwrite > /dev/null
  echo "  ok  $PREFIX/$1  ($2, $size bytes)"
}

echo ">> Subiendo a SSM Parameter Store ($REGION)"
put docker-compose.yml String       "$COMPOSE"
put mailserver.env     String       "$TMP/mailserver.env"
put mail.crt           String       "$CRT"
put mail.key           SecureString "$KEY"
echo ">> Hecho. Comprueba:  aws ssm get-parameters-by-path --region $REGION --path $PREFIX --query 'Parameters[].Name'"
