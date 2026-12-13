// Alur langkah demi langkah: Tambah sampel (pilih unit › kotak › posisi › isi) dan Siapkan sampel baru.
import 'package:flutter/material.dart';

import '../src/actions.dart';
import '../src/consts.dart';
import '../src/excel_io.dart';
import '../src/i18n.dart';
import '../src/model.dart';
import '../src/pdf_print.dart';
import '../src/store.dart';
import '../src/util.dart';
import 'box.dart';
import 'common.dart';
import 'label_page.dart';
import 'sample_form.dart';

class StepHeader extends StatelessWidget {
  final int step, of;
  final String title, sub;
  const StepHeader(this.step, this.of, this.title, this.sub, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          for (var i = 0; i < of; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(color: i < step ? cs.primary : cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(2)),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Text(tr(title), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: TextStyle(color: cs.onSurfaceVariant))),
      ]),
    );
  }
}

class ChoiceTile extends StatelessWidget {
  final Widget? leading;
  final String title, sub;
  final String? trailing;
  final VoidCallback? onTap;
  final bool selected;
  const ChoiceTile({super.key, this.leading, required this.title, this.sub = '', this.trailing, this.onTap, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      color: selected ? cs.primaryContainer : null,
      child: ListTile(
        enabled: onTap != null,
        leading: leading,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: sub.isEmpty ? null : Text(sub),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (trailing != null) Text(trailing!, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right),
        ]),
        onTap: onTap,
      ),
    );
  }
}

// ---------------- Tambah sampel ----------------
class QuickAdd extends StatefulWidget {
  final String? unitId, boxId;
  const QuickAdd({super.key, this.unitId, this.boxId});
  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  String? unitId, rackId, boxId, pos;
  int step = 1;

  @override
  void initState() {
    super.initState();
    unitId = widget.unitId;
    boxId = widget.boxId;
    if (boxId != null) {
      final x = store.lab.findBox(boxId!);
      unitId = x?.u.id;
      step = x == null ? 1 : 3;
    } else if (unitId != null) {
      step = 2;
    }
  }

  void _back() {
    if (step <= 1) {
      Navigator.pop(context);
    } else {
      setState(() => step--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = store.lab;
    final u = unitId == null ? null : l.findUnit(unitId!);
    final x = boxId == null ? null : l.findBox(boxId!);
    Widget body;
    if (step == 1 || u == null) {
      body = ListView(children: [
        StepHeader(1, 4, 'Pilih freezer / unit', tr('Ketuk tempat sampel akan disimpan.')),
        for (final u in l.units)
          () {
            final empty = u.capacity - u.filled;
            return ChoiceTile(
              leading: Icon(unitIcon(u)),
              title: u.name,
              sub: [trData(unitTypes[u.type] ?? u.type), if (u.temp.isNotEmpty) u.temp, '${u.boxCount} ${tr(u.words.b)}'].join(' · '),
              trailing: empty > 0 ? (isEn ? '$empty empty' : '$empty posisi kosong') : tr('penuh'),
              onTap: empty > 0
                  ? () => setState(() {
                        unitId = u.id;
                        step = 2;
                      })
                  : null,
            );
          }(),
        if (l.units.isEmpty) EmptyNote(Icons.ac_unit, tr('Belum ada unit penyimpanan.')),
      ]);
    } else if (step == 2 || x == null || x.u.id != u.id) {
      body = ListView(children: [
        StepHeader(2, 4, u.isSemen ? 'Pilih kanister & goblet' : 'Pilih rak & kotak', u.name),
        for (final r in u.racks) ...[
          Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 4), child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700))),
          for (final b in r.boxes)
            ChoiceTile(
              leading: Dot(b.color.isEmpty ? Colors.grey : hexColor(b.color), size: 16),
              title: b.name,
              sub: '${trData(b.kindLabel)} · ${tr('terisi')} ${b.count}/${b.capacity}',
              trailing: b.capacity > b.count ? '${b.capacity - b.count} ${tr('kosong')}' : tr('penuh'),
              onTap: b.capacity > b.count
                  ? () => setState(() {
                        boxId = b.id;
                        pos = null;
                        step = 3;
                      })
                  : null,
            ),
          if (r.boxes.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(tr('Belum ada kotak di rak ini.'))),
        ],
      ]);
    } else if (step == 3 || pos == null || x.b.samples[pos] != null) {
      final b = x.b;
      final fe = b.firstEmpty();
      body = ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        StepHeader(3, 4, 'Pilih posisi kosong', '${u.name} › ${x.r.name} › ${b.name} · ${b.capacity - b.count} ${tr('posisi kosong')}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Card(child: Padding(padding: const EdgeInsets.all(10), child: BoxGrid(b, sel: pos, emptyOnly: true, onTap: (p) => setState(() {
                        pos = p;
                        step = 4;
                      })))),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: Legend()),
        if (fe != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () => setState(() {
                pos = fe;
                step = 4;
              }),
              child: Text(isEn ? 'Use the first empty position (${b.posLabel(fe)})' : 'Pakai posisi kosong pertama (${b.posLabel(fe)})'),
            ),
          ),
      ]);
    } else {
      final b = x.b;
      body = ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        StepHeader(4, 4, 'Isi data sampel', '${u.name} › ${x.r.name} › ${b.name} › ${b.posLabel(pos!)}'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SampleForm(
            key: ValueKey('$boxId$pos'),
            init: freshEntry(),
            edit: false,
            submitLabel: tr('Simpan & lanjut isi'),
            onSubmit: (d, n) {
              final ps = saveNew(b.id, pos!, d, n);
              if (ps.isEmpty) return;
              final nx = store.lab.findBox(b.id)!.b.firstEmpty(ps.last);
              setState(() {
                pos = nx;
                step = nx == null ? 2 : 4;
              });
            },
          ),
        ),
        Hint('Jenis, pemilik, tanggal, dan kolom tambahan diingat untuk sampel berikutnya.'),
      ]);
    }
    return PopScope(
      canPop: step <= 1 || widget.boxId != null,
      onPopInvokedWithResult: (did, _) {
        if (!did) _back();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr('Tambah sampel')), leading: IconButton(icon: const BackButtonIcon(), onPressed: _back)),
        body: Watch((_) => body),
      ),
    );
  }
}

