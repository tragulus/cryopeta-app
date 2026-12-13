import 'package:flutter/material.dart';

import '../src/actions.dart';
import '../src/consts.dart';
import '../src/excel_io.dart';
import '../src/i18n.dart';
import '../src/model.dart';
import '../src/pdf_print.dart';
import '../src/store.dart';
import '../src/util.dart';
import 'common.dart';
import 'label_page.dart';
import 'sample_form.dart';

/// Peta kotak: lingkaran (tabung) atau persegi (straw), diberi warna sesuai jenis sampel.
class BoxGrid extends StatelessWidget {
  final Box b;
  final String? sel;
  final void Function(String pos) onTap;
  final bool emptyOnly;
  const BoxGrid(this.b, {super.key, this.sel, required this.onTap, this.emptyOnly = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sw = b.isStraw, R = b.rows, C = b.cols;
    final head = TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600);
    return LayoutBuilder(builder: (c, box) {
      final lab = sw ? 0.0 : 18.0;
      final cell = ((box.maxWidth - lab) / C).clamp(10.0, 44.0);
      final dia = cell - (cell > 24 ? 5 : 3);
      Widget pos(int i, int j) {
        final p = posName(i, j);
        final s = b.samples[p];
        final selected = p == sel;
        final dis = emptyOnly && s != null;
        final col = s == null ? null : typeColor(s.type);
        final out = s?.outAt != null;
        final exp = s?.expired == true;
        final shape = sw ? BoxShape.rectangle : BoxShape.circle;
        return SizedBox(
          width: cell,
          height: sw ? cell * 2.2 : cell,
          child: Center(
            child: Semantics(
              button: true,
              label: '${b.posLabel(p)} ${s?.name ?? tr('kosong')}',
              child: InkWell(
                customBorder: sw ? null : const CircleBorder(),
                onTap: dis ? null : () => onTap(p),
                child: Container(
                  width: dia,
                  height: sw ? cell * 2.1 : dia,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: shape,
                    borderRadius: sw ? BorderRadius.circular(dia / 3) : null,
                    color: col == null ? cs.surface : (out ? col.withValues(alpha: .35) : col),
                    border: Border.all(
                      color: selected
                          ? cs.primary
                          : exp
                              ? const Color(0xfff59e0b)
                              : cs.outlineVariant,
                      width: selected ? 3 : (exp ? 2.4 : 1),
                    ),
                  ),
                  child: dia >= 22 && sw
                      ? Text('${j + 1}', style: TextStyle(fontSize: 10, color: col == null ? cs.onSurfaceVariant : onColor(col)))
                      : null,
                ),
              ),
            ),
          ),
        );
      }

      return Column(mainAxisSize: MainAxisSize.min, children: [
        if (!sw)
          Row(children: [
            SizedBox(width: lab),
            for (var j = 0; j < C; j++) SizedBox(width: cell, child: Center(child: Text('${j + 1}', style: head))),
          ]),
        for (var i = 0; i < R; i++)
          Row(children: [
            if (!sw) SizedBox(width: lab, child: Text(String.fromCharCode(65 + i), style: head)),
            for (var j = 0; j < C; j++) pos(i, j),
          ]),
      ]);
    });
  }
}

class Legend extends StatelessWidget {
  final Box? b;
  const Legend({super.key, this.b});
  @override
  Widget build(BuildContext context) {
    final used = b?.samples.values.map((s) => s.type).toSet();
    final ts = store.lab.types.where((t) => used == null || used.contains(t[0])).toList();
    final ts2 = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Wrap(spacing: 12, runSpacing: 6, children: [
      for (final t in ts)
        Row(mainAxisSize: MainAxisSize.min, children: [Dot(hexColor(t[1]), size: 10), const SizedBox(width: 5), Text(t[0], style: ts2)]),
      Row(mainAxisSize: MainAxisSize.min, children: [const Dot(Color(0xfff59e0b), size: 10, ring: true), const SizedBox(width: 5), Text(tr('Kedaluwarsa'), style: ts2)]),
      if (b?.samples.values.any((s) => s.outAt != null) == true)
        Row(mainAxisSize: MainAxisSize.min, children: [Dot(Colors.grey.withValues(alpha: .4), size: 10), const SizedBox(width: 5), Text(tr('Pudar: sedang diambil'), style: ts2)]),
    ]);
  }
}

