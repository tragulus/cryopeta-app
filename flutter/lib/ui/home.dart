// Kerangka utama: menu bawah Penyimpanan, Cari, Sampel, Pengaturan.
import 'package:flutter/material.dart';

import '../src/actions.dart';
import '../src/excel_io.dart';
import '../src/i18n.dart';
import '../src/model.dart';
import '../src/store.dart';
import '../src/util.dart';
import 'box.dart';
import 'common.dart';
import 'flows.dart';
import 'scan.dart';
import 'settings.dart';
import 'storage.dart';

final ValueNotifier<int> homeTab = ValueNotifier(0);

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: homeTab,
      builder: (c, i, _) => Scaffold(
        body: IndexedStack(index: i, children: const [StorageTab(), FindTab(), WorkTab(), SettingsPage()]),
        bottomNavigationBar: Watch(
          (_) => NavigationBar(
            selectedIndex: i,
            onDestinationSelected: (v) => homeTab.value = v,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              NavigationDestination(icon: const Icon(Icons.ac_unit_outlined), selectedIcon: const Icon(Icons.ac_unit), label: tr('Penyimpanan')),
              NavigationDestination(icon: const Icon(Icons.search), label: tr('Cari')),
              NavigationDestination(
                icon: Badge(isLabelVisible: _outCount() > 0, label: Text('${_outCount()}'), child: const Icon(Icons.science_outlined)),
                selectedIcon: const Icon(Icons.science),
                label: tr('Sampel'),
              ),
              NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: tr('Pengaturan')),
            ],
          ),
        ),
      ),
    );
  }
}

int _outCount() => outList().where((e) => e.k == 's').length;

BoxRef? _findBoxAll(String id) {
  for (final l in store.labs) {
    for (final x in l.boxes()) {
      if (x.b.id.toLowerCase() == id) return x;
    }
  }
  return null;
}

/// Kode kotak dari tautan (#k=) atau kode yang diketik.
String? boxRef(String txt) {
  final t = txt.trim();
  var m = RegExp(r'[#?&](?:k|kotak)=([a-z0-9_-]{3,16})', caseSensitive: false).firstMatch(t);
  if (m != null) return m.group(1)!.toLowerCase();
  m = RegExp(r'^(?:kotak|box|kode|code)?[\s:#-]*([a-z0-9]{6,12})$', caseSensitive: false).firstMatch(t);
  return m != null && _findBoxAll(m.group(1)!.toLowerCase()) != null ? m.group(1)!.toLowerCase() : null;
}

/// Buka hasil scan: QR kotak membuka kotaknya, QR label tabung membuka sampelnya. Juga lintas lab.
bool openBoxCode(BuildContext context, String raw) {
  final id = boxRef(raw);
  if (id != null) {
    final x = _findBoxAll(id);
    if (x == null) {
      showToast(isEn
          ? 'Box ${id.toUpperCase()} is not on this device. Restore a backup or sync the lab data first.'
          : 'Kotak ${id.toUpperCase()} tidak ada di perangkat ini. Pulihkan cadangan atau sinkronkan data lab dulu.');
      return false;
    }
    if (x.lab.id != store.lab.id) store.switchLab(x.lab.id);
    push(context, BoxScreen(x.b.id));
    return true;
  }
  final parts = raw.split('|').map((e) => e.trim()).toList();
  final nm = parts.first.toLowerCase(), loc = parts.length > 1 ? parts[1].toLowerCase() : '';
  SampleRef? hit;
  for (final l in [store.lab, ...store.labs.where((l) => l.id != store.lab.id)]) {
    for (final y in l.samples()) {
      if (loc.isNotEmpty && loc == '${y.x.b.name} ${y.x.b.posLabel(y.pos)}'.toLowerCase()) {
        hit = y;
        break;
      }
    }
    hit ??= l.samples().where((y) => y.s.name.toLowerCase() == nm).firstOrNull;
    if (hit != null) break;
  }
  if (hit == null) {
    showToast(isEn ? 'Sample not found: ${parts.first}' : 'Sampel tidak ditemukan: ${parts.first}');
    return false;
  }
  if (hit.x.lab.id != store.lab.id) store.switchLab(hit.x.lab.id);
  push(context, BoxScreen(hit.x.b.id, pos: hit.pos));
  return true;
}

