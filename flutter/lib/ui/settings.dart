// Pengaturan: Tampilan, Lab, Data, Sinkron, Bantuan.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../src/actions.dart';
import '../src/consts.dart';
import '../src/excel_io.dart';
import '../src/i18n.dart';
import '../src/pdf_print.dart';
import '../src/store.dart';
import '../src/sync.dart';
import '../src/updater.dart';
import '../src/util.dart';
import 'common.dart';
import 'home.dart';
import 'intro.dart';
import 'label_page.dart';
import 'storage.dart';

int settingsTab = 0;

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      initialIndex: settingsTab.clamp(0, 4),
      child: Watch(
        (_) => Scaffold(
          appBar: AppBar(
            title: Text(tr('Pengaturan')),
            bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelPadding: const EdgeInsets.symmetric(horizontal: 2),
              tabs: [
                for (final t in ['Tampilan', 'Lab', 'Data', 'Sinkron', 'Bantuan'])
                  Tab(child: Text(tr(t), maxLines: 1, softWrap: false, overflow: TextOverflow.visible)),
              ],
            ),
          ),
          body: const TabBarView(children: [_Display(), _LabTab(), _DataTab(), _SyncTab(), _HelpTab()]),
        ),
      ),
    );
  }
}

/// Baris pengaturan: judul dan keterangan penuh, kontrol di bawahnya bila ada.
class SetRow extends StatelessWidget {
  final String title;
  final String sub;
  final Widget? below;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? color;
  const SetRow(this.title, {super.key, this.sub = '', this.below, this.icon, this.onTap, this.color});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final head = Row(children: [
      if (icon != null) ...[Icon(icon, color: color ?? cs.onSurfaceVariant), const SizedBox(width: 16)],
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(title), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: color)),
          if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(tr(sub), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13))),
        ]),
      ),
      if (onTap != null) Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
    ]);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          head,
          if (below != null) Padding(padding: EdgeInsets.only(top: 10, left: icon == null ? 0 : 40), child: below),
        ]),
      ),
    );
  }
}

class Group extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const Group(this.title, this.children, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
          child: Text(tr(title).toUpperCase(), style: TextStyle(fontSize: 12, letterSpacing: .6, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
        ),
        Card(margin: const EdgeInsets.symmetric(horizontal: 12), clipBehavior: Clip.antiAlias, child: Column(children: _sep(children))),
      ]);
  static List<Widget> _sep(List<Widget> xs) {
    final o = <Widget>[];
    for (var i = 0; i < xs.length; i++) {
      if (i > 0) o.add(const Divider(height: 1, indent: 20));
      o.add(xs[i]);
    }
    return o;
  }
}

// ---------------- Tampilan ----------------
class _Display extends StatelessWidget {
  const _Display();
  @override
  Widget build(BuildContext context) => Watch((_) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Group('Tampilan', [
            SetRow('Bahasa', below: Seg([('id', 'Indonesia'), ('en', 'English')], lang, store.setLang)),
            SetRow('Tema', below: Seg([('auto', 'Otomatis'), ('light', 'Terang'), ('dark', 'Gelap')], store.themeKey, store.setTheme)),
            SetRow(
              'Warna aplikasi',
              sub: 'Pilih warna favorit Anda. Bisa diganti kapan saja di Pengaturan.',
              below: Wrap(spacing: 12, runSpacing: 12, children: [
                for (final a in accents)
                  Tooltip(
                    message: trData(a.name),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => store.setAccent(a.key),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Color(dark ? a.dark : a.light),
                          shape: BoxShape.circle,
                          border: Border.all(color: store.accentKey == a.key ? Theme.of(context).colorScheme.onSurface : Colors.transparent, width: 3),
                        ),
                        child: store.accentKey == a.key ? Icon(Icons.check, color: onColor(Color(dark ? a.dark : a.light))) : null,
                      ),
                    ),
                  ),
              ]),
            ),
            SetRow('Tampilan kotak', sub: 'Cara kotak dibuka pertama kali', below: Seg([('map', 'Peta'), ('list', 'Daftar')], store.boxView, store.setBoxView)),
          ]),
        ]);
      });
}

// ---------------- Lab ----------------
class _LabTab extends StatefulWidget {
  const _LabTab();
  @override
  State<_LabTab> createState() => _LabTabState();
}

class _LabTabState extends State<_LabTab> {
  late final user = TextEditingController(text: store.user);
  late final labName = TextEditingController(text: store.lab.name);
  String labId = store.lab.id;

