import 'dart:math';

import 'package:flutter/material.dart';

final Random _rnd = Random();

/// id 8 karakter base36, sama seperti uid() versi web.
String uid() {
  const a = '0123456789abcdefghijklmnopqrstuvwxyz';
  return List.generate(8, (_) => a[_rnd.nextInt(36)]).join();
}

String pad2(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';
String today() => ymd(DateTime.now());

String posName(int r, int c) => '${String.fromCharCode(65 + r)}${c + 1}';

List<int>? parsePos(String? p) {
  final m = RegExp(r'^([A-Za-z])\s*(\d+)$').firstMatch((p ?? '').trim());
  if (m == null) return null;
  return [m.group(1)!.toUpperCase().codeUnitAt(0) - 65, int.parse(m.group(2)!) - 1];
}

int sortPos(String a, String b) {
  final p = parsePos(a), q = parsePos(b);
  if (p == null || q == null) return a.compareTo(b);
  return p[0] != q[0] ? p[0] - q[0] : p[1] - q[1];
}

int clampInt(Object? v, int a, int b) {
  final n = (v is num) ? v.round() : (num.tryParse('${v ?? ''}'.trim().replaceAll(',', '.'))?.round());
  if (n == null || n == 0 && a > 0) return a;
  return max(a, min(b, n));
}

bool hexOk(Object? c) => RegExp(r'^#[0-9a-f]{6}$', caseSensitive: false).hasMatch('${c ?? ''}'.trim());

Color hexColor(Object? c, [Color fb = const Color(0xff94a3b8)]) {
  final s = '${c ?? ''}'.trim();
  if (!hexOk(s)) return fb;
  return Color(int.parse(s.substring(1), radix: 16) | 0xff000000);
}

String colorHex(Color c) {
  final v = c.toARGB32() & 0xffffff;
  return '#${v.toRadixString(16).padLeft(6, '0')}';
}

/// Warna teks yang terbaca di atas [bg].
Color onColor(Color bg) => bg.computeLuminance() > 0.45 ? const Color(0xff0b1b33) : Colors.white;

Color tint(Color c, double a) => Color.lerp(c, Colors.white, a)!;
Color shade(Color c, double a) => Color.lerp(c, Colors.black, a)!;

const _monId = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const _monEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String fmtDate(String? s, {bool en = false}) {
  if (s == null || s.isEmpty) return '–';
  final p = s.split('-');
  if (p.length != 3) return s;
  final m = int.tryParse(p[1]) ?? 0, d = int.tryParse(p[2]) ?? 0;
  if (m < 1 || m > 12) return s;
  return '$d ${(en ? _monEn : _monId)[m - 1]} ${p[0]}';
}

String fmtTime(int ms, {bool en = false}) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final hm = '${pad2(d.hour)}:${pad2(d.minute)}';
  if (ymd(d) == today()) return hm;
  return '${d.day} ${(en ? _monEn : _monId)[d.month - 1]} $hm';
}

String fmtDateTime(int ms, {bool en = false}) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${(en ? _monEn : _monId)[d.month - 1]} ${d.year} ${pad2(d.hour)}:${pad2(d.minute)}';
}

String dur(int ms, {bool en = false}) {
  final m = max(0, (ms / 60000).round());
  if (m < 60) return en ? '$m min' : '$m menit';
  final h = m ~/ 60;
  if (h < 48) {
    final r = m % 60;
    return en ? '$h h${r > 0 ? ' $r min' : ''}' : '$h jam${r > 0 ? ' $r menit' : ''}';
  }
  return en ? '${h ~/ 24} days' : '${h ~/ 24} hari';
}

class Qty {
  final double n;
  final String u;
  final bool comma;
  Qty(this.n, this.u, this.comma);
}

Qty? qtyNum(String? t) {
  final m = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*(.*)$').firstMatch(t ?? '');
  if (m == null) return null;
  return Qty(double.parse(m.group(1)!.replaceAll(',', '.')), m.group(2)!.trim(), m.group(1)!.contains(','));
}

String _numStr(double x) {
  final r = double.parse(x.toStringAsFixed(3));
  if (r == r.roundToDouble()) return r.round().toString();
  return r.toString();
}

/// Kurangi jumlah dipakai dari volume, mis. "1 mL" - 0.2 => "0.8 mL". null bila tidak bisa.
({String used, String left})? qtyMinus(String? t, String? used) {
  final q = qtyNum(t);
  final u = double.tryParse((used ?? '').replaceAll(',', '.').replaceAll(RegExp(r'[^\d.]'), ''));
  if (q == null || u == null || !(u > 0)) return null;
  final left = max(0.0, double.parse((q.n - u).toStringAsFixed(3)));
  String f(double x) {
    var v = _numStr(x);
    if (q.comma) v = v.replaceAll('.', ',');
    return q.u.isNotEmpty ? '$v ${q.u}' : v;
  }

  return (used: f(u), left: f(left));
}

String slug(String? t) {
  final s = (t ?? '').replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(RegExp(r'\s+'), '-').toLowerCase();
  return s.isEmpty ? 'lab' : s;
}

/// Hash PIN sama dengan versi web (FNV-1a 32 bit atas 'cryopeta|'+pin, base36).
String pinHash(String v) {
  var h = 2166136261;
  for (final c in 'cryopeta|$v'.codeUnits) {
    h ^= c;
    h = (h * 16777619) & 0xffffffff;
  }
  return h.toRadixString(36);
}

double? tempOf(String? temp) {
  final m = RegExp(r'-?\d+(\.\d+)?').firstMatch((temp ?? '').replaceAll(RegExp('[−–]'), '-'));
  return m == null ? null : double.parse(m.group(0)!);
}