class BoxScreen extends StatefulWidget {
  final String boxId;
  final String? pos;
  const BoxScreen(this.boxId, {super.key, this.pos});
  @override
  State<BoxScreen> createState() => _BoxScreenState();
}

class _BoxScreenState extends State<BoxScreen> {
  String? sel;

  @override
  void initState() {
    super.initState();
    sel = widget.pos;
    if (sel != null) WidgetsBinding.instance.addPostFrameCallback((_) => _tap(sel!));
  }

  @override
  Widget build(BuildContext context) {
    return Watch((c) {
      final x = store.lab.findBox(widget.boxId);
      if (x == null) {
        return Scaffold(appBar: AppBar(), body: EmptyNote(Icons.inventory_2_outlined, tr('Kotak tidak ditemukan di lab ini')));
      }
      final b = x.b;
      final list = store.boxView == 'list';
      final cs = Theme.of(c).colorScheme;
      return Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.name, overflow: TextOverflow.ellipsis),
            Text('${x.u.name} › ${x.r.name}', style: Theme.of(c).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
          ]),
          actions: [
            IconButton(
              tooltip: tr(list ? 'Peta' : 'Daftar'),
              icon: Icon(list ? Icons.grid_view : Icons.view_list),
              onPressed: () => store.setBoxView(list ? 'map' : 'list'),
            ),
            PopupMenuButton<String>(onSelected: (k) => _menu(k, x), itemBuilder: (_) => _menuItems(x)),
          ],
        ),
        floatingActionButton: b.firstEmpty() == null
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _tap(b.firstEmpty()!),
                icon: const Icon(Icons.add),
                label: Text(tr('Tambah sampel')),
              ),
        body: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 160), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Chip(
                avatar: b.color.isEmpty ? null : Dot(hexColor(b.color)),
                label: Text(trData(b.kindLabel)),
                visualDensity: VisualDensity.compact,
              ),
              Chip(label: Text('${b.count}/${b.capacity} ${tr('terisi')}'), visualDensity: VisualDensity.compact),
              Chip(label: Text('${tr('Kode')} ${b.code}'), visualDensity: VisualDensity.compact),
            ]),
          ),
          if (b.outAt != null)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              color: cs.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(isEn ? 'At ${x.u.name} for ${dur(nowMs - b.outAt!, en: true)}' : 'Di ${x.u.name} sejak ${dur(nowMs - b.outAt!)} lalu'),
                subtitle: b.home == null ? null : Text('${tr('Asal')}: ${_rackPath(b.home!)}'),
                trailing: b.home != null && store.lab.findRack(b.home!) != null
                    ? FilledButton.tonal(onPressed: () => moveBox(b.id, b.home!), child: Text(tr('Kembalikan')))
                    : null,
              ),
            ),
          if (!list)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: BoxGrid(b, sel: sel, onTap: _tap),
                ),
              ),
            ),
          if (!list) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Legend(b: b)),
          if (!list && b.count == 0) Hint(tr('Ketuk posisi kosong untuk menambah sampel.')),
          if (list) ..._listRows(b),
        ]),
      );
    });
  }

  String _rackPath(String rackId) {
    final t = store.lab.findRack(rackId);
    return t == null ? '–' : '${t.u.name} › ${t.r.name}';
  }

  List<Widget> _listRows(Box b) {
    final ps = b.filledPositions();
    if (ps.isEmpty) return [EmptyNote(Icons.science_outlined, tr('Kotak kosong'))];
    return [
      for (final p in ps)
        () {
          final s = b.samples[p]!;
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: typeColor(s.type),
              foregroundColor: onColor(typeColor(s.type)),
              child: Text(b.posLabel(p).replaceFirst('Straw ', ''), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            title: Text(s.name),
            subtitle: Text([s.type, if (s.owner.isNotEmpty) s.owner, if (s.exp.isNotEmpty) '${tr('Kedaluwarsa')} ${fd(s.exp)}'].join(' · ')),
            trailing: s.expired
                ? const Icon(Icons.warning_amber_rounded, color: Color(0xfff59e0b))
                : s.outAt != null
                    ? const Icon(Icons.back_hand_outlined)
                    : null,
            onTap: () => _tap(p),
          );
        }(),
    ];
  }

  Future<void> _tap(String p) async {
    final x = store.lab.findBox(widget.boxId);
    if (x == null) return;
    setState(() => sel = p);
    if (x.b.samples[p] == null) {
      await push(context, AddSampleScreen(boxId: x.b.id, pos: p));
    } else {
      await showSample(context, x.b.id, p);
    }
    if (mounted) setState(() {});
  }

  List<PopupMenuEntry<String>> _menuItems(BoxRef x) {
    PopupMenuItem<String> it(String k, IconData i, String t) => PopupMenuItem(value: k, child: ListTile(leading: Icon(i), title: Text(tr(t)), contentPadding: EdgeInsets.zero));
    final hasBench = store.lab.units.any((u) => u.isBench);
    return [
      it('print', Icons.print_outlined, 'Cetak peta kotak'),
      it('qr', Icons.qr_code_2, 'Label QR kotak'),
      if (x.b.count > 0) it('labels', Icons.label_outline, 'Cetak label sampel'),
      it('xlsx', Icons.table_view_outlined, 'Ekspor kotak ini (Excel)'),
      const PopupMenuDivider(),
      it('edit', Icons.edit_outlined, 'Pengaturan kotak'),
      it('move', Icons.drive_file_move_outline, 'Pindahkan kotak ke rak lain'),
      if (!x.u.isBench && hasBench) it('bench', Icons.table_restaurant_outlined, 'Bawa ke meja kerja'),
      it('del', Icons.delete_outline, 'Hapus kotak'),
    ];
  }

  Future<void> _menu(String k, BoxRef x) async {
    switch (k) {
      case 'print':
        final bytes = await boxPdf(x.b.id);
        await printPdf(bytes, '${tr('Peta kotak')} ${x.b.name}');
      case 'qr':
        await push(context, LabelPage(targets: [LabelTarget.box(x.b)], title: 'Label QR kotak', boxLabel: true));
      case 'labels':
        await push(context, LabelPage(targets: [for (final p in x.b.filledPositions()) LabelTarget.sample(x.b, p, x.b.samples[p]!)], title: 'Cetak label sampel'));
      case 'xlsx':
        final r = exportSamples(boxId: x.b.id);
        if (r != null) await deliver(r.name, r.bytes, xlsxMime);
      case 'edit':
        await editBoxDialog(context, x);
      case 'move':
        await moveBoxDialog(context, x);
      case 'bench':
        boxToBench(x.b.id);
      case 'del':
        if (await confirm(context, 'Hapus kotak ${x.b.name}?', x.b.count > 0 ? 'Kotak dan ${x.b.count} sampel di dalamnya ikut terhapus.' : '')) {
          deleteBox(x);
          if (mounted) Navigator.pop(context);
        }
    }
  }
}