  Future<void> _logo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 256, maxHeight: 256, imageQuality: 85);
    if (x == null) return;
    final b = await x.readAsBytes();
    setLogo(dataUrl(b, x.mimeType ?? (x.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg')));
  }

  @override
  Widget build(BuildContext context) => Watch((_) {
        final l = store.lab;
        if (l.id != labId) {
          labId = l.id;
          labName.text = l.name;
        }
        final cs = Theme.of(context).colorScheme;
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Group('Pengguna', [
            SetRow(
              'Nama Anda',
              sub: 'Dicatat di riwayat setiap perubahan, jadi terlihat siapa yang menyimpan atau mengambil sampel.',
              below: Row(children: [
                Expanded(child: TextField(controller: user, decoration: InputDecoration(hintText: tr('Nama Anda, mis. Rina'), isDense: true))),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () async {
                    await store.setUser(user.text);
                    showToast(user.text.trim().isEmpty ? 'Nama dihapus' : 'Nama disimpan');
                  },
                  child: Text(tr('Simpan')),
                ),
              ]),
            ),
          ]),
          Group('Lab', [
            SetRow(
              'Nama lab',
              below: Row(children: [
                Expanded(child: TextField(controller: labName, decoration: const InputDecoration(isDense: true))),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () {
                    if (labName.text.trim().isEmpty) return showToast('Nama lab tidak boleh kosong');
                    if (renameLab(labName.text)) showToast('Nama lab disimpan');
                  },
                  child: Text(tr('Simpan')),
                ),
              ]),
            ),
            SetRow(
              'Logo lab',
              sub: 'Tampil di kartu Pilih lab dan header lab. Gambar diperkecil otomatis.',
              below: Row(children: [
                LabAvatar(l, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(onPressed: _logo, icon: const Icon(Icons.image_outlined), label: Text(tr(l.logo == null ? 'Unggah logo' : 'Ganti logo'))),
                    if (l.logo != null) TextButton(onPressed: () => setLogo(null), child: Text(tr('Hapus'))),
                  ]),
                ),
              ]),
            ),
          ]),
          Group('Semua lab', [
            for (final x in store.labs)
              ListTile(
                leading: LabAvatar(x, size: 36),
                title: Text(x.name),
                subtitle: Text('${x.units.length} ${tr('unit')} · ${x.samples().length} ${tr('sampel')}'),
                trailing: x.id == l.id ? Icon(Icons.check_circle, color: cs.primary) : null,
                onTap: () => store.switchLab(x.id),
              ),
            SetRow('+ Lab baru', icon: Icons.add, onTap: () => newLabDialog(context)),
            if (store.labs.length > 1)
              SetRow(
                isEn ? 'Delete ${l.name}' : 'Hapus ${l.name}',
                icon: Icons.delete_outline,
                color: cs.error,
                sub: isEn ? 'Deletes this lab and its ${l.samples().length} samples' : 'Menghapus lab ini beserta ${l.samples().length} sampelnya',
                onTap: () async {
                  if (await confirm(context, isEn ? 'Delete ${l.name}?' : 'Hapus ${l.name}?', isEn ? 'Back it up first if you may need it again.' : 'Cadangkan dulu bila mungkin masih diperlukan.')) {
                    deleteLab();
                  }
                },
              ),
          ]),
          Group('Unit penyimpanan', [
            for (final u in l.units)
              ListTile(
                leading: Icon(unitIcon(u)),
                title: Text(u.name),
                subtitle: Text([trData(unitTypes[u.type] ?? u.type), if (u.temp.isNotEmpty) u.temp].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => push(context, UnitScreen(u.id)),
              ),
            SetRow('Tambah unit penyimpanan', icon: Icons.add, sub: 'Freezer, kulkas, tangki LN2, atau meja kerja', onTap: () => push(context, const UnitForm())),
          ]),
        ]);
      });
}

