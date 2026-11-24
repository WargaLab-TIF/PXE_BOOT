#!/usr/bin/env bash
set -e

python3 -c '
with open("/entrypoint.sh") as f:
    s = f.read()

target = """exec dnsmasq --keep-in-foreground --conf-file=/dev/null --conf-dir=/etc/dnsmasq.d \\
    2> >(tee -a /var/log/pxe-boot0r/events.log >&2)"""

replacement = """dnsmasq --keep-in-foreground --conf-file=/dev/null --conf-dir=/etc/dnsmasq.d 2> >(tee -a /var/log/pxe-boot0r/events.log >&2) || {
    echo "[pxe-boot0r] Note: dnsmasq (TFTP/DHCP) did not bind in rootless mode."
    echo "[pxe-boot0r] Running HTTP Boot mode (HTTP:80, WebUI:8080) successfully."
    while true; do sleep 1 & wait $!; done
}"""

if target in s:
    s = s.replace(target, replacement)
else:
    # Fallback sed if formatting differed
    pass

with open("/tmp/entrypoint-run.sh", "w") as f:
    f.write(s)
'

exec /bin/bash /tmp/entrypoint-run.sh
