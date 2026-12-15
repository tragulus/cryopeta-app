// Sinkron Google per item: tiap lab/unit/rak/kotak/sampel digabung sendiri di
// server (terbaru menang per item), jadi banyak pengguna bisa bekerja bersamaan
// di kotak berbeda. Protokol: POST text/plain {action:'sync2',user,items}.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'i18n.dart';
import 'item_sync.dart';
import 'model.dart';
import 'store.dart';
import 'util.dart';

class GSync {
  static final RegExp urlRe = RegExp(r'^https://script\.google\.com/macros/s/[\w-]+/exec$');
  bool busy = false;
  Timer? _t;
  String status = '';

  String get url => store.prefs.getString(K.gsUrl) ?? '';
  int get ts => int.tryParse(store.prefs.getString(K.gsTs) ?? '') ?? 0;
  int get last => int.tryParse(store.prefs.getString(K.gsLast) ?? '') ?? 0;

  String statusText() {
    if (url.isEmpty) return tr('Belum terhubung.');
    if (last > 0) return tr('Terhubung. Sinkron terakhir {d}.', {'d': fmtDateTime(last, en: isEn)});
    return tr('Terhubung. Tekan "Sinkron sekarang" untuk sinkron pertama.');
  }

  Future<dynamic> _json(http.Response r) async {
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<void> test(String u) async {
    final r = await _json(await http.get(Uri.parse('$u?action=ping')).timeout(const Duration(seconds: 25)));
    if (r is! Map || r['app'] != 'cryopeta') throw Exception(isEn ? 'not a CryoPeta web app' : 'bukan web app CryoPeta');
  }

  Future<void> connect(String u) async {
    u = u.trim();
    if (!urlRe.hasMatch(u)) throw Exception(tr('URL harus berbentuk https://script.google.com/macros/s/…/exec'));
    await test(u);
    await store.prefs.setString(K.gsUrl, u);
    if (ts == 0) await store.prefs.setString(K.gsTs, '${DateTime.now().millisecondsSinceEpoch}');
    store.touch();
  }

  Future<void> disconnect() async {
    await store.prefs.remove(K.gsUrl);
    await store.prefs.remove(K.gsLast);
    store.touch();
  }


  Future<dynamic> _post(Map<String, dynamic> payload) async {
    final req = http.Request('POST', Uri.parse(url))
      ..headers['Content-Type'] = 'text/plain;charset=utf-8'
      ..body = jsonEncode(payload)
      ..followRedirects = false;
    final c = http.Client();
    try {
      var sr = await c.send(req).timeout(const Duration(seconds: 60));
      var hops = 0;
      while (sr.isRedirect && sr.headers['location'] != null && hops < 5) {
        sr = await c.send(http.Request('GET', Uri.parse(sr.headers['location']!)))
            .timeout(const Duration(seconds: 60));
        hops++;
      }
      final r = await _json(await http.Response.fromStream(sr));
      if (r is! Map || r['ok'] != true) {
        throw Exception((r is Map ? r['error'] : null) ?? 'jawaban tidak dikenali');
      }
      return r;
    } finally {
      c.close();
    }
  }

  /// Daftar tanggal snapshot backup harian di server.
  Future<List<String>> backups() async {
    final r = await _post({'action': 'backups'});
    return ((r['dates'] as List?) ?? []).map((e) => '$e').toList();
  }

  /// Pulihkan snapshot backup tanggal tertentu (yyyy-MM-dd) dari server.
  Future<void> restoreBackup(String date) async {
    final r = await _post({'action': 'restore', 'date': date, 'user': store.user});
    _applyItems(r);
  }

  void _applyItems(dynamic r) {
    final items = ((r['items'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    if (items.isEmpty) return;
    final merged = mergeItems(flattenDb(store.db), items);
    final d = rebuildDb(merged, cur: '${store.db['cur'] ?? ''}');
    if ((d['labs'] as List).isEmpty) return;
    mergeLogs(d, store.db);
    store.replaceDb(d, sync: false);
  }

  void queue() {
    if (url.isEmpty) return;
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 1500), () => sync(false));
  }

  /// Kembalikan pesan untuk pengguna bila manual.
  Future<String?> sync(bool manual) async {
    final u = url;
    if (u.isEmpty || busy) return null;
    busy = true;
    status = tr('Menyinkronkan ke Google…');
    store.touch();
    try {
      final r = await _post({
        'action': 'sync2',
        'user': store.user,
        'items': flattenDb(store.db),
      });
      _applyItems(r);
      await store.prefs.setString(K.gsTs, '${r['ts'] ?? DateTime.now().millisecondsSinceEpoch}');
      await store.prefs.setString(K.gsLast, '${DateTime.now().millisecondsSinceEpoch}');
      status = tr('Tersinkron ke Google');
      return manual ? tr('Sudah tersinkron ke Google.') : null;
    } catch (e) {
      status = tr('Sinkron Google gagal');
      return manual ? tr('Sinkron gagal: {e}', {'e': '$e'.replaceFirst('Exception: ', '')}) : null;
    } finally {
      busy = false;
      store.touch();
    }
  }
}

final GSync gsync = GSync();

/// Dipakai saat DB diganti agar lab aktif tetap.
J? pickCur(J d, String cur) => d;
