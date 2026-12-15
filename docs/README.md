# Gambar dokumentasi

Semua gambar di folder ini dibuat secara **programatik** — bukan foto siapa pun,
tidak memuat data pribadi, dan dapat direproduksi kapan saja.

| Berkas | Dibuat oleh | Isi |
|---|---|---|
| `sample-with-ai-metadata.png` | `Make-Demo.ps1` | Gambar sintetis + metadata AI palsu |
| `sample-cleaned.png` | `Make-Demo.ps1` | Versi bersih (hasil tool sungguhan) |
| `sample-comparison.png` | `Make-Comparison.ps1` | Keduanya berdampingan |
| `cli-clean.png` | `Make-Screenshots.ps1` | Keluaran terminal `Remove-ImageMetadata.ps1` |
| `cli-verify.png` | `Make-Screenshots.ps1` | Keluaran terminal `Test-ImageMetadata.ps1` |
| `cli-before-after.png` | `Make-Screenshots.ps1` | Tag metadata sebelum vs sesudah |

## Prinsip

1. **Tidak ada identitas.** Path di screenshot diganti menjadi contoh generik
   (`C:\Sample\photos`) dan lokasi tools menjadi `C:\Tools\ai-metadata-cleaner`.
   `Make-Screenshots.ps1` melakukan penggantian ini secara otomatis, termasuk
   jaring pengaman untuk profil pengguna mana pun.
2. **Bukan rekayasa.** Screenshot dibuat dengan menjalankan tool sungguhan lalu
   merender keluarannya. Teks tidak ditulis tangan, sehingga gambar tidak bisa
   mengklaim perilaku yang tidak nyata.
3. **Reproducible.** Jalankan ulang skrip kapan pun setelah mengubah tool.

## Membuat ulang

```powershell
powershell -ExecutionPolicy Bypass -File Make-Demo.ps1
powershell -ExecutionPolicy Bypass -File Make-Screenshots.ps1
powershell -ExecutionPolicy Bypass -File Make-Comparison.ps1
```

> Membutuhkan ExifTool terpasang — jalankan `..\windows\install.ps1` lebih dulu.

## Butuh font

Skrip memakai **Segoe UI** (teks) dan **Consolas** (terminal), keduanya bawaan
Windows. Emoji diganti penanda ASCII karena Consolas tidak menyediakan glyph-nya.
