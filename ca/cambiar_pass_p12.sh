#!/usr/bin/env bash
# cambiar_pass_p12.sh - Cambia la contraseña de la clave y del .p12 de un director.
# El certificado NO cambia (mismo directorN.crt): lo ya firmado/cifrado sigue valiendo y en Thunderbird
# no hay que hacer nada (lo que ya se importó queda guardado en su propio almacén).
# Uso:  ./cambiar_pass_p12.sh <N>          (pide la contraseña actual y la nueva, sin que se vean)
#       P12_OLD=... P12_NEW=... ./cambiar_pass_p12.sh <N>
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")"
n="${1:?Uso: ./cambiar_pass_p12.sh <número de director>}"
u="director$n"; mail="$u@zerofayos.internal"
[ -f "smime/$u.key" ] && [ -f "smime/$u.crt" ] || { echo "Falta smime/$u.key o .crt"; exit 1; }
if [ -z "${P12_OLD:-}" ]; then read -rsp "Contraseña ACTUAL de $u: " P12_OLD; echo; fi
if [ -z "${P12_NEW:-}" ]; then read -rsp "Contraseña NUEVA (mín. 12): " P12_NEW; echo; fi
[ "${#P12_NEW}" -ge 12 ] || { echo "Demasiado corta. No se ha cambiado nada."; exit 1; }
export P12_OLD P12_NEW
openssl pkey -in "smime/$u.key" -passin env:P12_OLD -noout 2>/dev/null \
  || { echo "ERROR: la contraseña actual no abre smime/$u.key. No se ha cambiado nada."; exit 1; }
tmp="$(mktemp -d ./.tmp_smime.XXXX)"
# 1. La misma clave, cifrada con la contraseña nueva
openssl pkey -in "smime/$u.key" -passin env:P12_OLD -aes256 -passout env:P12_NEW -out "$tmp/$u.key"
# 2. Comprobar que es la clave del certificado
[ "$(openssl pkey -in "$tmp/$u.key" -passin env:P12_NEW -pubout)" = "$(openssl x509 -in "smime/$u.crt" -noout -pubkey)" ] \
  || { echo "ERROR: la clave no corresponde al certificado"; exit 1; }
# 3. Nuevo .p12 (certificado + clave + CA) con la contraseña nueva
openssl pkcs12 -export -name "Director $n ($mail)" -inkey "$tmp/$u.key" -passin env:P12_NEW \
  -in "smime/$u.crt" -certfile pki/ca.crt -passout env:P12_NEW -out "$tmp/$u.p12"
openssl pkcs12 -in "$tmp/$u.p12" -passin env:P12_NEW -noout
# 4. Copia de los antiguos (fuera del repo) y sustitución
mkdir -p ../_respaldo_p12_antiguos
cp -f "smime/$u.key" "smime/$u.p12" ../_respaldo_p12_antiguos/
mv -f "$tmp/$u.key" "smime/$u.key"; mv -f "$tmp/$u.p12" "smime/$u.p12"
chmod 600 "smime/$u.key" "smime/$u.p12" 2>/dev/null || true
rmdir "$tmp" 2>/dev/null || true
echo ">> $u: contraseña del .key y del .p12 cambiada (certificado igual)."
