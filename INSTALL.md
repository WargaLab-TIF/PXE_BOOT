***

## Persiapan Server

### 1. Letakkan ISO Windows 11

Pastikan file ISO Windows 11 berada di direktori `isos/`:

```bash
ls -lh isos/win11.iso
```

### 2. Konfigurasi Environment

Salin template konfigurasi jika file `.env` belum ada:

```bash
cp .env.example .env
```

Atur variabel di dalam file `.env`:

```env
DHCP_MODE=off
PXE_SERVER_IP=192.5.7.229
```

> [!NOTE]
> Nilai `PXE_SERVER_IP` harus berupa alamat IP lokal laptop/komputer server yang dapat diakses oleh komputer target dalam satu jaringan lokal.

### 3. Jalankan Server

Jalankan server menggunakan Podman atau Docker Compose:

```bash
podman-compose up -d
# atau
docker compose up -d
```

Verifikasi endpoint server dapat diakses:

```bash
curl -I http://127.0.0.1/tftp/menu.ipxe
```
