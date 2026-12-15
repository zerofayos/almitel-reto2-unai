#!/usr/bin/env bash
# abrir_ftp.sh - En CloudShell: grupo de seguridad del FTP + despliegue del FTPS en la EC2 del correo.
# Antes: subir_a_ssm.sh (FTP). Uso: ./abrir_ftp.sh
set -euo pipefail
export AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""   # sin paginador (si no, se para en ":")
NAME="zerofayos-mail"; VPN_SG_NAME="zerofayos-sg-vpn"; FTP_SG_NAME="zerofayos-sg-ftp"
txt() { "$@" --output text; }

ID=$(txt aws ec2 describe-instances --filters "Name=tag:Name,Values=$NAME" "Name=instance-state-name,Values=running" --query 'Reservations[0].Instances[0].InstanceId')
[ "$ID" != "None" ] || { echo "ERROR: $NAME no está encendida"; exit 1; }
VPC_ID=$(txt aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].VpcId')
VPN_SG=$(txt aws ec2 describe-security-groups --filters "Name=group-name,Values=$VPN_SG_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[0].GroupId')
[ "$VPN_SG" != "None" ] || VPN_SG=$(txt aws ec2 describe-security-groups --filters "Name=tag:Name,Values=$VPN_SG_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[0].GroupId')
[ "$VPN_SG" != "None" ] || { echo "ERROR: no encuentro $VPN_SG_NAME"; exit 1; }
N=$(txt aws ssm get-parameters-by-path --path /almitel/ftp --query 'length(Parameters)')
[ "$N" -ge 8 ] || { echo "ERROR: faltan parámetros en /almitel/ftp ($N de 8): ejecuta subir_a_ssm.sh"; exit 1; }

echo ">> 1. Grupo de seguridad $FTP_SG_NAME"
FTP_SG=$(txt aws ec2 describe-security-groups --filters "Name=group-name,Values=$FTP_SG_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[0].GroupId')
if [ "$FTP_SG" = "None" ]; then
  FTP_SG=$(txt aws ec2 create-security-group --vpc-id "$VPC_ID" --group-name "$FTP_SG_NAME" \
     --description "FTPS AlmiTel: 21 y pasivos 21100-21110 solo desde la VPN" \
     --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$FTP_SG_NAME}]" --query GroupId)
  aws ec2 authorize-security-group-ingress --group-id "$FTP_SG" --ip-permissions \
    "IpProtocol=tcp,FromPort=21,ToPort=21,UserIdGroupPairs=[{GroupId=$VPN_SG,Description=FTPS control desde la VPN}]" \
    "IpProtocol=tcp,FromPort=21100,ToPort=21110,UserIdGroupPairs=[{GroupId=$VPN_SG,Description=FTPS pasivo desde la VPN}]" > /dev/null
  echo "   creado $FTP_SG"
else echo "   ya existía $FTP_SG"; fi

echo ">> 2. Añadirlo a la instancia (sin quitar el del correo)"
ACTUALES=$(txt aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].SecurityGroups[].GroupId')
if echo "$ACTUALES" | grep -qw "$FTP_SG"; then echo "   ya estaba"; else
  # shellcheck disable=SC2086
  aws ec2 modify-instance-attribute --instance-id "$ID" --groups $ACTUALES "$FTP_SG"; echo "   añadido"; fi
aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].SecurityGroups[].GroupName' --output text

echo ">> 3. Desplegar el FTPS en la EC2 (Run Command, ~1-2 min)"
CMD='mkdir -p /opt/ftp && TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60") && R=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region) && aws ssm get-parameter --region $R --name /almitel/ftp/desplegar.sh --query Parameter.Value --output text > /opt/ftp/desplegar.sh && chmod 700 /opt/ftp/desplegar.sh && /opt/ftp/desplegar.sh > /tmp/ftp_deploy.log 2>&1; R=$?; tail -15 /tmp/ftp_deploy.log; exit $R'
C=$(txt aws ssm send-command --instance-ids "$ID" --document-name AWS-RunShellScript \
      --parameters "$(python3 -c 'import json,sys; print(json.dumps({"commands":[sys.argv[1]]}))' "$CMD")" --timeout-seconds 600 --query Command.CommandId)
for _ in $(seq 1 40); do
  S=$(txt aws ssm get-command-invocation --command-id "$C" --instance-id "$ID" --query Status 2>/dev/null || echo Pending)
  case "$S" in Success|Failed|Cancelled|TimedOut) break;; esac; sleep 5
done
echo "   Estado: $S"
txt aws ssm get-command-invocation --command-id "$C" --instance-id "$ID" --query StandardOutputContent
[ "$S" = "Success" ] || txt aws ssm get-command-invocation --command-id "$C" --instance-id "$ID" --query StandardErrorContent
echo ">> Pide a Gorka:  ftp IN A 10.0.2.25   (zona zerofayos.internal)"
