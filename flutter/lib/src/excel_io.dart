// Ekspor/impor Excel, CSV, dan cadangan JSON. Nama kolom dan berkas sama dengan versi web.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'actions.dart';
import 'consts.dart';
import 'i18n.dart';
import 'model.dart';
import 'normalize.dart';
import 'store.dart';
import 'util.dart';

const List<String> sampleCols = [
  'Unit', 'Jenis unit', 'Suhu', 'Rak', 'Kotak', 'Posisi', 'Nama', 'Jenis', 'Pemilik', 'Tanggal simpan',
  'Kedaluwarsa', 'Volume/jumlah', 'Freeze-thawing', 'Catatan',
];

const Map<String, String> hdrEn = {
  'Jenis unit': 'Unit type', 'Suhu': 'Temperature', 'Rak': 'Rack', 'Kotak': 'Box', 'Ukuran kotak': 'Box size',
  'Posisi': 'Position', 'Nama': 'Name', 'Jenis': 'Type', 'Pemilik': 'Owner', 'Tanggal simpan': 'Date stored',
  'Kedaluwarsa': 'Expiry', 'Volume/jumlah': 'Volume/amount', 'Freeze-thawing': 'Freeze-thaw', 'Warna': 'Colour',
  'Terisi': 'Filled', 'Kapasitas': 'Capacity', 'Catatan': 'Notes', 'Lokasi': 'Location', 'Tanggal': 'Date',
};

String hdr(String k) => isEn ? (hdrEn[k] ?? k) : k;
String unitTypeName(String k) => trData(unitTypes[k] ?? k);

String sizeStr(Box b) {
  if (b.isStraw) return 'goblet ${b.cols}';
  if (b.isPlate && b.capacity == 96) return 'plate 96';
  if (b.isPlate && b.capacity == 384) return 'plate 384';
  return '${b.rows}x${b.cols}';
}

CellValue _cv(Object? v) {
  if (v is int) return IntCellValue(v);
  if (v is double) return DoubleCellValue(v);
  return TextCellValue('${v ?? ''}');
}

class Book {
  final Excel ex = Excel.createExcel();
  bool _used = false;

  void sheet(String name, List<String> header, List<List<Object?>> rows, List<double> widths) {
    final def = ex.getDefaultSheet() ?? 'Sheet1';
    if (!_used) {
      ex.rename(def, name);
      _used = true;
    }
    final sh = ex[name];
    if (header.isNotEmpty) sh.appendRow(header.map(_cv).toList());
    for (final r in rows) {
      sh.appendRow(r.map(_cv).toList());
    }
    for (var i = 0; i < widths.length; i++) {
      sh.setColumnWidth(i, widths[i]);
    }
  }

  Uint8List bytes() => Uint8List.fromList(ex.save() ?? <int>[]);
}

const String xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Ekspor sampel (semua, atau satu kotak).
({String name, Uint8List bytes})? exportSamples({String? boxId}) {
  final l = store.lab;
  final bx = boxId == null ? null : l.findBox(boxId);
  final rows = <List<Object?>>[];
  for (final x in l.samples()) {
    if (bx != null && x.x.b.id != bx.b.id) continue;
    rows.add([
      x.x.u.name, unitTypeName(x.x.u.type), x.x.u.temp, x.x.r.name, x.x.b.name, sizeStr(x.x.b), x.pos, x.s.name,
      x.s.type, x.s.owner, x.s.date, x.s.exp, x.s.qty, x.s.ft, x.s.notes,
      ...l.fields.map((f) => '${x.s.x[f['id']] ?? ''}'),
    ]);
  }
  final h = [...sampleCols.sublist(0, 5), 'Ukuran kotak', ...sampleCols.sublist(5), ...l.fields.map((f) => '${f['label']}')];
  final bk = Book()
    ..sheet(isEn ? 'Samples' : 'Sampel', h.map(hdr).toList(), rows,
        [22, 20, 10, 8, 14, 12, 7, 28, 14, 10, 13, 13, 12, 10, 24, ...l.fields.map((_) => 16.0)].map((e) => e.toDouble()).toList());
  final nm = '${bx != null ? '${isEn ? 'box' : 'kotak'}-${slug(bx.b.name)}' : isEn ? 'samples' : 'sampel'}-${slug(l.name)}-${today()}.xlsx';
  return (name: nm, bytes: bk.bytes());
}

