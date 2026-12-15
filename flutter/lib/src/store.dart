import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'item_sync.dart';
import 'model.dart';
import 'normalize.dart';
import 'platform.dart' as plat;
import 'util.dart';

/// Kunci preferensi sama dengan localStorage versi web.
class K {
  static const lang = 'cryopeta.lang';
  static const theme = 'cryopeta.theme';
  static const accent = 'cryopeta.accent';
  static const user = 'cryopeta.user';
  static const pin = 'cryopeta.pin';
  static const intro = 'cryopeta.intro';
  static const lastBackup = 'cryopeta.lastBackup';
  static const label = 'cryopeta.label';
  static const boxview = 'cryopeta.boxview';
  static const gsUrl = 'cryopeta.gsync.url';
  static const gsTs = 'cryopeta.gsync.ts';
  static const gsLast = 'cryopeta.gsync.last';
  static const cur = 'labsampel3d.v2.cur';
  static const migrated = 'cryopeta.flutter.migrated';
  static const updLast = 'cryopeta.upd.last';
}

class Store extends ChangeNotifier {
  late SharedPreferences prefs;
  J db = {'v': 2, 'cur': '', 'labs': <dynamic>[]};
  bool ready = false;
  bool hasData = false;
  final List<String> _undo = [];
  Timer? _saveT;

  /// Dipanggil setelah setiap simpan lokal (untuk sinkron Google).
  void Function()? afterSave;