// ------------------- sampel -------------------
Future<void> showSample(BuildContext context, String boxId, String pos) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => SampleSheet(boxId, pos),
    );

class SampleSheet extends StatefulWidget {
  final String boxId, pos;
  const SampleSheet(this.boxId, this.pos, {super.key});
  @override
  State<SampleSheet> createState() => _SampleSheetState();
}

class _SampleSheetState extends State<SampleSheet> {
  late String boxId = widget.boxId, pos = widget.pos;

  @override
  Widget build(BuildContext context) {
    return Watch((c) {
      final x = store.lab.findBox(boxId);
      final s = x?.b.samples[pos];
      if (x == null || s == null) {
        return SizedBox(height: 160, child: Center(child: Text(tr('Sampel sudah tidak ada di posisi ini'))));
      }
      final b = x.b;
      final cs = Theme.of(c).colorScheme;
      final fl = b.filledPositions();
      final ix = fl.indexOf(pos);
      final q = qtyNum(s.qty);
      Widget row(String k, String v, {bool warn = false}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 130, child: Text(tr(k), style: TextStyle(color: cs.onSurfaceVariant))),
              Expanded(child: Text(v.isEmpty ? '–' : v, style: warn ? const TextStyle(color: Color(0xffd97706), fontWeight: FontWeight.w700) : null)),
            ]),
          );
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: .72,
        maxChildSize: .95,
        builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Row(children: [
            IconButton(onPressed: ix > 0 ? () => setState(() => pos = fl[ix - 1]) : null, icon: const Icon(Icons.chevron_left), tooltip: tr('Sampel sebelumnya')),
            Expanded(
              child: Column(children: [
                Text(s.name, textAlign: TextAlign.center, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                Text('${ix + 1} / ${fl.length}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
              ]),
            ),
            IconButton(onPressed: ix < fl.length - 1 ? () => setState(() => pos = fl[ix + 1]) : null, icon: const Icon(Icons.chevron_right), tooltip: tr('Sampel berikutnya')),
          ]),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [
            Chip(avatar: Dot(typeColor(s.type)), label: Text(s.type), visualDensity: VisualDensity.compact),
            if (s.expired)
              Chip(
                avatar: const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xffd97706)),
                label: Text(tr('Kedaluwarsa')),
                visualDensity: VisualDensity.compact,
              ),
          ]),
          const SizedBox(height: 4),
          Text('${x.u.name} › ${x.r.name} › ${b.name} › ${b.posLabel(pos)}', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
          if (s.outAt != null)
            Card(
              color: cs.tertiaryContainer,
              margin: const EdgeInsets.only(top: 12),
              child: ListTile(
                leading: const Icon(Icons.back_hand_outlined),
                title: Text(s.outBy.isNotEmpty
                    ? (isEn ? 'Held by ${s.outBy} since ${fmtDateTime(s.outAt!, en: true)}' : 'Dipegang ${s.outBy} sejak ${fmtDateTime(s.outAt!)}')
                    : (isEn ? 'Held since ${fmtDateTime(s.outAt!, en: true)}' : 'Dipegang sejak ${fmtDateTime(s.outAt!)}')),
              ),
            ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: s.outAt != null ? null : () => takeSample(b, pos),
                icon: const Icon(Icons.back_hand_outlined),
                label: Text(tr('Ambil')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: s.outAt == null && s.home == null
                    ? null
                    : () {
                        final r = returnSample(b.id, pos);
                        if (r != null) setState(() { boxId = r.$1; pos = r.$2; });
                      },
                icon: const Icon(Icons.undo),
                label: Text(tr('Kembalikan')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(foregroundColor: cs.error),
                onPressed: () async {
                  if (await confirm(c, 'Sampel habis?', '${s.name} dikeluarkan dari ${b.name} ${b.posLabel(pos)}.', ok: 'Habis')) {
                    depleteSample(b, pos);
                    if (c.mounted) Navigator.pop(c);
                  }
                },
                icon: const Icon(Icons.done_all),
                label: Text(tr('Habis')),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          row('Pemilik', s.owner),
          row('Disimpan', fd(s.date)),
          row('Kedaluwarsa', fd(s.exp), warn: s.expired),
          row('Volume/jumlah', s.qty),
          row('Freeze-thawing', s.ft > 0 ? '${s.ft}×' : '', warn: s.ft >= 3),
          if ('${s.m['tube'] ?? ''}'.isNotEmpty) row('Tabung', '${s.m['tube']}'),
          for (final f in store.lab.fields) row('${f['label']}', '${s.x[f['id']] ?? ''}'),
          row('Catatan', s.notes),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => push(c, EditSampleScreen(b.id, pos)),
              icon: const Icon(Icons.edit_outlined),
              label: Text(tr('Ubah')),
            ),
            if (q != null)
              OutlinedButton.icon(onPressed: () => _use(c, b, s), icon: const Icon(Icons.water_drop_outlined), label: Text(tr('Catat pemakaian'))),
            OutlinedButton.icon(
              onPressed: () async {
                final r = await push<(String, String)>(c, MoveSampleScreen(b.id, pos));
                if (r != null) setState(() { boxId = r.$1; pos = r.$2; });
              },
              icon: const Icon(Icons.drive_file_move_outline),
              label: Text(tr('Pindahkan')),
            ),
            if (s.outAt == null && s.home == null && !x.u.isBench && store.lab.units.any((u) => u.isBench))
              OutlinedButton.icon(
                onPressed: () {
                  final r = benchSample(b.id, pos);
                  if (r != null) setState(() { boxId = r.$1; pos = r.$2; });
                },
                icon: const Icon(Icons.table_restaurant_outlined),
                label: Text(tr('Ke meja kerja')),
              ),
            OutlinedButton.icon(
              onPressed: () => push(c, LabelPage(targets: [LabelTarget.sample(b, pos, s)], title: 'Cetak label')),
              icon: const Icon(Icons.label_outline),
              label: Text(tr('Cetak label')),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: cs.error),
              onPressed: () async {
                if (await confirm(c, 'Hapus sampel ${s.name}?', '')) {
                  deleteSample(b, pos);
                  if (c.mounted) Navigator.pop(c);
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('Hapus')),
            ),
          ]),
        ]),
      );
    });
  }

  Future<void> _use(BuildContext c, Box b, Sample s) async {
    final q = qtyNum(s.qty)!;
    final v = await prompt(c, '${tr('Catat pemakaian')} ${s.name}',
        hint: isEn ? 'Amount used${q.u.isEmpty ? '' : ' (${q.u})'}, e.g. 50' : 'Jumlah dipakai${q.u.isEmpty ? '' : ' (${q.u})'}, mis. 50',
        kb: const TextInputType.numberWithOptions(decimal: true));
    if (v != null && v.trim().isNotEmpty) useQty(b, pos, v);
  }
}

