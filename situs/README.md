# Situs CryoPeta

Halaman perkenalan CryoPeta (fitur, unduhan, cara mulai, manual). Terbit di
https://tragulus.github.io/cryopeta-app/situs/ . Alamat akar tetap aplikasi web, karena QR kotak yang sudah dicetak menunjuk ke sana (`#k=<id>`).

## Isi folder

| Berkas | Isi |
|---|---|
| `index.html` | Halaman (dua bahasa: Indonesia bawaan, English lewat tombol atau `?lang=en`; pilihan diingat di `cryopeta.site.lang`) |
| `style.css`, `script.js` | Tampilan dan skrip kecil, tanpa build, tanpa huruf atau pelacak eksternal |
| `versi.json` | Versi cadangan bila API rilis GitHub tidak terjangkau (`{"versi": "x.y.z"}`); perbarui saat rilis |
| `img/` | Screenshot hasil `shoot.mjs` dan gambar bagikan `og.jpg` |
| `shoot.mjs` | Pengambil screenshot (Playwright, data contoh palsu) |

Tombol unduh Android menunjuk ke aset rilis bernama tetap `cryopeta.apk`
(`https://github.com/tragulus/cryopeta-app/releases/latest/download/cryopeta.apk`), jadi setiap rilis perlu menyertakan berkas dengan nama itu.

## Membuat ulang screenshot

```
python3 -m http.server 8080 &          # dari folder yang berisi aplikasi web (index.html PWA)
node situs/shoot.mjs http://localhost:8080/ situs
```

Butuh paket npm `playwright` dan Chromium-nya (`npx playwright install --with-deps chromium`).
Hasilnya `img/<nama>.jpg` (Indonesia) dan `img/<nama>-en.jpg` (English) untuk HP 390×844 @2x, `img/laptop*.jpg` (1440×900), dan `img/og.jpg` (1200×630). Log ada di `shoot-log.txt`; skrip keluar dengan kode 1 bila ada langkah gagal atau gambar yang kurang.

Selama gambar belum ada, halaman tetap rapi: setiap gambar diganti kotak pengganti dengan rasio yang sama, dan gambar English yang belum ada diganti versi Indonesia.

Hanya data contoh bawaan aplikasi yang dipakai; jangan pakai data lab asli.