// ---------------- Siapkan sampel baru ----------------
class PrepFlow extends StatefulWidget {
  const PrepFlow({super.key});
  @override
  State<PrepFlow> createState() => _PrepFlowState();
}

String _lastTube = '';
String _lastKind = '';

class _PrepFlowState extends State<PrepFlow> {
  String step = 'type';
  final hist = <String>[];
  String type = '', tube = '', kind = '', boxId = '', unitId = '';
  int n = 12;
  final name = TextEditingController();
  bool nameAuto = true;
  ({String boxId, List<String> pos, bool bench})? done;

  static const steps = ['type', 'tube', 'count', 'box', 'dest'];
  int get ix => step == 'unit' || step == 'rack' ? 4 : steps.indexOf(step);

  void go(String s) => setState(() {
        hist.add(step);
        step = s;
      });

  void back() {
    if (hist.isEmpty || step == 'done') {
      Navigator.pop(context);
      return;
    }
    setState(() => step = hist.removeLast());
  }

  String defName() => '$type ${today()}';
  List<String> get kindsFor => tube == 'straw' ? ['goblet10', 'goblet6'] : ['box9', 'box10', 'box5'];
  int kcap(String k) => kindByKey(k)!.rows * kindByKey(k)!.cols;
  String defKind() {
    if (kindsFor.contains(_lastKind)) return _lastKind;
    return tube == 'straw' ? 'goblet10' : (tube == '5 mL' || tube == '15 mL') ? 'box5' : 'box9';
  }

  List<Unit> freeFz() =>
      store.lab.units.where((u) => !u.isBench && (tube != 'straw' || u.type == 'ln2') && u.racks.any((r) => !r.full)).toList();
  Rack? benchRack() {
    for (final u in store.lab.units.where((u) => u.isBench)) {
      for (final r in u.racks) {
        if (!r.full) return r;
      }
    }
    return null;
  }

  List<BoxRef> oldBoxes() => store.lab
      .boxes()
      .where((x) =>
          !x.u.isBench &&
          !x.b.isPlate &&
          (tube == 'straw') == x.b.isStraw &&
          (tube != 'straw' || x.u.type == 'ln2') &&
          x.b.capacity - x.b.count >= n)
      .take(30)
      .toList();

