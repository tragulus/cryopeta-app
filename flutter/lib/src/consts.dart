// Konstanta yang sama dengan versi web (sample-tracker-3d/src/app.html).
// Format data harus tetap sama agar cadangan dan sinkron Google cocok dengan versi web.

const String appUrl = 'https://tragulus.github.io/cryopeta-app/';
const String releaseRepo = 'tragulus/cryopeta-app';
const String manualUrl = 'https://tragulus.github.io/cryopeta-app/manual/';
const String manualPdfUrl = 'https://tragulus.github.io/cryopeta-app/manual/CryoPeta-Manual.pdf';
const String gsTemplateUrl =
    'https://docs.google.com/spreadsheets/d/121-hAE63hD7I_9Ekx4rjJK9CtYQfDCGIvLrbDJtyLrU/copy';

/// Jenis sampel bawaan [nama, warna].
const List<List<String>> defaultTypes = [
  ['Stok gliserol', '#f2b62e'],
  ['DNA', '#3b82f6'],
  ['RNA', '#8b5cf6'],
  ['Protein', '#10b981'],
  ['Sel', '#ec4f7f'],
  ['Serum/plasma', '#f97316'],
  ['Jaringan', '#a16207'],
  ['Semen/sperma', '#0ea5e9'],
  ['Embrio', '#d946ef'],
  ['Lainnya', '#64748b'],
];

const Map<String, String> typesEn = {
  'Stok gliserol': 'Glycerol stock',
  'Sel': 'Cells',
  'Jaringan': 'Tissue',
  'Semen/sperma': 'Semen/sperm',
  'Embrio': 'Embryo',
  'Lainnya': 'Other',
};

const List<String> typePalette = [
  '#f2b62e', '#3b82f6', '#8b5cf6', '#10b981', '#ec4f7f', '#f97316', '#a16207', '#0ea5e9',
  '#d946ef', '#14b8a6', '#84cc16', '#e11d48', '#6366f1', '#facc15', '#64748b',
];

const List<String> boxColors = ['#ff6aa8', '#ffb52e', '#3cb8f0', '#3ccf8e', '#a78bfa', '#f87171', '#94a3b8'];
const List<String> boxColorNames = ['Merah muda', 'Kuning', 'Biru', 'Hijau', 'Ungu', 'Merah', 'Abu-abu'];

class Kind {
  final String key, label, shape;
  final int rows, cols;
  const Kind(this.key, this.label, this.rows, this.cols, this.shape);
}

const List<Kind> kinds = [
  Kind('box9', 'Kotak 9×9', 9, 9, 'box'),
  Kind('box10', 'Kotak 10×10', 10, 10, 'box'),
  Kind('box5', 'Kotak 5×5', 5, 5, 'box'),
  Kind('plate96', 'Plate 96 sumur', 8, 12, 'plate'),
  Kind('goblet10', 'Goblet 10 straw', 1, 10, 'straw'),
  Kind('goblet6', 'Goblet 6 straw', 1, 6, 'straw'),
];

Kind? kindByKey(String? k) {
  for (final x in kinds) {
    if (x.key == k) return x;
  }
  return null;
}

const Map<String, String> unitTypes = {
  'upright': 'Freezer tegak',
  'small': 'Freezer kecil / bawah meja',
  'chest': 'Chest freezer (horizontal)',
  'fridge': 'Kulkas tegak (pintu kaca)',
  'ln2': 'Tangki LN2',
  'bench': 'Meja kerja',
};

const Map<String, int> defCap = {'upright': 5, 'small': 3, 'chest': 8, 'fridge': 4, 'ln2': 6, 'bench': 6};

const int capMax = 120;

class Preset {
  final String key, name, type, temp, kind;
  final int racks, cap;
  const Preset(this.key, this.name, this.type, this.temp, this.racks, this.cap, this.kind);
}

const List<Preset> presets = [
  Preset('ult', 'Freezer -80 °C tegak (ULT)', 'upright', '-80 °C', 5, 5, 'box9'),
  Preset('up20', 'Freezer -20 °C tegak', 'upright', '-20 °C', 4, 4, 'box9'),
  Preset('under', 'Freezer bawah meja', 'small', '-20 °C', 2, 3, 'box9'),
  Preset('chest', 'Chest freezer -80 °C', 'chest', '-80 °C', 6, 8, 'box9'),
  Preset('fridge', 'Kulkas 4 °C', 'fridge', '4 °C', 4, 4, 'box9'),
  Preset('ln2', 'Tangki LN2', 'ln2', '-196 °C', 6, 10, 'box10'),
  Preset('ln2straw', 'Tangki LN2 (straw semen/embrio)', 'ln2', '-196 °C', 6, 4, 'goblet10'),
  Preset('bench', 'Meja kerja', 'bench', 'Suhu ruang', 1, 6, 'plate96'),
];

