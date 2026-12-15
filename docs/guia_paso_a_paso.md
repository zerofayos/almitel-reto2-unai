# Guía paso a paso · Correo, FTPS y certificados de AlmiTel

Para un técnico que empieza de cero. Cada paso dice **dónde** se ejecuta:

| Etiqueta | Dónde | Cómo se reconoce |
|---|---|---|
| 🖥️ GIT BASH | PC Windows del administrador (Git Bash, no PowerShell) | `usuario@PC ... $` |
| ☁️ CLOUDSHELL | Consola AWS → CloudShell (región us-east-1) | `aws $` o `~ $` |
| 🐧 UBUNTU | Ubuntu en WSL2 (cliente Linux) | `usuario@PC:~$` |
| 📦 EC2 | Dentro de la EC2, entrando desde CloudShell con `aws ssm start-session --target <id>` | `sh-5.2$` |

Arquitectura y diagramas: [arquitectura.md](arquitectura.md). Teoría: [teoria_correo.md](teoria_correo.md).

## 0. Requisitos
- Git para Windows (incluye Git Bash y OpenSSL), Docker Desktop (solo para probar en local), Thunderbird, FileZilla.
- Acceso al AWS Learner Lab del equipo (región us-east-1) y a la VPN Tailscale del equipo.
- Red de Gorka ya creada: VPC `zerofayos-vpc`, subred privada `zerofayos-privada`, router PAT encendido,
  subnet router Tailscale con su grupo `zerofayos-sg-vpn`, Bind9 en 10.0.2.20.
- Carpeta `unai/` del repositorio. **Nunca** se suben al repo: `*.key`, `*.p12`, `docker-data/`, zips de CloudShell
  (lo impide `.gitignore`).

## 1. CA propia y certificados de servidor
🖥️ GIT BASH
```bash
cd unai/ca
./crear_ca.sh                 # pide CA_PASS por variable: export CA_PASS=... o read -rsp
```
- Crea `pki/ca.key` (cifrada, AES-256) y `pki/ca.crt` (10 años) si no existen, y `mail.` / `ftp.` (825 días,
  SAN solo con el nombre). Si la contraseña es incorrecta, no toca nada.
- Comprobar: `openssl x509 -in pki/mail.crt -noout -ext subjectAltName` → `DNS:mail.zerofayos.internal`.
- Cambiar la contraseña de la CA (la CA no cambia): `./cambiar_pass_ca.sh`.
- Pruebas solo en local con `localhost`: `SAN_LOCAL=1 ./crear_ca.sh` (no usar ese certificado en AWS).

## 2. Correo en AWS
Detalle completo: `mail/aws/README.md`.
1. 🖥️ Revisar `mail/mailserver.env` (ClamAV/SpamAssassin apagados, `SSL_TYPE=manual`, `SPOOF_PROTECTION=1`).
2. Preparar un zip con `mail/aws/{subir_a_ssm.sh,lanzar_ec2.sh,user-data.sh}`, `mail/docker-compose.yml`,
   `mail/mailserver.env`, `ca/pki/mail.crt`, `ca/pki/mail.key` (misma estructura de carpetas).
3. ☁️ Acciones → Cargar archivo → el zip. Luego:
   ```bash
   unzip -o para_cloudshell.zip -d reto && rm para_cloudshell.zip
   cd reto/mail/aws && REGION=us-east-1 ./subir_a_ssm.sh && rm ../../ca/pki/mail.key && ./lanzar_ec2.sh
   ```
   `lanzar_ec2.sh` comprueba VPC, subred, router PAT, IP libre y parámetros de SSM; crea `zerofayos-sg-mail`;
   pregunta y lanza la EC2 `zerofayos-mail` (10.0.2.25, t3.small, `LabInstanceProfile`). En el primer arranque
   `user-data.sh` instala Docker y Compose y despliega el correo leyendo de SSM.
4. ☁️ Entrar y crear cuentas (las contraseñas, mejor en una línea y con `</dev/null`):
   ```bash
   aws ssm start-session --target <id-de-la-instancia>
   ```
   📦 `sudo docker exec mailserver setup email add director1@zerofayos.internal '<contraseña>' </dev/null; history -c`
   📦 `sudo docker exec mailserver setup email list </dev/null` y `sudo docker ps` → `(healthy)`.
