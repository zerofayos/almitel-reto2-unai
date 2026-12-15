#!/usr/bin/env bash
# crear_smime.sh - Certificados S/MIME personales (uno por director), firmados por la CA propia.
# Uso:   ./crear_smime.sh [números de director]      (por defecto 1 2 3 4 5)
# Ej.:   ./crear_smime.sh 1 2
# Pide (sin que se vea):
#   - la contraseña de la CA (para firmar)
#   - una contraseña para los .p12 (protege la clave privada del director al importarla en Thunderbird)
#
# Resultado en ./smime/ :
#   directorN.crt   certificado público (se puede compartir)
#   directorN.key   clave privada, CIFRADA con la contraseña del .p12   -> NUNCA al repo
#   directorN.p12   certificado + clave + ca.crt, para importar en Thunderbird -> NUNCA al repo
set -euo pipefail
export MSYS_NO_PATHCONV=1

DOMAIN="zerofayos.internal"
ORG="AlmiTel"
DAYS=825
PKI="./pki"
OUT="./smime"
DIRECTORES="${*:-1 2 3 4 5}"

[ -f "$PKI/ca.key" ] && [ -f "$PKI/ca.crt" ] || { echo "Falta la CA en $PKI (ejecuta antes crear_ca.sh)"; exit 1; }

# Contraseñas: de variables si existen, si no se preguntan
if [ -z "${CA_PASS:-}" ]; then read -rsp "Contraseña de la CA: " CA_PASS; echo; fi
export CA_PASS
openssl pkey -in "$PKI/ca.key" -passin env:CA_PASS -noout 2>/dev/null \
  || { echo "ERROR: contraseña de la CA incorrecta. No se ha cambiado nada."; exit 1; }
if [ -z "${P12_PASS:-}" ]; then
  read -rsp "Contraseña para los .p12 (mín. 8 caracteres): " P12_PASS; echo
  read -rsp "Repítela: " P12_PASS2; echo
  [ "$P12_PASS" = "$P12_PASS2" ] || { echo "No coinciden"; exit 1; }
fi
[ "${#P12_PASS}" -ge 8 ] || { echo "La contraseña del .p12 es demasiado corta"; exit 1; }
export P12_PASS

mkdir -p "$OUT"
for n in $DIRECTORES; do
  user="director${n}"
  mail="${user}@${DOMAIN}"
  echo ">> $mail"
  tmp="$(mktemp -d ./.tmp_smime.XXXX)"

  # 1. Clave privada del director (cifrada: es su identidad)
  openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 \
      -aes256 -pass env:P12_PASS -out "$tmp/$user.key" 2>/dev/null

  # 2. CSR con su nombre y su correo
  openssl req -new -key "$tmp/$user.key" -passin env:P12_PASS \
      -subj "/C=ES/O=$ORG/CN=Director $n/emailAddress=$mail" -out "$tmp/$user.csr"

  # 3. Extensiones S/MIME: el correo va en el SAN; emailProtection = válido para firmar y cifrar correo;
  #    nonRepudiation = también para firmar documentos
  cat > "$tmp/$user.ext" <<EXT
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,nonRepudiation,keyEncipherment
extendedKeyUsage=emailProtection,clientAuth
subjectAltName=email:${mail}
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
EXT

  # 4. La CA firma
  openssl x509 -req -in "$tmp/$user.csr" -CA "$PKI/ca.crt" -CAkey "$PKI/ca.key" \
      -passin env:CA_PASS -CAserial "$PKI/ca.srl" -CAcreateserial \
      -sha256 -days "$DAYS" -extfile "$tmp/$user.ext" -out "$tmp/$user.crt" 2>/dev/null
  openssl verify -CAfile "$PKI/ca.crt" -purpose smimesign "$tmp/$user.crt" > /dev/null

  # 5. .p12 = certificado + clave privada + certificado de la CA, protegido con contraseña
  openssl pkcs12 -export -name "Director $n ($mail)" \
      -inkey "$tmp/$user.key" -passin env:P12_PASS \
      -in "$tmp/$user.crt" -certfile "$PKI/ca.crt" \
      -passout env:P12_PASS -out "$tmp/$user.p12"

  # Solo si todo ha ido bien, se sustituyen los ficheros
  chmod 600 "$tmp/$user.key" "$tmp/$user.p12"
  for f in crt key p12; do mv -f "$tmp/$user.$f" "$OUT/$user.$f"; done
  rm -rf "$tmp" 2>/dev/null || true
  openssl x509 -in "$OUT/$user.crt" -noout -subject -ext subjectAltName,extendedKeyUsage | sed 's/^/   /'
done
echo ">> Listo. En Thunderbird: Configuración de la cuenta > Cifrado de extremo a extremo > S/MIME > Importar el .p12"
echo "   NO subas smime/*.key ni smime/*.p12 al repo."
