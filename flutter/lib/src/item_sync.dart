// Sinkron per item: data dipecah menjadi item lab/kolom/unit/rak/kotak/sampel.
// Tiap item punya kunci stabil, waktu ubah (_u), pengubah (_by), dan urutan (_o).
// Penghapusan dicatat sebagai tombstone di lab['_del'] agar item tidak bangkit
// dari perangkat lain yang masih menyimpan salinan lama.
import 'dart:convert';

import 'model.dart';
import 'normalize.dart';

typedef Item = Map<String, dynamic>;

String _key(String type, String labId, String id) => '$type|$labId|$id';

Item _item(String type, String labId, String parent, String id, int ord, J data) => {
      'k': _key(type, labId, id),
      'type': type,
      'lab': labId,
      'parent': parent,
      'id': id,
      'ord': ord,
      'u': n(data['_u']),
      'by': s(data['_by']),
      'del': data['_del'] == true,
      'd': data,
    };

J _strip(J m, List<String> drop) {
  final o = deepCopy(m) as J;
  for (final k in drop) {
    o.remove(k);
  }
  return o;
}

/// Pecah seluruh DB menjadi item. Sampel identitasnya kotak+posisi.
List<Item> flattenDb(J db) {
  final out = <Item>[];
  final labs = (db['labs'] as List? ?? []).cast<J>();
  for (var li = 0; li < labs.length; li++) {
    final l = labs[li];
    final labId = s(l['id']);
    out.add(_item('lab', labId, '', labId, li, _strip(l, ['units', 'fields'])));
    final fields = (l['fields'] as List? ?? []).cast<J>();
    for (var i = 0; i < fields.length; i++) {
      out.add(_item('field', labId, labId, s(fields[i]['id']), i, deepCopy(fields[i]) as J));
    }
    final units = (l['units'] as List? ?? []).cast<J>();
    for (var ui = 0; ui < units.length; ui++) {
      final u = units[ui];
      out.add(_item('unit', labId, labId, s(u['id']), ui, _strip(u, ['racks'])));
      final racks = (u['racks'] as List? ?? []).cast<J>();
      for (var ri = 0; ri < racks.length; ri++) {
        final r = racks[ri];
        out.add(_item('rack', labId, s(u['id']), s(r['id']), ri, _strip(r, ['boxes'])));
        final boxes = (r['boxes'] as List? ?? []).cast<J>();
        for (var bi = 0; bi < boxes.length; bi++) {
          final b = boxes[bi];
          out.add(_item('box', labId, s(r['id']), s(b['id']), bi, _strip(b, ['s'])));
          final samples = (b['s'] as Map? ?? {}).cast<String, dynamic>();
          var si = 0;
          for (final pos in samples.keys) {
            out.add(_item('sample', labId, s(b['id']), '${b['id']}@$pos', si++,
                deepCopy(samples[pos]) as J));
          }
        }
      }
    }
    for (final d in (l['_del'] as List? ?? [])) {
      if (d is Map) {
        out.add({
          'k': s(d['k']),
          'type': s(d['type']),
          'lab': labId,
          'parent': s(d['parent']),
          'id': s(d['id']),
          'ord': 0,
          'u': n(d['u']),
          'by': s(d['by']),
          'del': true,
          'd': <String, dynamic>{'_u': n(d['u']), '_by': s(d['by']), '_del': true},
        });
      }
    }
  }
  return out;
}

String _sig(Item it) {
  final d = deepCopy(it['d']) as J;
  d.remove('_u');
  d.remove('_by');
  return jsonEncode([it['parent'], it['ord'], it['del'] == true, d]);
}

/// Cap waktu/pengubah pada item yang berubah antara DB lama dan baru, dan
/// catat tombstone untuk item yang hilang. Mengubah [after] di tempat.
/// Riwayat log lab tidak dihitung sebagai perubahan item lab.
void stampChanges(J before, J after, int now, String user) {
  final old = {for (final it in flattenDb(before)) s(it['k']): it};
  final neu = flattenDb(after);
  final newKeys = <String>{};
  // Peta kunci -> map data hidup di [after] untuk dicap.
  final live = <String, J>{};
  for (final l in (after['labs'] as List? ?? []).cast<J>()) {
    final labId = s(l['id']);
    live[_key('lab', labId, labId)] = l;
    for (final f in (l['fields'] as List? ?? []).cast<J>()) {
      live[_key('field', labId, s(f['id']))] = f;
    }
    for (final u in (l['units'] as List? ?? []).cast<J>()) {
      live[_key('unit', labId, s(u['id']))] = u;
      for (final r in (u['racks'] as List? ?? []).cast<J>()) {
        live[_key('rack', labId, s(r['id']))] = r;
        for (final b in (r['boxes'] as List? ?? []).cast<J>()) {
          live[_key('box', labId, s(b['id']))] = b;
          final samples = (b['s'] as Map? ?? {}).cast<String, dynamic>();
          for (final pos in samples.keys) {
            live[_key('sample', labId, '${b['id']}@$pos')] = samples[pos] as J;
          }
        }
      }
    }
  }
  for (final it in neu) {
    final k = s(it['k']);
    newKeys.add(k);
    if (it['del'] == true) continue;
    final o = old[k];
    final d = deepCopy(it['d']) as J;
    d.remove('log');
    final od = o == null ? null : (deepCopy(o['d']) as J..remove('log'));
    final changed = o == null ||
        o['parent'] != it['parent'] ||
        o['ord'] != it['ord'] ||
        jsonEncode(od) != jsonEncode(d);
    if (changed && live[k] != null) {
      live[k]!['_u'] = now;
      live[k]!['_by'] = user;
    }
  }
  // Item hilang -> tombstone pada lab pemiliknya.
  final labs = {for (final l in (after['labs'] as List? ?? []).cast<J>()) s(l['id']): l};
  for (final it in old.values) {
    final k = s(it['k']);
    if (newKeys.contains(k) || it['del'] == true) continue;
    final lab = labs[s(it['lab'])];
    if (lab == null) continue; // lab utuh hilang: tidak disinkronkan sebagai hapus
    final del = (lab['_del'] as List?) ?? <dynamic>[];
    del.removeWhere((d) => d is Map && d['k'] == k);
    del.add({'k': k, 'type': it['type'], 'parent': it['parent'], 'id': it['id'], 'u': now, 'by': user});
    lab['_del'] = del;
  }
}