5. Gorka: `mail IN A 10.0.2.25` y `@ IN MX 10 mail.zerofayos.internal.` (`mail/aws/bind9_para_pove.txt`).
6. 🖥️ Con Tailscale conectado: `cd mail/aws && ./probar_cliente.sh` → `Verify return code: 0 (ok)` en 993, 587, 25.
   Capturas: [VPN, TLS y DNS de Gorka](capturas/dia10_vpn_tls_dns.png) · [A, MX y TLS por nombre](capturas/dia10_correo_dns_tls.png).

## 3. FTPS en la misma EC2
Detalle: `ftp/README.md`.
1. 🖥️ `cd ftp && ./crear_usuario.sh empleado1` (guarda solo el hash en `docker-data/usuarios`).
2. Zip con `ftp/{Dockerfile,vsftpd.conf,entrypoint.sh,docker-compose.yml,docker-data/usuarios}`,
   `ftp/aws/{subir_a_ssm.sh,abrir_ftp.sh,desplegar.sh}`, `ca/pki/ftp.crt`, `ca/pki/ftp.key`.
3. ☁️
   ```bash
   unzip -o para_cloudshell_ftp.zip -d reto && rm para_cloudshell_ftp.zip
   cd ~/reto/ftp/aws && REGION=us-east-1 ./subir_a_ssm.sh && rm ../../ca/pki/ftp.key && ./abrir_ftp.sh
   ```
   Crea `zerofayos-sg-ftp`, lo añade a la EC2 y despliega con SSM Run Command (sin entrar en la máquina).
4. Gorka: `ftp IN A 10.0.2.25`.
5. 🖥️ `cd ftp/aws && ./probar_cliente.sh empleado1` → 530 sin TLS, subida y listado con TLS, no sale de la jaula.
   Captura: [prueba FTPS con la contraseña nueva](capturas/dia10_ftps_prueba.png).

## 4. Thunderbird (Windows y Linux)
1. Ajustes → Privacidad y seguridad → Certificados → Gestionar certificados → **Autoridades** → Importar
   `ca.crt` → marcar «identificar sitios web» y «usuarios de correo».
2. Añadir cuenta → *Configurar manualmente*:
   - IMAP `mail.zerofayos.internal` · 993 · **SSL/TLS** · contraseña normal
   - SMTP `mail.zerofayos.internal` · 587 · **STARTTLS** · contraseña normal
   - Usuario: la dirección completa (`director1@zerofayos.internal`)
3. Prueba: correo de director1 a director2 y respuesta, sin avisos de certificado
   ([captura](capturas/dia10_thunderbird_windows.png)).

### 4.b Cliente Linux sin VirtualBox: Ubuntu en WSL2
Linux de verdad (kernel propio en una VM ligera) dentro de Windows; WSLg dibuja sus ventanas en el escritorio.
1. PowerShell (administrador): `wsl --install -d Ubuntu`.
2. 🐧 UBUNTU: CA en el almacén del sistema (para `openssl`, `curl`...):
   ```bash
   sudo cp ca.crt /usr/local/share/ca-certificates/almitel.crt && sudo update-ca-certificates   # "1 added"
   getent hosts mail.zerofayos.internal                                                         # 10.0.2.25
   openssl s_client -connect mail.zerofayos.internal:993 -brief </dev/null                      # sin -CAfile
   ```
3. Thunderbird oficial de Mozilla en `/opt/thunderbird` (el de `apt` es un snap que falla en WSL):
   `sudo apt install libgtk-3-0t64 libdbus-glib-1-2 libasound2t64 libx11-xcb1 xz-utils`, descargar el
   `.tar.xz` de Mozilla y `sudo tar -xf thunderbird-*.tar.xz -C /opt`.
