#!/usr/bin/env bash
# crear_usuario.sh - Añade (o cambia la contraseña de) un usuario FTP.
# Uso:  ./crear_usuario.sh <usuario>        (pide la contraseña sin que se vea)
# Guarda "usuario:hash SHA-512" en docker-data/usuarios (fuera del repo). La contraseña en claro no se guarda.
# Después: docker compose restart   (o en la EC2: sudo /opt/ftp/desplegar.sh)
set -euo pipefail
U="${1:?Uso: ./crear_usuario.sh <usuario>}"
[[ "$U" =~ ^[a-z][a-z0-9_-]{2,31}$ ]] || { echo "Nombre no válido (minúsculas, números, - y _)"; exit 1; }
if [ -z "${FTP_PASS:-}" ]; then
  read -rsp "Contraseña para $U: " FTP_PASS; echo
  read -rsp "Repítela: " P2; echo
  [ "$FTP_PASS" = "$P2" ] || { echo "No coinciden"; exit 1; }
fi
[ "${#FTP_PASS}" -ge 10 ] || { echo "Mínimo 10 caracteres"; exit 1; }
HASH=$(printf '%s' "$FTP_PASS" | openssl passwd -6 -stdin)
F=docker-data/usuarios
mkdir -p docker-data; touch "$F"; chmod 600 "$F" 2>/dev/null || true
grep -v "^$U:" "$F" > "$F.nuevo" || true
echo "$U:$HASH" >> "$F.nuevo"
mv -f "$F.nuevo" "$F"
echo ">> $U guardado en $F ($(grep -c . "$F") usuario(s))"
