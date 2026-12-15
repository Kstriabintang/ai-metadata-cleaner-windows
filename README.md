# AI Metadata Cleaner — Windows

**Hapus metadata AI dari gambar di Windows 10/11 — C2PA, Content Credentials, "Made with AI".**

DALL·E, Midjourney, Stable Diffusion, Firefly, dan ChatGPT menyisipkan **C2PA (Content Credentials)** ke setiap gambar yang mereka hasilkan. Saat diunggah ke X, Instagram, Facebook, atau portal yang memeriksa provenance, platform membaca metadata itu dan menampilkan label **"AI generated"**. Tool ini menghapus semua metadata tersebut — **tanpa menyentuh satu piksel pun**. Gambar tetap identik secara visual; yang hilang hanya blok metadata.

Ditulis ulang dari nol dalam **PowerShell 5.1** (bawaan Windows). Tanpa Python, tanpa Node, tanpa dependensi tambahan.

[![Tests](https://github.com/Kstriabintang/ai-metadata-cleaner-windows/actions/workflows/tests.yml/badge.svg)](https://github.com/Kstriabintang/ai-metadata-cleaner-windows/actions/workflows/tests.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6)

---

## Hasil nyata

Foto potret 1024×1536 dari ChatGPT (`gpt-image`), sebelum dan sesudah:

| | Sebelum | Sesudah |
|---|---|---|
| Penanda provenance | **21 tag kritis** | **0** |
| Total metadata | **76 tag** | **19 tag** (hanya struktural PNG) |
| `Actions Software Agent` | `ChatGPT` | — |
| `Digital Source Type` | `trainedAlgorithmicMedia` | — |
| `Claim Generator` | `OpenAI Media Service API` | — |
| Ukuran berkas | 1.608.152 B | 1.586.259 B |
| Piksel | 1024×1536 | 1024×1536 (**tidak berubah**) |

```
Sebelum:  [JUMBF] JUMDLabel     : c2pa
          [CBOR]  ActionsSoftwareAgentName : ChatGPT
          [CBOR]  ActionsDigitalSourceType : .../trainedAlgorithmicMedia
          [CBOR]  Claim_Generator_InfoName : OpenAI Media Service API

Sesudah:  [PNG] ImageWidth  : 1024
          [PNG] ImageHeight : 1536
          [PNG] BitDepth    : 8
          [PNG] ColorType   : RGB
```

---

## Mulai cepat

**Tanpa terminal sama sekali:**

1. Klik dua kali **`windows\install.cmd`** — mengunduh ExifTool 13.68 + verifikasi SHA-256
2. **Drag & drop** foto atau folder ke **`windows\Remove-ImageMetadata.cmd`**
3. Hasil ada di `<folder>\output\` — berkas asli tidak disentuh

**Lewat terminal:**

```powershell
cd windows
powershell -ExecutionPolicy Bypass -File .\install.ps1 -AddToPath

# bersihkan satu folder
powershell -ExecutionPolicy Bypass -File .\Remove-ImageMetadata.ps1 "C:\Pictures\foto"

# verifikasi bahwa metadata AI benar-benar hilang
powershell -ExecutionPolicy Bypass -File .\Test-ImageMetadata.ps1 "C:\Pictures\foto\output"
```

> Berkas `.cmd` menjalankan PowerShell dengan `-ExecutionPolicy Bypass` **hanya untuk proses itu**. Kebijakan sistem tidak diubah — jadi tidak ada peringatan, tidak perlu admin.

---

## Kenapa bisa dipercaya

Tool pembersih metadata biasa cuma menjalankan `exiftool -all=` dan berharap beres. Ini yang membedakan:

- **Verifikasi terpisah.** `Test-ImageMetadata.ps1` membaca ulang hasil dan mengklasifikasi setiap tag: **KRITIS** (penanda AI) vs **residual** (EXIF/XMP/IPTC). Mode `-Strict` menggagalkan bila masih ada residual apa pun.
- **Berkas asli dijamin utuh.** Test otomatis membandingkan SHA-256 sumber sebelum dan sesudah.
- **Checksum ExifTool diverifikasi.** Unduhan dicek terhadap `exiftool.org/checksums.txt`; bila tidak cocok, instalasi berhenti.
- **13 test otomatis**, dijalankan di CI pada PowerShell 5.1 dan 7.
- **Audit per batch.** `manifest.json` + `results.csv` mencatat hash dan jumlah tag setiap berkas.

### Validasi di CI

Setiap push menjalankan: instalasi ExifTool (dengan verifikasi checksum) → 13 test → pengecekan checksum berkas sumber. Bila ada yang gagal, badge merah.

---

## Kualitas penanganan

Empat masalah nyata yang ditemukan dan diperbaiki saat membangun ini — karena versi naive-nya gagal:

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
│   ├── install.ps1 / .cmd            # pasang ExifTool + verifikasi SHA-256
│   ├── Remove-ImageMetadata.ps1 / .cmd  # inti pembersihan
│   ├── Test-ImageMetadata.ps1 / .cmd    # verifikasi KRITIS vs residual
│   ├── Show-ToolMenu.ps1             # dialog GUI pilih folder
│   ├── Register-ExplorerMenu.ps1     # menu klik-kanan Explorer
│   ├── uninstall.ps1                 # hapus bersih
│   ├── config.json                   # konfigurasi default
│   ├── manifest.json                 # checksum berkas sumber
│   ├── lib/Common.ps1                # library bersama
│   ├── tests/Run-Tests.ps1           # 13 test otomatis
│   └── tools/exiftool.exe            # ExifTool 13.68 (diunduh saat install)
├── .github/workflows/tests.yml       # CI: PowerShell 5.1 + 7
├── LICENSE                           # MIT
└── .gitattributes
```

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
