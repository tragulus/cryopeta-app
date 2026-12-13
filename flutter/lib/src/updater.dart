// Pembaruan otomatis: baca daftar rilis GitHub, unduh APK, pasang lewat Android.
// Sama dengan versi Java: rilis bertag android-v<versi>, berkas cryopeta-<versi>.apk.
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'consts.dart';
import 'platform.dart' as plat;
import 'store.dart';

int cmpVer(String a, String b) {
  final x = a.split('.').map((e) => int.tryParse(e) ?? 0).toList(), y = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  for (var i = 0; i < 3; i++) {
    final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
    if (p != q) return p.compareTo(q);
  }
  return 0;
}

class Updater extends ChangeNotifier {
  static final Updater i = Updater._();
  Updater._();

  String current = '';
  String? latest; // versi lebih baru yang tersedia
  bool checking = false;
  double? progress; // 0..1 saat mengunduh
  String? error;

  bool get supported => !kIsWeb && plat.isAndroid;
  String apkUrl(String v) => 'https://github.com/$releaseRepo/releases/download/android-v$v/cryopeta-$v.apk';

  Future<void> loadVersion() async {
    if (current.isEmpty) current = await plat.appVersion();
  }

  /// Cek rilis baru. Kembalikan versi baru, atau null bila sudah terbaru.
  Future<String?> check() async {
    if (!supported) return null;
    await loadVersion();
    checking = true;
    error = null;
    notifyListeners();
    try {
      final r = await http.get(Uri.parse('https://github.com/$releaseRepo/releases.atom'), headers: {'User-Agent': 'CryoPeta-Android'}).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      String? best;
      for (final m in RegExp(r'/releases/tag/android-v([0-9.]+)').allMatches(r.body)) {
        final v = m.group(1)!.replaceAll(RegExp(r'\.+$'), '');
        if (best == null || cmpVer(v, best) > 0) best = v;
      }
      await store.prefs.setString(K.updLast, '${DateTime.now().millisecondsSinceEpoch}');
      latest = best != null && current.isNotEmpty && cmpVer(best, current) > 0 ? best : null;
      return latest;
    } catch (e) {
      error = '$e';
      return null;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  /// Cek otomatis paling sering sekali per 20 jam.
  Future<String?> autoCheck() async {
    if (!supported) return null;
    final last = int.tryParse(store.prefs.getString(K.updLast) ?? '') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - last < 20 * 3600 * 1000) return null;
    return check();
  }

  Future<void> openInstallSettings() => plat.openInstallSettings();

  /// Unduh lalu buka penginstal. Kembalikan false bila izin pasang belum diberikan.
  Future<bool> install(String v) async {
    if (!await plat.canInstallPackages()) return false;
    progress = 0;
    error = null;
    notifyListeners();
    try {
      final path = await plat.downloadTo(apkUrl(v), 'cryopeta-$v.apk', (p) {
        progress = p;
        notifyListeners();
      });
      progress = 1;
      notifyListeners();
      await plat.installApk(path);
    } catch (e) {
      error = '$e';
    } finally {
      progress = null;
      notifyListeners();
    }
    return true;
  }
}
