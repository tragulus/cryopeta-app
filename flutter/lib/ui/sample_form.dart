import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../src/actions.dart';
import '../src/i18n.dart';
import '../src/model.dart';
import '../src/store.dart';
import '../src/util.dart';
import 'common.dart';

/// Isian terakhir diingat untuk sampel berikutnya (jenis, pemilik, tanggal, kolom tambahan).
SampleData? lastEntry;

class DateField extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  const DateField(this.label, this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final now = DateTime.now();
        final cur = DateTime.tryParse(value) ?? now;
        final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(1990), lastDate: DateTime(now.year + 30));
        if (d != null) onChanged(ymd(d));
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: tr(label),
          suffixIcon: value.isEmpty
              ? const Icon(Icons.event_outlined)
              : IconButton(icon: const Icon(Icons.close), tooltip: tr('Kosongkan'), onPressed: () => onChanged('')),
        ),
        child: Text(value.isEmpty ? '–' : fd(value)),
      ),
    );
  }
}

/// Formulir sampel (baru atau ubah).
class SampleForm extends StatefulWidget {
  final SampleData init;
  final bool edit;
  final String submitLabel;
  final bool showCount;
  final void Function(SampleData d, int count) onSubmit;
  const SampleForm({super.key, required this.init, required this.edit, required this.submitLabel, required this.onSubmit, this.showCount = true});
  @override
  State<SampleForm> createState() => _SampleFormState();
}

class _SampleFormState extends State<SampleForm> {
  late SampleData d;
  final _f = GlobalKey<FormState>();
  late final TextEditingController name, owner, qty, notes, ft, count;
  final Map<String, TextEditingController> xs = {};

  @override
  void initState() {
    super.initState();
    d = widget.init;
    final types = store.lab.types;
    if (d.type.isEmpty) d.type = types.any((t) => t[0] == 'Stok gliserol') ? 'Stok gliserol' : types.first[0];
    if (!widget.edit && d.date.isEmpty) d.date = today();
    name = TextEditingController(text: d.name);
    owner = TextEditingController(text: d.owner.isEmpty && !widget.edit ? store.user : d.owner);
    qty = TextEditingController(text: d.qty);
    notes = TextEditingController(text: d.notes);
    ft = TextEditingController(text: '${d.ft}');
    count = TextEditingController(text: '1');
    for (final f in store.lab.fields) {
      xs['${f['id']}'] = TextEditingController(text: '${d.x[f['id']] ?? ''}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = store.lab;
    final types = l.types.map((t) => t[0]).toList();
    if (!types.contains(d.type)) types.add(d.type);
    const gap = SizedBox(height: 12);
    return Form(
      key: _f,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(
          controller: name,
          autofocus: !widget.edit,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: tr('Nama sampel'), hintText: tr('mis. E. coli BL21 pET28a-01')),
          validator: (v) => (v ?? '').trim().isEmpty ? tr('Isi nama sampel') : null,
        ),
        gap,
        DropdownButtonFormField<String>(
          value: d.type,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Jenis')),
          items: [
            for (final t in types)
              DropdownMenuItem(value: t, child: Row(children: [Dot(typeColor(t)), const SizedBox(width: 10), Flexible(child: Text(t, overflow: TextOverflow.ellipsis))]))
          ],
          onChanged: (v) => setState(() => d.type = v ?? d.type),
        ),
        gap,
        TextField(controller: owner, decoration: InputDecoration(labelText: tr('Pemilik'))),
        gap,
        Row(children: [
          Expanded(child: DateField('Tanggal simpan', d.date, (v) => setState(() => d.date = v))),
          const SizedBox(width: 12),
          Expanded(child: DateField('Kedaluwarsa', d.exp, (v) => setState(() => d.exp = v))),
        ]),
        gap,
        Row(children: [
          Expanded(child: TextField(controller: qty, decoration: InputDecoration(labelText: tr('Volume/jumlah'), hintText: tr('mis. 1 mL')))),
          const SizedBox(width: 12),
          if (widget.edit)
            Expanded(
                child: TextField(
                    controller: ft,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(labelText: tr('Freeze-thawing (kali)'))))
          else if (widget.showCount)
            Expanded(
                child: TextField(
                    controller: count,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(labelText: tr('Jumlah tabung'))))
          else
            const Spacer(),
        ]),
        for (final f in l.fields) ...[gap, _field(f)],
        gap,
        TextField(controller: notes, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: tr('Catatan'))),
        if (!widget.edit && widget.showCount) Hint(tr('Jumlah tabung > 1 mengisi posisi kosong berikutnya dan menambah akhiran -1, -2, ….')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _submit, child: Text(widget.submitLabel)),
      ]),
    );
  }

  Widget _field(J f) {
    final id = '${f['id']}', lbl = '${f['label']}', t = '${f['type']}';
    final c = xs[id]!;
    if (t == 'select') {
      final opts = ((f['options'] as List?) ?? const []).map((e) => '$e').toList();
      final v = opts.contains(c.text) ? c.text : '';
      return DropdownButtonFormField<String>(
        value: v,
        isExpanded: true,
        decoration: InputDecoration(labelText: lbl),
        items: [const DropdownMenuItem(value: '', child: Text('–')), for (final o in opts) DropdownMenuItem(value: o, child: Text(o))],
        onChanged: (x) => c.text = x ?? '',
      );
    }
    if (t == 'date') {
      return StatefulBuilder(builder: (ctx, ss) => DateField(lbl, c.text, (v) => ss(() => c.text = v)));
    }
    return TextField(
      controller: c,
      keyboardType: t == 'number' ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
      decoration: InputDecoration(labelText: lbl),
    );
  }

  void _submit() {
    if (!_f.currentState!.validate()) return;
    d
      ..name = name.text
      ..owner = owner.text
      ..qty = qty.text
      ..notes = notes.text
      ..ft = int.tryParse(ft.text) ?? 0
      ..x = {for (final e in xs.entries) e.key: e.value.text.trim()};
    if (!widget.edit) {
      lastEntry = SampleData()
        ..type = d.type
        ..owner = d.owner
        ..date = d.date
        ..exp = d.exp
        ..qty = d.qty
        ..x = Map.of(d.x);
    }
    widget.onSubmit(d, clampInt(count.text, 1, 100));
  }
}

/// Isian sampel baru berdasarkan isian terakhir.
SampleData freshEntry() {
  final p = lastEntry;
  final d = SampleData();
  if (p != null) {
    d
      ..type = p.type
      ..owner = p.owner
      ..date = p.date
      ..exp = p.exp
      ..x = Map.of(p.x);
  }
  return d;
}