({String name, Uint8List bytes})? exportBoxes() {
  final l = store.lab;
  final rows = <List<Object?>>[];
  for (final x in l.boxes()) {
    final ci = boxColors.indexOf(x.b.color);
    rows.add([
      x.u.name, unitTypeName(x.u.type), x.u.temp, x.r.name, x.b.name, sizeStr(x.b),
      x.b.color.isEmpty ? '' : ci >= 0 ? trData(boxColorNames[ci]) : x.b.color, x.b.count, x.b.capacity,
    ]);
  }
  if (rows.isEmpty) {
    toast(tr('Belum ada kotak untuk diekspor'));
    return null;
  }
  const h = ['Unit', 'Jenis unit', 'Suhu', 'Rak', 'Kotak', 'Ukuran kotak', 'Warna', 'Terisi', 'Kapasitas'];
  final bk = Book()..sheet(isEn ? 'Boxes' : 'Kotak', h.map(hdr).toList(), rows, [22, 24, 10, 12, 16, 12, 12, 8, 10]);
  return (name: '${isEn ? 'boxes' : 'kotak'}-${slug(l.name)}-${today()}.xlsx', bytes: bk.bytes());
}

/// Sasaran label: sampel atau kotak.
class LabelTarget {
  final String k; // 's' atau 'box'
  final Box b;
  final String p;
  final Sample? s;
  LabelTarget.sample(this.b, this.p, Sample this.s) : k = 's';
  LabelTarget.box(this.b)
      : k = 'box',
        p = '',
        s = null;

  String get qrText =>
      k == 'box' ? b.url : [s!.name, '${b.name} ${b.posLabel(p)}', s!.date].where((e) => e.trim().isNotEmpty).join(' | ');
}

({String name, Uint8List bytes})? exportNiimbot(List<LabelTarget> ts, String fname, int copies) {
  if (ts.isEmpty) {
    toast(tr('Tidak ada sampel untuk diekspor'));
    return null;
  }
  final l = store.lab;
  final n = max(1, copies);
  final rows = <List<Object?>>[];
  for (final t in ts) {
    final x = l.findBox(t.b.id);
    final loc = x == null ? '' : '${x.u.name} › ${x.r.name} › ${t.b.name}';
    List<Object?> row;
    if (t.k == 'box') {
      row = [t.b.name, 'Kode ${t.b.code}', '', '', '', '', t.b.name, '', loc, t.b.url];
    } else {
      final pl = t.b.posLabel(t.p);
      row = [t.s!.name, t.s!.type, t.s!.date, t.s!.exp, t.s!.owner, t.s!.qty, t.b.name, pl, '$loc › $pl', t.qrText];
    }
    for (var i = 0; i < n; i++) {
      rows.add(row.map((e) => '${e ?? ''}').toList());
    }
  }
  const h = ['Nama', 'Jenis', 'Tanggal', 'Kedaluwarsa', 'Pemilik', 'Volume', 'Kotak', 'Posisi', 'Lokasi', 'QR'];
  final bk = Book()..sheet('Label', h.map(hdr).toList(), rows, [24, 14, 12, 12, 12, 10, 16, 8, 36, 40]);
  return (name: fname, bytes: bk.bytes());
}

