// Cetak A4: peta kotak dengan QR, dan lembar label QR kotak (3 kolom).
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'consts.dart';
import 'i18n.dart';
import 'model.dart';
import 'store.dart';
import 'util.dart';

pw.ThemeData? _theme;

Future<pw.ThemeData> _th() async {
  if (_theme != null) return _theme!;
  final r = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final b = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  return _theme = pw.ThemeData.withFont(base: r, bold: b);
}

PdfColor _pc(String hex) => PdfColor.fromInt(hexColor(hex).toARGB32());

String _d(String s) => fmtDate(s, en: isEn);

pw.Widget _qr(String data, double size, {bool low = false}) => pw.BarcodeWidget(
      barcode: pw.Barcode.qrCode(errorCorrectLevel: low ? pw.BarcodeQRCorrectionLevel.low : pw.BarcodeQRCorrectionLevel.medium),
      data: data,
      width: size,
      height: size,
      drawText: false,
    );

Future<Uint8List> boxPdf(String boxId) async {
  final l = store.lab;
  final x = l.findBox(boxId)!;
  final b = x.b, u = x.u, r = x.r;
  final sw = b.isStraw, R = b.rows, C = b.cols;
  final cell = ((66 - (C + 1) * .8) / (C + (sw ? 0 : .7))).clamp(3.5, 9.0) * PdfPageFormat.mm;
  final fs = (cell / PdfPageFormat.mm * .95).clamp(4.5, 8.0);
  final list = <({int n, String p, Sample s})>[];
  final rows = <pw.TableRow>[];
  if (!sw) {
    rows.add(pw.TableRow(children: [
      pw.SizedBox(width: cell * .7),
      for (var c = 0; c < C; c++) pw.Center(child: pw.Text('${c + 1}', style: pw.TextStyle(fontSize: fs, color: PdfColors.grey700))),
    ]));
  }
  for (var i = 0; i < R; i++) {
    rows.add(pw.TableRow(children: [
      if (!sw)
        pw.Container(
            width: cell * .7,
            height: cell,
            alignment: pw.Alignment.center,
            child: pw.Text(String.fromCharCode(65 + i), style: pw.TextStyle(fontSize: fs, color: PdfColors.grey700))),
      for (var j = 0; j < C; j++)
        () {
          final p = posName(i, j), s = b.samples[p], n = i * C + j + 1;
          if (s != null) list.add((n: n, p: p, s: s));
          return pw.Container(
            width: cell,
            height: cell,
            margin: const pw.EdgeInsets.all(.4 * PdfPageFormat.mm),
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(
              shape: sw ? pw.BoxShape.rectangle : pw.BoxShape.circle,
              color: s == null ? PdfColors.white : _pc(l.typeColor(s.type)),
              border: pw.Border.all(
                  color: s != null && s.expired ? PdfColors.orange : PdfColors.grey500, width: s != null && s.expired ? 1.6 : .5),
            ),
            child: pw.Text('$n', style: pw.TextStyle(fontSize: fs * .85, fontWeight: pw.FontWeight.bold, color: s == null ? PdfColors.grey600 : PdfColors.black)),
          );
        }(),
    ]));
  }
  final used = list.map((e) => e.s.type).toSet().toList();
  final ci = boxColors.indexOf(b.color);
  pw.TableRow kv(String k, pw.Widget v) => pw.TableRow(children: [
        pw.Padding(padding: const pw.EdgeInsets.only(right: 8, bottom: 3), child: pw.Text(tr(k), style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))),
        pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: v),
      ]);
  pw.Widget tx(String s) => pw.Text(s, style: const pw.TextStyle(fontSize: 9.5));
  final doc = pw.Document(theme: await _th(), title: b.name);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(12 * PdfPageFormat.mm),
    build: (ctx) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(2 * PdfPageFormat.mm),
          decoration: pw.BoxDecoration(
              border: pw.Border.all(color: b.color.isEmpty ? PdfColors.grey400 : _pc(b.color), width: b.color.isEmpty ? .8 : 1.6 * PdfPageFormat.mm),
              borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Table(defaultColumnWidth: const pw.IntrinsicColumnWidth(), children: rows),
        ),
        pw.SizedBox(width: 8 * PdfPageFormat.mm),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: pw.Text(b.name, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold))),
              pw.Column(children: [
                _qr(b.url, 26 * PdfPageFormat.mm),
                pw.SizedBox(height: 2),
                pw.Text('${tr('Kode')} ${b.code}', style: const pw.TextStyle(fontSize: 7.5)),
              ]),
            ]),
            pw.SizedBox(height: 6),
            pw.Table(columnWidths: const {0: pw.IntrinsicColumnWidth(), 1: pw.FlexColumnWidth()}, children: [
              kv('Lab', tx(l.name)),
              kv('Unit', tx(u.name)),
              if (u.temp.isNotEmpty) kv('Suhu', tx(u.temp)),
              kv(u.type == 'ln2' ? 'Kanister' : 'Rak', tx(r.name)),
              kv('Kotak', tx('${b.name} · ${trData(b.kindLabel)}')),
              if (b.color.isNotEmpty)
                kv(
                    'Warna kotak',
                    pw.Row(children: [
                      pw.Container(width: 8, height: 8, decoration: pw.BoxDecoration(color: _pc(b.color), shape: pw.BoxShape.circle)),
                      pw.SizedBox(width: 4),
                      tx(ci >= 0 ? trData(boxColorNames[ci]) : b.color),
                    ])),
              kv('Terisi', tx('${list.length}/${b.capacity}')),
              kv('Dicetak', tx(_d(today()))),
            ]),
            pw.SizedBox(height: 6),
            pw.Wrap(spacing: 8, runSpacing: 3, children: [
              for (final t in used)
                pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                  pw.Container(width: 7, height: 7, decoration: pw.BoxDecoration(color: _pc(l.typeColor(t)), shape: pw.BoxShape.circle)),
                  pw.SizedBox(width: 3),
                  pw.Text(t, style: const pw.TextStyle(fontSize: 8)),
                ]),
              if (list.any((e) => e.s.expired))
                pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                  pw.Container(width: 7, height: 7, decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.orange, width: 1.5), shape: pw.BoxShape.circle)),
                  pw.SizedBox(width: 3),
                  pw.Text(tr('Kedaluwarsa'), style: const pw.TextStyle(fontSize: 8)),
                ]),
            ]),
          ]),
        ),
      ]),
      pw.SizedBox(height: 8 * PdfPageFormat.mm),
      pw.TableHelper.fromTextArray(
        headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 8),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        headers: ['No', 'Posisi', 'Nama sampel', 'Jenis', 'Pemilik', 'Disimpan', 'Kedaluwarsa', 'Volume/jumlah'].map(tr).toList(),
        data: list.isEmpty
            ? [
                [tr('Kotak kosong'), '', '', '', '', '', '', '']
              ]
            : [for (final e in list) ['${e.n}', b.posLabel(e.p), e.s.name, e.s.type, e.s.owner, _d(e.s.date), _d(e.s.exp), e.s.qty]],
      ),
    ],
  ));
  return doc.save();
}