// ---------------- Data ----------------
class _DataTab extends StatelessWidget {
  const _DataTab();
  @override
  Widget build(BuildContext context) => Watch((_) {
        final l = store.lab;
        final n = l.samples().length, nb = l.boxes().length;
        final lb = store.lastBackup;
        final cs = Theme.of(context).colorScheme;
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Group('Jenis sampel', [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in l.types) Chip(avatar: Dot(hexColor(t[1])), label: Text(t[0]), visualDensity: VisualDensity.compact),
              ]),
            ),
            SetRow('Atur jenis sampel', icon: Icons.palette_outlined, sub: 'Ganti nama, warna, tambah, atau hapus', onTap: () => push(context, const TypesScreen())),
            SetRow('Kolom tambahan sampel', icon: Icons.view_column_outlined, sub: isEn ? '${l.fields.length} field(s)' : '${l.fields.length} kolom', onTap: () => push(context, const FieldsScreen())),
            SetRow('Unduh template jenis sampel', icon: Icons.download_outlined, sub: 'Excel berisi jenis yang ada sekarang. Isi, lalu impor lagi.', onTap: () {
              final f = typesTemplate();
              deliver(f.name, f.bytes, xlsxMime);
            }),
            SetRow('Impor jenis sampel', icon: Icons.upload_outlined, sub: 'Dari Excel, CSV, atau teks (satu jenis per baris)', onTap: () async {
              final f = await pickFile(['xlsx', 'csv', 'txt']);
              if (f != null) showToast(importTypes(f.name, f.bytes));
            }),
          ]),
          Group('Template Excel', [
            SetRow('Template kotak + sampel', icon: Icons.download_outlined, sub: 'Untuk mengisi lab baru: daftar kotak dan sampelnya', onTap: () {
              final f = template(true);
              deliver(f.name, f.bytes, xlsxMime);
            }),
            SetRow('Template daftar sampel', icon: Icons.download_outlined, sub: 'Untuk menambah sampel ke kotak yang sudah ada', onTap: () {
              final f = template(false);
              deliver(f.name, f.bytes, xlsxMime);
            }),
            SetRow('Impor Excel yang sudah diisi', icon: Icons.upload_file, sub: 'Juga untuk CSV dan file cadangan', onTap: importDialog),
          ]),
          Group('Data dan cadangan', [
            SetRow(
              'Cadangkan ke Drive',
              icon: Icons.cloud_upload_outlined,
              sub: lb == 0 ? 'Belum pernah dicadangkan' : (isEn ? 'Last backup ${dur(nowMs - lb, en: true)} ago' : 'Terakhir ${dur(nowMs - lb)} lalu'),
              onTap: doBackup,
            ),
            SetRow('Pulihkan dari cadangan', icon: Icons.restore, sub: 'Pilih file cadangan .txt atau .json', onTap: () async {
              final f = await pickFile(['json', 'txt']);
              if (f == null || !context.mounted) return;
              if (await confirm(context, 'Pulihkan dari cadangan?', 'Data di perangkat ini diganti dengan isi file cadangan.', ok: 'Pulihkan')) {
                showToast(restoreJson(decodeUtf8(f.bytes), f.name));
              }
            }),
            SetRow('Ekspor daftar sampel ke Excel', icon: Icons.table_view_outlined, sub: isEn ? '$n samples, all columns' : '$n sampel, semua kolom', onTap: () {
              final f = exportSamples();
              if (f == null) return showToast('Tidak ada sampel untuk diekspor');
              deliver(f.name, f.bytes, xlsxMime);
            }),
            SetRow('Ekspor daftar kotak ke Excel', icon: Icons.grid_on, sub: isEn ? '$nb boxes: location, size, colour, filled' : '$nb kotak: lokasi, ukuran, warna, terisi', onTap: () {
              final f = exportBoxes();
              if (f == null) return showToast('Belum ada kotak untuk diekspor');
              deliver(f.name, f.bytes, xlsxMime);
            }),
            SetRow('Ekspor label Niimbot', icon: Icons.label_outline, sub: 'Excel untuk aplikasi Niimbot', onTap: exportAllNiimbot),
            SetRow('Cetak lembar QR semua kotak', icon: Icons.qr_code_2, sub: 'PDF A4 berisi QR tiap kotak untuk ditempel', onTap: () async {
              final b = await qrSheetPdf(null);
              if (b == null) return showToast('Belum ada kotak');
              await printPdf(b, isEn ? 'Box QR codes' : 'QR kotak');
            }),
          ]),
          Group('Keamanan dan reset', [
            SetRow(store.pin == null ? 'Buat PIN' : 'Ganti PIN', icon: Icons.pin_outlined, sub: store.pin == null ? 'Belum ada PIN' : 'PIN sudah dibuat', onTap: () => pinDialog(context)),
            SetRow('Reset data', icon: Icons.restart_alt, color: cs.error, sub: 'Kosongkan lab, isi data contoh, atau hapus semua. Perlu PIN.', onTap: () => resetDialog(context)),
          ]),
        ]);
      });
}

