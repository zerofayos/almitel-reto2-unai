#!/usr/bin/env bash
# crear_ca.sh - Crea una CA propia y certificados de servidor (mail. y ftp.)
# Uso:   CA_PASS='una-contraseña-larga' ./crear_ca.sh [dominio]
# Ej.:   CA_PASS='...' ./crear_ca.sh zerofayos.internal
#
# Por defecto el SAN lleva SOLO el nombre del servidor (valido para AWS).
# Para pruebas en local (Thunderbird -> localhost) anade SAN_LOCAL=1:
#        SAN_LOCAL=1 CA_PASS='...' ./crear_ca.sh zerofayos.internal
#
# Resultado en ./pki/ :
#   ca.key        clave privada de la CA (cifrada con CA_PASS)  -> NUNCA al repo
#   ca.crt        certificado público de la CA                  -> se reparte a los clientes
#   mail.key/.crt certificado del servidor de correo
#   ftp.key/.crt  certificado del servidor FTP
set -euo pipefail

# Git Bash en Windows convierte "/C=ES/..." en una ruta; esto lo evita.
export MSYS_NO_PATHCONV=1

DOMAIN="${1:-zerofayos.internal}"
ORG="AlmiTel"
PKI_DIR="./pki"
CA_DAYS=3650      # la CA dura 10 años
CERT_DAYS=825     # los certificados de servidor, ~2 años
SAN_LOCAL="${SAN_LOCAL:-0}"   # 1 = añade localhost e 127.0.0.1 al SAN (solo pruebas locales)

: "${CA_PASS:?Define CA_PASS con la contraseña de la CA (no la escribas en el repo)}"

mkdir -p "$PKI_DIR"
cd "$PKI_DIR"

# ---------- 1. La CA ----------
if [ ! -f ca.key ]; then
  echo ">> Creando la CA para $DOMAIN"
  # Clave privada de la CA, cifrada con contraseña
  openssl genrsa -aes256 -passout env:CA_PASS -out ca.key 4096
  chmod 600 ca.key
  # Certificado autofirmado de la CA
  openssl req -x509 -new -key ca.key -passin env:CA_PASS \
    -sha256 -days "$CA_DAYS" \
    -subj "/C=ES/O=$ORG/CN=$ORG Root CA" \
    -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -out ca.crt
else
  echo ">> ca.key ya existe: se reutiliza la CA"
  # Comprobar la contraseña ANTES de tocar ningún certificado
  if ! openssl pkey -in ca.key -passin env:CA_PASS -noout 2>/dev/null; then
    echo "ERROR: CA_PASS no abre ca.key (contraseña incorrecta). No se ha cambiado nada."
    exit 1
  fi
fi

# ---------- 2. Certificado de servidor ----------
# Uso: crear_servidor <nombre>   (genera <nombre>.key y <nombre>.crt)
crear_servidor() {
  local host="$1"
  local fqdn="${host}.${DOMAIN}"
  echo ">> Certificado de servidor para $fqdn"

  # Se genera todo en ficheros .nuevo y solo se sustituyen los buenos al final
  # Clave privada del servidor (sin contraseña: el servicio debe arrancar solo)
  openssl genrsa -out "${host}.key.nuevo" 2048
  chmod 600 "${host}.key.nuevo"

  # CSR: la "solicitud" que le pasamos a la CA
  openssl req -new -key "${host}.key.nuevo" \
    -subj "/C=ES/O=$ORG/CN=$fqdn" \
    -out "${host}.csr"

  # El nombre va en el SAN (los clientes miran el SAN, no el CN)
  local san="DNS:${fqdn}"
  if [ "$SAN_LOCAL" = "1" ]; then
    san="${san},DNS:localhost,IP:127.0.0.1"
    echo "   (SAN_LOCAL=1: se añaden localhost e 127.0.0.1; NO usar este cert en AWS)"
  fi

  # Extensiones del certificado
  cat > "${host}.ext" <<EXT
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=${san}
EXT

  # La CA firma la CSR
  openssl x509 -req -in "${host}.csr" \
    -CA ca.crt -CAkey ca.key -passin env:CA_PASS -CAcreateserial \
    -sha256 -days "$CERT_DAYS" -extfile "${host}.ext" \
    -out "${host}.crt.nuevo"

  openssl verify -CAfile ca.crt "${host}.crt.nuevo" > /dev/null
  mv -f "${host}.key.nuevo" "${host}.key"
  mv -f "${host}.crt.nuevo" "${host}.crt"
  rm -f "${host}.ext"
}

crear_servidor mail
crear_servidor ftp

# ---------- 3. Comprobación ----------
echo ">> Verificando"
openssl verify -CAfile ca.crt mail.crt ftp.crt
echo ">> SAN de mail.crt:"
openssl x509 -in mail.crt -noout -ext subjectAltName
echo ">> Listo. Reparte ca.crt a los clientes. NO subas ca.key ni *.key al repo."