4. CA dentro de Thunderbird (usa su propio almacén NSS, no el de Linux) y cuentas: script [`tb_linux.sh`](../tb_linux.sh).
   Pone la CA con una **política de empresa** (`/opt/thunderbird/distribution/policies.json`,
   `Certificates.Install`) y añade las cuentas en `prefs.js` del perfil (`~/.config/thunderbird/*.default-release`).
   Se puede hacer igual a mano con los pasos 1 y 2 de arriba.
5. Abrir con `/opt/thunderbird/thunderbird &`, poner las contraseñas y enviar director1 → director2.
   Capturas: [director1 entra sin avisos](capturas/dia9_thunderbird_linux_director1.png) · [correo recibido](capturas/dia9_thunderbird_linux_correo.png).

Tres almacenes de certificados distintos: Windows, Linux (`/etc/ssl/certs`) y Thunderbird (NSS). La CA se importa
en el que use cada programa.

## 5. S/MIME: correo firmado y cifrado
1. 🖥️ `cd ca && ./crear_smime.sh` (o `./crear_smime.sh 1 2`) → `smime/directorN.crt|key|p12`.
   Cambiar la contraseña de un .p12 (el certificado no cambia): `./cambiar_pass_p12.sh N`.
   Cada director tiene la suya, distinta de la de la CA.
2. Thunderbird → Configuración de la cuenta → **Cifrado de extremo a extremo** → S/MIME → Gestionar
   certificados → *Sus certificados* → Importar `directorN.p12` → elegir ese certificado para firmar y cifrar.
3. Intercambiar certificados públicos: cada director envía al otro un correo **firmado**.
4. Enviar un correo **cifrado**: el destinatario lo lee; en el servidor (📦 `sudo docker exec mailserver
   sh -c 'cat /var/mail/zerofayos.internal/director2/new/*'`) solo se ve `application/pkcs7-mime` ilegible.
   Capturas: [firmado y cifrado, emitido por AlmiTel Root CA](capturas/dia10_smime_cifrado.png) ·
   [Ctrl+U: `enveloped-data` ilegible frente al texto descifrado](capturas/dia10_smime_codigo_fuente.png).
   Thunderbird cifra para el destinatario **y para el remitente** (por eso director1 puede leer su copia en *Sent*).

## 6. Documentos firmados
🖥️
```bash
cd firma
./firmar.sh acta.pdf 1        # -> acta.pdf.p7s (firma separada)
./verificar.sh acta.pdf       # FIRMA VÁLIDA
# cambiar un byte del documento y verificar contra la firma del original -> FIRMA NO VÁLIDA
./verificar.sh acta_MANIPULADA.pdf acta.pdf.p7s
```
Enviar `acta.pdf` + `acta.pdf.p7s` en un correo firmado S/MIME. Ver `firma/README.md`.
[Captura: válida y manipulada](capturas/dia10_firma_verificacion.png).

## 7. Operación
| Tarea | Cómo |
|---|---|
| Ver logs del correo | 📦 `sudo docker exec mailserver tail -50 /var/log/mail/mail.log` |
| Cambiar contraseña de un buzón | 📦 `sudo docker exec mailserver setup email update <cuenta> '<nueva>' </dev/null; history -c` |
| Cambiar configuración | 🖥️ editar → ☁️ `subir_a_ssm.sh` → 📦 `sudo /opt/mail/desplegar.sh` (FTP: ☁️ `abrir_ftp.sh`) |
| Renovar certificados (825 días) | 🖥️ `crear_ca.sh` → subir a SSM → redesplegar |
| Copia de seguridad | Snapshot del volumen EBS `zerofayos-mail-disco` |
| Learner Lab | Al acabar la sesión la EC2 se para (no se borra); al volver arranca sola con los contenedores |

