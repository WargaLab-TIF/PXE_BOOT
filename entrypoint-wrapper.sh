#!/usr/bin/env bash
set -e

python3 -c '
# 1. Patch /entrypoint.sh agar tetap berjalan di rootless mode jika dnsmasq gagal bind port 69/67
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

with open("/tmp/entrypoint-run.sh", "w") as f:
    f.write(s)

# 2. Patch /opt/pxe-boot0r/scripts/scan_isos.py agar mendukung install.esd & install.swm (Win10/11 Lite)
scan_path = "/opt/pxe-boot0r/scripts/scan_isos.py"
with open(scan_path) as f:
    sc = f.read()

http_old = "\"if exist E:\\\\sources\\\\install.wim goto run\\r\\n\""
http_new = (
    "\"if exist E:\\\\sources\\\\install.wim goto run\\r\\n\"\n"
    "        \"if exist E:\\\\sources\\\\install.esd goto run\\r\\n\"\n"
    "        \"if exist E:\\\\sources\\\\install.swm goto run\\r\\n\""
)
if http_old in sc:
    sc = sc.replace(http_old, http_new)

smb_old = "\"if exist Z:\\\\sources\\\\install.wim goto run\\r\\n\""
smb_new = (
    "\"if exist Z:\\\\sources\\\\install.wim goto run\\r\\n\"\n"
    "        \"if exist Z:\\\\sources\\\\install.esd goto run\\r\\n\"\n"
    "        \"if exist Z:\\\\sources\\\\install.swm goto run\\r\\n\""
)
if smb_old in sc:
    sc = sc.replace(smb_old, smb_new)

# Ubah marker_value agar boot.wim yang sudah terlanjur diekstrak otomatis di-patch ulang
marker_old = "marker_value = f\"{win_mode}|{autoinstall_url or \x27\x27}\""
marker_new = "marker_value = f\"{win_mode}|{autoinstall_url or \x27\x27}|esd\""
if marker_old in sc:
    sc = sc.replace(marker_old, marker_new)

with open(scan_path, "w") as f:
    f.write(sc)
'

exec /bin/bash /tmp/entrypoint-run.sh
