// Pengenalan fitur dan layar pembuka saat belum ada lab.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../src/actions.dart';
import '../src/excel_io.dart';
import '../src/i18n.dart';
import '../src/store.dart';
import 'common.dart';

const _slides = [
  (Icons.ac_unit, 'Peta freezer lab Anda',
      'Freezer, rak, kotak, dan posisi tiap tabung dalam satu peta. Cari sampel lewat nama, jenis, atau pemilik, lalu langsung tahu letaknya.'),
  (Icons.science_outlined, 'Kerja dengan sampel',
      'Catat sampel baru di meja kerja, ambil sampel dari freezer, lalu kembalikan ke tempat asalnya. Terlihat sampel mana yang sedang di luar dan sudah berapa lama.'),
  (Icons.qr_code_2, 'Cetak peta dan label',
      'Cetak peta kotak dengan daftar sampel bernomor, atau label tabung lewat printer Niimbot (Excel atau Bluetooth).'),
  (Icons.cloud_done_outlined, 'Data tetap di perangkat Anda',
      'Jalan tanpa internet. Cadangkan ke Google Drive kapan saja, dan pindahkan data dari Excel lewat template.'),
];

class IntroScreen extends StatefulWidget {
  final bool replay;
  const IntroScreen({super.key, this.replay = false});
  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final pc = PageController();
  int i = 0;

  void _next() {
    if (i < _slides.length - 1) {
      pc.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    } else {
      _finish();
    }
  }

  void _finish() {
    store.prefs.setString(K.intro, '1');
    if (widget.replay) {
      Navigator.pop(context);
    } else {
      store.touch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _finish, child: Text(tr('Lewati')))),
          Expanded(
            child: PageView(
              controller: pc,
              onPageChanged: (v) => setState(() => i = v),
              children: [
                for (final (ic, t, d) in _slides)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(36)),
                        child: Icon(ic, size: 60, color: cs.onPrimaryContainer),
                      ),
                      const SizedBox(height: 32),
                      Text(tr(t), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      Text(tr(d), textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: cs.onSurfaceVariant, height: 1.4)),
                    ]),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < _slides.length; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                width: k == i ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(color: k == i ? cs.primary : cs.outlineVariant, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _next, child: Text(tr(i < _slides.length - 1 ? 'Lanjut' : (widget.replay ? 'Selesai' : 'Mulai'))))),
          ),
        ]),
      ),
    );
  }
}

/// Mulai dari mana: lab kosong, Excel, data contoh, atau cadangan.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});
  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  final lab = TextEditingController();
  late final user = TextEditingController(text: store.user);

  Future<bool> _make(String mode) async {
    if (user.text.trim().isNotEmpty) await store.setUser(user.text);
    var nm = lab.text.trim();
    if (nm.isEmpty && mode == 'sample') nm = isEn ? 'Example lab' : 'Lab contoh';
    if (nm.isEmpty) {
      showToast('Isi nama lab dulu');
      return false;
    }
    return newLab(nm, mode);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget opt(IconData ic, String t, String s, VoidCallback f) => Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: CircleAvatar(backgroundColor: cs.primaryContainer, child: Icon(ic, color: cs.onPrimaryContainer)),
            title: Text(tr(t), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(tr(s)),
            trailing: const Icon(Icons.chevron_right),
            onTap: f,
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Mulai dari mana?')),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.translate),
            onSelected: (v) => store.setLang(v).then((_) => setState(() {})),
            itemBuilder: (_) => const [PopupMenuItem(value: 'id', child: Text('Indonesia')), PopupMenuItem(value: 'en', child: Text('English'))],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        TextField(controller: lab, decoration: InputDecoration(labelText: tr('Nama lab'), hintText: tr('mis. Lab Reproduksi Hewan'), helperText: tr('Lab atau ruangan tempat freezer berada.'))),
        const SizedBox(height: 12),
        TextField(
          controller: user,
          decoration: InputDecoration(labelText: tr('Nama Anda'), hintText: tr('Nama Anda, mis. Rina'), helperText: tr('Dicatat di riwayat setiap perubahan.'), helperMaxLines: 2),
        ),
        const SizedBox(height: 20),
        opt(Icons.add_home_work_outlined, 'Lab baru, mulai dari kosong', 'Beri nama lab, lalu tambah freezer dan kotak', () => _make('empty')),
        opt(Icons.table_view_outlined, 'Isi dari Excel', 'Unduh template, isi di laptop, lalu impor', () async {
          final f = await pickFile(['xlsx', 'csv']);
          if (f == null) {
            final t = template(true);
            await deliver(t.name, t.bytes, xlsxMime, msg: 'Template diunduh. Isi di Excel, lalu tekan Impor Excel/CSV/JSON.');
            return;
          }
          if (await _make('empty')) {
            try {
              showToast(importFile(f.name, f.bytes));
            } catch (e) {
              showToast('${tr('Impor gagal')}: $e');
            }
          }
        }),
        opt(Icons.auto_awesome_outlined, 'Coba dengan data contoh', 'Lihat dulu cara kerjanya dengan lab contoh', () => _make('sample')),
        opt(Icons.restore, 'Pulihkan cadangan', 'Buka file cadangan CryoPeta (.json atau .txt) dari Drive atau HP', () async {
          final f = await pickFile(['json', 'txt']);
          if (f == null) return;
          try {
            if (user.text.trim().isNotEmpty) await store.setUser(user.text);
            showToast(restoreJson(utf8.decode(f.bytes, allowMalformed: true), f.name));
          } catch (e) {
            showToast('${tr('Berkas JSON tidak dikenali')}: $e');
          }
        }),
        const SizedBox(height: 8),
        Text(
          tr('Isi dari Excel: pilih file yang sudah diisi. Bila belum punya, tekan Batal untuk mengunduh template dulu.'),
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
        ),
      ]),
    );
  }
}