String decodeUtf8(List<int> b) {
  try {
    return const Utf8Decoder().convert(b);
  } catch (_) {
    return String.fromCharCodes(b);
  }
}

String? _pinErr(String a, String b) {
  if (!RegExp(r'^\d{4,8}$').hasMatch(a)) return tr('PIN harus 4 sampai 8 angka');
  if (a != b) return tr('Ulangan PIN tidak sama');
  return null;
}

Widget _pinField(TextEditingController c, String label) => TextField(
      controller: c,
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: 8,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: tr(label), counterText: ''),
    );

Future<void> pinDialog(BuildContext context) async {
  final old = TextEditingController(), p1 = TextEditingController(), p2 = TextEditingController();
  String? err;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(tr(store.pin == null ? 'Buat PIN' : 'Ganti PIN')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('PIN diminta sebelum data di-reset.'), style: TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant)),
          if (store.pin != null) _pinField(old, 'PIN lama'),
          _pinField(p1, 'PIN baru (4–8 angka)'),
          _pinField(p2, 'Ulangi PIN'),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: TextStyle(color: Theme.of(c).colorScheme.error))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          FilledButton(
            onPressed: () async {
              if (store.pin != null && !store.pinOk(old.text)) return set(() => err = tr('PIN lama salah'));
              final e = _pinErr(p1.text, p2.text);
              if (e != null) return set(() => err = e);
              await store.setPin(p1.text);
              if (c.mounted) Navigator.pop(c);
              showToast('PIN disimpan');
            },
            child: Text(tr('Simpan')),
          ),
        ],
      ),
    ),
  );
}

Future<void> resetDialog(BuildContext context) async {
  final p1 = TextEditingController(), p2 = TextEditingController();
  var pick = 'wipe';
  String? err;
  final hasPin = store.pin != null;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(tr('Reset data')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (k, t, s) in [
              ('wipe', 'Kosongkan lab ini', 'Freezer dan sampel di lab ini dihapus; jenis sampel tetap'),
              ('demo', 'Isi data contoh', 'Lab ini diganti dengan data contoh'),
              ('all', 'Hapus semua data', 'Semua lab di perangkat ini dihapus, kembali ke layar pembuka'),
            ])
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: k,
                groupValue: pick,
                title: Text(tr(t)),
                subtitle: Text(tr(s)),
                onChanged: (v) => set(() => pick = v!),
              ),
            const SizedBox(height: 8),
            if (hasPin) _pinField(p1, 'PIN') else ...[
              Text(tr('Buat PIN dulu. PIN ini diminta setiap kali reset.')),
              _pinField(p1, 'PIN baru (4–8 angka)'),
              _pinField(p2, 'Ulangi PIN'),
            ],
            if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: TextStyle(color: Theme.of(c).colorScheme.error))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error, foregroundColor: Theme.of(c).colorScheme.onError),
            onPressed: () async {
              if (hasPin) {
                if (!store.pinOk(p1.text)) return set(() => err = tr('PIN salah'));
              } else {
                final e = _pinErr(p1.text, p2.text);
                if (e != null) return set(() => err = e);
                await store.setPin(p1.text);
              }
              if (c.mounted) Navigator.pop(c);
              if (pick == 'all') {
                navKey.currentState?.popUntil((r) => r.isFirst);
                await store.resetAll();
              } else if (pick == 'demo') {
                resetToDemo();
              } else {
                wipeLab();
              }
            },
            child: Text(tr('Reset')),
          ),
        ],
      ),
    ),
  );
}

// ---------------- Jenis sampel dan kolom ----------------
class TypesScreen extends StatefulWidget {
  const TypesScreen({super.key});
  @override
  State<TypesScreen> createState() => _TypesScreenState();
}

class _TypesScreenState extends State<TypesScreen> {
  late List<String> olds;
  late List<TextEditingController> names;
  late List<String> cols;

