#!/bin/bash
# tb_linux.sh · Día 9 · Configura Thunderbird de Linux (WSL2) sin usar el menú:
#   1) Importa la CA AlmiTel con una política de empresa (policies.json).
#   2) Crea las cuentas director1 y director2 (IMAP 993 SSL/TLS, SMTP 587 STARTTLS).
# Las contraseñas NO van aquí: Thunderbird las pide la primera vez que conecta.
set -e
DOM=zerofayos.internal
HOST=mail.$DOM
CA=/usr/local/share/ca-certificates/almitel.crt
TB=/opt/thunderbird

echo "== 1/4 Comprobaciones"
[ -f "$CA" ] || { echo "ERROR: falta $CA (la CA en el almacén de Linux)"; exit 1; }
[ -x "$TB/thunderbird" ] || { echo "ERROR: no está $TB/thunderbird"; exit 1; }
getent hosts $HOST || echo "AVISO: $HOST no resuelve (¿Tailscale conectado? El DNS de zerofayos.internal es el Bind9 10.0.2.20)"

echo "== 2/4 Cerrar Thunderbird (tiene que estar cerrado para leer la config)"
pkill -f "$TB/thunderbird" 2>/dev/null && sleep 3 || true

echo "== 3/4 Política: instalar la CA en Thunderbird (pide la contraseña de sudo)"
sudo mkdir -p $TB/distribution
echo '{"policies":{"Certificates":{"Install":["'$CA'"]}}}' | sudo tee $TB/distribution/policies.json
# Thunderbird lee distribution/policies.json al arrancar y mete la CA en su
# propio almacén (NSS) con confianza para web y correo. Es lo mismo que
# Ajustes > Privacidad y seguridad > Gestionar certificados > Autoridades > Importar.

echo "== 4/4 Cuentas director1 y director2"
PERFIL=$(ls -d ~/.thunderbird/*.default* ~/.config/thunderbird/*.default* 2>/dev/null | head -1)
if [ -z "$PERFIL" ]; then
  echo "No hay perfil todavía: abro Thunderbird 15 s para que lo cree..."
  $TB/thunderbird >/dev/null 2>&1 &
  sleep 15; pkill -f "$TB/thunderbird" || true; sleep 3
  PERFIL=$(ls -d ~/.thunderbird/*.default* ~/.config/thunderbird/*.default* 2>/dev/null | head -1)
fi
[ -n "$PERFIL" ] || { echo "ERROR: no encuentro el perfil de Thunderbird"; exit 1; }
echo "Perfil: $PERFIL"
cp "$PERFIL/prefs.js" "$PERFIL/prefs.js.antes_dia9" 2>/dev/null || true

# Thunderbird guarda las cuentas como preferencias en prefs.js.
# Una cuenta = account (une) + server (IMAP entrante) + identity (dirección) + smtpserver (saliente).
# socketType 3 = SSL/TLS desde el primer byte (993) · try_ssl 2 = STARTTLS (587)
# authMethod 3 = contraseña normal (va dentro del TLS, nunca en claro).
{
echo ''
echo '// ---- Día 9: cuentas AlmiTel añadidas por tb_linux.sh ----'
echo 'user_pref("mail.accountmanager.accounts", "account91,account92");'
echo 'user_pref("mail.accountmanager.defaultaccount", "account91");'
echo 'user_pref("mail.smtpservers", "smtp91,smtp92");'
for n in 1 2; do
  U=director$n
  echo "user_pref(\"mail.account.account9$n.server\", \"server9$n\");"
  echo "user_pref(\"mail.account.account9$n.identities\", \"id9$n\");"
  echo "user_pref(\"mail.server.server9$n.type\", \"imap\");"
  echo "user_pref(\"mail.server.server9$n.hostname\", \"$HOST\");"
  echo "user_pref(\"mail.server.server9$n.port\", 993);"
  echo "user_pref(\"mail.server.server9$n.socketType\", 3);"
  echo "user_pref(\"mail.server.server9$n.authMethod\", 3);"
  echo "user_pref(\"mail.server.server9$n.userName\", \"$U@$DOM\");"
  echo "user_pref(\"mail.server.server9$n.name\", \"$U@$DOM\");"
  echo "user_pref(\"mail.server.server9$n.login_at_startup\", true);"
  echo "user_pref(\"mail.identity.id9$n.fullName\", \"Director $n\");"
  echo "user_pref(\"mail.identity.id9$n.useremail\", \"$U@$DOM\");"
  echo "user_pref(\"mail.identity.id9$n.smtpServer\", \"smtp9$n\");"
  echo "user_pref(\"mail.identity.id9$n.valid\", true);"
  echo "user_pref(\"mail.smtpserver.smtp9$n.hostname\", \"$HOST\");"
  echo "user_pref(\"mail.smtpserver.smtp9$n.port\", 587);"
  echo "user_pref(\"mail.smtpserver.smtp9$n.try_ssl\", 2);"
  echo "user_pref(\"mail.smtpserver.smtp9$n.authMethod\", 3);"
  echo "user_pref(\"mail.smtpserver.smtp9$n.username\", \"$U@$DOM\");"
  echo "user_pref(\"mail.smtpserver.smtp9$n.description\", \"SMTP $U\");"
done
} >> "$PERFIL/prefs.js"
# Un SMTP por cuenta: docker-mailserver tiene SPOOF_PROTECTION (solo dejas
# enviar como la dirección con la que te autenticas), igual que en Windows.

echo ""
echo "LISTO. Abre Thunderbird:  $TB/thunderbird &"
echo "Al conectar te pedirá la contraseña de cada director (CONTRASENAS.txt)."
