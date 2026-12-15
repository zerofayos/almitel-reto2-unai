# Arquitectura · Correo, FTPS y certificados (Unai)

## 1. Red y servicios

```mermaid
flowchart LR
  subgraph Clientes["Portátiles de los directores y empleados (Windows / Linux)"]
    TB["Thunderbird<br/>IMAPS 993 · SMTP 587<br/>S/MIME (.p12)"]
    FZ["FileZilla / curl<br/>FTPS explícito 21"]
  end

  subgraph AWS["AWS us-east-1 · VPC zerofayos-vpc 10.0.0.0/16"]
    subgraph Pub["Subred pública"]
      PAT["zerofayos-router<br/>10.0.1.10<br/>PAT (salida a Internet)"]
    end
    subgraph Priv["Subred privada zerofayos-privada 10.0.2.0/24"]
      TS["zerofayos-vpn<br/>10.0.2.10<br/>Tailscale subnet router (SNAT)"]
      DNS["Bind9 10.0.2.20<br/>zona zerofayos.internal<br/>mail / ftp → 10.0.2.25 · MX"]
      subgraph EC2["EC2 zerofayos-mail · 10.0.2.25 · Amazon Linux 2023 · sin IP pública"]
        MS["Contenedor mailserver<br/>Postfix + Dovecot<br/>25 · 587 · 993"]
        FT["Contenedor ftps<br/>vsftpd<br/>21 · 21100-21110"]
        VOL[("Volúmenes Docker en EBS<br/>buzones · cola · ftp-data")]
        WM["Webmin (en la EC2)<br/>HTTPS 10000"]
      end
    end
    SSM["SSM Parameter Store<br/>/almitel/mail/* · /almitel/ftp/*<br/>claves = SecureString (KMS)"]
  end

  TB -- "Tailscale (WireGuard)" --> TS
  FZ -- "Tailscale (WireGuard)" --> TS
  TS -- "SG: solo desde zerofayos-sg-vpn" --> MS
  TS --> FT
  TS --> WM
  TS -. "DNS de zerofayos.internal<br/>(split DNS de Tailscale)" .-> DNS
  MS --- VOL
  FT --- VOL
  EC2 -- "rol LabInstanceProfile<br/>lee config y claves" --> SSM
  EC2 -- "Docker, imágenes" --> PAT
```

**Grupos de seguridad de la EC2**

| Grupo | Puerto | Origen |
|---|---|---|
| `zerofayos-sg-mail` | 587, 993 | `zerofayos-sg-vpn` (router de Tailscale) |
| `zerofayos-sg-mail` | 25 | 10.0.0.0/16 (VPC) |
| `zerofayos-sg-ftp` | 21, 21100-21110 | `zerofayos-sg-vpn` |
| `zerofayos-sg-mail` | 10000 (Webmin) | `zerofayos-sg-vpn` |
| — | 22 (SSH) | **cerrado**: administración con SSM Session Manager |

## 2. Cadena de confianza (PKI)

```mermaid
flowchart TD
  CA["AlmiTel Root CA<br/>ca.crt (10 años) · ca.key cifrada, solo en el PC de Unai"]
  CA --> M["mail.zerofayos.internal<br/>serverAuth · 825 días"]
  CA --> F["ftp.zerofayos.internal<br/>serverAuth · 825 días"]
  CA --> D["director1..5@zerofayos.internal<br/>emailProtection · nonRepudiation<br/>.p12 por director"]
  M --> U1["TLS del correo (993 / 587 / 25)"]
  F --> U2["TLS del FTP (21 + datos)"]
  D --> U3["Correo firmado y cifrado S/MIME<br/>Firma de documentos (.p7s)"]
  C["Clientes: importan ca.crt<br/>→ confían en todo lo que firma la CA"] -.-> CA
```

## 3. Recorrido de un correo cifrado entre directores

```mermaid
sequenceDiagram
  participant D1 as Thunderbird director1
  participant P as Postfix (587)
  participant DV as Dovecot (buzones)
  participant D2 as Thunderbird director2
  D1->>D1: Firma con SU clave privada y cifra con la clave PÚBLICA de director2 (S/MIME)
  D1->>P: SMTP 587 → STARTTLS → login
  P->>DV: Entrega local en el buzón de director2 (el servidor solo ve el mensaje cifrado)
  D2->>DV: IMAPS 993 (TLS desde el primer byte) → login
  DV-->>D2: Mensaje cifrado
  D2->>D2: Descifra con SU clave privada y comprueba la firma de director1 con ca.crt
```

Dos capas de cifrado distintas:
- **TLS** protege el *camino* (portátil ↔ servidor). El servidor ve el correo en claro si no hay S/MIME.
- **S/MIME** protege el *mensaje* de extremo a extremo: ni el servidor ni el administrador pueden leerlo.