  void _load() {
    final t = store.lab.types;
    olds = [for (final x in t) x[0]];
    names = [for (final x in t) TextEditingController(text: x[0])];
    cols = [for (final x in t) x[1]];
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _pickColor(int i) async {
    final v = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(tr('Warna')), children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final h in typePalette)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => Navigator.pop(c, h),
                child: CircleAvatar(radius: 18, backgroundColor: hexColor(h), child: h == cols[i] ? Icon(Icons.check, color: onColor(hexColor(h))) : null),
              ),
          ]),
        ),
      ]),
    );
    if (v != null) setState(() => cols[i] = v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Jenis sampel'))),
      body: ListView(padding: const EdgeInsets.only(bottom: 100), children: [
        Hint('Berlaku untuk lab ini saja. Ganti nama juga mengganti jenis pada sampel yang sudah ada.'),
        for (var i = 0; i < names.length; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
            child: Row(children: [
              InkWell(customBorder: const CircleBorder(), onTap: () => _pickColor(i), child: CircleAvatar(radius: 18, backgroundColor: hexColor(cols[i]))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: names[i], decoration: InputDecoration(labelText: tr('Nama jenis'), isDense: true))),
              IconButton(
                tooltip: tr('Hapus'),
                icon: const Icon(Icons.delete_outline),
                onPressed: i < olds.length
                    ? () {
                        if (deleteType(i)) setState(_load);
                      }
                    : () => setState(() {
                          names.removeAt(i);
                          cols.removeAt(i);
                        }),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            onPressed: () => setState(() {
              names.add(TextEditingController());
              cols.add(typePalette[names.length % typePalette.length]);
            }),
            icon: const Icon(Icons.add),
            label: Text(tr('Tambah jenis')),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: () {
              final ns = names.map((c) => c.text.trim()).toList();
              final o = olds.length;
              if (!saveTypes(olds, ns.sublist(0, o), cols.sublist(0, o))) return;
              for (var i = o; i < ns.length; i++) {
                if (ns[i].isNotEmpty) addType(ns[i], cols[i]);
              }
              setState(_load);
              showToast('Perubahan disimpan');
            },
            child: Text(tr('Simpan perubahan')),
          ),
        ),
      ),
    );
  }
}

