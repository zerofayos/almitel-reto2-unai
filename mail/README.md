# Servidor de correo (Postfix + Dovecot)

Requisito: haber ejecutado antes `../ca/crear_ca.sh` (necesita `ca/pki/mail.crt` y `mail.key`).

```bash
cd mail
docker compose up -d
# En menos de 2 minutos, crear al menos una cuenta (sin cuentas Dovecot no arranca):
docker exec -it mailserver setup email add director1@zerofayos.internal
docker exec -it mailserver setup email list
```

La contraseña se pide por teclado y se guarda cifrada en `docker-data/` (fuera del repo).

## Pruebas
```bash
# IMAPS: debe mostrar "CN = mail.zerofayos.internal" emitido por "AlmiTel Root CA"
openssl s_client -connect localhost:993 -CAfile ../ca/pki/ca.crt </dev/null | grep -E "subject|issuer|Verify return"
# Envío con STARTTLS en 587
openssl s_client -connect localhost:587 -starttls smtp -CAfile ../ca/pki/ca.crt </dev/null | grep "Verify return"
```
`Verify return code: 0 (ok)` = el certificado es válido para nuestra CA.

| Puerto | Protocolo | Cifrado |
|---|---|---|
| 25  | SMTP entre servidores | STARTTLS opcional |
| 587 | Envío de usuarios     | STARTTLS obligatorio antes de autenticarse |
| 993 | IMAPS                 | TLS implícito desde el primer byte |

## En AWS (EC2 + Docker)
Ver `aws/README.md`: SSM Parameter Store para la config y la clave, EC2 `zerofayos-mail` (10.0.2.25)
en la subred privada, acceso solo por la VPN de Gorka.
