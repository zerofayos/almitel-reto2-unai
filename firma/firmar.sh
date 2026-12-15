#!/usr/bin/env bash
# firmar.sh - Un director firma un documento (firma CMS/PKCS#7 separada, fichero .p7s).
# Uso:   ./firmar.sh <documento> <número de director>
# Ej.:   ./firmar.sh informe.pdf 1      -> crea informe.pdf.p7s
# Se envían los DOS ficheros (documento + .p7s) por correo; el que lo recibe ejecuta verificar.sh.
set -euo pipefail
export MSYS_NO_PATHCONV=1
DOC="${1:?Uso: ./firmar.sh <documento> <nº director>}"
N="${2:?Falta el número de director}"
SMIME="../ca/smime"
CRT="$SMIME/director$N.crt"; KEY="$SMIME/director$N.key"; CA="../ca/pki/ca.crt"
[ -f "$DOC" ] && [ -f "$CRT" ] && [ -f "$KEY" ] || { echo "Falta $DOC, $CRT o $KEY"; exit 1; }
if [ -z "${P12_PASS:-}" ]; then read -rsp "Contraseña de la clave de director$N: " P12_PASS; echo; fi
export P12_PASS

# -binary: firmar los bytes tal cual (PDF, docx...) ; sin -nodetach: firma SEPARADA del documento
openssl cms -sign -binary -in "$DOC" -signer "$CRT" -inkey "$KEY" -passin env:P12_PASS \
    -certfile "$CA" -md sha256 -outform DER -out "$DOC.p7s"
echo ">> Firmado: $DOC.p7s"
echo "   Huella SHA-256 del documento: $(openssl dgst -sha256 -r "$DOC" | cut -d' ' -f1)"
