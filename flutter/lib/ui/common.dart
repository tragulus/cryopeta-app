import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../src/i18n.dart';
import '../src/model.dart';
import '../src/platform.dart' as plat;
import '../src/store.dart';
import '../src/util.dart';

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> msgKey = GlobalKey<ScaffoldMessengerState>();

void showToast(String m, {bool undo = false, SnackBarAction? action}) {
  final s = msgKey.currentState;
  if (s == null) return;
  s.hideCurrentSnackBar();
  s.showSnackBar(SnackBar(
    content: Text(tr(m)),
    behavior: SnackBarBehavior.floating,
    duration: Duration(seconds: undo || action != null ? 5 : 3),
    action: action ?? (undo && store.canUndo ? SnackBarAction(label: tr('Urungkan'), onPressed: store.undo) : null),
  ));
}

Future<T?> push<T>(BuildContext c, Widget w) => Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => w));

/// Bangun ulang saat data berubah.
class Watch extends StatelessWidget {
  final Widget Function(BuildContext) builder;
  final Listenable? also;
  const Watch(this.builder, {super.key, this.also});
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: also == null ? store : Listenable.merge([store, also]), builder: (c, _) => builder(c));
}

class Dot extends StatelessWidget {
  final Color color;
  final double size;
  final bool ring;
  const Dot(this.color, {super.key, this.size = 12, this.ring = false});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: ring ? null : color,
          shape: BoxShape.circle,
          border: ring ? Border.all(color: color, width: 2) : null,
        ),
      );
}

class Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Widget? trailing;
  const Section(this.title, this.children, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Row(children: [
              Expanded(
                  child: Text(tr(title),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w600))),
              if (trailing != null) trailing!,
            ]),
          ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: cs.outlineVariant.withValues(alpha: .5)),
              children[i],
            ]
          ]),
        ),
      ]),
    );
  }
}

class Hint extends StatelessWidget {
  final String text;
  const Hint(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Text(tr(text), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
      );
}

class EmptyNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const EmptyNote(this.icon, this.text, {super.key, this.action});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 48, color: cs.onSurfaceVariant.withValues(alpha: .6)),
        const SizedBox(height: 12),
        Text(tr(text), textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ]),
    );
  }
}

Future<bool> confirm(BuildContext c, String title, String body, {String ok = 'Hapus', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (c) => AlertDialog(
      title: Text(tr(title)),
      content: body.isEmpty ? null : Text(tr(body)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Batal'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error, foregroundColor: Theme.of(c).colorScheme.onError) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(tr(ok)),
        ),
      ],
    ),
  );
  return r == true;
}

Future<String?> prompt(BuildContext c, String title, {String value = '', String hint = '', String ok = 'Simpan', TextInputType? kb}) async {
  final t = TextEditingController(text: value);
  final r = await showDialog<String>(
    context: c,
    builder: (c) => AlertDialog(
      title: Text(tr(title)),
      content: TextField(
        controller: t,
        autofocus: true,
        keyboardType: kb,
        decoration: InputDecoration(hintText: tr(hint)),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
        FilledButton(onPressed: () => Navigator.pop(c, t.text), child: Text(tr(ok))),
      ],
    ),
  );
  return r;
}

/// Simpan berkas ke Download/CryoPeta, lalu tawarkan Bagikan.
Future<void> deliver(String name, Uint8List bytes, String mime, {String? msg}) async {
  if (kIsWeb) {
    showToast(msg ?? tr('Berkas disimpan'));
    return;
  }
  try {
    final where = await plat.saveToDownloads(name, bytes, mime);
    showToast(
      msg ?? (isEn ? 'Saved to $where' : 'Disimpan di $where'),
      action: SnackBarAction(label: tr('Bagikan'), onPressed: () => shareBytes(name, bytes)),
    );
  } catch (e) {
    await shareBytes(name, bytes);
  }
}

Future<void> shareBytes(String name, Uint8List bytes, {String? text}) async {
  if (kIsWeb) return;
  final p = await plat.tempFile(name, bytes);
  await SharePlus.instance.share(ShareParams(files: [XFile(p)], text: text));
}

Future<void> shareFiles(List<(String, Uint8List)> files, {String? text}) async {
  if (kIsWeb) return;
  final xs = <XFile>[];
  for (final (n, b) in files) {
    xs.add(XFile(await plat.tempFile(n, b)));
  }
  await SharePlus.instance.share(ShareParams(files: xs, text: text));
}

Future<({String name, Uint8List bytes})?> pickFile(List<String> ext) async {
  final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ext, withData: true);
  final f = r?.files.firstOrNull;
  if (f == null) return null;
  final b = f.bytes ?? (f.path != null ? await plat.readFileBytes(f.path!) : null);
  if (b == null) return null;
  return (name: f.name, bytes: b);
}

Future<void> openUrl(String u) async {
  await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
}

String dataUrl(Uint8List b, String mime) => 'data:$mime;base64,${base64Encode(b)}';

ImageProvider? imgOf(String? dataUrl) {
  if (dataUrl == null || !dataUrl.startsWith('data:image/')) return null;
  final i = dataUrl.indexOf(',');
  if (i < 0) return null;
  try {
    return MemoryImage(base64Decode(dataUrl.substring(i + 1)));
  } catch (_) {
    return null;
  }
}

Color typeColor(String t) => hexColor(store.lab.typeColor(t));

/// Ikon kecil untuk jenis unit.
IconData unitIcon(Unit u) {
  switch (u.type) {
    case 'ln2':
      return Icons.propane_tank_outlined;
    case 'bench':
      return Icons.table_restaurant_outlined;
    case 'fridge':
      return Icons.kitchen_outlined;
    case 'chest':
      return Icons.inventory_2_outlined;
    case 'small':
      return Icons.ac_unit;
    default:
      return Icons.ac_unit;
  }
}

class LabAvatar extends StatelessWidget {
  final Lab lab;
  final double size;
  const LabAvatar(this.lab, {super.key, this.size = 44});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final img = imgOf(lab.logo);
    final ini = lab.name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: img == null ? cs.primaryContainer : Colors.white,
        borderRadius: BorderRadius.circular(size * .28),
        image: img == null ? null : DecorationImage(image: img, fit: BoxFit.contain),
      ),
      alignment: Alignment.center,
      child: img == null
          ? Text(ini.isEmpty ? 'L' : ini, style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700, fontSize: size * .36))
          : null,
    );
  }
}

/// Bilah kemajuan kecil (terisi/kapasitas).
class FillBar extends StatelessWidget {
  final int n, cap;
  const FillBar(this.n, this.cap, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final f = cap == 0 ? 0.0 : (n / cap).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: f,
        minHeight: 6,
        backgroundColor: cs.surfaceContainerHighest,
        color: f >= .9 ? cs.error : cs.primary,
      ),
    );
  }
}

/// Pilihan bersegmen dengan teks yang tidak terpotong.
class Seg<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  const Seg(this.items, this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [for (final (v, l) in items) ButtonSegment(value: v, label: Text(tr(l), softWrap: false, overflow: TextOverflow.fade))],
        selected: {value},
        onSelectionChanged: (s) => onChanged(s.first),
      );
}

String fd(String s) => fmtDate(s, en: isEn);