  String seq() {
    final w = n.toString().length < 2 ? 2 : n.toString().length;
    final nm = name.text.trim().isEmpty ? defName() : name.text.trim();
    return n > 1 ? '$nm-${'1'.padLeft(w, '0')} … $nm-${'$n'.padLeft(w, '0')}' : nm;
  }

  void create(String? rackId) {
    final l = store.lab;
    final ex = boxId.isEmpty ? null : l.findBox(boxId);
    final base = name.text.trim().isEmpty ? defName() : name.text.trim();
    ({Unit u, Rack r})? tgt;
    if (ex != null) {
      if (ex.b.capacity - ex.b.count < n) return showToast('Kotak ini sudah penuh');
    } else {
      tgt = l.findRack(rackId ?? '');
      if (tgt == null) return;
      if (tgt.r.full) return showToast('${tgt.r.name} penuh');
    }
    final z = sizeOf(kind);
    final J bx = ex?.b.m ??
        <String, dynamic>{
          'id': uid(),
          'name': '${kind.startsWith('goblet') ? 'Goblet' : isEn ? 'Box' : 'Kotak'} $base',
          ...z.toJson(),
          'color': boxColors[l.boxes().length % 6],
          's': <String, dynamic>{},
        };
    final bb = Box(bx);
    final ps = <String>[];
    for (var r = 0; r < bb.rows && ps.length < n; r++) {
      for (var c = 0; c < bb.cols && ps.length < n; c++) {
        final p = posName(r, c);
        if (bb.raw[p] == null) ps.add(p);
      }
    }
    if (ps.length < n) return showToast('Kotak ini sudah penuh');
    final w = '$n'.length < 2 ? 2 : '$n'.length;
    final own = store.user, dt = today();
    final bench = (tgt != null && tgt.u.isBench) || (ex != null && ex.u.isBench);
    store.mutate('$n tabung $base disiapkan di ${bb.name}', () {
      if (tgt != null) tgt.r.rawBoxes.add(bx);
      for (var i = 0; i < ps.length; i++) {
        bb.raw[ps[i]] = <String, dynamic>{
          'name': n > 1 ? '$base-${'${i + 1}'.padLeft(w, '0')}' : base,
          'type': type,
          'owner': own,
          'date': dt,
          'exp': '',
          'qty': '',
          'notes': '',
          'x': <String, dynamic>{},
          'tube': tube,
        };
      }
    });
    setState(() {
      done = (boxId: bb.id, pos: ps, bench: bench);
      step = 'done';
      hist.clear();
    });
  }

  void pickRack() {
    final u = store.lab.findUnit(unitId);
    final rs = u?.racks.where((r) => !r.full).toList() ?? [];
    if (rs.isEmpty) return showToast('Tidak ada rak kosong');
    if (rs.length == 1) {
      create(rs.first.id);
    } else {
      go('rack');
    }
  }

  String room(int r) => isEn ? 'room for $r ${tube == 'straw' ? 'goblets' : 'boxes'}' : 'ruang untuk $r ${tube == 'straw' ? 'goblet' : 'kotak'}';