({String name, Uint8List bytes}) template(bool full) {
  final l = store.lab;
  final en = isEn;
  final fl = l.fields.map((f) => '${f['label']}').toList();
  final exn = en ? 'EXAMPLE' : 'CONTOH';
  final t0 = l.types.first[0];
  final semen = l.types.firstWhere((t) => RegExp('semen', caseSensitive: false).hasMatch(t[0]), orElse: () => l.types.first)[0];
  final ex = [
    ['$exn Freezer -80 A', unitTypeName('upright'), '-80 °C', 'Rak 1', 'Gliserol 01', '9x9', 'A1', 'E. coli DH5a pUC19', t0, 'Rina', today(), '', '500 µL', ''],
    ['$exn Freezer -80 A', unitTypeName('upright'), '-80 °C', 'Rak 1', 'Gliserol 01', '9x9', 'A2', 'B. subtilis 168', t0, 'Rina', today(), '', '500 µL', ''],
    ['$exn${en ? ' LN2 tank' : ' Tangki LN2'}', unitTypeName('ln2'), '-196 °C', 'Kanister 1', 'Goblet 01', 'goblet 10', 'A1', 'Semen sapi 001', semen, 'Andi', today(), '', '0,25 mL', 'Straw 1'],
  ];
  final tips = en
      ? [
          'CryoPeta import template', '', 'How to use',
          full ? '1. Boxes tab: one row per box (Unit, Rack, Box, Box size). Empty boxes are fine.' : '1. Samples tab: one row per sample.',
          full
              ? '2. Samples tab: one row per sample. Unit, Rack and Box must match the Boxes tab.'
              : '2. Write Unit, Rack and Box exactly as they appear in the app. Missing ones are created.',
          '3. Position: row letter + column number, e.g. A1, B12. For straw goblets: A1 = straw 1, A2 = straw 2.',
          '4. Write dates as YYYY-MM-DD, e.g. 2026-12-04.',
          '5. Rows whose Unit starts with EXAMPLE are skipped on import. Delete them or leave them.',
          '6. Save, then in CryoPeta open Data › Import Excel/CSV/JSON and pick this file.', '',
          'Required columns: Unit, Box, Position, Name. Other columns may be empty. Extra columns on the right become custom sample fields.',
          'Allowed values (Unit type, Box size, Sample type) are in the Options tab.',
          'Indonesian column names (Unit, Rak, Kotak, Posisi, Nama, ...) are accepted too.',
        ]
      : [
          'Template impor CryoPeta', '', 'Cara pakai',
          full ? '1. Tab Kotak: satu baris per kotak (Unit, Rak, Kotak, Ukuran kotak). Kotak kosong juga boleh.' : '1. Tab Sampel: satu baris per sampel.',
          full
              ? '2. Tab Sampel: satu baris per sampel. Unit, Rak, dan Kotak harus sama dengan tab Kotak.'
              : '2. Unit, Rak, dan Kotak ditulis sama persis dengan yang ada di aplikasi. Kalau belum ada, otomatis dibuat.',
          '3. Posisi: huruf baris + nomor kolom, mis. A1, B12. Untuk goblet straw: A1 = straw 1, A2 = straw 2.',
          '4. Tanggal ditulis TTTT-BB-HH, mis. 2026-12-04.',
          '5. Baris yang Unit-nya diawali CONTOH dilewati saat impor. Boleh dihapus atau dibiarkan.',
          '6. Simpan, lalu di CryoPeta buka Data › Impor Excel/CSV/JSON dan pilih file ini.', '',
          'Kolom wajib: Unit, Kotak, Posisi, Nama. Kolom lain boleh kosong. Kolom tambahan di sebelah kanan ikut menjadi kolom tambahan sampel.',
          'Pilihan isian (Jenis unit, Ukuran kotak, Jenis sampel) ada di tab Pilihan.',
          'Nama kolom bahasa Inggris (Unit, Rack, Box, Position, Name, ...) juga diterima.',
        ];
  final bk = Book()..sheet(en ? 'Instructions' : 'Petunjuk', const [], tips.map((e) => <Object?>[e]).toList(), [110]);
  if (full) {
    final seen = <String>{};
    final bx = <List<Object?>>[];
    for (final r in ex) {
      final k = '${r[0]}|${r[3]}|${r[4]}';
      if (seen.add(k)) bx.add([r[0], r[1], r[2], r[3], r[4], r[5]]);
    }
    bx.add(['$exn Freezer -80 A', unitTypeName('upright'), '-80 °C', 'Rak 2', 'Plate PCR 01', 'plate 96']);
    bk.sheet(en ? 'Boxes' : 'Kotak', ['Unit', 'Jenis unit', 'Suhu', 'Rak', 'Kotak', 'Ukuran kotak'].map(hdr).toList(), bx, [24, 26, 10, 12, 16, 14]);
  }
  final sh = ['Unit', 'Jenis unit', 'Suhu', 'Rak', 'Kotak', if (!full) 'Ukuran kotak', 'Posisi', 'Nama', 'Jenis', 'Pemilik', 'Tanggal simpan', 'Kedaluwarsa', 'Volume/jumlah', 'Catatan', ...fl];
  final rows = ex.map((r) => <Object?>[...r.sublist(0, 5), if (!full) r[5], ...r.sublist(6), ...fl.map((_) => '')]).toList();
  bk.sheet(en ? 'Samples' : 'Sampel', sh.map(hdr).toList(), rows,
      [24, 26, 10, 12, 16, if (!full) 14, 7, 26, 16, 10, 13, 13, 12, 22, ...fl.map((_) => 16)].map((e) => e.toDouble()).toList());
  final ul = unitTypes.keys.map(unitTypeName).toList();
  final kl = [...kinds.map((k) => trData(k.label)), en ? '8x12 (custom)' : '8x12 (kustom)', 'plate 384', 'goblet 6'];
  final tl = l.types.map((t) => t[0]).toList();
  final mx = [ul.length, kl.length, tl.length].reduce(max);
  bk.sheet(en ? 'Options' : 'Pilihan', en ? ['Unit type', 'Box size', 'Sample type'] : ['Jenis unit', 'Ukuran kotak', 'Jenis sampel'],
      List.generate(mx, (i) => [i < ul.length ? ul[i] : '', i < kl.length ? kl[i] : '', i < tl.length ? tl[i] : '']), [24, 22, 22]);
  final nm = en
      ? (full ? 'cryopeta-template-boxes-and-samples.xlsx' : 'cryopeta-template-samples.xlsx')
      : (full ? 'template-cryopeta-kotak-dan-sampel.xlsx' : 'template-cryopeta-sampel.xlsx');
  return (name: nm, bytes: bk.bytes());
}

