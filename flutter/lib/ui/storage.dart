import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../src/actions.dart';
import '../src/consts.dart';
import '../src/i18n.dart';
import '../src/model.dart';
import '../src/pdf_print.dart';
import '../src/store.dart';
import '../src/util.dart';
import 'box.dart';
import 'common.dart';

/// Kartu satu unit penyimpanan.
class UnitCard extends StatelessWidget {
  final Unit u;
  const UnitCard(this.u, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final n = u.filled, cap = u.capacity;
    final exp = u.racks.fold<int>(0, (a, r) => a + r.boxes.fold(0, (x, b) => x + b.samples.values.where((s) => s.expired).length));
    final photo = imgOf(u.photo);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => push(context, UnitScreen(u.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
                image: photo == null ? null : DecorationImage(image: photo, fit: BoxFit.cover),
              ),
              child: photo == null ? Icon(unitIcon(u), color: cs.onSecondaryContainer) : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  [trData(unitTypes[u.type] ?? u.type), if (u.temp.isNotEmpty) u.temp, '${u.boxCount} ${tr(u.words.b)}'].join(' · '),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 8),
                if (!u.isBench) FillBar(n, cap),
                const SizedBox(height: 4),
                Text(
                  '$n ${tr('sampel')}${u.isBench ? '' : ' · ${cap == 0 ? 0 : (n / cap * 100).round()}% ${tr('terisi')}'}${exp > 0 ? ' · $exp ${tr('kedaluwarsa')}' : ''}',
                  style: TextStyle(fontSize: 12, color: exp > 0 ? const Color(0xffd97706) : cs.onSurfaceVariant),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}

class UnitScreen extends StatelessWidget {
  final String unitId;
  const UnitScreen(this.unitId, {super.key});

  @override
  Widget build(BuildContext context) {
    return Watch((c) {
      final u = store.lab.findUnit(unitId);
      if (u == null) return Scaffold(appBar: AppBar(), body: EmptyNote(Icons.ac_unit, tr('Unit tidak ditemukan')));
      final w = u.words;
      return Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u.name, overflow: TextOverflow.ellipsis),
            Text([trData(unitTypes[u.type] ?? u.type), if (u.temp.isNotEmpty) u.temp, if (u.sub.isNotEmpty) u.sub].join(' · '),
                style: Theme.of(c).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
          ]),
          actions: [
            PopupMenuButton<String>(
              onSelected: (k) async {
                switch (k) {
                  case 'edit':
                    await push(c, UnitForm(unitId: u.id));
                  case 'rack':
                    addRack(u);
                  case 'qr':
                    final b = await qrSheetPdf(u.id);
                    if (b == null) {
                      showToast('Belum ada kotak');
                    } else {
                      await printPdf(b, '${tr('Label QR kotak')} ${u.name}');
                    }
                  case 'del':
                    if (await confirm(c, 'Hapus unit ${u.name}?', u.filled > 0 ? 'Semua rak, kotak, dan ${u.filled} sampel di dalamnya ikut terhapus.' : '')) {
                      deleteUnit(u);
                      if (c.mounted) Navigator.pop(c);
                    }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(tr('Ubah unit'))),
                PopupMenuItem(value: 'rack', child: Text('${tr('Tambah')} ${trData(w.r)}')),
                PopupMenuItem(value: 'qr', child: Text(tr('Lembar QR kotak (A4)'))),
                PopupMenuItem(value: 'del', child: Text(tr('Hapus unit'), style: TextStyle(color: Theme.of(c).colorScheme.error))),
              ],
            ),
          ],
        ),
        body: u.racks.isEmpty
            ? EmptyNote(Icons.view_agenda_outlined, isEn ? 'No ${w.r == 'rak' ? 'racks' : 'canisters'} yet.' : 'Belum ada ${w.r}.',
                action: FilledButton.icon(onPressed: () => addRack(u), icon: const Icon(Icons.add), label: Text('${tr('Tambah')} ${trData(w.r)}')))
            : ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 120), children: [for (final r in u.racks) _RackBlock(u, r)]),
      );
    });
  }
}

