# CA propia

```bash
cd ca
CA_PASS='contraseña-larga-de-la-CA' ./crear_ca.sh            # dominio por defecto: zerofayos.internal
```

Crea `ca/pki/` con:

| Archivo | Qué es | ¿Al repo? |
|---|---|---|
| `ca.crt` | Certificado de la CA. Se importa en los clientes (Thunderbird, FileZilla) | Sí |
| `ca.key` | Clave privada de la CA (cifrada con CA_PASS) | **No** |
| `mail.crt` / `ftp.crt` | Certificados de servidor firmados por la CA, nombre en el SAN | Sí |
| `mail.key` / `ftp.key` | Claves privadas de los servidores | **No** |

Prueba: `openssl verify -CAfile pki/ca.crt pki/mail.crt` → `OK`.

Otros scripts:

| Script | Para qué |
|---|---|
| `cambiar_pass_ca.sh` | Cambia la contraseña de `ca.key` (la CA sigue siendo la misma) |
| `crear_smime.sh [N...]` | Certificados S/MIME de los directores (`smime/directorN.crt|key|p12`) |
| `cambiar_pass_p12.sh N` | Cambia la contraseña de la clave y el `.p12` de un director |
