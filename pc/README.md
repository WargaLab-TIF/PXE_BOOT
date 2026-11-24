# Panduan Bootloader iPXE untuk Real PC (Komputer Fisik / Lab)

### Cara Kerja di Jaringan Lab

1. Komputer fisik di lab mengambil alamat IP secara otomatis dari router lab via DHCP (biasanya `10.5.7.xxx`).
2. Bootloader iPXE yang dibuat oleh skrip ini akan langsung menghubungi server PXE (laptop Anda) pada IP yang ditentukan (misalnya `http://10.5.7.229/tftp/menu.ipxe`).
3. Komputer lab akan menampilkan menu **OC LAB INSTALLER** dan langsung mendownload Windows 11 melalui HTTP.

---

### Cara Membuat Bootloader

Cukup jalankan perintah berikut di folder ini:

```bash
# Ganti dengan IP laptop/server PXE Anda saat ini:
./create_boot.sh 10.5.7.229
```

Skrip akan secara otomatis:

1. Menyimpan IP server PXE.
2. Menanyakan apakah ingin menyinkronkan IP ke `server/.env`.
3. Menghasilkan 2 output siap pakai:

#### 1. Folder `usb_root/` (Paling Praktis Tanpa Format Flashdisk)

Jika Anda sudah punya flashdisk dengan format FAT32:

- Buka flashdisk tersebut.
- Salin seluruh isi dari folder `usb_root/` ke dalam direktori utama (root) flashdisk:
  ```text
  Flashdisk:/
  ├── EFI/
  │   └── BOOT/
  │       └── BOOTX64.EFI
  └── autoexec.ipxe
  ```

#### 2. File `ipxe_boot.iso`

File ISO hybrid UEFI standar:

- Bisa di-burn menggunakan Rufus, Ventoy, BalenaEtcher, atau perintah `dd`:
  ```bash
  sudo dd if=ipxe_boot.iso of=/dev/sdX bs=4M status=progress
  ```

---

### Mengubah IP Server di Lain Waktu

Jika suatu saat IP laptop/server PXE berubah (misal menjadi `10.5.7.150`), cukup jalankan ulang:

```bash
./create_boot.sh 10.5.7.150 --sync-server
```

Opsi `--sync-server` akan otomatis memperbarui file `.env` di server dan merestart container PXE agar siap melayani IP baru.
