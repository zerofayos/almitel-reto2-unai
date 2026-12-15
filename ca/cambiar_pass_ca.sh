#!/usr/bin/env bash
# cambiar_pass_ca.sh - Cambia la contraseña que protege ca.key. La CA NO cambia (mismo ca.crt,
# los certificados ya emitidos siguen valiendo y no hay que reimportar nada en Thunderbird).
# Uso: ./cambiar_pass_ca.sh      (pide la actual y la nueva, sin que se vean)
set -euo pipefail
cd "$(dirname "$0")/pki"
read -rsp "Contraseña ACTUAL de la CA: " OLD; echo
openssl pkey -in ca.key -passin pass:"$OLD" -noout 2>/dev/null || { echo "ERROR: la contraseña actual no es correcta. No se ha cambiado nada."; exit 1; }
read -rsp "Contraseña NUEVA (mín. 14 caracteres): " NEW; echo
read -rsp "Repítela: " NEW2; echo
[ "$NEW" = "$NEW2" ] || { echo "No coinciden. No se ha cambiado nada."; exit 1; }
[ "${#NEW}" -ge 14 ] || { echo "Demasiado corta. No se ha cambiado nada."; exit 1; }
export OLD NEW
openssl pkey -in ca.key -passin env:OLD -aes256 -passout env:NEW -out ca.key.nuevo
# comprobar que la nueva abre la clave y que es la MISMA clave que la del certificado de la CA
openssl pkey -in ca.key.nuevo -passin env:NEW -noout
[ "$(openssl pkey -in ca.key.nuevo -passin env:NEW -pubout)" = "$(openssl x509 -in ca.crt -noout -pubkey)" ] || { echo "ERROR inesperado"; exit 1; }
cp -f ca.key ca.key.antes_cambio_pass   # copia por si acaso (protegida con la contraseña ANTIGUA): bórrala cuando compruebes
mv -f ca.key.nuevo ca.key; chmod 600 ca.key
echo ">> Contraseña de la CA cambiada. Guárdala en un sitio seguro: sin ella no se pueden firmar más certificados."
echo "   Cuando compruebes que funciona, borra ca/pki/ca.key.antes_cambio_pass"
