#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$SCRIPT_DIR"

CONFIG_FILE="$SCRIPT_DIR/config.env"

SAVED_SERVER_IP="10.5.7.229"
if [ -f "$CONFIG_FILE" ]; then
    source "$CONFIG_FILE"
    SAVED_SERVER_IP="${PXE_SERVER_IP:-$SAVED_SERVER_IP}"
elif [ -f "$SERVER_DIR/.env" ]; then
    source "$SERVER_DIR/.env"
    SAVED_SERVER_IP="${PXE_SERVER_IP:-$SAVED_SERVER_IP}"
fi

DETECTED_IP="$(ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | head -n1 || true)"
DETECTED_IP="${DETECTED_IP:-$SAVED_SERVER_IP}"

echo "=================================================================="
echo "    iPXE Bootloader Creator (Manual IP Prompt) untuk Real PC"
echo "=================================================================="

TARGET_SERVER_IP=""
USB_DEVICE=""
FORCE_UPDATE_ENV=false

while [ $# -gt 0 ]; do
    case "$1" in
        --ip)
            TARGET_SERVER_IP="$2"
            shift 2
            ;;
        --usb)
            USB_DEVICE="$2"
            shift 2
            ;;
        --sync-server)
            FORCE_UPDATE_ENV=true
            shift
            ;;
        --help|-h)
            echo "Penggunaan: ./create_boot2.sh [SERVER_IP] [OPTIONS]"
            echo ""
            echo "Pilihan:"
            echo "  [SERVER_IP]          Alamat IP server PXE (contoh: 10.5.7.125)"
            echo "  --ip <IP>            Sama seperti di atas"
            echo "  --usb <DEVICE>       Tulis langsung ke flashdisk (contoh: /dev/sdb)"
            echo "  --sync-server        Otomatis update PXE_SERVER_IP di server/.env"
            echo ""
            echo "Contoh:"
            echo "  ./create_boot2.sh 10.5.7.125"
            echo "  ./create_boot2.sh 10.5.7.125 --usb /dev/sdb"
            exit 0
            ;;
        *)
            if [ -z "$TARGET_SERVER_IP" ]; then
                TARGET_SERVER_IP="$1"
                shift
            else
                echo "[!] Argumen tidak dikenal: $1"
                exit 1
            fi
            ;;
    esac
done

if [ -z "$TARGET_SERVER_IP" ]; then
    if [ -t 0 ]; then
        echo "IP laptop/server lokal terdeteksi : $DETECTED_IP"
        echo "IP server terakhir yang tersimpan : $SAVED_SERVER_IP"
        echo ""
        read -r -p "Masukkan IP PXE Server [Default: $SAVED_SERVER_IP]: " USER_INPUT
        TARGET_SERVER_IP="${USER_INPUT:-$SAVED_SERVER_IP}"
    else
        TARGET_SERVER_IP="$SAVED_SERVER_IP"
    fi
fi

echo ""
echo "-> PXE Server IP yang digunakan : http://${TARGET_SERVER_IP}"
echo ""

cat << EOF > "$CONFIG_FILE"
# Konfigurasi target PXE Server terakhir
PXE_SERVER_IP="${TARGET_SERVER_IP}"
EOF

if [ -f "$SERVER_DIR/.env" ]; then
    CURRENT_ENV_IP="$(grep -E '^PXE_SERVER_IP=' "$SERVER_DIR/.env" | cut -d= -f2 || true)"
    if [ "$CURRENT_ENV_IP" != "$TARGET_SERVER_IP" ]; then
        SHOULD_SYNC=false
        if [ "$FORCE_UPDATE_ENV" = true ]; then
            SHOULD_SYNC=true
        elif [ -t 0 ]; then
            read -r -p "IP di server/.env ($CURRENT_ENV_IP) berbeda. Update server/.env ke $TARGET_SERVER_IP? (Y/n): " SYNC_ANS
            if [[ "$SYNC_ANS" =~ ^[Yy]?$ ]]; then
                SHOULD_SYNC=true
            fi
        fi

        if [ "$SHOULD_SYNC" = true ]; then
            echo "[*] Memperbarui PXE_SERVER_IP di $SERVER_DIR/.env..."
            sed -i "s|^PXE_SERVER_IP=.*|PXE_SERVER_IP=${TARGET_SERVER_IP}|" "$SERVER_DIR/.env"
            echo "[*] Merestart container PXE server agar mengenali IP baru..."
            (cd "$SERVER_DIR" && (podman-compose up -d || docker compose up -d))
            echo "[✓] Server telah disinkronkan ke IP ${TARGET_SERVER_IP}."
        fi
    fi
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

IPXE_SRC=""
if curl -s -f -I "http://127.0.0.1/tftp/ipxe.efi" >/dev/null 2>&1; then
    IPXE_SRC="http://127.0.0.1/tftp/ipxe.efi"
elif curl -s -f -I "http://${TARGET_SERVER_IP}/tftp/ipxe.efi" >/dev/null 2>&1; then
    IPXE_SRC="http://${TARGET_SERVER_IP}/tftp/ipxe.efi"
fi

if [ -n "$IPXE_SRC" ]; then
    echo "[*] Mengunduh ipxe.efi dari $IPXE_SRC..."
    curl -sSL "$IPXE_SRC" -o "${TMP_DIR}/BOOTX64.EFI"
elif podman ps -q -f name=labtif-pxe-boot >/dev/null 2>&1; then
    echo "[*] Menyalin ipxe.efi langsung dari container labtif-pxe-boot..."
    podman cp labtif-pxe-boot:/srv/tftp/ipxe.efi "${TMP_DIR}/BOOTX64.EFI"
