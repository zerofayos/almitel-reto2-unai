#!/usr/bin/env bash
# probar_cliente.sh (FTP) - Desde el portátil con Tailscale (Git Bash), en unai/ftp/aws/
# Uso: ./probar_cliente.sh <usuario>     (pide la contraseña)
# --ssl-no-revoke: el curl de Git Bash usa Schannel (TLS de Windows), que exige comprobar la revocación
# y nuestra CA no publica CRL. El certificado se sigue verificando contra ca.crt.
set -uo pipefail
U="${1:?Uso: ./probar_cliente.sh <usuario>}"; H="ftp.zerofayos.internal"; CA="../../ca/pki/ca.crt"
IP="${IP:-}"   # si el DNS aún no funciona:  IP=10.0.2.25 ./probar_cliente.sh empleado1
R=(); [ -n "$IP" ] && R=(--resolve "$H:21:$IP")
read -rsp "Contraseña de $U: " P; echo
c() { curl -s --noproxy '*' "${R[@]}" --ssl-reqd --ssl-no-revoke --cacert "$CA" -u "$U:$P" "$@"; }
echo "== 1. Sin TLS (debe rechazar con 530)"
SIN=$(curl -sv --noproxy '*' "${R[@]}" -u "$U:$P" "ftp://$H/" 2>&1 || true)
echo "$SIN" | grep -m1 -E "^< 530" || echo "   ¡OJO! no ha rechazado"
echo "== 2. Con TLS: subir y listar archivos/"
# Schannel (TLS de Windows) a veces falla la conexión que va justo detrás de otra (curl 56,
# "Connection was reset"): por eso cada paso espera 2 s y se reintenta una vez.
paso() { local n="$1"; shift; c "$@" && return 0; sleep 2; echo "   ($n: reintento)"; c "$@"; }
echo "prueba $(date)" > prueba_ftps.txt
fallo() { E=$1; echo "   FALLA al $2 (curl $E: 67=usuario/contraseña, 60=certificado, 7/28=no conecta, 9=sin permiso, 56=conexión cortada)"
  echo "   Detalle:"; c -v "ftp://$H/archivos/" 2>&1 | grep -E "^< [0-9]|Connecting to|Connected to|SSL connection|curl: \(" | head -12 | sed 's/^/     /'
  rm -f prueba_ftps.txt; exit 1; }
paso subir -T prueba_ftps.txt "ftp://$H/archivos/" || fallo $? subir; echo "   OK subida"; sleep 2
paso listar "ftp://$H/archivos/" | sed 's/^/     /'; RC=${PIPESTATUS[0]}; [ "$RC" -eq 0 ] || fallo "$RC" listar; echo "   OK listado"; sleep 2
echo "== 3. Intentar salir de la jaula (debe fallar)"
c "ftp://$H/%2Fetc/" >/dev/null && echo "   ¡OJO! ha salido" || echo "   OK: no puede salir"
rm -f prueba_ftps.txt
echo "== Fin"
