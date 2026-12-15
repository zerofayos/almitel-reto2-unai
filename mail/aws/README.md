# Correo de AlmiTel en AWS (EC2 + Docker)

Servidor: `docker-mailserver` (Postfix + Dovecot) en una EC2 de la subred privada, con el
mismo `docker-compose.yml` que en local. Acceso solo por la VPN (Tailscale) de Gorka.

```
Thunderbird ──Tailscale──► subnet router (Gorka) ──VPC──► EC2 mail (10.0.2.25)
                                                          └─ Docker: mailserver
                                                               25  SMTP entre servidores
                                                               587 envío (STARTTLS + login)
                                                               993 IMAPS (TLS implícito)
Bind9 (Gorka):  mail.zerofayos.internal A 10.0.2.25   ·   zerofayos.internal MX 10 mail.zerofayos.internal.
```

## Ficheros de esta carpeta

| Fichero | Dónde se ejecuta | Qué hace |
|---|---|---|
| `mailserver.env.recomendado` | — | Valores para `../mailserver.env` (TLS con la CA, servicios pesados apagados) |
| `subir_a_ssm.sh` | Mi PC (Git Bash) o CloudShell | Sube compose, env, `mail.crt` y `mail.key` (cifrada) a SSM Parameter Store |
| `lanzar_ec2.sh` | CloudShell | Comprueba VPC/subred/PAT/IP/SSM, crea `zerofayos-sg-mail` y lanza la EC2 |
| `user-data.sh` | EC2, primer arranque | Instala Docker y Compose, crea `/opt/mail/desplegar.sh` y lo ejecuta |
| `desplegar.sh` | EC2 (`sudo /opt/mail/desplegar.sh`) | Baja la config de SSM y hace `docker compose up -d` |
| `probar_cliente.sh` | Mi PC con Tailscale | DNS + TLS en 993, 587 y 25 |
| `bind9_para_pove.txt` | Bind9 (Gorka) | Registros `A mail` y `MX` |

## Por qué así (para explicarlo)

- **EC2 en vez de Fargate**: el profe lo permite y es una sola máquina. No hace falta ECR (la imagen
  viene de GHCR), ni NLB (el DNS apunta a la IP privada), ni EFS.
- **Persistencia**: los buzones están en volúmenes de Docker, que viven en el disco **EBS** de la
  instancia (`/var/lib/docker/volumes`). Sobreviven a reiniciar el contenedor y la instancia. Si se
  *termina* la instancia se pierden → hacer snapshot del EBS antes de tocar nada gordo.
- **Secretos**: la clave privada `mail.key` va a SSM Parameter Store como **SecureString**
  (cifrada con KMS). La EC2 la lee con su **rol IAM**, sin claves de acceso guardadas en la
  máquina. La `ca.key` no sale nunca de mi PC: la EC2 no tiene que firmar nada.
- **Sin SSH**: no se abre el 22. Se entra con **SSM Session Manager** desde la consola.
- **Grupo de seguridad**: con el subnet router de Tailscale, el tráfico de los portátiles llega a
  la EC2 con la IP del router (SNAT), no con la 100.x de Tailscale. Por eso la regla se hace
  contra el grupo de seguridad del router (o el CIDR de la VPC).

## Pasos

### 0. En mi PC
```bash
cd unai/ca   && CA_PASS='...' ./crear_ca.sh zerofayos.internal    # SAN solo mail.zerofayos.internal
cd ../mail   # ajustar mailserver.env con mailserver.env.recomendado
```

### 1. Datos del equipo (confirmados 2/12)
| Dato | Valor |
|---|---|
| Cuenta | AWS Academy **Learner Lab** |
| Región | `us-east-1` |
| VPC | `zerofayos-vpc` · 10.0.0.0/16 |
| Subred privada | `zerofayos-privada` · 10.0.2.0/24 · us-east-1a |
| Salida a Internet | Instancia PAT `zerofayos-router` (10.0.1.10, iptables MASQUERADE). **Tiene que estar encendida** para instalar Docker y bajar la imagen |
| Subnet router Tailscale | `zerofayos-vpn` 10.0.2.10 · SG `zerofayos-sg-vpn` · hace SNAT |
| DNS | Bind9 10.0.2.20 · zona `zerofayos.internal` |
| IP de la EC2 del correo | **10.0.2.25** (fija; confirmar con Gorka que está libre) |