class _RackBlock extends StatelessWidget {
  final Unit u;
  final Rack r;
  const _RackBlock(this.u, this.r);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bs = r.boxes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              TextSpan(text: '  ${bs.length}/${r.cap} ${tr(u.words.b)}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            ])),
          ),
          IconButton(tooltip: tr('Atur'), icon: const Icon(Icons.tune, size: 20), onPressed: () => _editRack(context)),
        ]),
        LayoutBuilder(builder: (c, box) {
          final cols = (box.maxWidth / 170).floor().clamp(2, 6);
          final w = (box.maxWidth - (cols - 1) * 8) / cols;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (var j = 0; j < bs.length; j++) SizedBox(width: w, child: _BoxTile(bs[j], r.stack > 1 ? trData(layerName(r.layerOf(j), r.stack)) : null)),
            if (!r.full)
              SizedBox(
                width: w,
                height: 86,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: () => addBoxDialog(context, u, r),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.add), Text('${tr('Tambah')} ${tr(u.words.b)}')]),
                ),
              ),
          ]);
        }),
      ]),
    );
  }

  Future<void> _editRack(BuildContext context) async {
    final name = TextEditingController(text: r.name), cap = TextEditingController(text: '${r.cap}');
    var deep = r.deep, stack = r.stack;
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, ss) => AlertDialog(
          title: Text('${tr('Atur')} ${r.name}'),
          scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: tr('Nama'))),
            const SizedBox(height: 12),
            TextField(
                controller: cap,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: isEn ? 'Boxes per ${u.words.r == 'rak' ? 'rack' : 'canister'}' : '${u.words.B} per ${u.words.r}')),
            if (u.hasDeep) ...[
              const SizedBox(height: 12),
              _stepper(c, tr('Baris ke belakang'), deep, 1, 4, (v) => ss(() => deep = v)),
              _stepper(c, tr('Tumpukan'), stack, 1, 6, (v) => ss(() => stack = v)),
            ],
          ]),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.pop(c);
                if (r.rawBoxes.isNotEmpty) {
                  showToast(isEn ? '${r.name} still holds boxes. Move or delete them first.' : '${r.name} masih berisi kotak. Pindahkan atau hapus dulu.');
                  return;
                }
                if (await confirm(context, 'Hapus ${r.name}?', '')) deleteRack(u, r);
              },
              child: Text(tr('Hapus'), style: TextStyle(color: Theme.of(c).colorScheme.error)),
            ),
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
            FilledButton(
              onPressed: () {
                if (editRack(r, name.text.trim().isEmpty ? r.name : name.text.trim(), clampInt(cap.text, 1, capMax), deep, stack)) Navigator.pop(c);
              },
              child: Text(tr('Simpan')),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _stepper(BuildContext c, String label, int v, int lo, int hi, ValueChanged<int> on) => Row(children: [
      Expanded(child: Text(label)),
      IconButton(onPressed: v > lo ? () => on(v - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
      SizedBox(width: 24, child: Text('$v', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
      IconButton(onPressed: v < hi ? () => on(v + 1) : null, icon: const Icon(Icons.add_circle_outline)),
    ]);

class _BoxTile extends StatelessWidget {
  final Box b;
  final String? layer;
  const _BoxTile(this.b, this.layer);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final col = b.color.isEmpty ? cs.outline : hexColor(b.color);
    final exp = b.samples.values.where((s) => s.expired).length;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => push(context, BoxScreen(b.id)),
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: col, width: 5))),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text([trData(b.kindLabel), if (layer != null) layer!].join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            FillBar(b.count, b.capacity),
            const SizedBox(height: 4),
            Row(children: [
              Text('${b.count}/${b.capacity}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              const Spacer(),
              if (exp > 0) ...[const Icon(Icons.warning_amber_rounded, size: 14, color: Color(0xffd97706)), Text(' $exp', style: const TextStyle(fontSize: 12, color: Color(0xffd97706)))],
              if (b.outAt != null) const Icon(Icons.table_restaurant_outlined, size: 14),
            ]),
          ]),
        ),
      ),
    );
  }
}