## 8. Problemas conocidos
| Síntoma | Causa | Solución |
|---|---|---|
| `openssl: command not found` | PowerShell | Usar Git Bash |
| `maybe wrong password` | Contraseña de la CA mal | Repetir; el script ya no toca nada si falla |
| Contenedor de correo se reinicia | No hay cuentas | Crear al menos una |
| En Session Manager se «come» las líneas pegadas | El primer comando lee del teclado | Una sola línea y `</dev/null` |
| `compose build requires buildx` | Amazon Linux no trae buildx | `DOCKER_BUILDKIT=0 docker build` (ya en `desplegar.sh`) |
| curl FTPS da error 60 en Windows | curl de Git Bash usa Schannel y comprueba revocación (la CA no tiene CRL) | `--ssl-no-revoke` (ya en el script) |
| CloudShell «SUSPENDED» o *Timed out* | Inactividad | Esperar a que arranque o F5 |
| Nada responde desde el portátil | Sin Tailscale o sin rutas | Conectar Tailscale con «Use Tailscale subnets» |
| El nombre no resuelve | El PC usa el DNS de casa | Split DNS de `zerofayos.internal` → 10.0.2.20 en Tailscale |
| `nslookup` dice *Non-existent domain* pero todo funciona | `nslookup` se salta las reglas de split DNS (NRPT) de Tailscale y pregunta al router de casa | Comprobar con `Resolve-DnsName` (PowerShell) o `nslookup <nombre> 10.0.2.20`; `probar_cliente.sh` ya usa `Resolve-DnsName` |
| FTP: `530 Login incorrect` tras cambiar contraseñas | `entrypoint.sh` aplica los usuarios solo al **arrancar**; `compose up -d` no recrea el contenedor si solo cambia el contenido de `usuarios` | `desplegar.sh` usa `--force-recreate` (11/12). A mano: ☁️ Run Command `docker restart ftps` |
| FTP: curl 56 *Connection was reset* al listar | Schannel (TLS de Windows) en conexiones seguidas o con TLS 1.2 no reutiliza la sesión TLS y vsftpd (`require_ssl_reuse=YES`) corta los datos | Con TLS 1.3 funciona; `probar_cliente.sh` espera 2 s y reintenta |
| Credenciales: *Error retrieving metadata ... 500* en CloudShell | Fallo del servicio de credenciales de CloudShell en el Learner Lab | Learner Lab → AWS Details → AWS CLI → copiar a `~/.aws/credentials` en CloudShell (caducan con la sesión) |
| `apt install thunderbird` falla en WSL | Es un snap | Thunderbird de Mozilla en `/opt` |
| Thunderbird Linux avisa del certificado | Usa su almacén NSS, no el de Linux | Importar `ca.crt` en Thunderbird (o `policies.json`) |
| CloudShell: `InvalidClientTokenId` | Credenciales viejas o cortadas al copiar (o se pegó otra cosa) | Recargar el Learner Lab (F5), copiar de nuevo AWS Details y comprobar con `awk -F= '{print NR": "$1}' ~/.aws/credentials` |
| Chrome: «La conexión no es privada» con un certificado de nuestra CA | La CA no está en el almacén de Windows (solo en Thunderbird) | `certutil -user -addstore Root ca.crt` y reiniciar Chrome |
| SSM Run Command: `--output truncated--` | La salida pasa de 24 000 caracteres (p. ej. `dnf install`) | Comprobar después con una orden corta (`rpm -q`, `systemctl is-active`) |
| Ctrl+V no pega en la consola de Ubuntu | Terminal de Windows | Clic derecho o Ctrl+Shift+V |
| `verificar.sh` da NO VÁLIDA con `Can't open "/dev/null"` | El openssl de Git Bash es de Windows y, con `MSYS_NO_PATHCONV=1`, `-out /dev/null` le llega sin traducir | Arreglado (14/12): se descarta la salida con `>/dev/null` de bash |
| `Falta acta_MANIPULADA.pdf.p7s` | Por defecto busca `<doc>.p7s` | Pasar la firma del original: `./verificar.sh acta_MANIPULADA.pdf acta_reunion_directores.pdf.p7s` |
| CloudShell: *ExpiredToken* | Queda un `~/.aws/credentials` de una sesión anterior del lab | `rm ~/.aws/credentials`; si da error 500, copiar de nuevo las de AWS Details |

