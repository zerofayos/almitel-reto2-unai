# Firma digital de documentos (día 7)

Requisito: certificados S/MIME de los directores (`../ca/crear_smime.sh`, día 6).

```bash
# El director 1 firma (pide la contraseña de su clave)
./firmar.sh acta.pdf 1            # -> acta.pdf.p7s  (firma separada CMS/PKCS#7)
# Se envían acta.pdf + acta.pdf.p7s por correo (firmado S/MIME desde Thunderbird)

# El que lo recibe verifica con la CA de la empresa
./verificar.sh acta.pdf           # FIRMA VÁLIDA
# Prueba negativa: cambiar un byte del documento y verificar otra vez -> FIRMA NO VÁLIDA
```

| La firma garantiza | La firma NO garantiza |
|---|---|
| Integridad: el documento no ha cambiado ni un byte | Confidencialidad: cualquiera puede leer el documento |
| Autoría: lo firmó la clave privada de ese director | Que el contenido sea verdad |
| No repudio: el director no puede negar que lo firmó | |

Cómo funciona: se calcula el hash SHA-256 del documento y se cifra con la **clave privada** del
director; eso es la firma. Quien verifica descifra la firma con la **clave pública** (va en el
certificado dentro del .p7s), recalcula el hash y los compara. Si coinciden y el certificado lo
emitió nuestra CA (`ca.crt`), la firma es válida.