Dominio del correo: `zerofayos.internal` (el `.local` está reservado para mDNS y da problemas).

### 2. Subir configuración a SSM
```bash
cd unai/mail/aws
REGION=us-east-1 ./subir_a_ssm.sh
```

### 3. Grupo de seguridad `zerofayos-sg-mail`
| Tipo | Puerto | Origen | Para qué |
|---|---|---|---|
| TCP | 587 | `zerofayos-sg-vpn` | Envío desde Thunderbird |
| TCP | 993 | `zerofayos-sg-vpn` | Leer buzón |
| TCP | 25 | 10.0.0.0/16 (VPC) | Otros servidores del equipo que envíen avisos |
| — | 22 | **cerrado** | Se entra por SSM |

Salida: todo (hace falta para NAT, Docker Hub/GHCR y SSM).

### 4. Rol IAM
Learner Lab no deja crear roles: se usa el perfil de instancia **`LabInstanceProfile`** (rol `LabRole`),
que ya permite Session Manager y leer SSM Parameter Store.
Comandos `aws` desde **CloudShell** (icono `>_` de la consola): en Learner Lab las credenciales del PC
caducan con cada sesión del lab.

### 5. Lanzar la EC2
Automático (pasos 3, 4 y 5 de golpe), en CloudShell con `lanzar_ec2.sh` y `user-data.sh` en la misma carpeta:
```bash
chmod +x lanzar_ec2.sh && ./lanzar_ec2.sh
```
A mano desde la consola, equivale a:
- Nombre `zerofayos-mail` · AMI **Amazon Linux 2023** · `t3.small` (2 GB) · sin par de claves
- Red: `zerofayos-vpc`, subred `zerofayos-privada`, sin IP pública, grupo `zerofayos-sg-mail`
- Configuración de red avanzada → IP principal: **10.0.2.25**
- Disco: 20 GB gp3
- Detalles avanzados → Perfil de instancia IAM: `LabInstanceProfile` · Datos de usuario: `user-data.sh`

Comprobar (Session Manager):
```bash
sudo tail -f /var/log/almitel-user-data.log
cd /opt/mail && sudo docker compose ps
sudo docker compose exec mailserver tail /var/log/mail/mail.log
```

### 6. Cuentas (contraseñas fuertes, distintas a las de local)
```bash
cd /opt/mail
sudo docker compose exec mailserver setup email add director1@zerofayos.internal   # pide la contraseña
# ... director2..5
sudo docker compose exec mailserver setup email list
```
La contraseña se teclea al pedirla (no en el comando), así no queda en el historial.

### 7. DNS (Gorka) y pruebas
IP privada → `bind9_para_pove.txt` → Gorka. Luego, conectado a Tailscale:
```bash
cd unai/mail/aws && ./probar_cliente.sh      # Verify return code: 0 (ok) en 993, 587 y 25
```
Thunderbird: servidor `mail.zerofayos.internal` (IMAP 993 SSL/TLS, SMTP 587 STARTTLS).

Prueba de persistencia: enviar un correo, `sudo docker compose restart` y luego reiniciar la
instancia; el correo debe seguir en el buzón.

## Learner Lab: al acabar la sesión
Al terminar la sesión del lab las instancias se **paran** (no se borran): el disco EBS, la IP 10.0.2.25 y los
buzones se mantienen. Al volver a arrancar, Docker y el contenedor (`restart: always`) se levantan solos.
El presupuesto del lab es compartido: no dejar instancias grandes encendidas sin necesidad.

## Cambiar algo después
Cambio en local → `./subir_a_ssm.sh` → en la EC2 `sudo /opt/mail/desplegar.sh`.