## 9. Revisión de seguridad y prueba de recuperación
☁️ CLOUDSHELL, desde `mail/aws/` (subir los dos scripts con Acciones → Cargar archivo):
```bash
./revisar_seguridad_aws.sh   # solo lee: IP pública, SSH, IMDSv2, reglas de los SG, parámetros SecureString
./prueba_recuperacion.sh     # docker restart y reboot de la EC2; compara cuentas, mensajes y ficheros FTP
```
Resultado esperado: los mismos números antes y después de cada reinicio. Los datos viven en volúmenes de Docker
sobre el disco EBS, Docker arranca con el sistema (`systemctl enable docker`) y los contenedores tienen
`restart: always`. Lo que **no** aguanta es *terminar* la instancia (se borra el EBS): para eso, snapshot.

Resultado del 10/12: 5 cuentas, 10 mensajes y 1 fichero FTP antes y después de los dos reinicios
([captura](capturas/dia9_prueba_recuperacion.png)); claves y usuarios en SSM como SecureString ([captura](capturas/dia9_ssm_securestring.png)).

## 10. Webmin: panel web de administración (15/12)
Webmin administra la EC2 desde el navegador (servicios, usuarios, logs, discos). Lo pidió Gorka para las máquinas del grupo.
1. ☁️ Instalar sin entrar en la máquina (SSM Run Command). Amazon Linux 2023 usa `dnf`, no `apt`:
   ```bash
   aws ssm send-command --instance-ids <id> --document-name AWS-RunShellScript --parameters 'commands=[
     "cd /tmp && curl -fsSLo webmin-setup-repo.sh https://raw.githubusercontent.com/webmin/webmin/master/webmin-setup-repo.sh",
     "yes | sh webmin-setup-repo.sh", "dnf install -y webmin", "systemctl enable --now webmin"]'
   ```
   Comprobar: `rpm -q webmin` · `systemctl is-active webmin` · `ss -tlnp | grep 10000` (`miniserv.pl`) y que
   `mailserver` y `ftps` siguen `Up`.
2. ☁️ Puerto 10000 en `zerofayos-sg-mail` **solo desde `zerofayos-sg-vpn`** (nunca 0.0.0.0/0):
   `aws ec2 authorize-security-group-ingress --group-id <sg-mail> --ip-permissions "IpProtocol=tcp,FromPort=10000,ToPort=10000,UserIdGroupPairs=[{GroupId=<sg-vpn>}]"`
3. 📦 Contraseña del usuario `root` de Webmin sin que quede en pantalla ni en el historial (se apunta en `_secretos`):
   `sudo bash -c 'read -rsp "Contraseña: " P; echo; /usr/libexec/webmin/changepass.pl /etc/webmin root "$P"'`
4. Certificado de **nuestra CA** (el de `mail.zerofayos.internal`, leído de SSM) en `/etc/webmin/miniserv.pem`
   (clave + certificado, `chmod 600`; copia del original en `miniserv.pem.original`) y `systemctl restart webmin`.
5. 🖥️ Windows/Chrome usan el almacén de Windows, no el de Thunderbird: `certutil -user -addstore Root ca.crt` y reiniciar Chrome.
6. Entrar en `https://mail.zerofayos.internal:10000` con Tailscale → sin aviso de certificado
   ([captura](capturas/dia11_webmin_dashboard.png)).

## 11. Lista de seguridad
- [x] Ningún servicio con IP pública; solo accesibles por la VPN.
- [x] Grupos de seguridad mínimos; SSH cerrado (SSM).
- [x] TLS en todos los puertos (correo 993/587/25, FTP control y datos); TLS 1.2+.
- [x] Claves privadas en SSM SecureString; `ca.key` cifrada y fuera de AWS y del repo.
- [x] Contraseñas guardadas como hash (SHA512-crypt) en el servidor.
- [x] `SPOOF_PROTECTION`: nadie envía como otro usuario. FTP: usuarios enjaulados, sin anónimos.
- [x] Contraseñas fuertes y distintas: CA, cada buzón, cada .p12 (cambiadas el 10/12) y FTP (10/12).
- [x] Webmin (10000) solo desde la VPN, con certificado de nuestra CA y contraseña fuera del repo.
- [x] Ningún secreto en el repo (comprobado con `git add -A` en una copia: ni claves ni contraseñas).
