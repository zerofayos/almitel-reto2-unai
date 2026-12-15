#!/usr/bin/env bash
# prueba_recuperacion.sh - Día 9. En ☁️ CLOUDSHELL, desde unai/mail/aws/.  Uso: ./prueba_recuperacion.sh
# Comprueba que el correo y el FTPS sobreviven a:
#   1) reiniciar los contenedores (docker restart)
#   2) reiniciar la instancia EC2 entera (reboot)
# En cada paso cuenta cuentas de correo, mensajes de los buzones y ficheros del FTP: deben salir iguales.
# No toca nada más. Tarda unos 5 minutos (el reboot es lo lento).
set -euo pipefail
export AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""   # sin paginador (si no, se para en ":")
NAME="zerofayos-mail"
txt() { "$@" --output text; }

ID=$(txt aws ec2 describe-instances --filters "Name=tag:Name,Values=$NAME" "Name=instance-state-name,Values=running" \
     --query 'Reservations[0].Instances[0].InstanceId')
[ "$ID" != "None" ] || { echo "ERROR: $NAME no está encendida (arráncala en la consola EC2)"; exit 1; }
echo ">> Instancia $ID"

# Ejecuta un comando dentro de la EC2 con SSM Run Command y muestra la salida
run() {
  local C S
  C=$(txt aws ssm send-command --instance-ids "$ID" --document-name AWS-RunShellScript \
        --parameters "$(python3 -c 'import json,sys; print(json.dumps({"commands":[sys.argv[1]]}))' "$1")" \
        --timeout-seconds 300 --query Command.CommandId)
  for _ in $(seq 1 60); do
    S=$(txt aws ssm get-command-invocation --command-id "$C" --instance-id "$ID" --query Status 2>/dev/null || echo Pending)
    case "$S" in Success|Failed|Cancelled|TimedOut) break;; esac; sleep 3
  done
  txt aws ssm get-command-invocation --command-id "$C" --instance-id "$ID" --query StandardOutputContent
  [ "$S" = "Success" ] || { echo "   (estado $S)"; txt aws ssm get-command-invocation --command-id "$C" --instance-id "$ID" --query StandardErrorContent; }
}

# Foto del estado: qué contenedores hay, cuántas cuentas, cuántos correos y cuántos ficheros FTP
ESTADO='docker ps --format "   {{.Names}}: {{.Status}}";
echo "   cuentas de correo: $(docker exec mailserver setup email list 2>/dev/null | grep -c "@")";
echo "   mensajes en buzones: $(find /var/lib/docker/volumes/*mail-data/_data -type f \( -path "*/cur/*" -o -path "*/new/*" \) 2>/dev/null | wc -l)";
echo "   ficheros en el FTP: $(find /var/lib/docker/volumes/*ftp-data/_data -type f 2>/dev/null | wc -l)";
echo "   arrancado desde: $(uptime -s)"'

# Espera a que los dos contenedores estén en marcha (el correo tarda ~1 min en estar healthy)
ESPERA='for i in $(seq 1 40); do docker ps --format "{{.Names}} {{.Status}}" | grep -q "mailserver.*(healthy)" && docker ps --format "{{.Names}}" | grep -qx ftps && break; sleep 5; done'

echo; echo "== 0. ANTES"
run "$ESTADO"

echo; echo "== 1. Reinicio de los contenedores (docker restart mailserver ftps)"
run "docker restart mailserver ftps >/dev/null; $ESPERA; $ESTADO"

echo; echo "== 2. Reinicio de la instancia (aws ec2 reboot-instances)"
aws ec2 reboot-instances --instance-ids "$ID"
echo "   esperando a que se apague y vuelva..."; sleep 45
aws ec2 wait instance-status-ok --instance-ids "$ID"
for _ in $(seq 1 40); do
  P=$(txt aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$ID" --query 'InstanceInformationList[0].PingStatus')
  [ "$P" = "Online" ] && break; sleep 5
done
echo "   SSM: $P"
run "$ESPERA; $ESTADO"

echo
echo ">> Si las cuentas, los mensajes y los ficheros son iguales en 0, 1 y 2: PRUEBA SUPERADA."
echo "   Los datos viven en volúmenes de Docker sobre el disco EBS, y restart: always + docker.service"
echo "   habilitado hacen que todo arranque solo. Haz captura de esta salida para la documentación."
