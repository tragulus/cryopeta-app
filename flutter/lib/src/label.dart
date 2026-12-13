// Gambar label (sampel/kotak) dan cetak ke printer Niimbot lewat Bluetooth LE.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:qr/qr.dart';

import 'excel_io.dart' show LabelTarget;
import 'i18n.dart';
import 'store.dart';
import 'util.dart';

class LabelPrefs {
  String size = '40x12';
  String model = '';
  int copies = 1;
  bool qr = true;

  static LabelPrefs load() {
    final p = LabelPrefs();
    try {
      final j = jsonDecode(store.prefs.getString(K.label) ?? '{}') as Map;
      p.size = '${j['size'] ?? p.size}';
      p.model = '${j['model'] ?? ''}';
      p.copies = (j['copies'] is num ? (j['copies'] as num).round() : 1).clamp(1, 20);
      p.qr = j['qr'] != false;
    } catch (_) {}
    return p;
  }

  void save() => store.prefs.setString(K.label, jsonEncode({'size': size, 'model': model, 'copies': copies, 'qr': qr}));
}

/// Data model printer Niimbot yang dikenal (dpi, lebar kepala cetak, arah cetak).
class NiimModel {
  final String model;
  final int dpi, head;
  final String dir; // 'left' = label diputar 90°, 'top' = apa adanya
  const NiimModel(this.model, this.dpi, this.head, this.dir);
}

const List<NiimModel> niimModels = [
  NiimModel('D11', 203, 96, 'left'),
  NiimModel('D11_H', 300, 142, 'left'),
  NiimModel('D110', 203, 96, 'left'),
  NiimModel('D101', 203, 192, 'left'),
  NiimModel('D110_M', 203, 96, 'left'),
  NiimModel('B18', 203, 120, 'left'),
  NiimModel('B1', 203, 384, 'top'),
  NiimModel('B21', 203, 384, 'top'),
  NiimModel('B21_PRO', 300, 591, 'top'),
  NiimModel('B3S', 203, 576, 'top'),
];

NiimModel? modelByName(String name) {
  final up = name.toUpperCase().replaceAll('-', '_');
  NiimModel? best;
  for (final m in niimModels) {
    if (up == m.model || up.startsWith('${m.model}_') || up.startsWith(m.model)) {
      if (best == null || m.model.length > best.model.length) best = m;
    }
  }
  return best;
}

(double, double) labelMM(String size) {
  final z = RegExp(r'^(\d+(?:\.\d+)?)x(\d+(?:\.\d+)?)$').firstMatch(size == 'auto' ? '40x12' : size);
  if (z == null) return (40, 12);
  return (double.parse(z.group(1)!), double.parse(z.group(2)!));
}

class LabelBitmap {
  final int w, h;
  final Uint8List black; // 1 = hitam, baris demi baris
  LabelBitmap(this.w, this.h, this.black);

  Future<Uint8List> png() async {
    final rgba = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      final v = black[i] == 1 ? 0 : 255;
      rgba[i * 4] = v;
      rgba[i * 4 + 1] = v;
      rgba[i * 4 + 2] = v;
      rgba[i * 4 + 3] = 255;
    }
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, c.complete);
    final img = await c.future;
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    return bd!.buffer.asUint8List();
  }

  /// Putar 90° searah jarum jam (untuk printer yang kepala cetaknya melintang).
  LabelBitmap rotated() {
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        // (x,y) -> (h-1-y, x) pada gambar baru berukuran h x w
        out[x * h + (h - 1 - y)] = black[y * w + x];
      }
    }
    return LabelBitmap(h, w, out);
  }
}