  @override
  Widget build(BuildContext context) {
    final l = store.lab;
    final cs = Theme.of(context).colorScheme;
    Widget body;
    Widget? foot;
    Widget head(String t, String s) => StepHeader(ix + 1, steps.length, t, s);
    if (l.units.isEmpty) {
      body = EmptyNote(Icons.ac_unit, 'Lab ini belum punya tempat penyimpanan. Tambahkan freezer, kulkas, atau tangki LN2 dulu, baru sampel bisa dicatat.');
    } else {
      switch (step) {
        case 'type':
          final nOut = outList().where((e) => e.k == 's').length;
          body = ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            head('Jenis sampel apa?', tr('Ketuk jenis sampel yang akan disimpan.')),
            _chips([
              for (final t in l.types)
                _Chip(t[0], selected: type == t[0], color: hexColor(t[1]), onTap: () {
                  type = t[0];
                  if (nameAuto) name.text = defName();
                  go('tube');
                }),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: OutlinedButton(onPressed: nOut == 0 ? null : () => Navigator.pop(context, 'work'), child: Text(isEn ? 'Samples out ($nOut)' : 'Sampel di luar ($nOut)')),
            ),
          ]);
        case 'tube':
          body = ListView(children: [
            head('Ukuran tabung?', type),
            _chips([
              for (final t in prTubes)
                _Chip(t, selected: (tube.isEmpty ? _lastTube : tube) == t, onTap: () {
                  tube = t;
                  _lastTube = t;
                  go('count');
                }),
            ]),
          ]);
        case 'count':
          body = ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            head('Berapa tabung?', '$type · $tube'),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filledTonal(iconSize: 28, onPressed: n > 1 ? () => setState(() => n--) : null, icon: const Icon(Icons.remove)),
              SizedBox(width: 96, child: Text('$n', textAlign: TextAlign.center, style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700))),
              IconButton.filledTonal(iconSize: 28, onPressed: n < 100 ? () => setState(() => n++) : null, icon: const Icon(Icons.add)),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: TextField(
                controller: name,
                maxLength: 60,
                decoration: InputDecoration(labelText: tr('Nama dasar')),
                onChanged: (_) => setState(() => nameAuto = false),
              ),
            ),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('${tr('Contoh')}: ${seq()}', style: TextStyle(color: cs.onSurfaceVariant))),
          ]);
          foot = FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) name.text = defName();
              go('box');
            },
            child: Text(tr('Lanjut')),
          );
        case 'box':
          final def = defKind(), olds = oldBoxes();
          final anyFit = kindsFor.any((k) => kcap(k) >= n);
          body = ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            head('Masukkan ke kotak mana?', '$n ${tr('tabung')} · $tube'),
            Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Text(tr('Kotak baru'), style: const TextStyle(fontWeight: FontWeight.w700))),
            for (final k in kindsFor)
              () {
                final c = kcap(k), ok = c >= n;
                return ChoiceTile(
                  selected: k == def && ok,
                  title: trData(kindByKey(k)!.label),
                  sub: '$c ${tr('posisi')}${ok ? '' : ' · ${tr('tidak muat')}'}${k == def && ok ? ' · ${tr('Disarankan')}' : ''}',
                  onTap: ok
                      ? () {
                          kind = k;
                          _lastKind = k;
                          boxId = '';
                          go('dest');
                        }
                      : null,
                );
              }(),
            if (!anyFit && olds.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(tr('Tidak ada kotak yang muat. Kurangi jumlah tabung.'), style: const TextStyle(color: Color(0xffd97706)))),
            if (olds.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: Text(tr('Pakai kotak yang sudah ada'), style: const TextStyle(fontWeight: FontWeight.w700))),
              for (final x in olds)
                ChoiceTile(
                  leading: Dot(x.b.color.isEmpty ? Colors.grey : hexColor(x.b.color), size: 16),
                  title: x.b.name,
                  sub: '${x.u.name} › ${x.r.name}',
                  trailing: '${x.b.capacity - x.b.count} ${tr('kosong')}',
                  onTap: () {
                    boxId = x.b.id;
                    kind = '';
                    create(null);
                  },
                ),
            ],
          ]);
        case 'dest':
          final fz = freeFz().isNotEmpty, bn = benchRack() != null;
          body = ListView(children: [
            head('Disimpan di mana?', '${trData(kindByKey(kind)!.label)} · $n ${tr('tabung')} · $type'),
            ChoiceTile(
              leading: const Icon(Icons.ac_unit),
              title: tr('Simpan ke freezer'),
              sub: tr(fz ? 'Pilih freezer dan rak' : 'Belum ada freezer dengan rak kosong'),
              onTap: fz ? () => go('unit') : null,
            ),
            ChoiceTile(
              leading: const Icon(Icons.table_restaurant_outlined),
              title: tr('Tinggal di meja'),
              sub: tr(bn ? 'Kotak diletakkan di unit Meja kerja' : 'Belum ada unit Meja kerja dengan ruang kosong'),
              onTap: bn ? () => create(benchRack()!.id) : null,
            ),
          ]);
        case 'unit':
          body = ListView(children: [
            head('Freezer mana?', ''),
            for (final u in freeFz())
              ChoiceTile(
                leading: Icon(unitIcon(u)),
                title: u.name,
                sub: [trData(unitTypes[u.type] ?? u.type), if (u.temp.isNotEmpty) u.temp].join(' · '),
                trailing: room(u.racks.where((r) => !r.full).fold(0, (a, r) => a + r.cap - r.rawBoxes.length)),
                onTap: () {
                  unitId = u.id;
                  pickRack();
                },
              ),
          ]);
        case 'rack':
          final u = l.findUnit(unitId);
          body = ListView(children: [
            head(u != null && u.isSemen ? 'Kanister mana?' : 'Rak mana?', u?.name ?? ''),
            for (final r in u?.racks.where((r) => !r.full) ?? const <Rack>[])
              ChoiceTile(title: r.name, trailing: room(r.cap - r.rawBoxes.length), onTap: () => create(r.id)),
          ]);
        default:
          final d = done!;
          final x = l.findBox(d.boxId);
          body = ListView(padding: const EdgeInsets.all(20), children: [
            const SizedBox(height: 16),
            CircleAvatar(radius: 34, backgroundColor: cs.primaryContainer, child: Icon(Icons.check, size: 38, color: cs.onPrimaryContainer)),
            const SizedBox(height: 16),
            Text(tr('Tersimpan'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text('${d.pos.length} ${tr('tabung')} $type · $tube', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (x != null)
              Card(
                child: ListTile(
                  title: Text('${x.u.name} › ${x.r.name} › ${x.b.name}'),
                  subtitle: Text('${tr('Posisi')} ${x.b.posLabel(d.pos.first)}${d.pos.length > 1 ? '–${x.b.posLabel(d.pos.last)}' : ''}'),
                ),
              ),
            if (d.bench)
              Card(
                color: cs.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(tr('Kotak masih di meja kerja. Pindahkan ke freezer nanti lewat "Pindahkan kotak ke rak lain".')),
                ),
              ),
            const SizedBox(height: 16),
            if (x != null) ...[
              FilledButton.tonalIcon(
                onPressed: () => push(context, LabelPage(targets: [for (final p in d.pos) LabelTarget.sample(x.b, p, x.b.samples[p]!)], title: 'Cetak label')),
                icon: const Icon(Icons.label_outline),
                label: Text(tr('Cetak label')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async => printPdf(await boxPdf(x.b.id), '${tr('Peta kotak')} ${x.b.name}'),
                icon: const Icon(Icons.print_outlined),
                label: Text(tr('Cetak peta kotak')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => BoxScreen(x.b.id))),
                icon: const Icon(Icons.grid_view),
                label: Text(tr('Lihat kotak')),
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                step = 'type';
                hist.clear();
                done = null;
                boxId = '';
                nameAuto = true;
              }),
              icon: const Icon(Icons.replay),
              label: Text(tr('Siapkan lagi')),
            ),
          ]);
          foot = FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Selesai')));
      }
    }
    return PopScope(
      canPop: hist.isEmpty,
      onPopInvokedWithResult: (did, _) {
        if (!did) back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Siapkan sampel')),
          leading: step == 'done' ? const SizedBox.shrink() : IconButton(icon: const BackButtonIcon(), onPressed: back),
        ),
        body: body,
        bottomNavigationBar: foot == null ? null : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: foot)),
      ),
    );
  }

  Widget _chips(List<Widget> cs) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(builder: (c, box) {
          final cols = box.maxWidth > 520 ? 3 : 2;
          final w = (box.maxWidth - (cols - 1) * 10) / cols;
          return Wrap(spacing: 10, runSpacing: 10, children: [for (final x in cs) SizedBox(width: w, child: x)]);
        }),
      );
}

/// Pilihan besar; teks dibungkus per kata, tidak dipotong di tengah kata.
class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? color;
  final VoidCallback onTap;
  const _Chip(this.label, {required this.onTap, this.selected = false, this.color});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            if (color != null) ...[Dot(color!, size: 14), const SizedBox(width: 10)],
            Expanded(
              child: Text(label.replaceAll('/', '/​'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ),
          ]),
        ),
      ),
    );
  }
}