Future<void> scanAndOpen(BuildContext context) async {
  final code = await push<String>(context, const ScanScreen());
  if (code != null && context.mounted) openBoxCode(context, code);
}

Future<void> doBackup() async {
  final f = backupJson();
  await deliver(f.name, f.bytes, 'application/json', msg: 'Cadangan disimpan. Simpan file ini ke Google Drive.');
  await store.markBackup();
}

// ---------------- Penyimpanan ----------------
class StorageTab extends StatelessWidget {
  const StorageTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Watch((_) {
      final l = store.lab;
      final cs = Theme.of(context).colorScheme;
      final units = l.units;
      final all = l.samples().toList();
      final ex = all.where((x) => x.s.expired).length;
      final ol = outList();
      final out = ol.where((e) => e.k == 's').length;
      final late = ol.where((e) => nowMs - e.t > 4 * 3600000).length;
      final full = l.boxes().where((x) => x.nearlyFull).length;
      final due = all.isNotEmpty && store.backupDue;
      final chips = <Widget>[
        if (ex > 0) _alert(context, Icons.event_busy, isEn ? '$ex expired' : '$ex kedaluwarsa', true, () => push(context, const SampleListScreen(expired: true))),
        if (due) _alert(context, Icons.cloud_upload_outlined, tr('Cadangkan'), true, doBackup),
        if (full > 0) _alert(context, Icons.inventory_2_outlined, isEn ? '$full nearly full' : '$full kotak hampir penuh', false, () => push(context, const FullBoxesScreen())),
        if (out > 0) _alert(context, Icons.science_outlined, isEn ? '$out out' : '$out sampel di luar', true, () => homeTab.value = 2),
        if (late > 0) _alert(context, Icons.schedule, isEn ? '$late over 4 hours' : '$late lewat 4 jam', true, () => homeTab.value = 2),
      ];
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 12,
          title: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showLabSwitcher(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                LabAvatar(l, size: 36),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('CryoPeta', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                    Text(l.name.isEmpty ? tr('Lab Anda') : l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                  ]),
                ),
                const Icon(Icons.expand_more, size: 20),
              ]),
            ),
          ),
          actions: [
            IconButton(tooltip: tr('Scan QR'), icon: const Icon(Icons.qr_code_scanner), onPressed: () => scanAndOpen(context)),
            IconButton(tooltip: tr('Riwayat'), icon: const Icon(Icons.history), onPressed: () => push(context, const HistoryScreen())),
          ],
        ),
        floatingActionButton: units.isEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: () => push(context, const QuickAdd()),
                icon: const Icon(Icons.add),
                label: Text(tr('Tambah sampel')),
              ),
        body: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 160), children: [
          if (chips.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Wrap(spacing: 8, runSpacing: 8, children: chips)),
          if (units.isEmpty) ..._empty(context) else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text('${all.length} ${tr('sampel')} · ${units.length} ${tr('unit')}', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
            for (final u in units) UnitCard(u),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: OutlinedButton.icon(onPressed: () => push(context, const UnitForm()), icon: const Icon(Icons.add), label: Text(tr('Tambah unit penyimpanan'))),
            ),
          ],
        ]),
      );
    });
  }

  Widget _alert(BuildContext c, IconData i, String t, bool warn, VoidCallback onTap) {
    final cs = Theme.of(c).colorScheme;
    final col = warn ? const Color(0xffd97706) : cs.primary;
    return ActionChip(
      avatar: Icon(i, size: 18, color: col),
      label: Text(t),
      side: BorderSide(color: col.withValues(alpha: .5)),
      onPressed: onTap,
    );
  }

  List<Widget> _empty(BuildContext context) => [
        EmptyNote(Icons.ac_unit, 'Lab ini belum punya tempat penyimpanan. Tambahkan freezer, kulkas, atau tangki LN2 dulu, baru sampel bisa dicatat.'),
        ChoiceTile(
          leading: const Icon(Icons.add_box_outlined),
          title: tr('Tambah penyimpanan pertama'),
          sub: tr('Freezer, kulkas, tangki LN2, atau meja kerja'),
          onTap: () => push(context, const UnitForm()),
        ),
        ChoiceTile(
          leading: const Icon(Icons.table_view_outlined),
          title: tr('Isi dari Excel'),
          sub: tr('Unduh template kotak + sampel, isi, lalu impor'),
          onTap: () => showExcelSheet(context),
        ),
      ];
}

