# FTPS (vsftpd) · día 8

FTP **explícito sobre TLS** (el cliente conecta al 21 y pide `AUTH TLS`), usuarios **enjaulados** y modo
**pasivo** con 11 puertos. Mismo contenedor en local y en la EC2 del correo (`zerofayos-mail`, 10.0.2.25).

| Fichero | Qué es |
|---|---|
| `Dockerfile` | Ubuntu 24.04 + vsftpd 3.0.5 |
| `vsftpd.conf` | TLS 1.2/1.3 obligatorio, chroot, pasivos 21100-21110, modo activo desactivado |
| `entrypoint.sh` | Crea los usuarios de `docker-data/usuarios` y arranca vsftpd |
| `crear_usuario.sh` | Añade un usuario o cambia su contraseña (guarda solo el hash SHA-512) |
| `docker-compose.yml` | Puertos 21 y 21100-21110, volumen `ftp-data`, certificado `ftp.` de la CA |
| `aws/subir_a_ssm.sh` | Sube todo a SSM (`/almitel/ftp/`; clave y usuarios como SecureString) |
| `aws/abrir_ftp.sh` | CloudShell: crea `zerofayos-sg-ftp`, lo añade a la EC2 y despliega con Run Command |
| `aws/probar_cliente.sh` | Pruebas desde el portátil con la VPN |

## Usuarios
```bash
./crear_usuario.sh empleado1     # pide la contraseña (mín. 10 caracteres)
```
Cada usuario ve como `/` su carpeta `/home/ftp/<usuario>` (de root, no escribible) y sube a `archivos/`.

## Desplegar en AWS
1. Git Bash: `./crear_usuario.sh ...` y tener `ca/pki/ftp.crt` + `ftp.key` (los crea `crear_ca.sh`).
2. CloudShell (subir `ftp/` y los certificados): `REGION=us-east-1 ./subir_a_ssm.sh && ./abrir_ftp.sh`
3. Gorka: `ftp IN A 10.0.2.25`.
4. Portátil con Tailscale: `./probar_cliente.sh empleado1` (sin DNS: `IP=10.0.2.25 ./probar_cliente.sh empleado1`)
5. FileZilla: Cifrado **«Requiere FTP explícito sobre TLS»**, servidor `ftp.zerofayos.internal`, puerto 21,
   modo de transferencia **pasivo**. Aceptar/confiar en el certificado emitido por AlmiTel Root CA.

## Por qué así (para explicarlo)
- **FTP usa dos conexiones**: control (21: usuario, órdenes) y datos (listados y ficheros).
- **Activo vs pasivo**: en activo el *servidor* abre la conexión de datos hacia el cliente (no atraviesa NAT,
  VPN ni grupos de seguridad); en **pasivo** el *cliente* abre la conexión a un puerto que le dice el servidor
  (`227 Entering Passive Mode`). Por eso se abre el rango 21100-21110 y se fija `pasv_address=10.0.2.25`.
- **TLS en las dos conexiones** (`force_local_logins_ssl`, `force_local_data_ssl`): sin TLS responde
  `530 Non-anonymous sessions must use encryption`. `require_ssl_reuse` obliga a que la conexión de datos
  sea del mismo cliente que la de control.
- **chroot**: el usuario no puede ver nada fuera de su carpeta. vsftpd exige que la raíz de la jaula no sea
  escribible (evita ataques que meten ficheros de sistema falsos dentro), por eso se escribe en `archivos/`.
- Grupo de seguridad propio (`zerofayos-sg-ftp`): 21 y 21100-21110 solo desde el router de la VPN.

## Pruebas hechas (vsftpd 3.0.5, mismo config)
| Prueba | Resultado |
|---|---|
| Login sin TLS | `530 Non-anonymous sessions must use encryption` |
| TLS + verificar certificado por nombre | Sube y lista en `archivos/` |
| Ir a `/etc` o a `../empleado2` | Denegado (no existe dentro de la jaula) |
| Escribir en la raíz de la jaula | Denegado |
| Contraseña antigua tras cambiarla | Login denegado |
| Conectar por IP (no está en el SAN) | Certificado rechazado |
| Forzar TLS 1.1 | Handshake rechazado |
| Pasivo | Datos por el puerto 21102 (dentro del rango) |

## Probado en AWS (2/12, desde el portátil con Tailscale, por IP 10.0.2.25)
- `openssl s_client -connect 10.0.2.25:21 -starttls ftp -CAfile ca.crt -verify_hostname ftp.zerofayos.internal` → `Verify return code: 0 (ok)`
- Sin TLS → `530 Non-anonymous sessions must use encryption`
- curl con TLS: subir `p.txt` a `archivos/` y listarlo → OK (datos por los puertos pasivos a través de la VPN)
- Nota: el curl de Git Bash usa **Schannel** (TLS de Windows), que además comprueba la revocación del
  certificado; nuestra CA no publica CRL → hace falta `--ssl-no-revoke` (el certificado sí se verifica con ca.crt).
- Despliegue: Amazon Linux no trae buildx → `DOCKER_BUILDKIT=0 docker build` + `docker compose up -d`.
