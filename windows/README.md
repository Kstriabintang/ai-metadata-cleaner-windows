# AI Metadata Cleaner — Windows Edition

Port penuh dari [ai-metadata-cleaner](https://github.com/leyi-love-music/ai-metadata-cleaner) (aslinya macOS-only) ke **Windows 10/11 + PowerShell 5.1**.

Menghapus metadata AI dari gambar — **C2PA / Content Credentials / JUMBF**, `trainedAlgorithmicMedia`, `Made with AI`, serta metadata EXIF/XMP/IPTC yang menyimpan prompt (ChatGPT, DALL·E, Midjourney, Stable Diffusion). Berkas asli **tidak pernah diubah**.

---

## Yang berubah dari versi asli

| | macOS asli | Versi Windows ini |
|---|---|---|
| Bahasa | Bash | **PowerShell 5.1** (bawaan Windows) |
| Instalasi ExifTool | `installer -pkg` | Unduh ZIP resmi + **verifikasi SHA-256** |
| Integrasi | Finder + `.app` | **Klik-kanan Explorer** + dialog folder |
| Keamanan | `-overwrite_original -o` ⚠️ **menghapus sumber** | Pola aman `-o` saja + pengaman target≠sumber |
| Nama unicode | — | **Argfile UTF-8** — nama Jepang/spasi/simbol aman |
| Backup | ✗ | **copy / zip** otomatis |
| Audit | ✗ | **manifest.json + results.csv** |
| Format | 9 | 9 + **RAW** (CR2, NEF, ARW, DNG, dll) |
| Test | ✗ | **16 test otomatis** |
| Cara pakai | Terminal | **Klik-dua-kali / drag & drop** (`.cmd`), tidak perlu ubah ExecutionPolicy |

---

## Instalasi

**Cara termudah — tanpa terminal sama sekali:**

1. Klik dua kali **`install.cmd`**
2. Setelah selesai, **drag & drop** foto atau folder ke **`Remove-ImageMetadata.cmd`**

**Cara terminal:**

```powershell
cd <folder-tempat-kamu-ekstrak>\windows
powershell -ExecutionPolicy Bypass -File .\install.ps1 -AddToPath
```

> Berkas `.cmd` menjalankan PowerShell dengan `-ExecutionPolicy Bypass` hanya untuk proses itu. Kebijakan sistem Anda **tidak diubah** — jadi ini aman dan tidak memicu peringatan.

Installer akan:
1. Mengunduh ExifTool **13.68** dari SourceForge resmi.
2. Memverifikasi **SHA-256** terhadap `exiftool.org/checksums.txt` — berhenti bila tidak cocok.
3. Mengekstrak ke `tools\` (self-contained, bisa dihapus kapan saja).
4. Membuat `config.json` default.

> `-AddToPath` menambahkan `tools\` ke PATH pengguna agar `exiftool` bisa dipanggil dari terminal mana pun.

---

## Pemakaian

> Semua perintah di bawah bisa dijalankan lewat `.cmd` — ganti `Remove-ImageMetadata.ps1` menjadi `Remove-ImageMetadata.cmd` dan hapus bagian `powershell -ExecutionPolicy Bypass -File`. Contoh paling gampang: drag & drop folder ke berkas `.cmd`.

### Bersihkan

```powershell
# Satu folder (hasil di <folder>\output\)
.\Remove-ImageMetadata.ps1 "C:\Users\me\Pictures\foto"

# Rekursif + backup + audit
.\Remove-ImageMetadata.ps1 "C:\Users\me\Pictures\foto" -Recurse -Backup copy -Manifest

# Beberapa berkas, tumpuk ke satu folder
.\Remove-ImageMetadata.ps1 .\a.png .\b.jpg -OutDir .\hasil

# Pratinjau tanpa menulis
.\Remove-ImageMetadata.ps1 .\foto -DryRun

# Pertahankan profil warna & orientasi
.\Remove-ImageMetadata.ps1 .\foto -PreserveIcc -PreserveOrientation
```

### Verifikasi

```powershell
.\Test-ImageMetadata.ps1 "C:\Users\me\Pictures\foto\output"
.\Test-ImageMetadata.ps1 .\output -Strict        # residual metadata juga dianggap gagal
.\Test-ImageMetadata.ps1 .\output -Json          # keluaran mesin
```

### GUI / klik-kanan

```powershell
.\Show-ToolMenu.ps1                   # dialog pilih folder → bersihkan → verifikasi
.\Register-ExplorerMenu.ps1           # pasang "Bersihkan metadata AI" di klik-kanan Explorer
.\Register-ExplorerMenu.ps1 -Remove   # cabut
```

### Uninstall

```powershell
.\uninstall.ps1                       # hapus ExifTool + menu (backup dipertahankan)
.\uninstall.ps1 -RemoveBackups -Force # bersih total
```

---

## PDF

`exiftool -all=` **tidak bekerja untuk PDF** — ExifTool sendiri memperingatkan
*"PDF edits are reversible"*, dan manifest **C2PA / Content Credentials** yang
ditempel lewat *incremental update* tidak tersentuh sama sekali.

`Clear-PdfMetadata.ps1` menanganinya dengan operasi byte presisi:

```powershell
.\Clear-PdfMetadata.ps1 "dokumen.pdf"
# hasil: dokumen_clean.pdf
```

1. Membuang *incremental update* (segmen setelah `%%EOF` pertama) — tempat C2PA biasanya ditempel.
2. Menetralkan rujukan `/Info` di trailer.
3. Mengosongkan nilai `Title`, `Author`, `CreationDate`, dll.
4. Menjaga **panjang byte tetap sama** agar offset xref tidak bergeser — inilah yang membuat PDF tetap valid dan bisa dirender.

> **Konsekuensi:** operasi ini murni byte-level, bukan forensik. Byte lama yang
> ditimpa spasi masih bisa dipulihkan alat recovery tingkat lanjut. Yang dijamin
> hilang adalah metadata yang dibaca aplikasi.

Berkas asli tidak pernah diubah — hash sumber diverifikasi sebelum dan sesudah
(lihat test `PDF: metadata C2PA & Info dibersihkan`).

---

## Parameter `Remove-ImageMetadata.ps1`

| Parameter | Default | Keterangan |
|---|---|---|
| `-Path` | — | File/folder (wajib) |
| `-Recurse` | off | Telusuri subfolder |
| `-OutDir` | — | Folder tujuan bersama |
| `-Suffix` | `output` | Nama subfolder keluaran |
| `-PreserveIcc` | off | Simpan profil warna ICC |
| `-PreserveOrientation` | off | Simpan tag Orientation EXIF |
| `-Backup` | `none` | `none` / `copy` / `zip` |
| `-Sidecar` | off | Tulis `.metadata.json` berisi metadata asli |
| `-Manifest` / `-Csv` | on | Audit batch |
| `-IncludeRaw` | off | Ikutkan CR2/NEF/ARW/DNG |
| `-DryRun` | off | Pratinjau |
| `-OnOccupied` | `version` | `version` / `overwrite` / `skip` |
| `-LogPath` | — | Log berkas |
| `-PassThru` | off | Kembalikan objek hasil |

---

## Format yang didukung

PNG, JPG, JPEG, WebP, TIFF, HEIC, HEIF, AVIF, BMP
RAW (opt-in): CR2, CR3, NEF, ARW, DNG, ORF, RW2, RAF, SR2, PEF, SRW, RWL, KDC, MRW

---

## Struktur

```
windows/
├── install.ps1                  # Pasang ExifTool (unduh + verifikasi SHA-256)
├── install.cmd                  # Launcher klik-dua-kali untuk install.ps1
├── Remove-ImageMetadata.ps1     # Inti: ekspor gambar tanpa metadata
├── Remove-ImageMetadata.cmd     # Launcher drag & drop
├── Test-ImageMetadata.ps1       # Klasifikasi KRITIS / RESIDUAL
├── Test-ImageMetadata.cmd       # Launcher verifikasi
├── Show-ToolMenu.ps1            # Dialog GUI
├── Register-ExplorerMenu.ps1    # Menu klik-kanan Explorer
├── Clear-PdfMetadata.ps1        # Bersihkan metadata PDF (C2PA/Info)
├── uninstall.ps1                # Hapus
├── config.json                  # Konfigurasi (dibuat oleh installer)
├── manifest.json                # Checksum berkas sumber
├── lib/Common.ps1               # Library bersama
├── tests/Run-Tests.ps1          # 16 test otomatis
├── tools/exiftool.exe           # ExifTool 13.68 (diunduh)
└── backups/                     # Salinan asli (bila -Backup)
```

---

## Catatan penting

- **Piksel tidak berubah.** Hanya blok metadata yang dihapus; visual identik, ukuran menyusut beberapa KB.
- **`-all=` itu menyeluruh.** Yang hilang termasuk copyright, GPS, dan profil ICC. Pakai `-PreserveIcc` bila warna kritis.
- **Watermark piksel (mis. SynthID) tidak tersentuh** — tool ini hanya menghapus metadata, bukan mengubah gambar.
- **Nama berkas keluaran = nama asli**, tanpa akhiran tambahan; hanya foldernya bernama `output`. Pakai `-OnOccupied version` bila ingin versi terpisah saat nama bentrok.
- **Urutan kerja:** AI menghasilkan → bersihkan → **langsung unggah**. Jangan lewatkan lagi ke tools AI, karena akan menulis ulang C2PA.
- **Etika:** menghapus label "Made with AI" berarti menyembunyikan provenance dari audiens. Itu keputusan Anda.

---

## Lisensi

MIT — mengikuti proyek asli (Evose / Leyi Yue).
ExifTool © Phil Harvey ([exiftool.org](https://exiftool.org)).