class FieldsScreen extends StatelessWidget {
  const FieldsScreen({super.key});
  static const types = [('text', 'Teks'), ('number', 'Angka'), ('date', 'Tanggal'), ('select', 'Pilihan')];
  @override
  Widget build(BuildContext context) => Watch((_) {
        final fs = store.lab.fields;
        return Scaffold(
          appBar: AppBar(title: Text(tr('Kolom tambahan sampel'))),
          floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(context), icon: const Icon(Icons.add), label: Text(tr('Tambah kolom'))),
          body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Hint('Kolom ini muncul di formulir setiap sampel di lab ini, mis. nomor hewan atau nomor proyek.'),
            if (fs.isEmpty) EmptyNote(Icons.view_column_outlined, 'Belum ada kolom tambahan.'),
            for (final f in fs)
              ListTile(
                title: Text('${f['label']}'),
                subtitle: Text([
                  tr(types.firstWhere((t) => t.$1 == f['type'], orElse: () => types.first).$2),
                  if (f['type'] == 'select') (f['options'] as List? ?? const []).join(', '),
                ].join(' · ')),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, isEn ? 'Delete field ${f['label']}?' : 'Hapus kolom ${f['label']}?', isEn ? 'Values already filled in stay in the samples.' : 'Isian yang sudah ada tetap tersimpan di sampel.')) {
                      deleteField('${f['id']}');
                    }
                  },
                ),
              ),
          ]),
        );
      });

  Future<void> _add(BuildContext context) async {
    final label = TextEditingController(), opts = TextEditingController();
    var type = 'text';
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(tr('Tambah kolom')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: label, autofocus: true, decoration: InputDecoration(labelText: tr('Nama kolom'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: type,
                decoration: InputDecoration(labelText: tr('Tipe')),
                items: [for (final (k, l) in types) DropdownMenuItem(value: k, child: Text(tr(l)))],
                onChanged: (v) => set(() => type = v!),
              ),
              if (type == 'select') TextField(controller: opts, decoration: InputDecoration(labelText: tr('Pilihan, pisahkan dengan koma'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
            FilledButton(
              onPressed: () {
                if (addField(label.text, type, opts.text)) Navigator.pop(c);
              },
              child: Text(tr('Tambah kolom')),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Sinkron ----------------
class _SyncTab extends StatefulWidget {
  const _SyncTab();
  @override
  State<_SyncTab> createState() => _SyncTabState();
}

class _SyncTabState extends State<_SyncTab> {
  late final url = TextEditingController(text: gsync.url);
  bool busy = false;

  Future<String> _code() => rootBundle.loadString('assets/Code.gs');

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      showToast('${tr('Gagal')}: ${'$e'.replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Watch((_) {
        final cs = Theme.of(context).colorScheme;
        final steps = [
          'Salin kode Google Script (tombol 1).',
          'Buka script.new, hapus isi editor, tempel kode.',
          'Terapkan › Deployment baru › Aplikasi web. Jalankan sebagai saya, akses siapa saja yang memiliki link. Salin URL /exec.',
          'Tempel URL di bawah, uji koneksi, lalu sinkron. Sesudah itu otomatis.',
        ];
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Group('Sinkron Google', [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(children: [
                for (var i = 0; i < steps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CircleAvatar(radius: 12, backgroundColor: cs.primaryContainer, child: Text('${i + 1}', style: TextStyle(fontSize: 12, color: cs.onPrimaryContainer))),
                      const SizedBox(width: 10),
                      Expanded(child: Text(tr(steps[i]))),
                    ]),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: await _code()));
                    showToast('Kode disalin. Tempel di editor script.new.');
                  },
                  icon: const Icon(Icons.copy),
                  label: Text(tr('1 · Salin kode Google Script')),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final c = await _code();
                    await deliver('Code.gs', Uint8List.fromList(utf8.encode(c)), 'text/plain');
                  },
                  child: Text(tr('Unduh Code.gs')),
                ),
                OutlinedButton(onPressed: () => openUrl('https://script.new'), child: Text(tr('2 · Buka script.new'))),
                OutlinedButton(onPressed: () => openUrl(gsTemplateUrl), child: Text(tr('Salin template Sheet (opsional)'))),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(labelText: tr('URL web app Apps Script'), hintText: 'https://script.google.com/macros/s/…/exec'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => _run(() async {
                            await gsync.test(url.text.trim());
                            showToast('Koneksi berhasil');
                          }),
                  child: Text(tr('3 · Uji koneksi')),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => _run(() async {
                            if (gsync.url != url.text.trim()) await gsync.connect(url.text);
                            final m = await gsync.sync(true);
                            if (m != null) showToast(m);
                          }),
                  child: Text(tr('4 · Sinkron sekarang')),
                ),
                if (gsync.url.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      await gsync.disconnect();
                      url.clear();
                      showToast('Sinkron diputus');
                    },
                    child: Text(tr('Putuskan')),
                  ),
              ]),
            ),
            if (busy) const LinearProgressIndicator(),
            Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text(gsync.statusText(), style: const TextStyle(fontWeight: FontWeight.w600))),
            if (gsync.url.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => _run(() async {
                              final dates = await gsync.backups();
                              if (!context.mounted) return;
                              if (dates.isEmpty) {
                                showToast(tr('Belum ada backup di server. Backup dibuat otomatis saat sinkron.'));
                                return;
                              }
                              final pick = await showDialog<String>(
                                context: context,
                                builder: (c) => SimpleDialog(
                                  title: Text(tr('Pulihkan backup')),
                                  children: [
                                    for (final d in dates)
                                      SimpleDialogOption(onPressed: () => Navigator.pop(c, d), child: Text(d)),
                                  ],
                                ),
                              );
                              if (pick == null) return;
                              await gsync.restoreBackup(pick);
                              showToast(tr('Dipulihkan dari backup {d}.', {'d': pick}));
                            }),
                    icon: const Icon(Icons.restore),
                    label: Text(tr('Pulihkan backup server')),
                  ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                tr('Data disimpan di Google Sheet milik Anda dan digabung per item: banyak pengguna bisa bekerja bersamaan di kotak berbeda. Riwayat perubahan tercatat, dan server menyimpan backup harian (30 hari) yang bisa dipulihkan di bawah. Sesudah memperbarui aplikasi, salin ulang kode Google Script (langkah 1) dan terapkan deployment baru agar sinkron per item aktif.'),
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
              ),
            ),
          ]),
        ]);
      });
}