Future<void> showExcelSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(tr('Template Excel kotak + sampel')),
            onTap: () {
              Navigator.pop(c);
              final f = template(true);
              deliver(f.name, f.bytes, xlsxMime, msg: 'Template diunduh. Isi di Excel, lalu tekan Impor Excel/CSV/JSON.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(tr('Template Excel sampel saja')),
            onTap: () {
              Navigator.pop(c);
              final f = template(false);
              deliver(f.name, f.bytes, xlsxMime, msg: 'Template diunduh. Isi di Excel, lalu tekan Impor Excel/CSV/JSON.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: Text(tr('Impor Excel/CSV/JSON')),
            onTap: () async {
              Navigator.pop(c);
              await importDialog();
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );

Future<void> importDialog() async {
  final f = await pickFile(['xlsx', 'csv', 'json', 'txt']);
  if (f == null) return;
  showToast(importFile(f.name, f.bytes));
}

Future<void> showLabSwitcher(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Watch(
          (_) => ListView(shrinkWrap: true, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(tr('Sampel dicatat per lab. Pilih lab yang mau dibuka.'), style: TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant)),
            ),
            for (final l in store.labs)
              ListTile(
                leading: LabAvatar(l, size: 36),
                title: Text(l.name),
                subtitle: Text('${l.units.length} ${tr('unit')} · ${l.samples().length} ${tr('sampel')}'),
                trailing: l.id == store.lab.id ? Icon(Icons.check_circle, color: Theme.of(c).colorScheme.primary) : null,
                onTap: () {
                  store.switchLab(l.id);
                  Navigator.pop(c);
                },
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(tr('+ Lab baru')),
              onTap: () {
                Navigator.pop(c);
                newLabDialog(context);
              },
            ),
          ]),
        ),
      ),
    );

Future<void> newLabDialog(BuildContext context) async {
  final name = TextEditingController();
  var mode = 'empty';
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(tr('Buat lab baru')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, decoration: InputDecoration(labelText: tr('Nama lab'), hintText: tr('mis. Lab Reproduksi Hewan'))),
            const SizedBox(height: 12),
            for (final (k, l) in [('empty', 'Lab baru, mulai dari kosong'), ('copy', 'Salin freezer dan jenis sampel dari lab ini'), ('sample', 'Coba dengan data contoh')])
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: k,
                groupValue: mode,
                title: Text(tr(l)),
                onChanged: (v) => set(() => mode = v!),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          FilledButton(
            onPressed: () {
              if (newLab(name.text, mode)) Navigator.pop(c);
            },
            child: Text(tr('Buat lab')),
          ),
        ],
      ),
    ),
  );
}

// ---------------- Cari ----------------
class FindTab extends StatefulWidget {
  const FindTab({super.key});
  @override
  State<FindTab> createState() => _FindTabState();
}

class _FindTabState extends State<FindTab> {
  final q = TextEditingController();
  bool all = false, exp = false;
  String type = '', owner = '';

