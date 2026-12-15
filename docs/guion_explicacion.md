# Guion para explicar mi parte al profesor (5 minutos)

Abierto antes de empezar: Thunderbird con director1 y director2, Git Bash en `unai/firma`, `docs/arquitectura.md`.

## 1. Qué he montado (30 s) · diagrama 1 de `arquitectura.md`
«Soy el responsable del correo, el FTP y los certificados. Todo está en una EC2 sin IP pública en la subred
privada, con dos contenedores Docker: docker-mailserver (Postfix + Dovecot) y vsftpd. Solo se llega por la VPN
Tailscale de Gorka, y los nombres `mail.` y `ftp.zerofayos.internal` los resuelve su Bind9. Los clientes son Thunderbird en Windows y en Linux (Ubuntu en WSL2, sin VirtualBox).»

## 2. La CA (45 s) · diagrama 2
«He creado una CA propia, AlmiTel Root CA. Firma tres tipos de certificado: el del servidor de correo, el del FTP
y uno S/MIME por director. Los clientes solo importan `ca.crt` y confían en todo lo que firma. El cliente comprueba
que el certificado lo firma la CA y que el nombre al que se conecta está en el SAN. La clave de la CA está cifrada
y no sale de mi PC.»

## 3. Demo: correo cifrado (1 min 30 s) · diagrama 3
1. director1 → director2 con **Firmar** y **Cifrar** marcados.
2. director2 lo abre: se ve el sobre cerrado y el sello de firma.
3. Ctrl+U: `application/pkcs7-mime` → «en el servidor el administrador solo ve esto».
«TLS protege el camino: 993 con TLS desde el primer byte y 587 con STARTTLS. S/MIME protege el mensaje de extremo
a extremo. Para cifrar a alguien necesito su certificado público; firmo con mi clave privada.
El asunto no se cifra.»

## 4. Demo: documento firmado (1 min)
```bash
./verificar.sh recibido/acta_reunion_directores.pdf      # FIRMA VÁLIDA
./verificar.sh acta_MANIPULADA.pdf acta_reunion_directores.pdf.p7s  # FIRMA NO VÁLIDA (1 byte cambiado)
```
«Firmar es cifrar el hash SHA-256 del documento con la clave privada del director. Da integridad, autoría y no
repudio, pero no confidencialidad.»

## 5. FTPS y seguridad (1 min)
- FTPS explícito: sin TLS da `530`; usuarios enjaulados (chroot); pasivos 21100-21110; sin anónimos.
- Grupos de seguridad solo desde la VPN; sin SSH (Session Manager); claves en SSM SecureString (KMS); nada en el repo.
- Prueba de recuperación: reinicio de contenedores y de la instancia, y los buzones siguen (volúmenes en EBS).

## Preguntas que pueden caer
| Pregunta | Respuesta corta |
|---|---|
| ¿Por qué EC2 y no Fargate? | Una sola máquina: sin balanceador ni disco compartido. Menos piezas. |
| ¿Por qué `.internal` y no `.local`? | `.local` es de mDNS; `.internal` está reservado para redes privadas. |
| ¿Qué es el MX? | Registro DNS que dice qué servidor recibe el correo de un dominio. |
| ¿587 vs 993? | 587 envío (SMTP + STARTTLS + login); 993 lectura (IMAP con TLS implícito). |
| ¿Y si pierdes `ca.key`? | No se pueden emitir más certificados: habría que crear otra CA y reimportarla en todos. |
| ¿Por qué modo pasivo? | El cliente abre la conexión de datos: funciona a través de NAT y VPN. |
| ¿Dónde están las contraseñas? | En el servidor solo hashes SHA-512-crypt; las mías en un fichero fuera del repo. |
| ¿Cómo resuelve tu PC `mail.zerofayos.internal`? | Split DNS de Tailscale: solo las consultas de `zerofayos.internal` van al Bind9 de Gorka (10.0.2.20); el resto, por el DNS normal. |
| ¿Por qué `nslookup` falla y Thunderbird no? | `nslookup` se salta la regla de split DNS de Windows; `Resolve-DnsName` y los programas sí la usan. |
| ¿Qué es `require_ssl_reuse`? | La conexión de datos del FTP debe reutilizar la sesión TLS de la de control: nadie puede colarse en el canal de datos. |
| Si cambias una contraseña FTP, ¿por qué no vale al momento? | El servidor solo tiene hashes y los carga al arrancar: hay que subir el hash nuevo (SSM) y reiniciar el contenedor. |
| ¿Por qué no puedes recuperar una contraseña del servidor? | Un hash es de un solo sentido: se comprueba recalculándolo, no se puede descifrar. |
| ¿Qué es Webmin y cómo lo has protegido? | Un panel web para administrar el servidor. Escucha en el 10000 solo desde la VPN, usa el certificado de nuestra CA y la contraseña no está en ningún comando ni en el repo. |
| ¿Por qué Chrome avisaba y Thunderbird no? | Cada uno tiene su almacén de certificados: la CA estaba en Thunderbird pero no en Windows. Con `certutil` la añadí al de Windows. |
| ¿Qué pasa si se termina la EC2? | Se borra el EBS y con él los buzones: para eso el snapshot. Reiniciarla no pierde nada (probado). |