class AddSampleScreen extends StatelessWidget {
  final String boxId, pos;
  const AddSampleScreen({super.key, required this.boxId, required this.pos});
  @override
  Widget build(BuildContext context) {
    final x = store.lab.findBox(boxId)!;
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Sampel baru')} · ${x.b.posLabel(pos)}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${x.u.name} › ${x.r.name} › ${x.b.name} › ${x.b.posLabel(pos)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        SampleForm(
          init: freshEntry(),
          edit: false,
          submitLabel: '${tr('Simpan ke')} ${x.b.posLabel(pos)}',
          onSubmit: (d, n) {
            final ps = saveNew(boxId, pos, d, n);
            if (ps.isNotEmpty) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

class EditSampleScreen extends StatelessWidget {
  final String boxId, pos;
  const EditSampleScreen(this.boxId, this.pos, {super.key});
  @override
  Widget build(BuildContext context) {
    final x = store.lab.findBox(boxId)!;
    final s = x.b.samples[pos]!;
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Ubah')} ${x.b.posLabel(pos)}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SampleForm(
          init: SampleData.of(s),
          edit: true,
          submitLabel: tr('Simpan perubahan'),
          onSubmit: (d, _) {
            editSample(x.b, pos, d);
            Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

/// Pilih kotak dan posisi tujuan untuk memindah sampel.
class MoveSampleScreen extends StatefulWidget {
  final String boxId, pos;
  const MoveSampleScreen(this.boxId, this.pos, {super.key});
  @override
  State<MoveSampleScreen> createState() => _MoveSampleScreenState();
}

class _MoveSampleScreenState extends State<MoveSampleScreen> {
  late String to = widget.boxId;
  String? toPos;

  @override
  Widget build(BuildContext context) {
    final l = store.lab;
    final from = l.findBox(widget.boxId)!;
    final s = from.b.samples[widget.pos];
    final t = l.findBox(to) ?? from;
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Pindahkan')} ${s?.name ?? ''}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${tr('Dari')} ${from.b.name} › ${from.b.posLabel(widget.pos)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: to,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Kotak tujuan')),
          items: [
            for (final y in l.boxes())
              DropdownMenuItem(
                value: y.b.id,
                child: Text('${y.u.name} › ${y.r.name} › ${y.b.name} (${y.b.capacity - y.b.count} ${tr('kosong')})', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            to = v ?? to;
            toPos = null;
          }),
        ),
        const SizedBox(height: 16),
        Text(tr('Ketuk posisi kosong tujuan'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(child: Padding(padding: const EdgeInsets.all(10), child: BoxGrid(t.b, sel: toPos, emptyOnly: true, onTap: (p) => setState(() => toPos = p)))),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: toPos == null
              ? null
              : () {
                  if (moveSample(widget.boxId, widget.pos, to, toPos!)) Navigator.pop(context, (to, toPos!));
                },
          child: Text(toPos == null ? tr('Pilih posisi tujuan') : '${tr('Pindahkan ke')} ${t.b.name} ${t.b.posLabel(toPos!)}'),
        ),
      ]),
    );
  }
}

// ------------------- kotak -------------------
class SizePicker extends StatefulWidget {
  final String kind;
  final Size custom;
  final bool allowStraw;
  final void Function(String kind, Size custom) onChanged;
  const SizePicker({super.key, required this.kind, required this.custom, required this.onChanged, this.allowStraw = true});
  @override
  State<SizePicker> createState() => _SizePickerState();
}

class _SizePickerState extends State<SizePicker> {
  late String kind = widget.kind;
  late String shape = widget.custom.kind;
  late final rows = TextEditingController(text: '${widget.custom.rows}'), cols = TextEditingController(text: '${widget.custom.cols}');

  void _emit() => widget.onChanged(kind, Size(shape, clampInt(rows.text, 1, 26), clampInt(cols.text, 1, 24)));

  @override
  Widget build(BuildContext context) {
    final ks = kinds.where((k) => widget.allowStraw || k.shape != 'straw').toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<String>(
        value: ks.any((k) => k.key == kind) || kind == 'custom' ? kind : ks.first.key,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr('Ukuran kotak')),
        items: [
          for (final k in ks) DropdownMenuItem(value: k.key, child: Text(trData(k.label))),
          DropdownMenuItem(value: 'custom', child: Text(tr('Ukuran lain (atur sendiri)'))),
        ],
        onChanged: (v) {
          setState(() => kind = v ?? kind);
          _emit();
        },
      ),
      if (kind == 'custom') ...[
        const SizedBox(height: 12),
        Seg<String>([('box', 'Kotak'), ('plate', 'Plate'), if (widget.allowStraw) ('straw', 'Goblet straw')], shape, (v) {
          setState(() => shape = v);
          _emit();
        }),
        const SizedBox(height: 12),
        Row(children: [
          if (shape != 'straw') ...[
            Expanded(child: TextField(controller: rows, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Baris')), onChanged: (_) => _emit())),
            const SizedBox(width: 12),
          ],
          Expanded(
              child: TextField(
                  controller: cols,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr(shape == 'straw' ? 'Jumlah straw' : 'Kolom')),
                  onChanged: (_) => _emit())),
        ]),
      ],
    ]);
  }
}