({String name, Uint8List bytes}) typesTemplate() {
  final en = isEn;
  final bk = Book()
    ..sheet(en ? 'Sample types' : 'Jenis sampel', en ? ['Sample type', 'Colour (optional)'] : ['Jenis sampel', 'Warna (opsional)'],
        store.lab.types.map((t) => <Object?>[t[0], t[1]]).toList(), [28, 18])
    ..sheet(
        en ? 'Instructions' : 'Petunjuk',
        const [],
        (en
                ? [
                    'CryoPeta sample type template', '', '1. One sample type per row in column A, on the first sheet.',
                    '2. Column B is optional: a colour code such as #3b82f6. Leave it empty for an automatic colour.',
                    '3. Types that already exist are skipped. Renaming or deleting is done in the app.',
                    '4. In CryoPeta open Settings › Import sample types and pick this file.',
                  ]
                : [
                    'Template jenis sampel CryoPeta', '', '1. Satu jenis sampel per baris di kolom A, pada sheet pertama.',
                    '2. Kolom B boleh dikosongkan: kode warna seperti #3b82f6. Kosong = warna otomatis.',
                    '3. Jenis yang sudah ada dilewati. Ganti nama atau hapus dilakukan di aplikasi.',
                    '4. Di CryoPeta buka Pengaturan › Impor jenis sampel lalu pilih file ini.',
                  ])
            .map((e) => <Object?>[e])
            .toList(),
        [100]);
  return (name: en ? 'cryopeta-template-sample-types.xlsx' : 'cryopeta-template-jenis-sampel.xlsx', bytes: bk.bytes());
}

