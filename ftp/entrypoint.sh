#!/bin/sh
# entrypoint.sh - Prepara usuarios y configuración y arranca vsftpd.
#   /etc/vsftpd/usuarios : líneas "usuario:hash" (hash SHA-512 de crear_usuario.sh). NUNCA al repo.
#   PASV_ADDRESS         : IP que se anuncia en modo pasivo (EC2: 10.0.2.25; local: 127.0.0.1)
set -eu
CONF=/etc/vsftpd.conf
USUARIOS=/etc/vsftpd/usuarios

cp /etc/vsftpd/vsftpd.conf "$CONF"
echo "pasv_address=${PASV_ADDRESS:?Falta PASV_ADDRESS}" >> "$CONF"

[ -s "$USUARIOS" ] || { echo "ERROR: no hay usuarios en $USUARIOS"; exit 1; }
grep -v '^[[:space:]]*\(#\|$\)' "$USUARIOS" | tr -d '\r' | while IFS=: read -r u hash; do
  id "$u" >/dev/null 2>&1 || useradd -M -d "/home/ftp/$u" -s /usr/sbin/nologin "$u"
  echo "$u:$hash" | chpasswd -e
  # Jaula: /home/ftp/<u> es de root y no se puede escribir; dentro, "archivos" es del usuario
  mkdir -p "/home/ftp/$u/archivos"
  chown root:root "/home/ftp/$u";            chmod 755 "/home/ftp/$u"
  chown "$u:$u"   "/home/ftp/$u/archivos";   chmod 750 "/home/ftp/$u/archivos"
  echo ">> usuario FTP: $u"
done

touch /var/log/vsftpd.log
tail -F /var/log/vsftpd.log &
echo ">> vsftpd escuchando en 21 (pasivos 21100-21110, anuncia ${PASV_ADDRESS})"
exec /usr/sbin/vsftpd "$CONF"
