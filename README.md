# Unai · Correo, FTP y certificados (Reto 2 AlmiTel)

| Carpeta | Qué hay |
|---|---|
| `ca/`   | `crear_ca.sh`: crea la CA propia y los certificados de `mail.` y `ftp.` |
| `mail/` | `docker-compose.yml` + `mailserver.env`: Postfix + Dovecot (docker-mailserver) con TLS |
| `ftp/`  | vsftpd con FTPS (día 8) |
| `firma/` | Firmar y verificar documentos con el certificado S/MIME del director |
| `tb_linux.sh` | Cliente Linux (Ubuntu WSL2): CA y cuentas en Thunderbird |
| `docs/` | Documentación paso a paso, diagramas y guion (empezar por `docs/README.md`) |

Orden: primero `ca/` (los certificados los usan el correo y el FTP), después `mail/`.
Las claves privadas (`*.key`) y los datos de `mail/docker-data/` no se suben nunca (ver `.gitignore`).