// ---------------- cadangan ----------------
({String name, Uint8List bytes}) backupJson() =>
    (name: 'cryopeta-cadangan-${today()}.json', bytes: Uint8List.fromList(utf8.encode(store.dbJson)));

/// Pulihkan cadangan JSON. Kembalikan pesan.
String restoreJson(String text, String fileName) {
  final j = jsonDecode(text);
  if (j is Map && ((j['labs'] is List && (j['labs'] as List).isNotEmpty) || (!store.hasData && j['units'] is List))) {
    final d = Store.parseDb(j)!;
    final labs = d['labs'] as List;
    d['cur'] = labs.any((l) => l['id'] == j['cur']) ? j['cur'] : labs.first['id'];
    store.replaceDb(d);
    return isEn ? 'Backup restored: ${labs.length} labs' : 'Cadangan dipulihkan: ${labs.length} lab';
  }
  if (j is Map && j['units'] is List) {
    final x = normalizeLab(deepCopy(j) as J);
    store.mutate('Cadangan $fileName dipulihkan ke ${store.lab.name}', () {
      final l = store.lab.m;
      final nm = l['lab'], id = l['id'];
      l
        ..clear()
        ..addAll(x);
      l['id'] = id;
      l['lab'] = x['lab'] ?? nm;
      l['log'] ??= <dynamic>[];
    });
    return isEn ? 'Backup restored' : 'Cadangan dipulihkan';
  }
  throw FormatException(tr('Berkas JSON tidak dikenali'));
}

// ---------------- impor ----------------
String _cell(Data? d) {
  final v = d?.value;
  if (v == null) return '';
  if (v is DateCellValue) return ymd(DateTime(v.year, v.month, v.day));
  if (v is DateTimeCellValue) return ymd(DateTime(v.year, v.month, v.day));
  if (v is IntCellValue) return '${v.value}';
  if (v is DoubleCellValue) {
    final x = v.value;
    return x == x.roundToDouble() ? '${x.round()}' : '$x';
  }
  if (v is BoolCellValue) return '${v.value}';
  if (v is TextCellValue) return v.value.text ?? '';
  return '$v';
}

List<Map<String, String>> _sheetRows(Sheet sh) {
  final rows = sh.rows;
  if (rows.isEmpty) return [];
  final head = rows.first.map(_cell).toList();
  final out = <Map<String, String>>[];
  for (final r in rows.skip(1)) {
    final m = <String, String>{};
    var any = false;
    for (var i = 0; i < head.length; i++) {
      final v = i < r.length ? _cell(r[i]).trim() : '';
      if (head[i].trim().isEmpty) continue;
      m[head[i]] = v;
      if (v.isNotEmpty) any = true;
    }
    if (any) out.add(m);
  }
  return out;
}

List<List<String>> parseCsv(String text) {
  final out = <List<String>>[];
  var row = <String>[], cur = StringBuffer();
  var q = false;
  final sep = text.split('\n').first.contains(';') && !text.split('\n').first.contains(',') ? ';' : ',';
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (q) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cur.write('"');
          i++;
        } else {
          q = false;
        }
      } else {
        cur.write(c);
      }
    } else if (c == '"') {
      q = true;
    } else if (c == sep) {
      row.add(cur.toString());
      cur = StringBuffer();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cur.toString());
      cur = StringBuffer();
      if (row.any((e) => e.isNotEmpty)) out.add(row);
      row = <String>[];
    } else {
      cur.write(c);
    }
  }
  row.add(cur.toString());
  if (row.any((e) => e.isNotEmpty)) out.add(row);
  return out;
}

