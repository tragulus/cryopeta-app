// Perubahan data lab, sama dengan ACT/FORM versi web.
import 'dart:math';

import 'consts.dart';
import 'i18n.dart';
import 'model.dart';
import 'normalize.dart';
import 'store.dart';
import 'util.dart';

int get nowMs => DateTime.now().millisecondsSinceEpoch;

void toast(String m) => store.onToast?.call(m);

Lab get L => store.lab;

String _nextCol(List<String> used) =>
    typePalette.firstWhere((c) => !used.contains(c), orElse: () => typePalette[used.length % typePalette.length]);

/// Tambah jenis sampel (lewati yang sudah ada). Kembalikan jumlah yang ditambah.
int addTypesRaw(Lab l, List<String> names, List<String?> cols) {
  var k = 0;
  for (var i = 0; i < names.length; i++) {
    var nm = names[i].replaceAll(RegExp(r'\s+'), ' ').trim();
    if (nm.length > 60) nm = nm.substring(0, 60);
    if (nm.isEmpty || l.types.any((t) => t[0].toLowerCase() == nm.toLowerCase())) continue;
    final c = i < cols.length && hexOk(cols[i]) ? cols[i]!.trim().toLowerCase() : _nextCol(l.types.map((t) => t[1]).toList());
    l.rawTypes.add(<dynamic>[nm, c]);
    k++;
  }
  return k;
}

class Size {
  final String kind;
  final int rows, cols;
  const Size(this.kind, this.rows, this.cols);
  J toJson() => {'kind': kind, 'rows': rows, 'cols': cols};
}

Size sizeOf(String kindKey, {String shape = 'box', int rows = 9, int cols = 9}) {
  if (kindKey == 'custom') {
    if (shape == 'straw') return Size('straw', 1, cols.clamp(1, 24));
    return Size(shape == 'plate' ? 'plate' : 'box', rows.clamp(1, 26), cols.clamp(1, 24));
  }
  final k = kindByKey(kindKey) ?? kinds.first;
  return Size(k.shape, k.rows, k.cols);
}

// ---------------- unit ----------------
class UnitSpec {
  String name = '', type = 'upright', temp = '-80 °C', code = '', serial = '', kind = 'box9';
  String? style, photo;
  int racks = 5, cap = 5, deep = 1, stack = 1;
  bool fill = false, withDeep = false;
  Size? custom;
}

String addUnit(UnitSpec f) {
  final n = f.racks.clamp(1, 40), cap = f.cap.clamp(1, capMax);
  final size = f.kind == 'custom' ? (f.custom ?? const Size('box', 9, 9)) : sizeOf(f.kind);
  var k = L.boxes().length;
  final en = isEn;
  final u = <String, dynamic>{
    'id': uid(),
    'name': f.name.trim(),
    'type': f.type,
    'code': f.code.trim(),
    'serial': f.serial.trim(),
    if (f.photo != null && f.photo!.isNotEmpty) 'photo': f.photo,
    'temp': f.temp.trim(),
    if (f.type == 'ln2' && (f.style == 'semen' || f.style == 'cell')) 'style': f.style,
    'rackCap': cap,
    'boxSize': f.kind,
    'racks': List<dynamic>.generate(n, (i) {
      final rn = f.type == 'bench'
          ? (n > 1 ? 'Area ${i + 1}' : (en ? 'Bench' : 'Meja'))
          : size.kind == 'straw'
              ? '${en ? 'Canister' : 'Kanister'} ${i + 1}'
              : '${en ? 'Rack' : 'Rak'} ${i + 1}';
      return <String, dynamic>{
        'id': uid(),
        'name': rn,
        'cap': cap,
        if (f.withDeep) 'deep': f.deep.clamp(1, 4),
        if (f.withDeep) 'stack': f.stack.clamp(1, 6),
        'boxes': f.fill
            ? List<dynamic>.generate(cap, (j) => <String, dynamic>{
                  'id': uid(),
                  'name': size.kind == 'straw' ? '${en ? 'C' : 'K'}${i + 1}-Goblet ${j + 1}' : 'R${i + 1}-${en ? 'B' : 'K'}${j + 1}',
                  ...size.toJson(),
                  'color': boxColors[k++ % 6],
                  's': <String, dynamic>{},
                })
            : <dynamic>[],
      };
    }),
  };
  if (f.kind == 'custom') u['custom'] = size.toJson();
  store.mutate('Unit ${f.name.trim()} ditambahkan ($n rak × $cap kotak)', () => L.rawUnits.add(u));
  return u['id'];
}

