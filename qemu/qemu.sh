#!/usr/bin/env bash
# ==============================================================================
# server/qemu/qemu.sh — QEMU Tester Windows 11 PXE Boot (Tanpa DHCP)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$SCRIPT_DIR"

# Baca konfigurasi dari .env jika ada
if [ -f "$SERVER_DIR/.env" ]; then
    # shellcheck disable=SC1091
    source "$SERVER_DIR/.env"
fi

SERVER_IP="${PXE_SERVER_IP:-192.168.122.1}"
RAM="${QEMU_RAM:-4G}"
CPUS="${QEMU_CPUS:-4}"
DISK_IMG="win11_disk.qcow2"
DISK_SIZE="64G"
BOOT_ISO="ipxe_boot.iso"

OVMF_CODE="/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS_ORIG="/usr/share/edk2/x64/OVMF_VARS.4m.fd"
OVMF_VARS="OVMF_VARS_win11.fd"

echo "=================================================================="
echo "    QEMU Windows 11 Network/PXE Boot Tester (Folder: server/qemu)"
echo "=================================================================="
echo "Server IP  : $SERVER_IP"
echo "RAM / CPU  : $RAM / $CPUS Core"
echo "VM Disk    : $SCRIPT_DIR/$DISK_IMG"
echo "=================================================================="

# 1. Pastikan server pxe-boot0r aktif
if ! curl -s -f -I "http://${SERVER_IP}/tftp/menu.ipxe" >/dev/null 2>&1; then
    echo "[!] Server PXE di http://${SERVER_IP}/tftp/menu.ipxe belum merespons."
    echo "[*] Mencoba menyalakan container di server/..."
    (cd "$SERVER_DIR" && (podman-compose up -d || docker compose up -d))
    echo "[*] Menunggu server siap..."
    for i in {1..15}; do
        if curl -s -f -I "http://${SERVER_IP}/tftp/menu.ipxe" >/dev/null 2>&1; then
            echo "[✓] Server PXE siap!"
            break
        fi
        sleep 1
    done
fi

if ! curl -s -f -I "http://${SERVER_IP}/tftp/menu.ipxe" >/dev/null 2>&1; then
    echo "[ERROR] Server PXE tetap tidak dapat dihubungi di http://${SERVER_IP}/."
    echo "Pastikan podman/docker compose di folder server/ berjalan."
    exit 1
fi

# 2. Buat iPXE Boot ISO untuk QEMU jika belum ada
if [ ! -f "$BOOT_ISO" ]; then
    echo "[*] Membuat $BOOT_ISO bootable UEFI..."
    TMP_DIR="$(mktemp -d)"

    mkdir -p "${TMP_DIR}/EFI/BOOT"
    echo "[*] Mengunduh ipxe.efi dari http://${SERVER_IP}/tftp/ipxe.efi..."
    curl -sSL "http://${SERVER_IP}/tftp/ipxe.efi" -o "${TMP_DIR}/EFI/BOOT/BOOTX64.EFI"

    cat << EOF > "${TMP_DIR}/autoexec.ipxe"
#!ipxe
ifopen net0
set net0/ip 10.0.2.15
set net0/netmask 255.255.255.0
set net0/gateway 10.0.2.2
echo [info] Loading http://${SERVER_IP}/tftp/menu.ipxe ...
chain http://${SERVER_IP}/tftp/menu.ipxe || shell
EOF

    dd if=/dev/zero of="${TMP_DIR}/efiboot.img" bs=1M count=3 status=none
    mkfs.vfat "${TMP_DIR}/efiboot.img" >/dev/null
    mmd -i "${TMP_DIR}/efiboot.img" ::EFI
    mmd -i "${TMP_DIR}/efiboot.img" ::EFI/BOOT
    mcopy -i "${TMP_DIR}/efiboot.img" "${TMP_DIR}/EFI/BOOT/BOOTX64.EFI" ::EFI/BOOT/BOOTX64.EFI
    mcopy -i "${TMP_DIR}/efiboot.img" "${TMP_DIR}/autoexec.ipxe" ::autoexec.ipxe

    xorriso -as mkisofs -o "$BOOT_ISO" \
      -V "IPXE_BOOT" \
      -e efiboot.img -no-emul-boot \
      -graft-points \
      /efiboot.img="${TMP_DIR}/efiboot.img" \
      /EFI/BOOT/BOOTX64.EFI="${TMP_DIR}/EFI/BOOT/BOOTX64.EFI" \
      /autoexec.ipxe="${TMP_DIR}/autoexec.ipxe" 2>/dev/null

    rm -rf "$TMP_DIR"
    echo "[✓] Boot image $BOOT_ISO berhasil dibuat!"
fi

# 3. Persiapkan UEFI NVRAM Vars
if [ ! -f "$OVMF_VARS" ]; then
    echo "[*] Menyiapkan NVRAM UEFI ($OVMF_VARS)..."
    cp "$OVMF_VARS_ORIG" "$OVMF_VARS"
fi

# 4. Buat virtual hard disk jika belum ada
if [ ! -f "$DISK_IMG" ]; then
    echo "[*] Membuat virtual disk target Windows 11 ($DISK_SIZE)..."
    qemu-img create -f qcow2 "$DISK_IMG" "$DISK_SIZE"
fi

# 5. Konfigurasi display
DISPLAY_OPTS=("-vga" "virtio" "-display" "default,show-cursor=on")
if [ "${1:-}" = "--headless" ] || [ -z "${DISPLAY:-${WAYLAND_DISPLAY:-}}" ]; then
    echo "[i] Mode headless terdeteksi (tidak ada DISPLAY aktif). Menggunakan VNC di :1 (port 5901)..."
    DISPLAY_OPTS=("-vga" "virtio" "-vnc" "127.0.0.1:1")
fi

echo "[*] Menjalankan QEMU..."
echo "------------------------------------------------------------------"
echo "TIPS INSTALASI WINDOWS 11:"
echo "Jika muncul 'This PC can't run Windows 11' saat setup:"
echo "1. Tekan Shift + F10 untuk membuka Command Prompt."
echo "2. Ketik 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassTPMCheck /t REG_DWORD /d 1'"
echo "3. Ketik 'reg add HKLM\\SYSTEM\\Setup\\LabConfig /v BypassSecureBootCheck /t REG_DWORD /d 1'"
echo "4. Tutup CMD lalu klik tombol Back dan Next lagi."
echo "------------------------------------------------------------------"

exec qemu-system-x86_64 \
    -name "Windows-11-PXE-Test" \
    -machine q35 -accel kvm \
    -cpu host \
    -smp "$CPUS" \
    -m "$RAM" \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
    -drive if=pflash,format=raw,file="$OVMF_VARS" \
    -cdrom "$BOOT_ISO" \
    -drive file="$DISK_IMG",format=qcow2,if=none,id=targetdisk \
    -device ide-hd,bus=ide.0,drive=targetdisk \
    -netdev user,id=net0 \
    -device e1000e,netdev=net0 \
    -boot d \
    "${DISPLAY_OPTS[@]}" \
    -usb -device usb-tablet