Size? parseSize(String v) {
  final t = v.trim().toLowerCase();
  if (t.isEmpty) return null;
  for (final k in kinds) {
    if (k.key == t || k.label.toLowerCase() == t || toEn(k.label).toLowerCase() == t) return Size(k.shape, k.rows, k.cols);
  }
  var m = RegExp(r'(goblet|straw)\D*(\d+)').firstMatch(t) ?? RegExp(r'(\d+)\D*(straw)').firstMatch(t);
  if (m != null) {
    final g2 = m.group(2)!;
    final nn = int.parse(RegExp(r'\d').hasMatch(g2) ? g2 : m.group(1)!);
    return Size('straw', 1, nn.clamp(1, 24));
  }
  m = RegExp(r'(\d+)\s*[x×*]\s*(\d+)').firstMatch(t);
  if (m != null) {
    return Size(RegExp('plate|sumur|well').hasMatch(t) ? 'plate' : 'box', min(26, int.parse(m.group(1)!)), min(24, int.parse(m.group(2)!)));
  }
  m = RegExp(r'(\d+)').firstMatch(t);
  if (m != null && RegExp('plate|sumur|well').hasMatch(t) && int.parse(m.group(1)!) == 96) return const Size('plate', 8, 12);
  if (m != null && int.parse(m.group(1)!) == 384) return const Size('plate', 16, 24);
  return null;
}

bool isExample(String v) => RegExp(r'^(contoh|example)\b', caseSensitive: false).hasMatch(v.trim());

/// Impor berkas Excel/CSV/JSON. Kembalikan pesan hasil.
String importFile(String name, Uint8List bytes) {
  final low = name.toLowerCase();
  if (low.endsWith('.json') || low.endsWith('.txt')) {
    return restoreJson(utf8.decode(bytes, allowMalformed: true), name);
  }
  List<Map<String, String>> rows, brows = [];
  if (low.endsWith('.csv')) {
    final a = parseCsv(utf8.decode(bytes, allowMalformed: true).replaceFirst('﻿', ''));
    if (a.isEmpty) throw const FormatException('kosong');
    final head = a.first;
    rows = a.skip(1).map((r) => {for (var i = 0; i < head.length; i++) head[i]: i < r.length ? r[i].trim() : ''}).toList();
  } else {
    final ex = Excel.decodeBytes(bytes);
    final names = ex.tables.keys.toList();
    String? fs(String n) {
      for (final x in names) {
        if (x.trim().toLowerCase() == n) return x;
      }
      return null;
    }

    final kot = fs('kotak') ?? fs('boxes');
    final smp = fs('sampel') ??
        fs('samples') ??
        names.firstWhere((x) => !RegExp(r'^(petunjuk|pilihan|kotak|instructions|options|boxes)$', caseSensitive: false).hasMatch(x.trim()),
            orElse: () => names.first);
    rows = _sheetRows(ex.tables[smp]!);
    if (kot != null) brows = _sheetRows(ex.tables[kot]!);
  }
  return importRows(rows, name, brows);
}