bool editUnit(Unit u, UnitSpec f, {bool applyAll = false}) {
  final n = f.racks.clamp(1, 40), cap = f.cap.clamp(1, capMax);
  final rs = u.racks;
  if (n < rs.length) {
    final full = rs.sublist(n).where((r) => r.rawBoxes.isNotEmpty).toList();
    if (full.isNotEmpty) {
      toast('Tidak bisa mengurangi rak: ${full.map((r) => r.name).join(', ')} masih berisi kotak');
      return false;
    }
  }
  if (applyAll) {
    for (final r in rs.take(n)) {
      if (r.rawBoxes.length > cap) {
        toast('${r.name} berisi ${r.rawBoxes.length} kotak, lebih dari $cap');
        return false;
      }
    }
  }
  store.mutate('Unit ${u.name} diperbarui ($n rak × $cap kotak)', () {
    final m = u.m;
    m['name'] = f.name.trim();
    m['code'] = f.code.trim();
    m['serial'] = f.serial.trim();
    if (f.photo == '__del') {
      m.remove('photo');
    } else if (f.photo != null && f.photo!.isNotEmpty) {
      m['photo'] = f.photo;
    }
    m['type'] = f.type;
    m['temp'] = f.temp.trim();
    m['rackCap'] = cap;
    m['boxSize'] = f.kind;
    if (f.kind == 'custom') m['custom'] = (f.custom ?? const Size('box', 9, 9)).toJson();
    if (f.type == 'ln2' && (f.style == 'semen' || f.style == 'cell')) {
      m['style'] = f.style;
    }
    final dp = f.deep.clamp(1, 4), stk = f.stack.clamp(1, 6);
    final racks = m['racks'] as List;
    if (racks.length > n) racks.removeRange(n, racks.length);
    while (racks.length < n) {
      racks.add(<String, dynamic>{'id': uid(), 'name': 'Rak ${racks.length + 1}', 'cap': cap, 'deep': dp, 'stack': stk, 'boxes': <dynamic>[]});
    }
    if (applyAll) {
      for (final r in racks.cast<J>()) {
        r['cap'] = cap;
        if (f.withDeep) {
          r['deep'] = dp;
          r['stack'] = stk;
        }
      }
    }
  });
  return true;
}

void deleteUnit(Unit u) {
  store.mutate('Unit ${u.name} dihapus', () => L.rawUnits.removeWhere((x) => x['id'] == u.id));
}

// ---------------- rak ----------------
void addRack(Unit u) {
  final nm = '${trData(u.words.R)} ${u.racks.length + 1}';
  store.mutate('$nm ditambahkan ke ${u.name}',
      () => u.rawRacks.add(<String, dynamic>{'id': uid(), 'name': nm, 'cap': u.rackCap, 'boxes': <dynamic>[]}));
}

bool editRack(Rack r, String name, int cap, int deep, int stack) {
  final c = cap.clamp(1, capMax);
  if (c < r.rawBoxes.length) {
    toast('Rak berisi ${r.rawBoxes.length} kotak; kapasitas minimal ${r.rawBoxes.length}');
    return false;
  }
  final dp = deep.clamp(1, 4), st = stack.clamp(1, 6);
  store.mutate('${r.name} diperbarui ($c kotak${dp > 1 ? ', $dp baris' : ''}${st > 1 ? ', $st tumpuk' : ''})', () {
    r.m['name'] = name.trim().isEmpty ? r.name : name.trim();
    r.m['cap'] = c;
    r.m['deep'] = dp;
    r.m['stack'] = st;
  });
  return true;
}

bool deleteRack(Unit u, Rack r) {
  if (r.rawBoxes.isNotEmpty) {
    toast('${r.name} masih berisi ${r.rawBoxes.length} kotak. Pindahkan atau hapus kotaknya dulu.');
    return false;
  }
  store.mutate('${r.name} dihapus dari ${u.name}', () => u.rawRacks.removeWhere((x) => x['id'] == r.id));
  return true;
}