Future<LabelBitmap> drawLabel(LabelTarget t, LabelPrefs p, NiimModel? m) async {
  final dpi = m?.dpi ?? 203;
  final (wm, hm) = labelMM(p.size);
  var W = (wm / 25.4 * dpi).round(), H = (hm / 25.4 * dpi).round();
  if (m != null) {
    if (m.dir == 'left') {
      H = min(H, m.head);
    } else {
      W = min(W, m.head);
    }
  }
  W = max(64, W - W % 8);
  H = max(32, H - H % 8);
  final rec = ui.PictureRecorder();
  final g = Canvas(rec);
  g.drawRect(Rect.fromLTWH(0, 0, W.toDouble(), H.toDouble()), Paint()..color = Colors.white);
  final pad = (dpi / 25.4 * 1.2).roundToDouble();
  var x0 = pad;
  final bx = t.k == 'box';
  final blk = Paint()..color = Colors.black;
  if (p.qr || bx) {
    try {
      final q = QrCode.fromData(data: bx ? t.b.url : [t.s!.name, '${t.b.name} ${t.b.posLabel(t.p)}', t.s!.date].where((e) => e.isNotEmpty).join('\n'),
          errorCorrectLevel: bx ? QrErrorCorrectLevel.L : QrErrorCorrectLevel.M);
      final qi = QrImage(q);
      final n = qi.moduleCount;
      final side = min(H - 2 * pad, (W * .42).roundToDouble());
      final c = (side / n).floorToDouble();
      if (c >= 2) {
        final y0 = ((H - c * n) / 2).roundToDouble();
        for (var r = 0; r < n; r++) {
          for (var k = 0; k < n; k++) {
            if (qi.isDark(r, k)) g.drawRect(Rect.fromLTWH(pad + k * c, y0 + r * c, c, c), blk);
          }
        }
        x0 = pad * 2 + c * n;
      }
    } catch (_) {}
  }
  final tw = W - x0 - pad;
  final List<(String, FontWeight, double)> lines;
  if (bx) {
    final f = store.lab.findBox(t.b.id);
    lines = [
      (t.b.name, FontWeight.w700, .4),
      (f != null ? '${f.u.name} › ${f.r.name}' : '', FontWeight.w500, .3),
      ('${tr('Kode')} ${t.b.code}', FontWeight.w600, .3),
    ].where((l) => l.$1.isNotEmpty).toList();
  } else {
    final s = t.s!;
    lines = [
      (s.name, FontWeight.w700, .4),
      ([s.type, fmtDate(s.date, en: isEn)].where((x) => x.isNotEmpty && x != '–').join(' · '), FontWeight.w500, .3),
      ('${t.b.name} · ${t.b.posLabel(t.p)}', FontWeight.w500, .3),
    ].where((l) => l.$1.isNotEmpty).toList();
  }
  final avail = H - 2 * pad;
  var y = pad;
  for (final (txt, wt, share) in lines) {
    var fs = (avail * share * .92).floorToDouble();
    TextPainter mk(String s) => TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: Colors.black, fontSize: fs, fontWeight: wt, height: 1)),
        textDirection: TextDirection.ltr,
        maxLines: 1)
      ..layout();
    var tp = mk(txt);
    while (fs > 8 && tp.width > tw) {
      fs--;
      tp = mk(txt);
    }
    var out = txt;
    if (tp.width > tw) {
      while (out.length > 1 && mk('$out…').width > tw) {
        out = out.substring(0, out.length - 1);
      }
      out = '$out…';
      tp = mk(out);
    }
    tp.paint(g, Offset(x0, y + ((avail * share - fs) / 2).roundToDouble()));
    y += avail * share;
  }
  final img = await rec.endRecording().toImage(W, H);
  final bd = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final a = bd.buffer.asUint8List();
  final bl = Uint8List(W * H);
  for (var i = 0; i < W * H; i++) {
    final v = a[i * 4] * .3 + a[i * 4 + 1] * .59 + a[i * 4 + 2] * .11;
    bl[i] = v < 150 ? 1 : 0;
  }
  return LabelBitmap(W, H, bl);
}