Future<void> addBoxDialog(BuildContext context, Unit u, Rack? r) async {
  final straw = u.isSemen;
  final name = TextEditingController(text: '${straw ? 'Goblet' : tr('Kotak')} ${store.lab.boxes().length + 1}');
  var kind = straw ? 'goblet10' : (kindByKey(u.boxSize) != null ? u.boxSize : 'box9');
  var custom = const Size('box', 9, 9);
  var color = boxColors[store.lab.boxes().length % 6];
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, ss) => AlertDialog(
        title: Text('${tr('Tambah')} ${tr(u.words.b)}${r != null ? ' · ${r.name}' : ''}'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: tr('Nama'))),
          const SizedBox(height: 12),
          SizePicker(kind: kind, custom: custom, allowStraw: u.type == 'ln2', onChanged: (k, cz) => ss(() => (kind, custom) = (k, cz))),
          const SizedBox(height: 16),
          Text(tr('Warna'), style: Theme.of(c).textTheme.labelLarge),
          const SizedBox(height: 8),
          ColorPick(color, (v) => ss(() => color = v)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              final z = kind == 'custom' ? sizeOf('custom', shape: custom.kind, rows: custom.rows, cols: custom.cols) : sizeOf(kind);
              if (addBox(u, r?.id, name.text, z, color) != null) Navigator.pop(c);
            },
            child: Text(tr('Tambah')),
          ),
        ],
      ),
    ),
  );
}

/// Tambah atau ubah unit penyimpanan.
class UnitForm extends StatefulWidget {
  final String? unitId;
  const UnitForm({super.key, this.unitId});
  @override
  State<UnitForm> createState() => _UnitFormState();
}

class _UnitFormState extends State<UnitForm> {
  final f = UnitSpec();
  late final TextEditingController name, code, serial, temp, racks, cap;
  String preset = 'ult';
  bool applyAll = true;
  Unit? get u => widget.unitId == null ? null : store.lab.findUnit(widget.unitId!);

  @override
  void initState() {
    super.initState();
    final x = u;
    if (x != null) {
      f
        ..name = x.name
        ..type = x.type
        ..temp = x.temp
        ..code = x.code
        ..serial = x.serial
        ..style = x.style
        ..racks = x.racks.length
        ..cap = x.rackCap
        ..kind = x.boxSize.isEmpty ? 'box9' : x.boxSize
        ..deep = x.racks.isEmpty ? 1 : x.racks.first.deep
        ..stack = x.racks.isEmpty ? 1 : x.racks.first.stack
        ..withDeep = x.hasDeep;
      final c = x.m['custom'];
      if (c is Map) f.custom = Size('${c['kind'] ?? 'box'}', n(c['rows'], 9), n(c['cols'], 9));
    } else {
      _applyPreset(presets.first, setText: false);
      f.fill = true;
    }
    name = TextEditingController(text: f.name);
    code = TextEditingController(text: f.code);
    serial = TextEditingController(text: f.serial);
    temp = TextEditingController(text: f.temp);
    racks = TextEditingController(text: '${f.racks}');
    cap = TextEditingController(text: '${f.cap}');
  }