// ---------------- kotak ----------------
String? addBox(Unit u, String? rackId, String name, Size size, String color) {
  if (size.kind == 'straw' && u.type != 'ln2') {
    toast(tr('Goblet straw hanya bisa disimpan di tangki LN2.'));
    return null;
  }
  Rack? r;
  if (rackId != null) {
    r = u.racks.firstWhere((x) => x.id == rackId);
    if (r.full) {
      toast('${r.name} penuh (${r.cap} kotak)');
      return null;
    }
  }
  final b = <String, dynamic>{'id': uid(), 'name': name.trim(), ...size.toJson(), 'color': color, 's': <String, dynamic>{}};
  store.mutate('${b['name']} ditambahkan ke ${u.name}', () {
    var target = r;
    if (target == null) {
      final nr = <String, dynamic>{'id': uid(), 'name': '${trData(u.words.R)} ${u.racks.length + 1}', 'cap': u.rackCap, 'boxes': <dynamic>[]};
      u.rawRacks.add(nr);
      target = Rack(nr);
    }
    target.rawBoxes.add(b);
  });
  return b['id'];
}

bool editBox(Box b, String name, Size size, String color) {
  final bad = b.raw.keys.where((p) {
    final q = parsePos(p);
    return q == null || q[0] >= size.rows || q[1] >= size.cols;
  }).toList();
  if (bad.isNotEmpty) {
    toast('Ukuran terlalu kecil: ${bad.length} sampel di luar grid (mis. ${bad.first})');
    return false;
  }
  store.mutate('Kotak ${b.name} diperbarui', () {
    b.m['name'] = name.trim().isEmpty ? b.name : name.trim();
    b.m['color'] = color;
    b.m.addAll(size.toJson());
  });
  return true;
}

void deleteBox(BoxRef x) {
  store.mutate('Kotak ${x.b.name} dihapus (${x.b.count} sampel)', () => x.r.rawBoxes.removeWhere((e) => e['id'] == x.b.id));
}

bool moveBox(String boxId, String rackId) {
  final x = L.findBox(boxId), t = L.findRack(rackId);
  if (x == null || t == null) return false;
  if (t.r.full) {
    toast('${t.r.name} penuh');
    return false;
  }
  if (x.b.isStraw && t.u.type != 'ln2' && !t.u.isBench) {
    toast(tr('Goblet straw hanya bisa disimpan di tangki LN2.'));
    return false;
  }
  final toBench = t.u.isBench, fromBench = x.u.isBench;
  store.mutate('Kotak ${x.b.name} dipindah ${x.u.name} › ${x.r.name} → ${t.u.name} › ${t.r.name}', () {
    x.r.rawBoxes.removeWhere((e) => e['id'] == x.b.id);
    t.r.rawBoxes.add(x.b.m);
    if (toBench && !fromBench) {
      x.b.m['home'] = x.r.id;
      x.b.m['outAt'] = nowMs;
      for (final o in x.b.raw.values) {
        (o as J)['ft'] = n(o['ft']) + 1;
      }
    } else if (!toBench) {
      x.b.m.remove('home');
      x.b.m.remove('outAt');
    }
  });
  return true;
}

bool boxToBench(String boxId) {
  Rack? t;
  for (final u in L.units.where((u) => u.isBench)) {
    for (final r in u.racks) {
      if (!r.full) {
        t = r;
        break;
      }
    }
    if (t != null) break;
  }
  if (t == null) {
    toast(tr('Meja kerja penuh. Tambah kapasitasnya lewat "atur".'));
    return false;
  }
  return moveBox(boxId, t.id);
}

// ---------------- sampel ----------------
class SampleData {
  String name = '', type = '', owner = '', date = '', exp = '', qty = '', notes = '';
  J x = {};
  int ft = 0;
  SampleData();
  SampleData.of(Sample s)
      : name = s.name,
        type = s.type,
        owner = s.owner,
        date = s.date,
        exp = s.exp,
        qty = s.qty,
        notes = s.notes,
        x = Map<String, dynamic>.from(s.x),
        ft = s.ft;
  J base() => <String, dynamic>{
        'name': name.trim(),
        'type': type,
        'owner': owner.trim(),
        'date': date,
        'exp': exp,
        'qty': qty.trim(),
        'notes': notes.trim(),
        'x': Map<String, dynamic>.from(x..removeWhere((k, v) => '$v'.trim().isEmpty)),
      };
}

