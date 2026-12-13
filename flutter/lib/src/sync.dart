// Sinkron Google: aplikasi <-> web app Apps Script milik pengguna. Versi terakhir menang (timestamp).
// Protokol sama dengan versi web: POST text/plain {action:'sync',ts,db:{v:2,labs}}.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'i18n.dart';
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
      final body = jsonEncode({
        'action': 'sync',
        'ts': ts,
        'db': {'v': 2, 'labs': store.db['labs']},
      });
      final req = http.Request('POST', Uri.parse(u))
        ..headers['Content-Type'] = 'text/plain;charset=utf-8'
        ..body = body
        ..followRedirects = false;
      // Apps Script menjawab POST dengan pengalihan 302 ke googleusercontent; ikuti dengan GET.
      final c = http.Client();
      http.Response res;
      try {
        var sr = await c.send(req).timeout(const Duration(seconds: 60));
        var hops = 0;
        while (sr.isRedirect && sr.headers['location'] != null && hops < 5) {
          final loc = Uri.parse(sr.headers['location']!);
          sr = await c.send(http.Request('GET', loc)).timeout(const Duration(seconds: 60));
          hops++;
        }
        res = await http.Response.fromStream(sr);
      } finally {
        c.close();
      }
      final r = await _json(res);
      if (r is! Map || r['ok'] != true) throw Exception((r is Map ? r['error'] : null) ?? 'jawaban tidak dikenali');
      String? msg;
      final rdb = r['db'];
      if (r['newer'] == true && rdb is Map && rdb['labs'] is List && (rdb['labs'] as List).isNotEmpty) {
        final d = Store.parseDb(rdb);
        if (d != null) {
          final cur = store.db['cur'];
          if ((d['labs'] as List).any((l) => l['id'] == cur)) d['cur'] = cur;
          if ((d['cur'] as String).isEmpty) d['cur'] = (d['labs'] as List).first['id'];
          store.replaceDb(d, sync: false);
          await store.prefs.setString(K.gsTs, '${r['ts'] ?? DateTime.now().millisecondsSinceEpoch}');
          msg = tr('Data yang lebih baru dari Google dimuat.');
        }
      }
      await store.prefs.setString(K.gsLast, '${DateTime.now().millisecondsSinceEpoch}');
      status = tr('Tersinkron ke Google');
      return manual ? (msg ?? tr('Sudah tersinkron ke Google.')) : msg;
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