  List<SampleRef> rows() {
    final t = q.text.trim().toLowerCase();
    final labs = all ? store.labs : [store.lab];
    final out = <SampleRef>[];
    for (final l in labs) {
      for (final x in l.samples()) {
        final s = x.s;
        if (type.isNotEmpty && s.type != type) continue;
        if (owner.isNotEmpty && s.owner != owner) continue;
        if (exp && !s.expired) continue;
        if (t.isNotEmpty) {
          final hay = [s.name, s.type, s.owner, s.notes, x.x.b.name, x.x.u.name, x.x.r.name, ...s.x.values.map((v) => '$v'), if (all) l.name].join(' ').toLowerCase();
          if (!hay.contains(t)) continue;
        }
        out.add(x);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Watch((_) {
      final cs = Theme.of(context).colorScheme;
      final active = q.text.trim().isNotEmpty || type.isNotEmpty || owner.isNotEmpty || exp;
      final rs = active ? rows() : const <SampleRef>[];
      final types = store.lab.types.map((t) => t[0]).toList();
      final owners = (store.lab.samples().map((x) => x.s.owner).where((o) => o.isNotEmpty).toSet().toList()..sort());
      return Scaffold(
        appBar: AppBar(title: Text(tr('Cari sampel'))),
        body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(children: [
              Expanded(
                child: SearchBar(
                  controller: q,
                  hintText: tr('Nama, jenis, pemilik, lokasi…'),
                  leading: const Icon(Icons.search),
                  elevation: const WidgetStatePropertyAll(0),
                  trailing: [if (q.text.isNotEmpty) IconButton(icon: const Icon(Icons.close), onPressed: () => setState(q.clear))],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(iconSize: 26, tooltip: tr('Scan QR'), onPressed: () => scanAndOpen(context), icon: const Icon(Icons.qr_code_scanner)),
            ]),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              if (store.labs.length > 1) ...[
                FilterChip(label: Text(tr(all ? 'Semua lab' : 'Lab ini')), selected: all, onSelected: (v) => setState(() => all = v)),
                const SizedBox(width: 8),
              ],
              _menuChip(type.isEmpty ? tr('Jenis: semua') : type, type.isNotEmpty, ['', ...types], (v) => setState(() => type = v)),
              const SizedBox(width: 8),
              _menuChip(owner.isEmpty ? tr('Pemilik: semua') : owner, owner.isNotEmpty, ['', ...owners], (v) => setState(() => owner = v)),
              const SizedBox(width: 8),
              FilterChip(label: Text(tr('Kedaluwarsa')), selected: exp, onSelected: (v) => setState(() => exp = v)),
            ]),
          ),
          const SizedBox(height: 8),
          if (!active)
            EmptyNote(Icons.manage_search, 'Ketik nama sampel atau pilih saringan di atas.')
          else if (rs.isEmpty)
            EmptyNote(Icons.search_off, 'Tidak ada sampel yang cocok.')
          else ...[
            Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 4), child: Text(isEn ? '${rs.length} found' : '${rs.length} cocok', style: TextStyle(color: cs.onSurfaceVariant))),
            for (final x in rs.take(200)) SampleRow(x, showLab: all),
          ],
        ]),
      );
    });
  }

  Widget _menuChip(String label, bool on, List<String> opts, ValueChanged<String> pick) => PopupMenuButton<String>(
        onSelected: pick,
        itemBuilder: (_) => [for (final o in opts) PopupMenuItem(value: o, child: Text(o.isEmpty ? tr('Semua') : o))],
        child: Chip(
          label: Text(label),
          avatar: const Icon(Icons.arrow_drop_down, size: 18),
          backgroundColor: on ? Theme.of(context).colorScheme.secondaryContainer : null,
        ),
      );
}

/// Satu baris sampel; ketuk untuk membuka kotaknya.
class SampleRow extends StatelessWidget {
  final SampleRef x;
  final bool showLab;
  final Widget? trailing;
  const SampleRow(this.x, {super.key, this.showLab = false, this.trailing});
  @override
  Widget build(BuildContext context) {
    final s = x.s;
    final cs = Theme.of(context).colorScheme;
    final sub = [
      if (showLab) x.x.lab.name,
      x.where,
      if (s.owner.isNotEmpty) s.owner,
      if (s.outAt != null) '${tr('di luar')} ${dur(nowMs - s.outAt!, en: isEn)}${s.outBy.isNotEmpty ? ' · ${s.outBy}' : ''}',
    ].join(' · ');
    return ListTile(
      leading: Dot(hexColor(x.x.lab.typeColor(s.type)), size: 14, ring: s.expired),
      title: Text(s.name.isEmpty ? '—' : s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text.rich(TextSpan(children: [
        TextSpan(text: sub),
        if (s.expired) TextSpan(text: ' · ${tr('kedaluwarsa')}', style: const TextStyle(color: Color(0xffd97706), fontWeight: FontWeight.w600)),
      ]), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.onSurfaceVariant)),
      trailing: trailing,
      onTap: () {
        if (x.x.lab.id != store.lab.id) store.switchLab(x.x.lab.id);
        push(context, BoxScreen(x.x.b.id, pos: x.pos));
      },
    );
  }
}