/// Simpan n tabung mulai dari pos0. Kembalikan posisi yang terisi.
List<String> saveNew(String boxId, String pos0, SampleData d, int count) {
  final x = L.findBox(boxId)!;
  final b = x.b;
  final nn = count.clamp(1, 100);
  final ps = <String>[];
  final st = parsePos(pos0) ?? [0, 0];
  for (var i = st[0] * b.cols + st[1]; i < b.capacity && ps.length < nn; i++) {
    final p = posName(i ~/ b.cols, i % b.cols);
    if (!b.raw.containsKey(p)) ps.add(p);
  }
  if (ps.isEmpty) {
    toast(tr('Kotak ini sudah penuh'));
    return ps;
  }
  if (ps.length < nn) toast('Hanya ${ps.length} posisi kosong tersisa setelah $pos0');
  final base = d.base();
  store.mutate(
      ps.length > 1
          ? '${ps.length} tabung ${base['name']} disimpan di ${b.name} ${ps.first}–${ps.last}'
          : '${base['name']} disimpan di ${b.name} ${ps.first}', () {
    for (var i = 0; i < ps.length; i++) {
      b.raw[ps[i]] = <String, dynamic>{
        ...base,
        'x': Map<String, dynamic>.from(base['x'] as Map),
        'name': nn > 1 ? '${base['name']}-${i + 1}' : base['name'],
      };
    }
  });
  return ps;
}

void editSample(Box b, String pos, SampleData d) {
  final s = b.raw[pos] as J;
  store.mutate('${s['name']} diperbarui', () {
    s.addAll(d.base());
    if (d.ft > 0) {
      s['ft'] = d.ft;
    } else {
      s.remove('ft');
    }
  });
}

bool useQty(Box b, String pos, String used) {
  final s = b.raw[pos] as J;
  final r = qtyMinus('${s['qty'] ?? ''}', used);
  if (r == null) {
    toast(tr('Isi jumlah yang dipakai, mis. 50'));
    return false;
  }
  store.mutate('${s['name']}: dipakai ${r.used}, sisa ${r.left}', () => s['qty'] = r.left);
  return true;
}

void takeSample(Box b, String pos) {
  final s = b.raw[pos] as J;
  if (s['outAt'] != null) return;
  final u = store.user;
  store.mutate(u.isNotEmpty ? '${s['name']} diambil oleh $u' : '${s['name']} diambil', () {
    s['outAt'] = nowMs;
    if (u.isNotEmpty) {
      s['outBy'] = u;
    } else {
      s.remove('outBy');
    }
    s['ft'] = n(s['ft']) + 1;
  });
}

void depleteSample(Box b, String pos) {
  final s = b.raw[pos] as J;
  store.mutate('${s['name']} habis dipakai, dikeluarkan dari ${b.name} ${b.posLabel(pos)}', () => b.raw.remove(pos));
}

void deleteSample(Box b, String pos) {
  final s = b.raw[pos] as J;
  store.mutate('${s['name']} dihapus dari ${b.name} ${b.posLabel(pos)}', () => b.raw.remove(pos));
}

/// Kembalikan sampel yang diambil. Kembalikan (boxId,pos) tempat sampel sekarang, atau null bila gagal.
(String, String)? returnSample(String boxId, String from) {
  final x = L.findBox(boxId);
  if (x == null) return null;
  final s = x.b.raw[from] as J?;
  if (s == null) return null;
  final home = s['home'];
  if (home is! Map) {
    store.mutate('${s['name']} dikembalikan', () {
      s.remove('outAt');
      s.remove('outBy');
    });
    return (boxId, from);
  }
  final h = L.findBox('${home['box']}');
  final hp = '${home['pos']}';
  if (h == null || h.b.raw.containsKey(hp)) {
    toast(tr('Posisi asal sudah terisi atau kotaknya tidak ada. Pakai "Pindahkan".'));
    return null;
  }
  store.mutate('${s['name']} dikembalikan ke ${h.b.name} ${h.b.posLabel(hp)}', () {
    h.b.raw[hp] = s;
    x.b.raw.remove(from);
    s.remove('home');
    s.remove('outAt');
    s.remove('outBy');
  });
  return (h.b.id, hp);
}

(String, String)? benchSample(String boxId, String p) {
  final x = L.findBox(boxId)!;
  final s = x.b.raw[p] as J;
  BoxRef? t;
  for (final y in L.boxes()) {
    if (y.u.isBench && y.b.count < y.b.capacity) {
      t = y;
      break;
    }
  }
  if (t == null) {
    toast(tr('Belum ada kotak/plate kosong di meja kerja. Tambahkan dulu lewat unit Meja kerja.'));
    return null;
  }
  final tp = t.b.firstEmpty()!;
  final u = store.user;
  store.mutate('${s['name']} dibawa ke meja kerja (${t.b.name} $tp)', () {
    t!.b.raw[tp] = s;
    x.b.raw.remove(p);
    final was = s['outAt'] != null;
    s['home'] = <String, dynamic>{'box': boxId, 'pos': p};
    s['outAt'] = nowMs;
    if (u.isNotEmpty) s['outBy'] = u;
    s['ft'] = n(s['ft']) + (was ? 0 : 1);
  });
  return (t.b.id, tp);
}

