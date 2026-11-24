# QEMU Tester Windows 11 PXE Boot (Tanpa DHCP)

Folder ini berisi lingkungan uji coba lokal menggunakan emulator QEMU.

---

### Berkas di Folder Ini
- `qemu.sh` : Skrip utama untuk menjalankan emulator QEMU.
- `ipxe_boot.iso` : Image boot UEFI iPXE mandiri untuk VM QEMU.
- `win11_disk.qcow2` : Virtual disk target instalasi Windows 11 (64 GB).
- `OVMF_VARS_win11.fd` : NVRAM UEFI khusus untuk VM pengujian.

---

### Cara Menjalankan Tester

```bash
./qemu.sh
```

Atau jika ingin menjalankan dalam mode headless (VNC port 5901):
```bash
./qemu.sh --headless
```

---

### Tips Instalasi Windows 11 di QEMU
Jika muncul tampilan *"This PC can't run Windows 11"*:
1. Tekan tombol **`Shift + F10`** di dalam jendela VM.
2. Ketik di Command Prompt:
   ```cmd
   reg add HKLM\SYSTEM\Setup\LabConfig /v BypassTPMCheck /t REG_DWORD /d 1
   reg add HKLM\SYSTEM\Setup\LabConfig /v BypassSecureBootCheck /t REG_DWORD /d 1
   ```
3. Tutup CMD (`exit`), klik tombol **Back** di pojok kiri atas jendela installer, lalu klik **Next** lagi.