String labelFileName(LabelTarget t) =>
    'label-${(t.k == 'box' ? 'kotak-${t.b.name}' : t.s!.name.isEmpty ? 'sampel' : t.s!.name).replaceAll(RegExp(r'[^\w\-]+'), '_')}.png';

// ---------------- Niimbot BLE ----------------
class NiimPacket {
  final int type;
  final Uint8List data;
  NiimPacket(this.type, this.data);

  Uint8List bytes() {
    var chk = type ^ data.length;
    for (final b in data) {
      chk ^= b;
    }
    return Uint8List.fromList([0x55, 0x55, type, data.length, ...data, chk & 0xff, 0xAA, 0xAA]);
  }
}

class Niimbot extends ChangeNotifier {
  static final Niimbot i = Niimbot._();
  Niimbot._();

  BluetoothDevice? dev;
  BluetoothCharacteristic? _ch;
  NiimModel? model;
  String status = '';
  bool busy = false;
  final _buf = <int>[];
  final _waiters = <int, Completer<NiimPacket>>{};
  StreamSubscription? _sub, _conSub;

  bool get connected => dev != null && _ch != null;

  void _set(String s) {
    status = s;
    notifyListeners();
  }

  static Future<bool> get supported async {
    try {
      return await FlutterBluePlus.isSupported;
    } catch (_) {
      return false;
    }
  }

