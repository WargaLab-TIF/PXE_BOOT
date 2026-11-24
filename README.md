# PXE Boot OS (HTTP Mode)

Solusi instalasi Windows 11 melalui jaringan lokal menggunakan protokol HTTP dan iPXE.

---

#### Cara Kerja

1. **Server**: Menjalankan kontainer `pxe-boot0r` yang menyajikan file instalasi, BCD, `boot.wim`, dan ISO Windows 11 melalui HTTP (port 80).
2. **Klien (PC Paling?)**: Komputer target di-boot menggunakan media iPXE (flashdisk/ISO). iPXE memperoleh IP standar dari router lab via DHCP, lalu langsung memuat menu instalasi dari server melalui HTTP.

#### PERCOBAAN

3. **Klien (QEMU)**: Mesin virtual di-boot menggunakan ISO iPXE mandiri dengan konfigurasi jaringan terisolasi untuk simulasi lokal.

[BACAAN LEBIH LANJUT](INSTALL.md) << BACA WAJIB!

---

## Pengujian Lokal Menggunakan QEMU

Pengujian lokal mensimulasikan proses boot jaringan menggunakan firmware UEFI (OVMF), kartu jaringan Intel e1000e, dan controller disk SATA AHCI.

Jalankan perintah berikut:

```bash
./qemu/qemu.sh
# atau
./qemu.sh
```

Untuk pengujian tanpa antarmuka grafis (headless VNC pada port 5901):

```bash
./qemu/qemu.sh --headless
```

> [!WARNING]
> Jika installer Windows 11 memunculkan pesan "This PC can't run Windows 11" akibat pemeriksaan TPM atau Secure Boot pada lingkungan virtual:
>
> 1. Tekan `Shift + F10` untuk membuka Command Prompt.
> 2. Jalankan perintah registri berikut:
>    ```cmd
>    reg add HKLM\SYSTEM\Setup\LabConfig /v BypassTPMCheck /t REG_DWORD /d 1
>    reg add HKLM\SYSTEM\Setup\LabConfig /v BypassSecureBootCheck /t REG_DWORD /d 1
>    ```
> 3. Tutup Command Prompt (`exit`), klik tombol kembali di pojok kiri atas installer, lalu lanjutkan instalasi.

---

## Deployment ke Komputer Fisik (Lab Komputer)

Komputer target di jaringan lab menggunakan IP dari router lab (misal `192.5.7.xxx`) dan menghubungi server PXE pada IP yang ditentukan.

### 1. Buat Bootloader

Jalankan generator bootloader dengan menentukan IP server PXE Anda:

```bash
cd pc/
./create_boot.sh 192.5.7.229
```

Gunakan flag `--sync-server` jika ingin sekaligus memperbarui file `.env` pada server dan memuat ulang kontainer:

```bash
./create_boot.sh 192.5.7.229 --sync-server
```

### 2. Pemasangan ke Flashdisk

Pilih salah satu metode berikut:

#### Opsi A: Salin Langsung ke Flashdisk FAT32 (Direkomendasikan)

Buka flashdisk berformat FAT32, lalu salin seluruh isi folder `pc/usb_root/` ke direktori utama flashdisk:

```text
Flashdisk:/
├── autoexec.ipxe
└── EFI/
    └── BOOT/
        └── BOOTX64.EFI
```

#### Opsi B: Tulis File ISO

Gunakan file `pc/ipxe_boot.iso` dengan perangkat lunak seperti Rufus, Ventoy, atau perintah `dd`:

```bash
sudo dd if=pc/ipxe_boot.iso of=/dev/sdX bs=4M status=progress
```

> [!WARNING]
> Pastikan nama device target (misal `/dev/sdX`) sudah benar sebelum menjalankan perintah `dd`. Kesalahan penentuan target dapat menyebabkan hilangnya data pada partisi sistem.

---

## Troubleshooting

- **iPXE gagal menghubungi server (`Connection timed out`):**
  Periksa firewall pada laptop/komputer server. Pastikan port 80 TCP terbuka dan dapat menerima koneksi masuk dari jaringan LAN lab.
- **Port 69 UDP permission denied pada container:**
  Kontainer telah dilengkapi `entrypoint-wrapper.sh` agar tetap berjalan pada mode HTTP (port 80) saat dijalankan di lingkungan rootless tanpa hak akses privileged.
- **Komputer lab tidak memuat menu setelah DHCP:**
  Pastikan kabel LAN komputer target terhubung pada switch yang sama dan IP target server di file `autoexec.ipxe` sudah sesuai dengan IP laptop server saat ini.