String importRows(List<Map<String, String>> rows, String name, List<Map<String, String>> brows) {
  final l = store.lab;
  String key(Map<String, String> r, String k) {
    final ks = [k, hdrEn[k], if (k == 'Freeze-thawing') 'Beku-cair'].whereType<String>().map((x) => x.toLowerCase()).toList();
    for (final f in r.keys) {
      if (ks.contains(f.trim().toLowerCase())) return r[f] ?? '';
    }
    return '';
  }

  String dstr(String v) => v.trim().length > 10 ? v.trim().substring(0, 10) : v.trim();
  var ok = 0, skip = 0, nb = 0;
  final std = [...sampleCols, ...sampleCols.map((c) => hdrEn[c] ?? c), 'lab', 'ukuran kotak', 'box size'].map((c) => c.toLowerCase()).toSet();
  store.mutate('Impor $name', () {
    final hs = <String>{};
    for (final r in rows) {
      hs.addAll(r.keys);
    }
    final extra = hs.where((h) => h.trim().isNotEmpty && !h.startsWith('__EMPTY') && !std.contains(h.trim().toLowerCase())).toList();
    final fields = l.m['fields'] as List;
    for (final h in extra) {
      if (!l.fields.any((f) => '${f['label']}'.toLowerCase() == h.trim().toLowerCase())) {
        fields.add(<String, dynamic>{'id': uid(), 'label': h.trim(), 'type': 'text'});
      }
    }
    final fmap = extra.map((h) => [h, l.fields.firstWhere((f) => '${f['label']}'.toLowerCase() == h.trim().toLowerCase())['id']]).toList();
    J getU(String un, Map<String, String> r) {
      for (final u in l.rawUnits.cast<J>()) {
        if ('${u['name']}'.toLowerCase() == un.toLowerCase()) return u;
      }
      final ju = key(r, 'Jenis unit').trim().toLowerCase();
      String? jk;
      for (final k in unitTypes.keys) {
        if (unitTypes[k]!.toLowerCase() == ju || toEn(unitTypes[k]!).toLowerCase() == ju) jk = k;
      }
      final tp = jk ??
          (RegExp('ln2|nitrogen|dewar', caseSensitive: false).hasMatch(un)
              ? 'ln2'
              : RegExp('meja|bench', caseSensitive: false).hasMatch(un)
                  ? 'bench'
                  : RegExp(r'-20|kulkas|4 ?°?c', caseSensitive: false).hasMatch(un)
                      ? 'small'
                      : 'upright');
      final t = key(r, 'Suhu').trim();
      final u = <String, dynamic>{
        'id': uid(),
        'name': un,
        'type': tp,
        'rackCap': defCap[tp],
        'temp': t.isNotEmpty ? t : tp == 'ln2' ? '-196 °C' : tp == 'bench' ? 'Suhu ruang' : '-80 °C',
        'racks': <dynamic>[],
      };
      l.rawUnits.add(u);
      return u;
    }

    J getR(J u, String rn) {
      for (final r in (u['racks'] as List).cast<J>()) {
        if ('${r['name']}'.toLowerCase() == rn.toLowerCase()) return r;
      }
      final r = <String, dynamic>{'id': uid(), 'name': rn, 'cap': u['rackCap'] ?? defCap[u['type']], 'boxes': <dynamic>[]};
      (u['racks'] as List).add(r);
      return r;
    }

    J getB(J rk, String bn, String szv) {
      for (final b in (rk['boxes'] as List).cast<J>()) {
        if ('${b['name']}'.toLowerCase() == bn.toLowerCase()) return b;
      }
      final z = parseSize(szv);
      final pl = RegExp('plate|pcr|elisa|96', caseSensitive: false).hasMatch(bn), sw = RegExp('goblet|straw', caseSensitive: false).hasMatch(bn);
      final cnt = l.boxes().length;
      final b = <String, dynamic>{
        'id': uid(),
        'name': bn,
        'kind': z?.kind ?? (sw ? 'straw' : pl ? 'plate' : 'box'),
        'rows': z?.rows ?? (sw ? 1 : pl ? 8 : 9),
        'cols': z?.cols ?? (sw ? 10 : pl ? 12 : 9),
        'color': boxColors[cnt % 6],
        's': <String, dynamic>{},
      };
      (rk['boxes'] as List).add(b);
      nb++;
      return b;
    }

    for (final r in brows) {
      final un = key(r, 'Unit').trim(), bn = key(r, 'Kotak').trim();
      if (un.isEmpty || bn.isEmpty || isExample(un)) continue;
      final rn = key(r, 'Rak').trim();
      getB(getR(getU(un, r), rn.isEmpty ? 'Rak 1' : rn), bn, key(r, 'Ukuran kotak'));
    }
    for (final r in rows) {
      final un = key(r, 'Unit').trim(), rn0 = key(r, 'Rak').trim(), bn = key(r, 'Kotak').trim();
      final pos = key(r, 'Posisi').trim().toUpperCase(), nm = key(r, 'Nama').trim();
      final pp = parsePos(pos);
      if (isExample(un)) continue;
      if (un.isEmpty || bn.isEmpty || pp == null || nm.isEmpty) {
        if (un.isNotEmpty || nm.isNotEmpty) skip++;
        continue;
      }
      final u = getU(un, r), rk = getR(u, rn0.isEmpty ? 'Rak 1' : rn0), b = getB(rk, bn, key(r, 'Ukuran kotak'));
      if (pp[0] >= (b['rows'] as int)) b['rows'] = min(26, pp[0] + 1);
      if (pp[1] >= (b['cols'] as int)) b['cols'] = min(24, pp[1] + 1);
      final tp0 = key(r, 'Jenis').trim();
      String tp;
      if (tp0.isNotEmpty) {
        final hit = l.types.where((t) => t[0].toLowerCase() == tp0.toLowerCase()).toList();
        if (hit.isEmpty) addTypesRaw(l, [tp0], []);
        tp = hit.isNotEmpty ? hit.first[0] : tp0;
      } else {
        tp = l.types.firstWhere((t) => t[0] == 'Lainnya', orElse: () => l.types.last)[0];
      }
      final ft = double.tryParse(key(r, 'Freeze-thawing').replaceAll(',', '.')) ?? 0;
      final xx = <String, dynamic>{};
      for (final f in fmap) {
        final v = dstr(r[f[0]] ?? '');
        if (v.isNotEmpty) xx['${f[1]}'] = v;
      }
      (b['s'] as Map)[posName(pp[0], pp[1])] = <String, dynamic>{
        'name': nm,
        'type': tp,
        'owner': key(r, 'Pemilik').trim(),
        'date': dstr(key(r, 'Tanggal simpan')),
        'exp': dstr(key(r, 'Kedaluwarsa')),
        'qty': key(r, 'Volume/jumlah').trim(),
        if (ft > 0) 'ft': ft.round(),
        'notes': key(r, 'Catatan').trim(),
        'x': xx,
      };
      ok++;
    }
    normalizeLab(l.m);
  }, toast: false);
  final msg = 'Impor $name: $ok sampel masuk${nb > 0 ? ', $nb kotak baru' : ''}, $skip baris dilewati';
  (l.log.first as J)['m'] = msg;
  store.save();
  return msg;
}