  /// Pindai printer di sekitar (nama perangkat diawali huruf model Niimbot).
  static Stream<List<ScanResult>> scan() {
    FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));
    return FlutterBluePlus.scanResults.map((l) => l
        .where((r) => RegExp(r'^[A-Z]\d', caseSensitive: false).hasMatch(r.device.platformName) || modelByName(r.device.platformName) != null)
        .toList());
  }

  Future<void> connect(BluetoothDevice d) async {
    busy = true;
    _set(tr('Menghubungkan…'));
    try {
      await FlutterBluePlus.stopScan();
      await disconnect(quiet: true);
      await d.connect(timeout: const Duration(seconds: 12), autoConnect: false);
      try {
        await d.requestMtu(247);
      } catch (_) {}
      final svcs = await d.discoverServices();
      BluetoothCharacteristic? pick;
      for (final s in svcs) {
        for (final c in s.characteristics) {
          final pr = c.properties;
          if (pr.notify && pr.writeWithoutResponse) {
            if (pick == null || c.uuid.str.toLowerCase().startsWith('bef8d6c9')) pick = c;
          }
        }
      }
      if (pick == null) throw Exception(tr('Printer tidak dikenali'));
      _ch = pick;
      dev = d;
      await pick.setNotifyValue(true);
      _sub = pick.onValueReceived.listen(_onData);
      _conSub = d.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected && dev != null) {
          dev = null;
          _ch = null;
          _set(tr('Printer terputus'));
        }
      });
      model = modelByName(d.platformName);
      final p = LabelPrefs.load();
      if (model != null) {
        p.model = model!.model;
        p.save();
      }
      _set('${model?.model ?? d.platformName} ${tr('terhubung')}${model == null ? ' (${tr('model belum dikenal')})' : ''}');
    } catch (e) {
      dev = null;
      _ch = null;
      _set('${tr('Gagal terhubung')}: $e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect({bool quiet = false}) async {
    await _sub?.cancel();
    await _conSub?.cancel();
    _sub = _conSub = null;
    final d = dev;
    dev = null;
    _ch = null;
    if (d != null) {
      try {
        await d.disconnect();
      } catch (_) {}
    }
    if (!quiet) _set(tr('Printer belum terhubung'));
  }

  void _onData(List<int> v) {
    _buf.addAll(v);
    while (true) {
      final st = _indexOfHead();
      if (st < 0) {
        _buf.clear();
        return;
      }
      if (st > 0) _buf.removeRange(0, st);
      if (_buf.length < 4) return;
      final len = _buf[3];
      if (_buf.length < len + 7) return;
      final pk = NiimPacket(_buf[2], Uint8List.fromList(_buf.sublist(4, 4 + len)));
      _buf.removeRange(0, len + 7);
      final w = _waiters.remove(pk.type);
      if (w != null && !w.isCompleted) w.complete(pk);
    }
  }

  int _indexOfHead() {
    for (var i = 0; i + 1 < _buf.length; i++) {
      if (_buf[i] == 0x55 && _buf[i + 1] == 0x55) return i;
    }
    return _buf.length == 1 && _buf[0] == 0x55 ? 0 : -1;
  }

  Future<void> _write(Uint8List b) async {
    final c = _ch;
    if (c == null) throw Exception(tr('Printer terputus'));
    final mtu = max(20, (dev?.mtuNow ?? 23) - 3);
    for (var o = 0; o < b.length; o += mtu) {
      await c.write(b.sublist(o, min(b.length, o + mtu)), withoutResponse: true);
    }
  }

  Future<NiimPacket> _tx(int type, List<int> data, int respOffset, {Duration timeout = const Duration(seconds: 4)}) async {
    final rt = (type + respOffset) & 0xff;
    final c = Completer<NiimPacket>();
    _waiters[rt] = c;
    await _write(NiimPacket(type, Uint8List.fromList(data)).bytes());
    return c.future.timeout(timeout, onTimeout: () {
      _waiters.remove(rt);
      throw TimeoutException(tr('Printer tidak menjawab'));
    });
  }

  Future<void> _send(int type, List<int> data) => _write(NiimPacket(type, Uint8List.fromList(data)).bytes());

  /// Cetak label. Setiap gambar dicetak [copies] kali.
  Future<void> printAll(List<LabelBitmap> imgs, int copies, void Function(int done, int total) onProgress) async {
    if (!connected) throw Exception(tr('Hubungkan printer dulu'));
    final m = model;
    final total = imgs.length * copies;
    var done = 0;
    busy = true;
    notifyListeners();
    try {
      await _tx(0x21, [3], 16); // kepekatan
      await _tx(0x23, [1], 16); // jenis label: celah
      await _tx(0x01, [1], 1); // mulai cetak
      for (final im0 in imgs) {
        final im = m != null && m.dir == 'left' ? im0.rotated() : im0;
        await _tx(0x03, [1], 1); // mulai halaman
        await _tx(0x13, [im.h >> 8, im.h & 0xff, im.w >> 8, im.w & 0xff], 1); // ukuran
        await _tx(0x15, [copies >> 8, copies & 0xff], 1); // jumlah
        final bpr = (im.w + 7) >> 3;
        for (var y = 0; y < im.h; y++) {
          final line = Uint8List(bpr);
          var cnt = 0;
          for (var x = 0; x < im.w; x++) {
            if (im.black[y * im.w + x] == 1) {
              line[x >> 3] |= 0x80 >> (x & 7);
              cnt++;
            }
          }
          if (cnt == 0) {
            // baris kosong: perintah 0x84 (lewati 1 baris)
            await _send(0x84, [y >> 8, y & 0xff, 1]);
          } else {
            await _send(0x85, [y >> 8, y & 0xff, 0, 0, 0, 1, ...line]);
          }
        }
        var ok = false;
        for (var k = 0; k < 60 && !ok; k++) {
          final r = await _tx(0xE3, [1], 1);
          ok = r.data.isNotEmpty && r.data[0] == 1;
          if (!ok) await Future.delayed(const Duration(milliseconds: 80));
        }
        for (var k = 0; k < 200; k++) {
          final r = await _tx(0xA3, [1], 16);
          final page = r.data.length >= 2 ? (r.data[0] << 8) | r.data[1] : 0;
          if (page >= copies) break;
          await Future.delayed(const Duration(milliseconds: 120));
        }
        done += copies;
        onProgress(done, total);
      }
    } finally {
      try {
        await _tx(0xF3, [1], 1);
      } catch (_) {}
      busy = false;
      notifyListeners();
    }
  }
}