  void _applyPreset(Preset p, {bool setText = true}) {
    f
      ..name = trData(p.name)
      ..type = p.type
      ..temp = trData(p.temp)
      ..racks = p.racks
      ..cap = p.cap
      ..kind = p.kind
      ..withDeep = const ['upright', 'small', 'fridge'].contains(p.type);
    if (setText) {
      name.text = f.name;
      temp.text = f.temp;
      racks.text = '${f.racks}';
      cap.text = '${f.cap}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final edit = u != null;
    const gap = SizedBox(height: 12);
    final size = f.kind == 'custom' ? (f.custom ?? const Size('box', 9, 9)) : sizeOf(f.kind);
    final photo = imgOf(f.photo == '__del' ? null : (f.photo ?? u?.photo));
    return Scaffold(
      appBar: AppBar(title: Text(tr(edit ? 'Ubah unit' : 'Tambah unit penyimpanan'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!edit) ...[
          Text(tr('Pilih tipe'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in presets)
              ChoiceChip(
                label: Text(trData(p.name)),
                selected: preset == p.key,
                onSelected: (_) => setState(() {
                  preset = p.key;
                  _applyPreset(p);
                }),
              ),
          ]),
          const SizedBox(height: 20),
        ],
        TextField(controller: name, decoration: InputDecoration(labelText: tr('Nama'))),
        gap,
        Row(children: [
          Expanded(child: TextField(controller: code, decoration: InputDecoration(labelText: tr('Nomor/kode unit')))),
          const SizedBox(width: 12),
          Expanded(child: TextField(controller: serial, decoration: InputDecoration(labelText: tr('Nomor seri')))),
        ]),
        gap,
        DropdownButtonFormField<String>(
          value: f.type,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Bentuk unit')),
          items: [for (final e in unitTypes.entries) DropdownMenuItem(value: e.key, child: Text(trData(e.value)))],
          onChanged: (v) => setState(() {
            f.type = v ?? f.type;
            f.withDeep = const ['upright', 'small', 'fridge'].contains(f.type);
          }),
        ),
        gap,
        TextField(controller: temp, decoration: InputDecoration(labelText: tr('Suhu'))),
        if (f.type == 'ln2') ...[
          gap,
          Seg<String>([('', 'Otomatis'), ('semen', 'Straw semen/embrio'), ('cell', 'Cryovial')], f.style ?? '', (v) => setState(() => f.style = v.isEmpty ? null : v)),
        ],
        gap,
        Row(children: [
          Expanded(
              child: TextField(
                  controller: racks,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: tr(f.type == 'ln2' ? 'Jumlah kanister' : 'Jumlah rak')))),
          const SizedBox(width: 12),
          Expanded(
              child: TextField(
                  controller: cap,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: tr(f.type == 'ln2' ? 'Kotak per kanister' : 'Kotak per rak')))),
        ]),
        if (f.withDeep) ...[
          gap,
          _stepper(context, tr('Baris ke belakang'), f.deep, 1, 4, (v) => setState(() => f.deep = v)),
          _stepper(context, tr('Tumpukan'), f.stack, 1, 6, (v) => setState(() => f.stack = v)),
        ],
        gap,
        SizePicker(
          key: ValueKey('${f.kind}-$preset'),
          kind: f.kind,
          custom: f.custom ?? const Size('box', 9, 9),
          allowStraw: f.type == 'ln2',
          onChanged: (k, cz) => setState(() {
            f.kind = k;
            f.custom = cz;
          }),
        ),
        if (!edit)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: f.fill,
            onChanged: (v) => setState(() => f.fill = v ?? true),
            title: Text(tr('Langsung isi semua rak dengan kotak kosong')),
          ),
        if (edit)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: applyAll,
            onChanged: (v) => setState(() => applyAll = v ?? true),
            title: Text(tr('Terapkan kapasitas ke semua rak')),
          ),
        Text(capSummary(clampInt(racks.text, 1, 40), clampInt(cap.text, 1, capMax), size.rows * size.cols),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        gap,
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(backgroundImage: photo, child: photo == null ? const Icon(Icons.photo_camera_outlined) : null),
          title: Text(tr('Foto unit')),
          subtitle: Text(tr('Opsional, membantu mengenali freezer')),
          trailing: Wrap(children: [
            IconButton(onPressed: _pickPhoto, icon: const Icon(Icons.add_photo_alternate_outlined)),
            if (photo != null) IconButton(onPressed: () => setState(() => f.photo = '__del'), icon: const Icon(Icons.delete_outline)),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: Text(tr(edit ? 'Simpan' : 'Tambah unit'))),
      ]),
    );
  }

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 480, maxHeight: 480, imageQuality: 75);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() => f.photo = dataUrl(b, 'image/jpeg'));
  }

  void _save() {
    if (name.text.trim().isEmpty) {
      showToast('Isi nama unit');
      return;
    }
    f
      ..name = name.text
      ..code = code.text
      ..serial = serial.text
      ..temp = temp.text
      ..racks = clampInt(racks.text, 1, 40)
      ..cap = clampInt(cap.text, 1, capMax);
    if (u != null) {
      if (editUnit(u!, f, applyAll: applyAll)) Navigator.pop(context);
    } else {
      final id = addUnit(f);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => UnitScreen(id)));
    }
  }
}