class ColorPick extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const ColorPick(this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (var i = 0; i < boxColors.length; i++)
        Tooltip(
          message: trData(boxColorNames[i]),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onChanged(boxColors[i]),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: hexColor(boxColors[i]),
                shape: BoxShape.circle,
                border: Border.all(color: value == boxColors[i] ? cs.primary : cs.outlineVariant, width: value == boxColors[i] ? 3 : 1),
              ),
              child: value == boxColors[i] ? Icon(Icons.check, size: 18, color: onColor(hexColor(boxColors[i]))) : null,
            ),
          ),
        ),
    ]);
  }
}

Future<void> editBoxDialog(BuildContext context, BoxRef x) async {
  final b = x.b;
  final name = TextEditingController(text: b.name);
  var kind = b.kindKey, custom = Size(b.kind, b.rows, b.cols), color = b.color.isEmpty ? boxColors.first : b.color;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, ss) => AlertDialog(
        title: Text(tr('Pengaturan kotak')),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: tr('Nama'))),
          const SizedBox(height: 12),
          SizePicker(kind: kind, custom: custom, allowStraw: x.u.type == 'ln2' || x.u.isBench, onChanged: (k, cz) => ss(() => (kind, custom) = (k, cz))),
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
              if (editBox(b, name.text, z, color)) Navigator.pop(c);
            },
            child: Text(tr('Simpan')),
          ),
        ],
      ),
    ),
  );
}

Future<void> moveBoxDialog(BuildContext context, BoxRef x) async {
  final l = store.lab;
  String? to;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, ss) => AlertDialog(
        title: Text(tr('Pindahkan kotak ke rak lain')),
        content: DropdownButtonFormField<String>(
          value: to,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Rak tujuan')),
          items: [
            for (final u in l.units)
              for (final r in u.racks)
                if (r.id != x.r.id)
                  DropdownMenuItem(
                    value: r.id,
                    enabled: !r.full,
                    child: Text('${u.name} › ${r.name} (${r.rawBoxes.length}/${r.cap})', overflow: TextOverflow.ellipsis),
                  ),
          ],
          onChanged: (v) => ss(() => to = v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          FilledButton(
            onPressed: to == null
                ? null
                : () {
                    if (moveBox(x.b.id, to!)) Navigator.pop(c);
                  },
            child: Text(tr('Pindahkan kotak')),
          ),
        ],
      ),
    ),
  );
}
