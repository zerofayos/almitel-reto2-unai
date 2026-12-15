#!/usr/bin/env bash
# probar_cliente.sh - Pruebas desde TU PORTÁTIL, conectado a Tailscale (Git Bash), en unai/mail/aws/
set -uo pipefail
HOST="mail.zerofayos.internal"
CA="../../ca/pki/ca.crt"

echo "== 1. DNS (Bind9 de Gorka por la VPN)"
# Se usa el resolutor de Windows (Resolve-DnsName): respeta el split DNS de Tailscale (reglas NRPT).
# nslookup NO lo respeta: pregunta al DNS de la tarjeta de red (router de casa) y dice "Non-existent domain".
powershell.exe -NoProfile -Command "Resolve-DnsName $HOST -Type A | Format-Table Name,IPAddress -AutoSize; Resolve-DnsName zerofayos.internal -Type MX | Format-Table Name,NameExchange,Preference -AutoSize" 2>&1 | tr -d '\r' | grep -v '^$' || echo "   NO RESUELVE (¿Tailscale conectado? ¿split DNS de zerofayos.internal?)"

check() {  # check <puerto> [opciones extra de s_client]
  local port="$1"; shift
  echo "== Puerto $port $*"
  timeout 15 openssl s_client -connect "$HOST:$port" -servername "$HOST" \
      -CAfile "$CA" -verify_hostname "$HOST" "$@" < /dev/null 2>/dev/null \
    | grep -E "^subject=|^issuer=|Verify return code|^Protocol" || echo "   SIN RESPUESTA (¿SG, VPN o DNS?)"
}
echo "== 2. TLS (debe salir: Verify return code: 0 (ok))"
check 993                      # IMAPS: TLS desde el primer byte
check 587 -starttls smtp       # envío: en claro -> STARTTLS -> TLS
check 25  -starttls smtp       # entre servidores