/// Lembar A4 label QR kotak, 3 kolom. unitId null = semua kotak di lab ini.
Future<Uint8List?> qrSheetPdf(String? unitId) async {
  final l = store.lab;
  final list = l.boxes().where((x) => unitId == null || x.u.id == unitId).toList();
  if (list.isEmpty) return null;
  final u0 = unitId == null ? null : l.findUnit(unitId);
  final doc = pw.Document(theme: await _th(), title: tr('Label QR kotak'));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
    header: (c) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4 * PdfPageFormat.mm),
      child: pw.Text('${tr('Label QR kotak')} · ${l.name}${u0 != null ? ' › ${u0.name}' : ''} · ${list.length} ${tr('kotak')} · ${_d(today())}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ),
    build: (ctx) => [
      pw.GridView(crossAxisCount: 3, childAspectRatio: 30 / 63, children: [
        for (final x in list)
          pw.Container(
            margin: const pw.EdgeInsets.all(1),
            padding: const pw.EdgeInsets.all(2 * PdfPageFormat.mm),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                left: x.b.color.isEmpty
                    ? const pw.BorderSide(color: PdfColors.grey500, width: .6, style: pw.BorderStyle.dashed)
                    : pw.BorderSide(color: _pc(x.b.color), width: 3 * PdfPageFormat.mm),
                top: const pw.BorderSide(color: PdfColors.grey500, width: .6, style: pw.BorderStyle.dashed),
                right: const pw.BorderSide(color: PdfColors.grey500, width: .6, style: pw.BorderStyle.dashed),
                bottom: const pw.BorderSide(color: PdfColors.grey500, width: .6, style: pw.BorderStyle.dashed),
              ),
            ),
            child: pw.Row(children: [
              _qr(x.b.url, 22 * PdfPageFormat.mm, low: true),
              pw.SizedBox(width: 2 * PdfPageFormat.mm),
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.center, children: [
                  pw.Text(x.b.name, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold), maxLines: 2),
                  pw.Text('${x.u.name} › ${x.r.name}', style: const pw.TextStyle(fontSize: 7), maxLines: 2),
                  pw.Text('${trData(x.b.kindLabel)} · ${x.b.count}/${x.b.capacity}', style: const pw.TextStyle(fontSize: 7)),
                  pw.Text('${tr('Kode')} ${x.b.code}', style: pw.TextStyle(fontSize: 7, fontStyle: pw.FontStyle.italic)),
                ]),
              ),
            ]),
          ),
      ]),
    ],
  ));
  return doc.save();
}

Future<void> printPdf(Uint8List bytes, String name) => Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
Future<void> sharePdf(Uint8List bytes, String name) => Printing.sharePdf(bytes: bytes, filename: name);