/// Warna aksen [kunci, warna terang, warna gelap, nama].
class Accent {
  final String key, name;
  final int light, dark;
  const Accent(this.key, this.light, this.dark, this.name);
}

const List<Accent> accents = [
  Accent('blue', 0xff1d4ed8, 0xff67e8f9, 'Biru'),
  Accent('babyblue', 0xff1479b8, 0xff8ecdf0, 'Baby blue'),
  Accent('pink', 0xffc2185b, 0xfff9a8c9, 'Pink'),
  Accent('lavender', 0xff4f46e5, 0xffa5b4fc, 'Lavender'),
  Accent('mint', 0xff047857, 0xff6ee7b7, 'Mint'),
  Accent('peach', 0xffb45309, 0xfffdba74, 'Peach'),
  Accent('lilac', 0xff8b3fbf, 0xffe0aaff, 'Lilac'),
  Accent('teal', 0xff0f766e, 0xff5eead4, 'Toska'),
];

const List<String> prTubes = ['1.5 mL', '2 mL cryovial', '5 mL', '15 mL', 'straw'];

const List<List<String>> labelSizes = [
  ['40x12', '40 × 12 mm (D11, D110, D101)'],
  ['30x12', '30 × 12 mm'],
  ['30x15', '30 × 15 mm'],
  ['22x14', '22 × 14 mm'],
  ['25x15', '25 × 15 mm'],
  ['30x20', '30 × 20 mm'],
  ['40x30', '40 × 30 mm (B1, B21)'],
  ['50x30', '50 × 30 mm'],
  ['50x15', '50 × 15 mm'],
];

const String appVersion = '0.24.3';

class ChangeEntry {
  final String ver, date;
  final List<String> id, en;
  const ChangeEntry(this.ver, this.date, this.id, this.en);
}

const List<ChangeEntry> changelog = [
  ChangeEntry('0.24.3', '15 Des 2026', [
    'Sinkron Google sekarang per item: banyak pengguna bisa bekerja bersamaan di kotak berbeda tanpa saling menimpa.',
    'Riwayat perubahan tercatat siapa dan kapan; server menyimpan backup harian 30 hari yang bisa dipulihkan dari Pengaturan › Sinkron.',
    'Sesudah memperbarui, salin ulang kode Google Script dan terapkan deployment baru agar sinkron per item aktif.',
  ], [
    'Google sync is now per item: many users can work at the same time in different boxes without overwriting each other.',
    'Changes are recorded with who and when; the server keeps 30 daily backups restorable from Settings › Sync.',
    'After updating, copy the Google Script code again and deploy a new version to activate per-item sync.',
  ]),
  ChangeEntry('0.23.0', '13 Des 2026', [
    'Aplikasi Android dibuat ulang sebagai aplikasi asli: lebih cepat, tampilan rapi di terang dan gelap, menu bawah Penyimpanan, Cari, Sampel, Pengaturan.',
    'Data, cadangan, dan sinkron Google tetap sama dengan versi web, jadi bisa dipakai bergantian dengan iPhone.',
    'Scan QR kotak atau label tabung langsung dari kamera, cetak label Niimbot lewat Bluetooth, cetak peta kotak dan lembar QR.',
    'Pembaruan otomatis: dicek sekali sehari, juga lewat tombol Cek pembaruan di Pengaturan › Bantuan.',
  ], [
    'The Android app is rebuilt as a native app: faster, tidy in light and dark mode, with a bottom menu for Storage, Search, Samples and Settings.',
    'Data, backups and Google sync stay the same as the web version, so it works alongside iPhones.',
    'Scan box QR codes or tube labels with the camera, print Niimbot labels over Bluetooth, print box maps and QR sheets.',
    'Automatic updates: checked once a day, and with the Check for updates button in Settings › Help.',
  ]),
  ChangeEntry('0.22.1', '13 Des 2026', ['Tampilan aplikasi Android diperbaiki.'], ['The Android app layout is fixed.']),
  ChangeEntry('0.22.0', '13 Des 2026', [
    'Tiap kotak punya kode QR. Scan QR untuk langsung membuka isi kotak.',
    'Aplikasi Android dengan pembaruan otomatis.',
    'Panduan lengkap dengan gambar, juga sebagai PDF.',
  ], [
    'Every box has a QR code. Scan it to open the box straight away.',
    'Android app with automatic updates.',
    'Full manual with pictures, also as a PDF.',
  ]),
];