// ---------------- Bantuan ----------------
class _HelpTab extends StatelessWidget {
  const _HelpTab();
  @override
  Widget build(BuildContext context) => Watch(
        also: Updater.i,
        (_) {
          final up = Updater.i;
          final cs = Theme.of(context).colorScheme;
          String sub;
          if (up.progress != null) {
            sub = isEn ? 'Downloading… ${(up.progress! * 100).round()}%' : 'Mengunduh… ${(up.progress! * 100).round()}%';
          } else if (up.checking) {
            sub = tr('Memeriksa…');
          } else if (up.latest != null) {
            sub = isEn ? 'Version ${up.latest} is available' : 'Versi ${up.latest} tersedia';
          } else if (up.error != null) {
            sub = tr('Tidak bisa memeriksa. Periksa internet lalu coba lagi.');
          } else {
            sub = isEn ? 'You have version ${up.current}' : 'Versi terpasang ${up.current}';
          }
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            if (up.supported)
              Group('Pembaruan', [
                SetRow(
                  'Cek pembaruan',
                  icon: Icons.system_update_outlined,
                  sub: sub,
                  below: Wrap(spacing: 8, children: [
                    if (up.latest == null)
                      OutlinedButton(
                        onPressed: up.checking || up.progress != null
                            ? null
                            : () async {
                                final v = await up.check();
                                if (v == null && up.error == null) showToast('CryoPeta sudah versi terbaru');
                              },
                        child: Text(tr('Cek pembaruan')),
                      )
                    else
                      FilledButton(onPressed: up.progress != null ? null : () => installUpdate(context, up.latest!), child: Text(isEn ? 'Update to ${up.latest}' : 'Perbarui ke ${up.latest}')),
                  ]),
                ),
                if (up.progress != null) LinearProgressIndicator(value: up.progress),
              ]),
            Group('Bantuan', [
              SetRow('Pengenalan fitur', icon: Icons.slideshow_outlined, onTap: () => push(context, const IntroScreen(replay: true))),
              SetRow('Panduan', icon: Icons.menu_book_outlined, sub: 'Panduan lengkap dengan gambar', onTap: () => openUrl(manualUrl)),
              SetRow('Panduan PDF', icon: Icons.picture_as_pdf_outlined, onTap: () => openUrl(manualPdfUrl)),
              SetRow('Apa yang baru', icon: Icons.new_releases_outlined, onTap: () => showChangelog(context)),
              SetRow('Tentang CryoPeta', icon: Icons.info_outline, sub: 'Tragulus Workshop', onTap: () => showAbout(context)),
            ]),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('CryoPeta ${up.current.isEmpty ? appVersion : up.current}', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          ]);
        },
      );
}

/// Pasang versi baru; minta izin pasang aplikasi bila belum ada.
Future<void> installUpdate(BuildContext context, String v) async {
  final ok = await Updater.i.install(v);
  if (ok || !context.mounted) {
    if (Updater.i.error != null) showToast('${tr('Gagal mengunduh pembaruan')}: ${Updater.i.error}');
    return;
  }
  final go = await confirm(
    context,
    'Izinkan pemasangan',
    'Agar CryoPeta bisa memperbarui dirinya, izinkan "Pasang aplikasi tidak dikenal" untuk CryoPeta, lalu kembali dan tekan Perbarui lagi.',
    ok: 'Buka pengaturan',
    danger: false,
  );
  if (go) await Updater.i.openInstallSettings();
}

Future<void> showUpdateDialog(BuildContext context, String v) async {
  final go = await confirm(
    context,
    isEn ? 'CryoPeta $v is available' : 'CryoPeta $v tersedia',
    isEn ? 'Download and install it now? Your data stays on this phone.' : 'Unduh dan pasang sekarang? Data Anda tetap ada di HP ini.',
    ok: 'Perbarui',
    danger: false,
  );
  if (go && context.mounted) await installUpdate(context, v);
}

Future<void> showChangelog(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(tr('Apa yang baru'), style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          for (final e in changelog) ...[
            const SizedBox(height: 16),
            Text('${e.ver} · ${e.date}', style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final l in isEn ? e.en : e.id) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $l')),
          ],
        ]),
      ),
    );

void showAbout(BuildContext context) => showDialog(
      context: context,
      builder: (c) => AlertDialog(
        icon: Image.asset('assets/icon.png', width: 56, height: 56, errorBuilder: (_, __, ___) => const Icon(Icons.ac_unit, size: 48)),
        title: const Text('CryoPeta'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${tr('Versi')} ${Updater.i.current.isEmpty ? appVersion : Updater.i.current}'),
          const SizedBox(height: 8),
          Text(tr('Peta penyimpanan beku lab Anda'), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text('Tragulus Workshop'),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Tutup')))],
      ),
    );
