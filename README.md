# AI Metadata Cleaner — Windows

**Hapus metadata AI dari gambar di Windows 10/11 — C2PA, Content Credentials, "Made with AI".**

DALL·E, Midjourney, Stable Diffusion, Firefly, dan ChatGPT menyisipkan **C2PA (Content Credentials)** ke setiap gambar yang mereka hasilkan. Saat diunggah ke X, Instagram, Facebook, atau portal yang memeriksa provenance, platform membaca metadata itu dan menampilkan label **"AI generated"**. Tool ini menghapus semua metadata tersebut — **tanpa menyentuh satu piksel pun**.

[![Tests](https://github.com/Kstriabintang/ai-metadata-cleaner-windows/actions/workflows/tests.yml/badge.svg)](https://github.com/Kstriabintang/ai-metadata-cleaner-windows/actions/workflows/tests.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE)

---

## Sebelum & sesudah

![Komparasi: metadata AI sebelum dan sesudah pembersihan](docs/sample-comparison.png)

Piksel **identik**. Yang hilang hanya blok metadata di baliknya.

![Keluaran terminal: tag metadata sebelum vs sesudah](docs/cli-before-after.png)

---

## Cara kerja

```
   1. PILIH               2. BERSIHKAN              3. VERIFIKASI
   ┌──────────┐          ┌──────────────┐          ┌──────────────┐
   │  foto /  │   ───►   │  ExifTool    │   ───►   │   baca ulang │
   │  folder  │          │  -all=       │          │   klasifikasi│
   └──────────┘          └──────────────┘          └──────────────┘
         │                      │                         │
         │                      ▼                         ▼
         │               folder\output\            KRITIS vs residual
         │                                              │
         └─────── berkas asli TIDAK disentuh ◄──────────┘
```

Tiga langkah, dan langkah ketiga itu yang membedakan tool ini dari
`exiftool -all=` biasa: hasilnya **dibaca ulang** dan setiap tag diklasifikasi
sebagai penanda AI kritis atau sisa metadata residual.

---

## Mulai cepat

**Tanpa terminal sama sekali:**

1. Klik dua kali **`windows\install.cmd`** — mengunduh ExifTool 13.68 + verifikasi SHA-256
2. **Drag & drop** foto atau folder ke **`windows\Remove-ImageMetadata.cmd`**
3. Hasil ada di `<folder>\output\` — berkas asli tidak disentuh

![Keluaran Remove-ImageMetadata.ps1](docs/cli-clean.png)

**Lewat terminal:**

```powershell
cd windows
powershell -ExecutionPolicy Bypass -File .\install.ps1 -AddToPath

# bersihkan satu folder
powershell -ExecutionPolicy Bypass -File .\Remove-ImageMetadata.ps1 "C:\Pictures\foto"

# verifikasi bahwa metadata AI benar-benar hilang
powershell -ExecutionPolicy Bypass -File .\Test-ImageMetadata.ps1 "C:\Pictures\foto\output"
```

![Keluaran Test-ImageMetadata.ps1](docs/cli-verify.png)

> Berkas `.cmd` menjalankan PowerShell dengan `-ExecutionPolicy Bypass` **hanya untuk proses itu**. Kebijakan sistem tidak diubah — jadi tidak ada peringatan, tidak perlu admin.

---

## Kenapa bisa dipercaya

- **Verifikasi terpisah.** `Test-ImageMetadata.ps1` membaca ulang hasil dan mengklasifikasi setiap tag: **KRITIS** (penanda AI) vs **residual** (EXIF/XMP/IPTC). Mode `-Strict` menggagalkan bila masih ada residual apa pun.
- **Berkas asli dijamin utuh.** Test otomatis membandingkan SHA-256 sumber sebelum dan sesudah.
- **Checksum ExifTool diverifikasi.** Unduhan dicek terhadap `exiftool.org/checksums.txt`; bila tidak cocok, instalasi berhenti.
- **13 test otomatis**, dijalankan di CI pada PowerShell 5.1 dan 7.
- **Audit per batch.** `manifest.json` + `results.csv` mencatat hash dan jumlah tag setiap berkas.

### Validasi di CI

Setiap push menjalankan: instalasi ExifTool (dengan verifikasi checksum) → 13 test → pengecekan checksum berkas sumber. Bila ada yang gagal, badge merah.

---

## Masalah nyata yang ditemukan dan diperbaiki

Tool pembersih metadata biasa cuma menjalankan `exiftool -all=` dan berharap beres. Empat hal ini membuat versi naive-nya gagal:

| Masalah | Perilaku naive | Yang dilakukan tool ini |
|---|---|---|
| `-overwrite_original -o <file>` | **Menghapus berkas sumber** | `-o` tanpa `-overwrite_original`, plus pengaman target ≠ sumber |
| Nama berkas non-ASCII | Gagal, nama jadi `???` | Argfile UTF-8 (`-@`) + `-charset FileName=utf8` |
| DPI PNG hilang | `-all=` membuang chunk `pHYs`, foto turun ke 96 DPI | Pulihkan `pHYs` 300 DPI → tepat 4×6 cm |
| PowerShell + nama unicode | Berkas terlewat diam-diam | Diverifikasi oleh test suite |

---

## Pemakaian lanjutan

```powershell
# rekursif + backup asli + audit
.\Remove-ImageMetadata.ps1 "C:\Pictures" -Recurse -Backup copy -Manifest -Csv

# pratinjau tanpa menulis apa pun
.\Remove-ImageMetadata.ps1 "C:\Pictures" -DryRun

# pertahankan profil warna (hindari warna bergeser)
.\Remove-ImageMetadata.ps1 "C:\Pictures" -PreserveIcc

# tumpuk beberapa berkas ke satu folder
.\Remove-ImageMetadata.ps1 a.png b.jpg -OutDir .\hasil

# verifikasi ketat
.\Test-ImageMetadata.ps1 .\output -Strict
```

### Opsi penting

| Parameter | Default | Keterangan |
|---|---|---|
| `-Recurse` | off | Telusuri subfolder |
| `-Backup` | `none` | `none` / `copy` / `zip` — salinan asli |
| `-PreserveIcc` | off | Pertahankan profil warna ICC |
| `-PreserveOrientation` | off | Pertahankan tag Orientation |
| `-OutDir` / `-Suffix` | — / `output` | Lokasi keluaran |
| `-DryRun` | off | Pratinjau |
| `-OnOccupied` | `version` | `version` / `overwrite` / `skip` |
| `-IncludeRaw` | off | Ikutkan CR2/NEF/ARW/DNG |
| `-Sidecar` | off | Simpan metadata asli sebagai `.metadata.json` |

### Integrasi Explorer

```powershell
.\Register-ExplorerMenu.ps1          # tambah "Bersihkan metadata AI" ke klik-kanan (14 ekstensi)
.\Register-ExplorerMenu.ps1 -Remove  # cabut
```

### Uninstall

```powershell
.\uninstall.ps1                      # hapus ExifTool + menu (backup dipertahankan)
```

---

## Format yang didukung

**Umum:** PNG · JPG/JPEG · WebP · TIFF · HEIC/HEIF · AVIF · BMP
**RAW (opt-in `-IncludeRaw`):** CR2 · CR3 · NEF · ARW · DNG · ORF · RW2 · RAF · SR2 · PEF · SRW · RWL · KDC · MRW

---

## Struktur

```
ai-metadata-cleaner-windows/
├── windows/
│   ├── install.ps1 / .cmd              # pasang ExifTool + verifikasi SHA-256
│   ├── Remove-ImageMetadata.ps1 / .cmd # inti pembersihan
│   ├── Test-ImageMetadata.ps1 / .cmd   # verifikasi KRITIS vs residual
│   ├── Show-ToolMenu.ps1               # dialog GUI pilih folder
│   ├── Register-ExplorerMenu.ps1       # menu klik-kanan Explorer
│   ├── uninstall.ps1                   # hapus bersih
│   ├── config.json                     # konfigurasi default
│   ├── manifest.json                   # checksum berkas sumber
│   ├── lib/Common.ps1                  # library bersama
│   ├── tests/Run-Tests.ps1             # 13 test otomatis
│   └── tools/exiftool.exe              # ExifTool 13.68 (diunduh saat install)
├── docs/                               # gambar contoh & generatornya
│   ├── Make-Demo.ps1                   # buat gambar sintetis
│   ├── Make-Screenshots.ps1            # render screenshot dari keluaran nyata
│   ├── Make-Comparison.ps1             # komparasi sebelum/sesudah
│   └── *.png
├── .github/workflows/tests.yml         # CI: PowerShell 5.1 + 7
├── LICENSE                             # MIT
└── .gitattributes
```

---

## Membuat ulang gambar dokumentasi

Semua gambar di README dibuat secara programatik — tidak ada foto siapa pun,
tidak ada data pribadi. Hasilnya bisa direproduksi:

```powershell
powershell -ExecutionPolicy Bypass -File docs\Make-Demo.ps1
powershell -ExecutionPolicy Bypass -File docs\Make-Screenshots.ps1
powershell -ExecutionPolicy Bypass -File docs\Make-Comparison.ps1
```

Screenshot dibuat dengan **menjalankan tool sungguhan** lalu merender keluarannya,
sehingga tidak bisa "berbohong" soal perilaku tool.

---

## Catatan penting

- **Piksel tidak berubah.** Hanya blok metadata yang dihapus. Gambar bisa dibuka, dicetak, dan diunggah seperti biasa.
- **`-all=` itu menyeluruh.** Copyright, GPS, dan profil ICC ikut hilang. Pakai `-PreserveIcc` bila warna kritis.
- **Watermark piksel tidak tersentuh.** Ini menghapus metadata, bukan menyembunyikan watermark yang tertanam di dalam piksel (mis. SynthID).
- **Urutan kerja:** AI menghasilkan → bersihkan → langsung unggah. Jangan lewatkan lagi ke tool AI, karena C2PA akan ditulis ulang.
- **Etika.** Menghapus label "Made with AI" berarti menyembunyikan provenance dari audiens. Itu keputusan operator, dan tool ini tidak mengambil sikap atasnya.

---

## Kredit

Terinspirasi dari [ai-metadata-cleaner](https://github.com/leyi-love-music/ai-metadata-cleaner) oleh Evose (macOS, bash). Versi ini adalah port Windows yang ditulis ulang dari nol — tidak ada perintah macOS yang terbawa.

Metadata ditangani oleh [ExifTool](https://exiftool.org) © Phil Harvey (Artistic License / GPL). ExifTool tidak dibundel; diunduh saat instalasi dan diverifikasi SHA-256.

## Lisensi

MIT — lihat [LICENSE](LICENSE). Notice hak cipta proyek asal dipertahankan sesuai syarat MIT.