else
    echo "[*] Mengambil ipxe.efi dari image docker carnyc/pxe-boot0r..."
    podman run --rm docker.io/carnyc/pxe-boot0r:latest cat /srv/tftp/ipxe.efi > "${TMP_DIR}/BOOTX64.EFI"
fi

SUBNET_PREFIX="${TARGET_SERVER_IP%.*}"
DEFAULT_CLIENT_IP="${SUBNET_PREFIX}.200"
DEFAULT_GATEWAY="${SUBNET_PREFIX}.1"

cat << EOF > "${TMP_DIR}/autoexec.ipxe"
#!ipxe
set server_ip ${TARGET_SERVER_IP}

:start
menu Pilih Mode Jaringan iPXE
item dhcp    Otomatis (DHCP)
item static  Manual IP (Prompt Static IP)
item shell   Masuk ke iPXE Shell
choose --default static --timeout 5000 mode || goto start
goto \${mode}

:dhcp
echo [info] Mengambil IP via DHCP...
dhcp || goto dhcp_fail
goto boot

:dhcp_fail
echo [error] DHCP gagal!
prompt Tekan tombol apa saja untuk kembali ke menu...
goto start

:static
ifclose
set net0/ip ${DEFAULT_CLIENT_IP}
set net0/netmask 255.255.255.0
set net0/gateway ${DEFAULT_GATEWAY}

echo
echo === Konfigurasi IP Manual (Tekan Enter untuk pakai default) ===
echo -n IP Client [default \${net0/ip}]: 
read net0/ip
echo -n Netmask   [default \${net0/netmask}]: 
read net0/netmask
echo -n Gateway   [default \${net0/gateway}]: 
read net0/gateway
echo -n IP Server [default \${server_ip}]: 
read server_ip

ifopen net0 || goto static_fail
goto boot

:static_fail
echo [error] Gagal membuka interface net0!
prompt Tekan tombol apa saja untuk kembali ke menu...
goto start

:boot
echo
echo [info] IP: \${net0/ip} | Netmask: \${net0/netmask} | Gateway: \${net0/gateway}
echo [info] Menghubungi http://\${server_ip}/tftp/menu.ipxe ...
chain http://\${server_ip}/tftp/menu.ipxe || goto chain_fail

:chain_fail
echo [error] Gagal menghubungi server PXE!
prompt Tekan tombol apa saja untuk kembali ke menu...
goto start

:shell
shell
EOF

USB_ROOT_DIR="$SCRIPT_DIR/usb_root"
rm -rf "$USB_ROOT_DIR"
mkdir -p "$USB_ROOT_DIR/EFI/BOOT"
cp "${TMP_DIR}/BOOTX64.EFI" "$USB_ROOT_DIR/EFI/BOOT/BOOTX64.EFI"
cp "${TMP_DIR}/autoexec.ipxe" "$USB_ROOT_DIR/autoexec.ipxe"

ISO_OUTPUT="$SCRIPT_DIR/ipxe_boot.iso"
echo "[*] Membuat $ISO_OUTPUT (UEFI Bootable ISO)..."

dd if=/dev/zero of="${TMP_DIR}/efiboot.img" bs=1M count=3 status=none
mkfs.vfat "${TMP_DIR}/efiboot.img" >/dev/null
mmd -i "${TMP_DIR}/efiboot.img" ::EFI
mmd -i "${TMP_DIR}/efiboot.img" ::EFI/BOOT
mcopy -i "${TMP_DIR}/efiboot.img" "${TMP_DIR}/BOOTX64.EFI" ::EFI/BOOT/BOOTX64.EFI
mcopy -i "${TMP_DIR}/efiboot.img" "${TMP_DIR}/autoexec.ipxe" ::autoexec.ipxe

xorriso -as mkisofs -o "$ISO_OUTPUT" \
  -V "IPXE_BOOT" \
  -e efiboot.img -no-emul-boot \
  -graft-points \
  /efiboot.img="${TMP_DIR}/efiboot.img" \
  /EFI/BOOT/BOOTX64.EFI="${TMP_DIR}/BOOTX64.EFI" \
  /autoexec.ipxe="${TMP_DIR}/autoexec.ipxe" 2>/dev/null

echo "=================================================================="
echo " [✓] BERHASIL DIBUAT UNTUK TARGET PXE SERVER: ${TARGET_SERVER_IP}"
echo "=================================================================="
echo "Dua pilihan mudah untuk boot Real PC:"
echo ""
echo "Cara 1: Copy-Paste ke Flashdisk FAT32 (Paling Praktis, Tanpa Format)"
echo "   Colokkan flashdisk biasa (format FAT32), lalu salin isi folder:"
echo "   $USB_ROOT_DIR/"
echo "   (Berisi file: autoexec.ipxe dan folder EFI/BOOT/BOOTX64.EFI)"
echo ""
echo "Cara 2: Flash file ISO ke Flashdisk (Ventoy / Rufus / Balena / dd)"
echo "   Gunakan file: $ISO_OUTPUT"
if [ -n "$USB_DEVICE" ]; then
    echo ""
    echo "[!] Menulis langsung ke perangkat: $USB_DEVICE..."
    read -r -p "YAKIN ingin menimpa data di $USB_DEVICE? (ketik YES): " CONFIRM
    if [ "$CONFIRM" = "YES" ]; then
        sudo dd if="$ISO_OUTPUT" of="$USB_DEVICE" bs=4M status=progress conv=fsync
        echo "[✓] Selesai di-flash ke $USB_DEVICE!"
    else
        echo "Batal menulis ke flashdisk."
    fi
else
    echo "   Untuk flash langsung via terminal: sudo dd if=$ISO_OUTPUT of=/dev/sdX bs=4M status=progress"
fi
echo "=================================================================="
