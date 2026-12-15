#!/usr/bin/env bash
# lanzar_ec2.sh - Crea el grupo de seguridad del correo y lanza la EC2.
# Se ejecuta en AWS CloudShell (us-east-1), en la carpeta donde estén este script y user-data.sh.
# Uso:  ./lanzar_ec2.sh            (comprueba todo y pregunta antes de lanzar)
#
# Antes: subir_a_ssm.sh ya ejecutado (la EC2 lee de SSM al arrancar) y router PAT encendido.
set -euo pipefail
export AWS_DEFAULT_REGION=us-east-1

VPC_NAME="zerofayos-vpc"
SUBNET_NAME="zerofayos-privada"
VPN_SG_NAME="zerofayos-sg-vpn"
MAIL_SG_NAME="zerofayos-sg-mail"
VPC_CIDR="10.0.0.0/16"
MAIL_IP="10.0.2.25"
PAT_IP="10.0.1.10"
NAME="zerofayos-mail"
TYPE="t3.small"
AMI="resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"

falla() { echo "ERROR: $*"; exit 1; }
txt() { "$@" --output text; }

echo ">> 1. Comprobaciones"
[ -f user-data.sh ] || falla "no encuentro user-data.sh en esta carpeta"

VPC_ID=$(txt aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$VPC_NAME" --query 'Vpcs[0].VpcId')
[ "$VPC_ID" != "None" ] || falla "no existe la VPC $VPC_NAME"
SUBNET_ID=$(txt aws ec2 describe-subnets --filters "Name=tag:Name,Values=$SUBNET_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'Subnets[0].SubnetId')
[ "$SUBNET_ID" != "None" ] || falla "no existe la subred $SUBNET_NAME"

# El SG de la VPN puede estar identificado por nombre de grupo o por etiqueta Name
VPN_SG=$(txt aws ec2 describe-security-groups --filters "Name=group-name,Values=$VPN_SG_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[0].GroupId')
if [ "$VPN_SG" = "None" ]; then
  VPN_SG=$(txt aws ec2 describe-security-groups --filters "Name=tag:Name,Values=$VPN_SG_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[0].GroupId')
fi
[ "$VPN_SG" != "None" ] || falla "no encuentro el grupo de seguridad $VPN_SG_NAME"

PAT_STATE=$(txt aws ec2 describe-instances --filters "Name=private-ip-address,Values=$PAT_IP" --query 'Reservations[0].Instances[0].State.Name')
[ "$PAT_STATE" = "running" ] || falla "el router PAT ($PAT_IP) está '$PAT_STATE': pide a Gorka que lo encienda (sin él no hay Internet para Docker)"

USADA=$(txt aws ec2 describe-network-interfaces --filters "Name=addresses.private-ip-address,Values=$MAIL_IP" "Name=vpc-id,Values=$VPC_ID" --query 'length(NetworkInterfaces)')
[ "$USADA" = "0" ] || falla "la IP $MAIL_IP ya está en uso"

YA=$(txt aws ec2 describe-instances --filters "Name=tag:Name,Values=$NAME" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'length(Reservations)')
[ "$YA" = "0" ] || falla "ya existe una instancia $NAME (no lanzo otra)"

NPARAM=$(txt aws ssm get-parameters-by-path --path /almitel/mail --query 'length(Parameters)')
[ "$NPARAM" -ge 4 ] || falla "faltan parámetros en SSM /almitel/mail (hay $NPARAM de 4): ejecuta antes subir_a_ssm.sh"

echo "   VPC $VPC_ID · subred $SUBNET_ID · SG VPN $VPN_SG · PAT $PAT_STATE · IP $MAIL_IP libre · SSM ok"

echo ">> 2. Grupo de seguridad $MAIL_SG_NAME"
MAIL_SG=$(txt aws ec2 describe-security-groups --filters "Name=group-name,Values=$MAIL_SG_NAME" "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[0].GroupId')
if [ "$MAIL_SG" = "None" ]; then
  MAIL_SG=$(txt aws ec2 create-security-group --vpc-id "$VPC_ID" --group-name "$MAIL_SG_NAME" \
      --description "Correo AlmiTel: 587/993 desde la VPN, 25 desde la VPC. Sin SSH (SSM)" \
      --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$MAIL_SG_NAME}]" --query GroupId)
  # 587 y 993 solo desde el subnet router de Tailscale (hace SNAT: el origen es su SG)
  aws ec2 authorize-security-group-ingress --group-id "$MAIL_SG" --ip-permissions \
    "IpProtocol=tcp,FromPort=587,ToPort=587,UserIdGroupPairs=[{GroupId=$VPN_SG,Description=Envio desde la VPN}]" \
    "IpProtocol=tcp,FromPort=993,ToPort=993,UserIdGroupPairs=[{GroupId=$VPN_SG,Description=IMAPS desde la VPN}]" \
    "IpProtocol=tcp,FromPort=25,ToPort=25,IpRanges=[{CidrIp=$VPC_CIDR,Description=SMTP desde la VPC}]" > /dev/null
  echo "   creado $MAIL_SG"
else
  echo "   ya existía $MAIL_SG (no lo toco)"
fi
aws ec2 describe-security-groups --group-ids "$MAIL_SG" \
  --query 'SecurityGroups[0].IpPermissions[].{puerto:FromPort,origen:join(`,`,[IpRanges[].CidrIp,UserIdGroupPairs[].GroupId][])}' --output table

echo ">> 3. Lanzar $NAME ($TYPE, Amazon Linux 2023, $MAIL_IP, LabInstanceProfile)"
read -r -p "¿Lanzo la instancia? (s/N) " R
[ "$R" = "s" ] || { echo "Cancelado. El grupo de seguridad queda creado."; exit 0; }

ID=$(txt aws ec2 run-instances --image-id "$AMI" --instance-type "$TYPE" \
  --network-interfaces "[{\"DeviceIndex\":0,\"SubnetId\":\"$SUBNET_ID\",\"PrivateIpAddress\":\"$MAIL_IP\",\"Groups\":[\"$MAIL_SG\"],\"AssociatePublicIpAddress\":false}]" \
  --iam-instance-profile Name=LabInstanceProfile \
  --metadata-options HttpTokens=required,HttpEndpoint=enabled \
  --block-device-mappings '[{"DeviceName":"/dev/xvda","Ebs":{"VolumeSize":20,"VolumeType":"gp3","DeleteOnTermination":true}}]' \
  --user-data file://user-data.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME},{Key=Owner,Value=Unai}]" \
                       "ResourceType=volume,Tags=[{Key=Name,Value=$NAME-disco}]" \
  --query 'Instances[0].InstanceId')
echo "   instancia $ID"

echo ">> 4. Esperando a que arranque y se registre en SSM (2-4 min)"
aws ec2 wait instance-running --instance-ids "$ID"
for _ in $(seq 1 30); do
  S=$(txt aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$ID" --query 'InstanceInformationList[0].PingStatus')
  [ "$S" = "Online" ] && break
  sleep 10
done
echo "   SSM: $S"
echo ">> Listo. Entra con: Consola EC2 > $NAME > Conectar > Session Manager"
echo "   y mira el arranque:  sudo tail -f /var/log/almitel-user-data.log"
