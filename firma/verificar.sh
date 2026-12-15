#!/usr/bin/env bash
# verificar.sh - Comprueba la firma de un documento con la CA de la empresa.
# Uso:   ./verificar.sh <documento> [firma.p7s]     (por defecto <documento>.p7s)
# Comprueba: 1) que el documento no ha cambiado (integridad)
#            2) que lo firmó un certificado emitido por nuestra CA y válido para firmar (autoría)
set -uo pipefail
export MSYS_NO_PATHCONV=1
DOC="${1:?Uso: ./verificar.sh <documento> [firma.p7s]}"
SIG="${2:-$DOC.p7s}"
CA="${CA:-../ca/pki/ca.crt}"
[ -f "$DOC" ] && [ -f "$SIG" ] || { echo "Falta $DOC o $SIG"; exit 1; }
ERR="$(mktemp)"; trap 'rm -f "$ERR"' EXIT

echo ">> Firmante:"
openssl pkcs7 -inform DER -in "$SIG" -print_certs -noout 2>/dev/null | grep -i "subject" | grep -v "Root CA" | sed 's/^/   /'

if openssl cms -verify -binary -inform DER -in "$SIG" -content "$DOC" \
       -CAfile "$CA" -purpose smimesign >/dev/null 2>"$ERR"; then
  # (el contenido verificado se tira con >/dev/null de bash: con MSYS_NO_PATHCONV=1, "-out /dev/null"
  #  le llega tal cual al openssl de Windows, que no conoce /dev/null)
  echo ">> FIRMA VÁLIDA: el documento no ha cambiado y lo firmó un certificado de nuestra CA."
  exit 0
else
  echo ">> FIRMA NO VÁLIDA:"; sed 's/^/   /' "$ERR" | head -3
  exit 1
fi
