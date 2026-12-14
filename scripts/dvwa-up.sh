#!/bin/sh
# Bring DVWA up reliably on Kali.
# The kaakaww/dvwa-docker image is one-shot: its entrypoint deletes its DB seed
# file after the first run, so `docker start` fails forever after. So recreate it.
# Publishes port 80 and bind-mounts the Apache log to /opt/dvwa-logs, which the
# Wazuh agent reads as a log source.
set -e
LOGDIR=/opt/dvwa-logs
mkdir -p "$LOGDIR"
docker rm -f dvwa 2>/dev/null || true
docker run -d --name dvwa -p 80:80 -v "$LOGDIR":/var/log/apache2 kaakaww/dvwa-docker >/dev/null
echo "waiting for DVWA..."
i=0
while [ $i -lt 30 ]; do
  [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://localhost/login.php)" = "200" ] && { echo "DVWA up on http://localhost"; exit 0; }
  i=$((i+1)); sleep 3
done
echo "DVWA did not come up in time" >&2; exit 1
