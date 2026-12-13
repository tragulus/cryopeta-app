// Pindahkan data dari aplikasi Android lama (WebView) sekali saja.
// Aplikasi lama menyimpan data di localStorage WebView dengan origin https://appassets.androidplatform.net.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'i18n.dart';
import 'platform.dart' as plat;
import 'store.dart';

bool get needsMigration => plat.isAndroid && !store.hasData && store.prefs.getString(K.migrated) == null;

const _js = r'''
(function(){var o={};try{for(var i=0;i<localStorage.length;i++){var k=localStorage.key(i);
if(k&&(k.indexOf('labsampel3d')===0||k.indexOf('cryopeta')===0))o[k]=localStorage.getItem(k);}}catch(e){}
Mig.postMessage(JSON.stringify(o));})();
''';

class LegacyMigration extends StatefulWidget {
  final VoidCallback onDone;
  const LegacyMigration({super.key, required this.onDone});
  @override
  State<LegacyMigration> createState() => _LegacyMigrationState();
}

class _LegacyMigrationState extends State<LegacyMigration> {
  WebViewController? ctl;
  Timer? guard;
  bool done = false;

  @override
  void initState() {
    super.initState();
    try {
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..addJavaScriptChannel('Mig', onMessageReceived: (m) => _take(m.message))
        ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) => ctl?.runJavaScript(_js)));
      c.loadHtmlString('<!doctype html><html><body></body></html>', baseUrl: 'https://appassets.androidplatform.net/');
      ctl = c;
    } catch (_) {
      _finish();
    }
    guard = Timer(const Duration(seconds: 6), _finish);
  }

  Future<void> _take(String raw) async {
    if (done) return;
    try {
      final m = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final db = m['labsampel3d.v2'] ?? m['labsampel3d.v1'];
      if (db is String && db.isNotEmpty && store.loadJson(db, keepCur: true)) {
        for (final e in m.entries) {
          if (e.key == 'labsampel3d.v2' || e.key == 'labsampel3d.v1' || e.value is! String) continue;
          await store.prefs.setString(e.key, e.value as String);
        }
        final cur = m[K.cur];
        if (cur is String && store.labs.any((l) => l.id == cur)) store.db['cur'] = cur;
        await store.flush();
      }
    } catch (_) {}
    await _finish();
  }

  Future<void> _finish() async {
    if (done) return;
    done = true;
    guard?.cancel();
    await store.prefs.setString(K.migrated, '1');
    lang = store.prefs.getString(K.lang) == 'en' ? 'en' : 'id';
    widget.onDone();
  }

  @override
  void dispose() {
    guard?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const Center(child: CircularProgressIndicator()),
        if (ctl != null) Positioned(left: 0, top: 0, width: 1, height: 1, child: Opacity(opacity: 0.01, child: WebViewWidget(controller: ctl!))),
      ]),
    );
  }
}