/// Impor jenis sampel dari .xlsx/.csv/.txt. Kembalikan pesan.
String importTypes(String name, Uint8List bytes) {
  var names = <String>[], cols = <String>[];
  final low = name.toLowerCase();
  if (low.endsWith('.txt')) {
    names = utf8.decode(bytes, allowMalformed: true).split(RegExp(r'\r?\n')).map((x) => x.replaceFirst('﻿', '').trim()).where((x) => x.isNotEmpty).toList();
  } else if (low.endsWith('.csv')) {
    for (final r in parseCsv(utf8.decode(bytes, allowMalformed: true))) {
      if (r.isEmpty || r[0].trim().isEmpty) continue;
      names.add(r[0]);
      cols.add(r.length > 1 ? r[1] : '');
    }
  } else {
    final ex = Excel.decodeBytes(bytes);
    final sh = ex.tables[ex.tables.keys.first]!;
    for (final r in sh.rows) {
      final a = r.isEmpty ? '' : _cell(r[0]).trim();
      if (a.isEmpty) continue;
      names.add(a);
      cols.add(r.length > 1 ? _cell(r[1]) : '');
    }
  }
  if (names.isNotEmpty && RegExp(r'^(jenis( sampel)?|sample ?types?|types?|nama|name)$', caseSensitive: false).hasMatch(names.first.trim())) {
    names = names.sublist(1);
    if (cols.isNotEmpty) cols = cols.sublist(1);
  }
  var k = 0;
  store.mutate('Impor jenis dari $name', () => k = addTypesRaw(store.lab, names, cols), toast: false);
  (store.lab.log.first as J)['m'] = 'Impor jenis dari $name: $k jenis baru';
  store.save();
  return k > 0 ? (isEn ? '$k new types added' : '$k jenis baru ditambahkan') : (isEn ? 'No new types; all already exist' : 'Tidak ada jenis baru; semua sudah ada');
}
