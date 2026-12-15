# FTPS de AlmiTel: vsftpd con TLS obligatorio y usuarios enjaulados
FROM ubuntu:24.04
# Los usuarios FTP no tienen shell (nologin); PAM exige que esa "shell" esté en /etc/shells
RUN apt-get update \
 && apt-get install -y --no-install-recommends vsftpd \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /var/run/vsftpd/empty /etc/vsftpd/certs /home/ftp \
 && echo /usr/sbin/nologin >> /etc/shells
COPY vsftpd.conf /etc/vsftpd/vsftpd.conf
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 21 21100-21110
ENTRYPOINT ["/entrypoint.sh"]