// ---------------- Sampel (siapkan dan kerja) ----------------
class WorkTab extends StatefulWidget {
  const WorkTab({super.key});
  @override
  State<WorkTab> createState() => _WorkTabState();
}

class _WorkTabState extends State<WorkTab> {
  final q = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Watch((_) {
      final l = store.lab;
      final cs = Theme.of(context).colorScheme;
      final hb = l.units.any((u) => u.isBench);
      final ol = outList();
      final boxOut = ol.where((e) => e.k == 'box').toList();
      final out = ol.where((e) => e.k == 's').toList();
      final t = q.text.trim().toLowerCase();
      final found = t.isEmpty
          ? const <SampleRef>[]
          : l.samples().where((x) => [x.s.name, x.s.type, x.s.owner, x.x.b.name, x.x.u.name].join(' ').toLowerCase().contains(t)).take(60).toList();

      Widget act(SampleRef x) {
        if (x.s.home != null || x.s.outAt != null) {
          return FilledButton.tonal(
            onPressed: () => returnSample(x.x.b.id, x.pos),
            child: Text(tr('Kembalikan')),
          );
        }
        if (x.x.u.isBench || !hb) return const SizedBox.shrink();
        return OutlinedButton(onPressed: () => benchSample(x.x.b.id, x.pos), child: Text(tr('Ke meja')));
      }

      return Scaffold(
        appBar: AppBar(title: Text(tr('Sampel'))),
        body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          if (l.units.isEmpty)
            EmptyNote(Icons.ac_unit, 'Lab ini belum punya tempat penyimpanan. Tambahkan freezer, kulkas, atau tangki LN2 dulu, baru sampel bisa dicatat.')
          else ...[
            ChoiceTile(
              leading: const Icon(Icons.playlist_add),
              title: tr('Siapkan sampel baru'),
              sub: tr('Pilih jenis dan tabung, beri nama bernomor, pilih kotak, lalu cetak label'),
              onTap: () async {
                final r = await push<String>(context, const PrepFlow());
                if (r == 'work' && mounted) setState(() {});
              },
            ),
            ChoiceTile(
              leading: const Icon(Icons.add_circle_outline),
              title: tr('Tambah sampel'),
              sub: tr('Pilih freezer, kotak, dan posisi'),
              onTap: () => push(context, const QuickAdd()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(tr('Kerja dengan sampel'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                tr(hb
                    ? 'Cari sampel, tekan Ke meja saat diambil dari freezer, lalu Kembalikan ke posisi asalnya setelah selesai.'
                    : 'Tambahkan unit "Meja kerja" agar sampel yang diambil tercatat sedang di luar freezer.'),
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
            if (boxOut.isNotEmpty) ...[
              _h(context, '${tr('Kotak di meja kerja')} (${boxOut.length})'),
              for (final e in boxOut)
                ListTile(
                  leading: Dot(e.x.b.color.isEmpty ? Colors.grey : hexColor(e.x.b.color), size: 14),
                  title: Text(e.x.b.name),
                  subtitle: Text('${e.x.u.name} · ${e.x.b.count} ${tr('sampel')}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => push(context, BoxScreen(e.x.b.id)),
                ),
            ],
            if (out.isNotEmpty) ...[
              _h(context, '${tr('Sedang di luar freezer')} (${out.length})'),
              for (final e in out) () {
                final x = SampleRef(e.x, e.p!, e.x.b.samples[e.p]!);
                return SampleRow(x, trailing: act(x));
              }(),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(children: [
                Expanded(
                  child: SearchBar(
                    controller: q,
                    hintText: tr('nama, jenis, pemilik, kotak…'),
                    leading: const Icon(Icons.search),
                    elevation: const WidgetStatePropertyAll(0),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(tooltip: tr('Scan QR'), onPressed: () => scanAndOpen(context), icon: const Icon(Icons.qr_code_scanner)),
              ]),
            ),
            if (t.isNotEmpty) ...[
              if (found.isEmpty)
                Padding(padding: const EdgeInsets.all(20), child: Text(tr('Tidak ada yang cocok. Coba kata lain: nama, jenis, atau pemilik sampel.')))
              else
                for (final x in found) SampleRow(x, trailing: act(x)),
            ],
          ],
        ]),
      );
    });
  }

  Widget _h(BuildContext c, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
      );
}

// ---------------- Daftar ----------------
class SampleListScreen extends StatelessWidget {
  final bool expired;
  const SampleListScreen({super.key, this.expired = false});
  @override
  Widget build(BuildContext context) => Watch((_) {
        final rs = store.lab.samples().where((x) => !expired || x.s.expired).toList()
          ..sort((a, b) => (a.s.exp.isEmpty ? '9' : a.s.exp).compareTo(b.s.exp.isEmpty ? '9' : b.s.exp));
        return Scaffold(
          appBar: AppBar(title: Text(tr(expired ? 'Sampel kedaluwarsa' : 'Semua sampel'))),
          body: rs.isEmpty
              ? EmptyNote(Icons.check_circle_outline, 'Tidak ada.')
              : ListView(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                    child: Text(isEn ? '${rs.length} samples${expired ? ' past their expiry date' : ''}' : '${rs.length} sampel${expired ? ' melewati tanggal kedaluwarsa' : ''}'),
                  ),
                  for (final x in rs) SampleRow(x),
                ]),
        );
      });
}

class FullBoxesScreen extends StatelessWidget {
  const FullBoxesScreen({super.key});
  @override
  Widget build(BuildContext context) => Watch((_) {
        final bx = store.lab.boxes().where((x) => x.nearlyFull).toList()
          ..sort((a, b) => (b.b.count / b.b.capacity).compareTo(a.b.count / a.b.capacity));
        return Scaffold(
          appBar: AppBar(title: Text(tr('Kotak hampir penuh'))),
          body: ListView(children: [
            Hint('Kotak yang terisi 90% atau lebih.'),
            if (bx.isEmpty) EmptyNote(Icons.check_circle_outline, 'Tidak ada.'),
            for (final x in bx)
              ListTile(
                leading: Dot(x.b.color.isEmpty ? Colors.grey : hexColor(x.b.color), size: 14),
                title: Text(x.b.name),
                subtitle: Text('${x.u.name} › ${x.r.name} · ${x.b.count}/${x.b.capacity} ${tr('terisi')}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => push(context, BoxScreen(x.b.id)),
              ),
          ]),
        );
      });
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});
  @override
  Widget build(BuildContext context) => Watch((_) {
        final log = store.lab.log.reversed.whereType<Map>().take(500).toList();
        final cs = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(title: Text(tr('Riwayat'))),
          body: log.isEmpty
              ? EmptyNote(Icons.history, 'Belum ada riwayat.')
              : ListView.separated(
                  itemCount: log.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 20, endIndent: 20),
                  itemBuilder: (c, i) {
                    final e = log[i];
                    final t = (e['t'] as num?)?.toInt() ?? 0;
                    final u = '${e['u'] ?? ''}';
                    return ListTile(
                      title: Text(trData('${e['m'] ?? ''}')),
                      subtitle: Text([fmtDateTime(t, en: isEn), if (u.isNotEmpty) u].join(' · '), style: TextStyle(color: cs.onSurfaceVariant)),
                    );
                  },
                ),
        );
      });
}
