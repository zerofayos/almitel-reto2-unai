#!/usr/bin/env bash
# revisar_seguridad_aws.sh - Día 9. En ☁️ CLOUDSHELL. Solo LEE, no cambia nada.  Uso: ./revisar_seguridad_aws.sh
# Repasa: IP pública de la EC2, reglas de los grupos de seguridad, puerto 22, y que las claves en SSM van cifradas.
set -uo pipefail
export AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""   # sin paginador (si no, se para en ":")
txt() { "$@" --output text; }
OK() { echo "   ✅ $*"; }; MAL() { echo "   ❌ $*"; }

ID=$(txt aws ec2 describe-instances --filters "Name=tag:Name,Values=zerofayos-mail" --query 'Reservations[0].Instances[0].InstanceId')
echo ">> EC2 zerofayos-mail ($ID)"
PUB=$(txt aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].PublicIpAddress')
[ "$PUB" = "None" ] && OK "sin IP pública (solo 10.0.2.25, se llega por la VPN)" || MAL "tiene IP pública $PUB"
KEY=$(txt aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].KeyName')
[ "$KEY" = "None" ] && OK "sin par de claves SSH (se entra con Session Manager)" || echo "   ⚠️  tiene par de claves $KEY"
IMDS=$(txt aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].MetadataOptions.HttpTokens')
[ "$IMDS" = "required" ] && OK "IMDSv2 obligatorio" || echo "   ⚠️  IMDSv2 opcional ($IMDS)"

for SG in $(txt aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].SecurityGroups[].GroupId'); do
  N=$(txt aws ec2 describe-security-groups --group-ids "$SG" --query 'SecurityGroups[0].GroupName')
  echo ">> Grupo de seguridad $N ($SG): reglas de entrada"
  aws ec2 describe-security-groups --group-ids "$SG" --output table \
    --query 'SecurityGroups[0].IpPermissions[].{Desde:FromPort,Hasta:ToPort,CIDR:join(`,`,IpRanges[].CidrIp),Grupo:join(`,`,UserIdGroupPairs[].GroupId)}'
  [ "$(txt aws ec2 describe-security-groups --group-ids "$SG" --query "length(SecurityGroups[0].IpPermissions[?contains(IpRanges[].CidrIp,'0.0.0.0/0')])")" = "0" ] \
    && OK "nada abierto a 0.0.0.0/0" || MAL "hay reglas abiertas a todo Internet"
  [ "$(txt aws ec2 describe-security-groups --group-ids "$SG" --query "length(SecurityGroups[0].IpPermissions[?FromPort==\`22\`])")" = "0" ] \
    && OK "puerto 22 (SSH) cerrado" || MAL "puerto 22 abierto"
done

echo ">> Parámetros SSM: los secretos deben ser SecureString (cifrados con KMS)"
aws ssm describe-parameters --parameter-filters "Key=Name,Option=BeginsWith,Values=/almitel/" --output table \
  --query 'Parameters[].{Nombre:Name,Tipo:Type}'
for p in /almitel/mail/mail.key /almitel/ftp/ftp.key /almitel/ftp/usuarios; do
  T=$(txt aws ssm describe-parameters --parameter-filters "Key=Name,Values=$p" --query 'Parameters[0].Type')
  [ "$T" = "SecureString" ] && OK "$p es SecureString" || MAL "$p es $T"
done
echo ">> Haz captura de esta salida para la documentación (no enseña ningún secreto)."