bool moveSample(String fromBox, String fromPos, String toBox, String toPos) {
  final from = L.findBox(fromBox)!, to = L.findBox(toBox)!;
  if (toPos.isEmpty || to.b.raw.containsKey(toPos)) {
    toast(tr('Pilih posisi tujuan yang kosong'));
    return false;
  }
  final s = from.b.raw[fromPos] as J;
  final u = store.user;
  store.mutate('${s['name']} dipindah ${from.b.name} $fromPos → ${to.b.name} $toPos', () {
    to.b.raw[toPos] = s;
    from.b.raw.remove(fromPos);
    if (to.u.isBench && !from.u.isBench && from.b.outAt == null) {
      s['home'] = <String, dynamic>{'box': from.b.id, 'pos': fromPos};
      s['outAt'] = nowMs;
      if (u.isNotEmpty) s['outBy'] = u;
    } else if (!to.u.isBench) {
      s.remove('home');
      s.remove('outAt');
      s.remove('outBy');
    }
  });
  return true;
}

/// Daftar sampel/kotak yang sedang di luar, terlama dulu.
List<({String k, BoxRef x, String? p, int t})> outList() {
  final o = <({String k, BoxRef x, String? p, int t})>[];
  for (final x in L.boxes()) {
    if (x.b.outAt != null) o.add((k: 'box', x: x, p: null, t: x.b.outAt!));
    x.b.samples.forEach((p, s) {
      if (s.outAt != null) o.add((k: 's', x: x, p: p, t: s.outAt!));
    });
  }
  o.sort((a, b) => a.t.compareTo(b.t));
  return o;
}

// ---------------- lab ----------------
bool newLab(String name, String mode) {
  name = name.trim();
  if (name.isEmpty) {
    toast(tr('Isi nama lab dulu'));
    return false;
  }
  if (store.labs.any((l) => l.name.toLowerCase() == name.toLowerCase())) {
    toast(tr('Nama lab sudah dipakai'));
    return false;
  }
  J l;
  if (mode == 'sample') {
    l = demoLab!;
    l['lab'] = name;
  } else if (mode == 'copy') {
    final c = deepCopy(L.m) as J;
    l = <String, dynamic>{
      'lab': name,
      'fields': c['fields'],
      'types': c['types'],
      'units': (c['units'] as List).map((u) {
        u['id'] = uid();
        for (final r in u['racks'] as List) {
          r['id'] = uid();
          for (final b in r['boxes'] as List) {
            b['id'] = uid();
            b['s'] = <String, dynamic>{};
            b.remove('home');
            b.remove('outAt');
          }
        }
        return u;
      }).toList(),
    };
  } else {
    l = <String, dynamic>{'lab': name, 'units': <dynamic>[]};
  }
  l['id'] = uid();
  l['log'] = <dynamic>[
    {'t': nowMs, 'm': 'Lab $name dibuat${mode == 'copy' ? ' (salinan konfigurasi ${L.name})' : mode == 'sample' ? ' dengan data contoh' : ''}'}
  ];
  normalizeLab(l);
  store.addLabRaw(l);
  toast('Lab $name dibuat');
  return true;
}

bool renameLab(String nm) {
  nm = nm.trim();
  if (nm.isEmpty) return false;
  if (store.labs.any((l) => l.id != L.id && l.name.toLowerCase() == nm.toLowerCase())) {
    toast(tr('Nama lab sudah dipakai'));
    return false;
  }
  store.mutate('Nama lab diubah menjadi $nm', () => L.m['lab'] = nm);
  return true;
}

bool deleteLab() {
  if (store.labs.length < 2) {
    toast(tr('Minimal harus ada satu lab'));
    return false;
  }
  final nm = L.name, id = L.id;
  (store.db['labs'] as List).removeWhere((l) => l['id'] == id);
  store.db['cur'] = store.labs.first.id;
  store.save();
  store.touch();
  toast('Lab $nm dihapus');
  return true;
}

/// Data contoh (diisi dari aset saat aplikasi mulai).
J? Function() demoLabFactory = () => null;
J? get demoLab => demoLabFactory();