  /// Pesan singkat ke layar (diisi oleh UI).
  void Function(String msg, {bool undo})? onToast;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    lang = prefs.getString(K.lang) == 'en' ? 'en' : 'id';
    String? raw;
    try {
      raw = await plat.readDb();
    } catch (_) {}
    if (raw != null && raw.isNotEmpty) {
      hasData = loadJson(raw, keepCur: true);
    }
    ready = true;
    notifyListeners();
  }

  /// Muat DB dari teks JSON ({v:2,labs} atau satu lab versi lama {units}). true bila berhasil.
  bool loadJson(String raw, {bool keepCur = false}) {
    try {
      final j = jsonDecode(raw);
      final d = parseDb(j);
      if (d == null) return false;
      final cur = keepCur ? (j is Map ? '${j['cur'] ?? ''}' : '') : '';
      final pref = prefs.getString(K.cur) ?? '';
      final labs = (d['labs'] as List).cast<J>();
      String pick = labs.first['id'];
      for (final c in [cur, pref, '${db['cur']}']) {
        if (labs.any((l) => l['id'] == c)) {
          pick = c;
          break;
        }
      }
      d['cur'] = pick;
      db = d;
      _undo.clear();
      hasData = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Ubah JSON apa pun yang dikenali versi web menjadi {v:2,cur,labs}.
  static J? parseDb(dynamic j) {
    if (j is! Map) return null;
    final m = j.cast<String, dynamic>();
    if (m['labs'] is List && (m['labs'] as List).isNotEmpty) {
      final labs = <dynamic>[];
      for (final l in m['labs'] as List) {
        if (l is Map) {
          final x = deepCopy(l) as J;
          x['units'] ??= <dynamic>[];
          x['log'] ??= <dynamic>[];
          if ('${x['id'] ?? ''}'.isEmpty) x['id'] = uid();
          labs.add(normalizeLab(x));
        }
      }
      if (labs.isEmpty) return null;
      return {'v': 2, 'cur': '${m['cur'] ?? ''}', 'labs': labs};
    }
    if (m['units'] is List) {
      final x = deepCopy(m) as J;
      if ('${x['id'] ?? ''}'.isEmpty) x['id'] = uid();
      normalizeLab(x);
      return {'v': 2, 'cur': x['id'], 'labs': <dynamic>[x]};
    }
    return null;
  }

  List<Lab> get labs => (db['labs'] as List).map((e) => Lab(e as J)).toList();

  Lab get lab {
    final l = (db['labs'] as List).cast<J>();
    return Lab(l.firstWhere((x) => x['id'] == db['cur'], orElse: () => l.first));
  }

  String get user => prefs.getString(K.user) ?? '';
  Future<void> setUser(String v) async {
    await prefs.setString(K.user, v.trim());
    notifyListeners();
  }

  String get dbJson => jsonEncode(db);

  void switchLab(String id) {
    if (!labs.any((l) => l.id == id)) return;
    db['cur'] = id;
    _undo.clear();
    prefs.setString(K.cur, id);
    save(sync: false);
    notifyListeners();
  }

  void addLabRaw(J l, {bool select = true}) {
    (db['labs'] as List).add(l);
    if (select) db['cur'] = l['id'];
    hasData = true;
    save();
    notifyListeners();
  }

  /// Ganti seluruh DB (pulihkan cadangan, data sinkron, mulai baru).
  void replaceDb(J d, {bool sync = true}) {
    db = d;
    _undo.clear();
    hasData = true;
    save(sync: sync);
    notifyListeners();
  }

  /// Ubah data lab aktif, catat di riwayat, simpan, dan tawarkan urungkan.
  void mutate(String msg, void Function() fn, {bool toast = true}) {
    final before = jsonEncode(lab.m);
    _undo.add(before);
    if (_undo.length > 30) _undo.removeAt(0);
    fn();
    stampChanges({'labs': [jsonDecode(before)]}, db, DateTime.now().millisecondsSinceEpoch, user);
    final log = lab.log;
    log.insert(0, <String, dynamic>{
      't': DateTime.now().millisecondsSinceEpoch,
      'm': msg,
      if (user.isNotEmpty) 'u': user,
    });
    if (log.length > 300) log.removeRange(300, log.length);
    save();
    notifyListeners();
    if (toast) onToast?.call(msg, undo: true);
  }

  bool get canUndo => _undo.isNotEmpty;

  void undo() {
    if (_undo.isEmpty) return;
    final p = jsonDecode(_undo.removeLast()) as J;
    final l = (db['labs'] as List);
    final i = l.indexWhere((x) => x['id'] == p['id']);
    if (i < 0) return;
    final beforeUndo = jsonEncode(db);
    l[i] = p;
    stampChanges(jsonDecode(beforeUndo) as J, db, DateTime.now().millisecondsSinceEpoch, user);
    (p['log'] as List).insert(0, <String, dynamic>{'t': DateTime.now().millisecondsSinceEpoch, 'm': 'Perubahan terakhir dibatalkan'});
    save();
    notifyListeners();
    onToast?.call(tr('Perubahan dibatalkan'));
  }

  /// Tulis ke penyimpanan (ditunda sebentar agar banyak perubahan cepat jadi satu tulis).
  void save({bool sync = true}) {
    if (sync) {
      prefs.setString(K.gsTs, '${DateTime.now().millisecondsSinceEpoch}');
    }
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 250), () async {
      try {
        await plat.writeDb(dbJson);
      } catch (e) {
        onToast?.call('Gagal menyimpan: $e');
      }
    });
    if (sync) afterSave?.call();
  }

  Future<void> flush() async {
    _saveT?.cancel();
    await plat.writeDb(dbJson);
  }

  void touch() => notifyListeners();

  /// Hapus semua lab di perangkat ini dan kembali ke layar pembuka.
  Future<void> resetAll() async {
    _saveT?.cancel();
    db = {'v': 2, 'cur': '', 'labs': <dynamic>[]};
    _undo.clear();
    hasData = false;
    await plat.writeDb('');
    for (final k in [K.intro, K.lastBackup, K.cur]) {
      await prefs.remove(k);
    }
    notifyListeners();
  }

  // ---- preferensi tampilan ----
  ThemeMode get themeMode {
    switch (prefs.getString(K.theme)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  String get themeKey => prefs.getString(K.theme) ?? 'auto';
  Future<void> setTheme(String t) async {
    await prefs.setString(K.theme, t);
    notifyListeners();
  }

  String get accentKey {
    final a = prefs.getString(K.accent) ?? 'blue';
    return const {'green': 'mint', 'purple': 'lilac', 'rose': 'pink'}[a] ?? a;
  }

  Future<void> setAccent(String a) async {
    await prefs.setString(K.accent, a);
    notifyListeners();
  }

  Future<void> setLang(String l) async {
    lang = l == 'en' ? 'en' : 'id';
    await prefs.setString(K.lang, lang);
    notifyListeners();
  }

  int get lastBackup => int.tryParse(prefs.getString(K.lastBackup) ?? '') ?? 0;
  Future<void> markBackup() async {
    await prefs.setString(K.lastBackup, '${DateTime.now().millisecondsSinceEpoch}');
    notifyListeners();
  }

  bool get backupDue {
    final n = lab.samples().isNotEmpty;
    final lb = lastBackup;
    return n && (lb == 0 || DateTime.now().millisecondsSinceEpoch - lb > 7 * 864e5);
  }

  String? get pin => prefs.getString(K.pin);
  bool pinOk(String v) => pin != null && pinHash(v) == pin;
  Future<void> setPin(String? v) async {
    if (v == null) {
      await prefs.remove(K.pin);
    } else {
      await prefs.setString(K.pin, pinHash(v));
    }
    notifyListeners();
  }

  String get boxView => prefs.getString(K.boxview) == 'list' ? 'list' : 'map';
  Future<void> setBoxView(String v) async {
    await prefs.setString(K.boxview, v);
    notifyListeners();
  }
}

final Store store = Store();
