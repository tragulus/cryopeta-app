import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../src/consts.dart';
import '../src/excel_io.dart';
import '../src/i18n.dart';
import '../src/label.dart';
import '../src/store.dart';
import '../src/util.dart';
import 'common.dart';

class LabelPage extends StatefulWidget {
  final List<LabelTarget> targets;
  final String title;
  final bool boxLabel;
  const LabelPage({super.key, required this.targets, required this.title, this.boxLabel = false});
  @override
  State<LabelPage> createState() => _LabelPageState();
}

class _LabelPageState extends State<LabelPage> {
  final p = LabelPrefs.load();
  List<Uint8List> prev = [];
  String progress = '';
  final nb = Niimbot.i;

  NiimModel? get model => nb.model ?? (p.model.isEmpty ? null : modelByName(p.model));

  @override
  void initState() {
    super.initState();
    if (widget.boxLabel && p.size == '40x12') p.size = '40x30';
    _render();
  }

  Future<void> _render() async {
    final out = <Uint8List>[];
    for (final t in widget.targets.take(6)) {
      out.add(await (await drawLabel(t, p, model)).png());
    }
    if (mounted) setState(() => prev = out);
  }

  void _set(void Function() f) {
    setState(f);
    p.save();
    _render();
  }

  @override
  Widget build(BuildContext context) {
    final ts = widget.targets;
    final (wm, hm) = labelMM(p.size);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr(widget.title))),
      body: ListenableBuilder(
        listenable: nb,
        builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
          if (widget.boxLabel)
            Hint(isEn
                ? 'The QR links to this box (code ${ts.first.b.code}). Scan it with Scan QR in CryoPeta to open the box straight away. 40 × 30 mm or 50 × 30 mm labels scan most easily.'
                : 'QR berisi tautan ke kotak ini (kode ${ts.first.b.code}). Pindai dengan Scan QR di CryoPeta untuk langsung membuka isi kotak. Label 40 × 30 mm atau 50 × 30 mm paling mudah dipindai.'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                for (final im in prev)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: DecoratedBox(
                      decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(6)),
                      child: ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.memory(im, filterQuality: FilterQuality.none, gaplessPlayback: true)),
                    ),
                  ),
                if (prev.isEmpty) const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
                if (ts.length > 6) Text(isEn ? '+ ${ts.length - 6} more labels' : '+ ${ts.length - 6} label lainnya', style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 6),
                Text('${tr('Ukuran label')} ${_n(wm)} × ${_n(hm)} mm${model != null ? ' · ${model!.model} · ${model!.dpi} dpi' : ''}',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          if (!kIsWeb)
            Card(
              color: nb.connected ? cs.primaryContainer : null,
              child: ListTile(
                leading: Icon(nb.connected ? Icons.bluetooth_connected : Icons.bluetooth),
                title: Text(nb.status.isEmpty ? tr('Printer belum terhubung') : nb.status),
                trailing: nb.busy && progress.isEmpty
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : TextButton(onPressed: nb.busy ? null : _connect, child: Text(tr(nb.connected ? 'Ganti printer' : 'Hubungkan printer'))),
              ),
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: p.model,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Printer')),
            items: [
              DropdownMenuItem(value: '', child: Text(tr('Otomatis saat terhubung'))),
              for (final m in niimModels) DropdownMenuItem(value: m.model, child: Text(m.model)),
              if (p.model.isNotEmpty && !niimModels.any((m) => m.model == p.model)) DropdownMenuItem(value: p.model, child: Text(p.model)),
            ],
            onChanged: (v) => _set(() => p.model = v ?? ''),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: labelSizes.any((s) => s[0] == p.size) ? p.size : '40x12',
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Ukuran label')),
            items: [for (final s in labelSizes) DropdownMenuItem(value: s[0], child: Text(s[1]))],
            onChanged: (v) => _set(() => p.size = v ?? p.size),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: InputDecorator(
                decoration: InputDecoration(labelText: tr(widget.boxLabel ? 'Jumlah label' : 'Jumlah per sampel')),
                child: Row(children: [
                  IconButton(onPressed: p.copies > 1 ? () => _set(() => p.copies--) : null, icon: const Icon(Icons.remove)),
                  Expanded(child: Text('${p.copies}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                  IconButton(onPressed: p.copies < 20 ? () => _set(() => p.copies++) : null, icon: const Icon(Icons.add)),
                ]),
              ),
            ),
          ]),
          if (!widget.boxLabel)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Pakai kode QR')),
              value: p.qr,
              onChanged: (v) => _set(() => p.qr = v),
            ),
          const SizedBox(height: 12),
          if (progress.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(progress, textAlign: TextAlign.center)),
          if (!kIsWeb)
            FilledButton.icon(
              onPressed: nb.busy || !nb.connected ? null : _print,
              icon: const Icon(Icons.print),
              label: Text(isEn ? 'Print ${ts.length * p.copies} labels' : 'Cetak ${ts.length * p.copies} label'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _xlsx, icon: const Icon(Icons.table_view_outlined), label: Text(tr('Ekspor Excel untuk Niimbot'))),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _images, icon: const Icon(Icons.image_outlined), label: Text(tr('Simpan gambar label'))),
        ]),
      ),
    );
  }

  String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  Future<void> _connect() async {
    if (!await Niimbot.supported) {
      showToast('Bluetooth tidak tersedia di perangkat ini');
      return;
    }
    await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.locationWhenInUse].request();
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (_) {
        showToast('Nyalakan Bluetooth dulu');
        return;
      }
    }
    if (!mounted) return;
    final d = await showModalBottomSheet<BluetoothDevice>(
      context: context,
      showDragHandle: true,
      builder: (c) => StreamBuilder<List<ScanResult>>(
        stream: Niimbot.scan(),
        builder: (c, snap) {
          final rs = snap.data ?? const [];
          return Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(title: Text(tr('Pilih printer')), subtitle: Text(tr('Nyalakan printer Niimbot dan dekatkan ke HP.')), trailing: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            for (final r in rs)
              ListTile(
                leading: const Icon(Icons.print_outlined),
                title: Text(r.device.platformName.isEmpty ? r.device.remoteId.str : r.device.platformName),
                subtitle: Text(modelByName(r.device.platformName)?.model ?? tr('model belum dikenal')),
                onTap: () => Navigator.pop(c, r.device),
              ),
            if (rs.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(tr('Mencari printer…'))),
            const SizedBox(height: 16),
          ]);
        },
      ),
    );
    await FlutterBluePlus.stopScan();
    if (d == null) return;
    await nb.connect(d);
    if (mounted) _render();
  }

  Future<void> _print() async {
    final ts = widget.targets;
    final m = model;
    setState(() => progress = isEn ? 'Printing 0/${ts.length * p.copies}…' : 'Mencetak 0/${ts.length * p.copies}…');
    try {
      final imgs = <LabelBitmap>[];
      for (final t in ts) {
        imgs.add(await drawLabel(t, p, m));
      }
      await nb.printAll(imgs, p.copies, (d, n) {
        if (mounted) setState(() => progress = isEn ? 'Printing $d/$n…' : 'Mencetak $d/$n…');
      });
      final msg = isEn ? '${ts.length * p.copies} labels printed' : '${ts.length * p.copies} label tercetak';
      if (mounted) setState(() => progress = msg);
      showToast(msg);
    } catch (e) {
      final msg = '${tr('Gagal mencetak')}: $e';
      if (mounted) setState(() => progress = msg);
      showToast(msg);
    }
  }

  Future<void> _xlsx() async {
    final ts = widget.targets;
    final b = ts.first.b;
    final nm = 'label-niimbot-${slug(widget.boxLabel || ts.length > 1 ? b.name : ts.first.s?.name ?? b.name)}-${today()}.xlsx';
    final r = exportNiimbot(ts, nm, p.copies);
    if (r != null) {
      await deliver(r.name, r.bytes, xlsxMime, msg: isEn ? '${ts.length * p.copies} labels exported for Niimbot' : '${ts.length * p.copies} label diekspor untuk Niimbot');
    }
  }

  Future<void> _images() async {
    final files = <(String, Uint8List)>[];
    for (final t in widget.targets) {
      files.add((labelFileName(t), await (await drawLabel(t, p, model)).png()));
    }
    if (files.length == 1) {
      await deliver(files.first.$1, files.first.$2, 'image/png', msg: tr('Gambar label disimpan'));
    } else {
      await shareFiles(files, text: tr('Label CryoPeta'));
    }
  }
}

/// Label untuk semua sampel di lab (ekspor Excel Niimbot).
Future<void> exportAllNiimbot() async {
  final ts = <LabelTarget>[];
  for (final x in store.lab.boxes()) {
    for (final p in x.b.filledPositions()) {
      ts.add(LabelTarget.sample(x.b, p, x.b.samples[p]!));
    }
  }
  final r = exportNiimbot(ts, 'label-niimbot-${slug(store.lab.name)}-${today()}.xlsx', 1);
  if (r != null) await deliver(r.name, r.bytes, xlsxMime, msg: isEn ? '${ts.length} labels exported for Niimbot' : '${ts.length} label diekspor untuk Niimbot');
}
