# Documentación · Unai (correo, FTPS y certificados)

| Documento | Para qué |
|---|---|
| [guia_paso_a_paso.md](guia_paso_a_paso.md) | Montarlo todo desde cero (CA, correo y FTPS en AWS, Thunderbird, S/MIME, firma, operación, problemas) |
| [arquitectura.md](arquitectura.md) | Diagramas: red y servicios, cadena de confianza de la CA, recorrido de un correo cifrado |
| [teoria_correo.md](teoria_correo.md) | Teoría para explicar: Postfix/Dovecot, puertos, STARTTLS vs TLS implícito, AWS |
| [guion_explicacion.md](guion_explicacion.md) | Guion de 5 minutos para la explicación y la demo, con preguntas típicas |
| [../mail/aws/README.md](../mail/aws/README.md) | Despliegue del correo en EC2 (SSM, SG, user-data) |
| [../ftp/README.md](../ftp/README.md) | FTPS: configuración, despliegue y pruebas |
| [../firma/README.md](../firma/README.md) | Firma y verificación de documentos |

Los diagramas están en Mermaid: GitHub los dibuja solos al abrir `arquitectura.md`.