/// Gabung dua daftar item: per kunci, _u terbesar menang; seri -> tombstone
/// menang, lalu isi yang lebih besar leksikografis (deterministik).
List<Item> mergeItems(List<Item> a, List<Item> b) {
  final m = <String, Item>{};
  for (final it in [...a, ...b]) {
    final k = s(it['k']);
    if (k.isEmpty) continue;
    final cur = m[k];
    if (cur == null || _wins(it, cur)) m[k] = it;
  }
  return m.values.toList();
}

bool _wins(Item x, Item y) {
  if (n(x['u']) != n(y['u'])) return n(x['u']) > n(y['u']);
  if ((x['del'] == true) != (y['del'] == true)) return x['del'] == true;
  return _sig(x).compareTo(_sig(y)) > 0;
}

/// Susun kembali DB dari item hasil gabungan. Item yatim (induk terhapus/tidak
/// ada) dibuang. Log lab digabung unik menurut waktu+pesan+oleh.
J rebuildDb(List<Item> items, {String cur = ''}) {
  final live = items.where((i) => i['del'] != true).toList()
    ..sort((a, b) => n(a['ord']).compareTo(n(b['ord'])));
  List<Item> of(String type, String parent) =>
      live.where((i) => i['type'] == type && i['parent'] == parent).toList();
  final labs = <J>[];
  for (final li in live.where((i) => i['type'] == 'lab')) {
    final lab = deepCopy(li['d']) as J;
    final labId = s(li['lab']);
    lab['fields'] = of('field', labId).map((i) => deepCopy(i['d'])).toList();
    lab['units'] = of('unit', labId).map((ui) {
      final u = deepCopy(ui['d']) as J;
      u['racks'] = of('rack', s(ui['id'])).map((ri) {
        final r = deepCopy(ri['d']) as J;
        r['boxes'] = of('box', s(ri['id'])).map((bi) {
          final b = deepCopy(bi['d']) as J;
          final sm = <String, dynamic>{};
          for (final si in of('sample', s(bi['id']))) {
            final id = s(si['id']);
            final pos = id.substring(id.indexOf('@') + 1);
            sm[pos] = deepCopy(si['d']);
          }
          b['s'] = sm;
          return b;
        }).toList();
        return r;
      }).toList();
      return u;
    }).toList();
    // Tombstone yang masih relevan dipertahankan agar hapus tidak bangkit.
    lab['_del'] = items
        .where((i) => i['del'] == true && i['lab'] == labId)
        .map((i) => {'k': i['k'], 'type': i['type'], 'parent': i['parent'], 'id': i['id'], 'u': i['u'], 'by': i['by']})
        .toList();
    if ((lab['_del'] as List).isEmpty) lab.remove('_del');
    labs.add(normalizeLab(lab));
  }
  if (labs.isEmpty) return {'v': 2, 'cur': '', 'labs': <dynamic>[]};
  final pick = labs.any((l) => l['id'] == cur) ? cur : s(labs.first['id']);
  return {'v': 2, 'cur': pick, 'labs': labs};
}

/// Gabung log dua DB (unik waktu+pesan+oleh), terbaru dulu, maks 300/lab.
void mergeLogs(J into, J from) {
  final byId = {for (final l in (into['labs'] as List).cast<J>()) s(l['id']): l};
  for (final l in (from['labs'] as List? ?? []).cast<J>()) {
    final t = byId[s(l['id'])];
    if (t == null) continue;
    final seen = <String>{};
    final all = <J>[];
    for (final g in [...(t['log'] as List? ?? []), ...(l['log'] as List? ?? [])]) {
      if (g is! Map) continue;
      final k = '${g['t']}|${g['m']}|${g['u'] ?? ''}';
      if (seen.add(k)) all.add(deepCopy(g) as J);
    }
    all.sort((a, b) => n(b['t']).compareTo(n(a['t'])));
    t['log'] = all.take(300).toList();
  }
}