void resetToDemo() {
  final d = demoLab;
  if (d == null) return;
  store.mutate('Data contoh dipulihkan', () {
    final keepLog = L.log.toList(), nm = L.name;
    d['id'] = L.id;
    L.m
      ..clear()
      ..addAll(d);
    L.m['log'] = keepLog;
    L.m['lab'] = nm;
  });
}

void wipeLab() => store.mutate('Semua data dikosongkan', () => L.m['units'] = <dynamic>[]);

// ---------------- jenis & kolom ----------------
bool addType(String nm, String? col) {
  nm = nm.trim();
  if (nm.isEmpty) return false;
  if (L.types.any((t) => t[0].toLowerCase() == nm.toLowerCase())) {
    toast('Jenis $nm sudah ada');
    return false;
  }
  store.mutate('Jenis $nm ditambahkan', () => addTypesRaw(L, [nm], [col]));
  return true;
}

bool saveTypes(List<String> olds, List<String> names, List<String> cols) {
  final ns = names.map((x) => x.replaceAll(RegExp(r'\s+'), ' ').trim()).toList();
  if (ns.any((x) => x.isEmpty)) {
    toast(tr('Nama jenis tidak boleh kosong'));
    return false;
  }
  if (ns.map((x) => x.toLowerCase()).toSet().length != ns.length) {
    toast(tr('Ada nama jenis yang sama'));
    return false;
  }
  final ren = <String, String>{};
  for (var i = 0; i < olds.length; i++) {
    if (olds[i] != ns[i]) ren[olds[i]] = ns[i];
  }
  var moved = 0;
  store.mutate(
      ren.isNotEmpty ? 'Jenis sampel diubah: ${ren.entries.map((e) => '${e.key} → ${e.value}').join(', ')}' : 'Warna jenis sampel diubah',
      () {
    L.m['types'] = List<dynamic>.generate(ns.length, (i) => <dynamic>[ns[i], hexOk(cols[i]) ? cols[i] : '#94a3b8']);
    if (ren.isNotEmpty) {
      for (final x in L.boxes()) {
        for (final s in x.b.raw.values) {
          final t = '${(s as J)['type']}';
          if (ren.containsKey(t)) {
            s['type'] = ren[t];
            moved++;
          }
        }
      }
    }
  });
  if (moved > 0) toast('$moved sampel ikut diganti jenisnya');
  return true;
}

bool deleteType(int i) {
  if (L.types.length < 2) {
    toast(tr('Sisakan minimal satu jenis'));
    return false;
  }
  final t = L.types[i];
  store.mutate('Jenis ${t[0]} dihapus', () => L.rawTypes.removeAt(i));
  return true;
}

bool addField(String label, String type, String options) {
  label = label.trim();
  if (label.isEmpty) return false;
  if (L.fields.any((f) => '${f['label']}'.toLowerCase() == label.toLowerCase())) {
    toast('Kolom $label sudah ada');
    return false;
  }
  final opts = type == 'select' ? options.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList() : null;
  if (type == 'select' && opts!.isEmpty) {
    toast(tr('Isi minimal satu pilihan'));
    return false;
  }
  store.mutate('Kolom $label ditambahkan',
      () => (L.m['fields'] as List).add(<String, dynamic>{'id': uid(), 'label': label, 'type': type, if (opts != null) 'options': opts}));
  return true;
}

void deleteField(String id) {
  final fd = L.fields.firstWhere((f) => f['id'] == id);
  store.mutate('Kolom ${fd['label']} dihapus', () {
    (L.m['fields'] as List).removeWhere((f) => f['id'] == id);
    for (final x in L.boxes()) {
      for (final s in x.b.raw.values) {
        final xx = (s as J)['x'];
        if (xx is Map) xx.remove(id);
      }
    }
  });
}

void setLogo(String? dataUrl) {
  store.mutate(dataUrl == null ? 'Logo lab dihapus' : 'Logo lab diganti', () {
    if (dataUrl == null) {
      L.m.remove('logo');
    } else {
      L.m['logo'] = dataUrl;
    }
  });
}

/// Ringkasan "Kapasitas: r rak × c kotak = … posisi tabung".
String capSummary(int r, int c, int p) =>
    '${tr('Kapasitas')}: $r × $c = ${r * c} ${tr('kotak')} · ${r * c * p} ${isEn ? 'tube positions' : 'posisi tabung'}';

int maxOf(Iterable<int> xs) => xs.fold(0, max);
