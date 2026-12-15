# Correo de AlmiTel · teoría para explicar

## Las piezas
| Pieza | Qué hace | En nuestro montaje |
|---|---|---|
| **Postfix** (MTA) | Recibe y envía correo por SMTP. Decide si un correo es para un buzón local o hay que entregarlo a otro servidor | Dentro del contenedor `docker-mailserver` |
| **Dovecot** (MDA/IMAP) | Guarda los buzones y los sirve a los clientes por IMAP; también comprueba usuario y contraseña | Mismo contenedor; buzones en el volumen `mail-data` |
| **Thunderbird** (MUA) | Cliente: envía por SMTP 587 y lee por IMAPS 993 | Portátiles de los directores, por la VPN |
| **DNS (Bind9)** | `A mail` → IP del servidor; `MX` → qué servidor recibe el correo del dominio | Bind9 de Gorka, zona `zerofayos.internal` |

Recorrido de un correo de director1 a director2:
Thunderbird ─587 STARTTLS + login─► Postfix ─entrega local─► buzón de director2 (Dovecot) ─993 IMAPS─► Thunderbird de director2.
Si fuera para otro dominio, Postfix buscaría el **MX** de ese dominio y se lo pasaría a su servidor por el **puerto 25**.

## Puertos y cifrado
| Puerto | Uso | Cifrado |
|---|---|---|
| 25 | SMTP entre servidores | STARTTLS (opcional: no todos los servidores lo tienen) |
| 587 | Envío de los usuarios (submission) | **STARTTLS obligatorio** antes de enviar usuario y contraseña |
| 993 | IMAPS: leer el buzón | **TLS implícito**: cifrado desde el primer byte |
| 143 / 110 / 465 | IMAP sin TLS / POP3 / SMTPS | No publicados: no hacen falta |

- **STARTTLS**: la conexión empieza en claro, el cliente pide `STARTTLS` y a partir de ahí todo va cifrado.
- **TLS implícito**: el TLS empieza nada más conectar; si el cliente no habla TLS, no hay nada que hacer.
- En los dos casos la contraseña nunca viaja en claro (Postfix no deja autenticarse sin TLS).

## Certificados
- El servidor presenta `mail.crt`, firmado por **AlmiTel Root CA**.
- El cliente comprueba: (1) que la CA que lo firma está en su lista de confianza (por eso se importa `ca.crt`)
  y (2) que el nombre al que se conecta (`mail.zerofayos.internal`) está en el **SAN** del certificado.
- Prueba: `openssl s_client -connect mail.zerofayos.internal:993 -CAfile ca.crt` → `Verify return code: 0 (ok)`.

## Despliegue en AWS
- **EC2** `zerofayos-mail` (10.0.2.25) en la **subred privada**: sin IP pública, no se ve desde Internet.
- **Docker** con el mismo `docker-compose.yml` que en local. Buzones en volúmenes de Docker sobre el disco **EBS**.
- **Grupo de seguridad** (cortafuegos de la instancia): 587 y 993 solo desde el subnet router de Tailscale
  (hace SNAT, así que el origen es su grupo de seguridad), 25 desde la VPC, **22 cerrado**.
- **Sin SSH**: se administra con **SSM Session Manager**.
- **Secretos**: `mail.key` en **SSM Parameter Store** como SecureString (cifrada con KMS); la EC2 la lee con su
  rol IAM. La `ca.key` nunca sale del PC. Las contraseñas de los buzones se guardan como hash SHA512-crypt.
- Por qué no Fargate + NLB + EFS: con una sola máquina no hace falta balanceador ni disco compartido; menos piezas.
- `.internal` está reservado para redes privadas; `.local` es de mDNS y Windows/macOS lo resuelven por multicast.

## Pruebas que demuestran que funciona
1. Sin VPN: el servidor no responde (no está expuesto).
2. Con VPN: `openssl s_client` a 993, 587 y 25 → `Verify return code: 0 (ok)` con `CN=mail.zerofayos.internal`.
3. Correo director1 → director2 en Thunderbird, sin avisos de certificado.
4. Reiniciar contenedor/instancia: los correos siguen ahí (volúmenes en EBS).
