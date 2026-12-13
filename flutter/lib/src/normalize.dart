import 'dart:math';

import 'consts.dart';
import 'i18n.dart';
import 'model.dart';
import 'util.dart';

bool safeImg(Object? u) =>
    RegExp(r'^(data:image/(jpeg|png|webp);base64,|https://)').hasMatch('${u ?? ''}');

/// Sama dengan normalize() versi web.
J normalizeLab(J x) {
  if (!safeImg(x['logo']) || '${x['logo']}'.length > 70000) x.remove('logo');
  if (x['fields'] is! List) x['fields'] = <dynamic>[];
  if (x['units'] is! List) x['units'] = <dynamic>[];
  if (x['log'] is! List) x['log'] = <dynamic>[];
  final ty = <dynamic>[];
  if (x['types'] is List) {
    for (final t in x['types'] as List) {
      if (t is List && t.isNotEmpty && '${t[0] ?? ''}'.trim().isNotEmpty) {
        ty.add(<dynamic>['${t[0]}'.trim(), t.length > 1 && hexOk(t[1]) ? t[1] : '#94a3b8']);
      }
    }
  }
  if (ty.isEmpty) {
    for (final t in defaultTypes) {
      ty.add(<dynamic>[isEn ? (typesEn[t[0]] ?? t[0]) : t[0], t[1]]);
    }
  }
  x['types'] = ty;
  for (final u in (x['units'] as List).cast<J>()) {
    if (!unitTypes.containsKey(u['type'])) u['type'] = 'upright';
    final rc = (u['rackCap'] is num) ? (u['rackCap'] as num).round() : int.tryParse('${u['rackCap'] ?? ''}') ?? 0;
    u['rackCap'] = max(1, rc > 0 ? rc : defCap[u['type']]!);
    if ('${u['boxSize'] ?? ''}'.isEmpty) {
      u['boxSize'] = u['type'] == 'ln2' ? 'box10' : u['type'] == 'bench' ? 'plate96' : 'box9';
    }
    if (u['racks'] is! List) u['racks'] = <dynamic>[];
    for (final r in (u['racks'] as List).cast<J>()) {
      if (r['boxes'] is! List) r['boxes'] = <dynamic>[];
      final nb = (r['boxes'] as List).length;
      final c = (r['cap'] is num) ? (r['cap'] as num).round() : int.tryParse('${r['cap'] ?? ''}') ?? 0;
      r['cap'] = max(max(c > 0 ? c : u['rackCap'] as int, nb), 1);
      int cl(Object? v, int hi) {
        final k = (v is num) ? v.round() : int.tryParse('${v ?? ''}') ?? 1;
        return min(hi, max(1, k));
      }

      r['deep'] = cl(r['deep'], 4);
      r['stack'] = cl(r['stack'], 6);
      for (final b in (r['boxes'] as List).cast<J>()) {
        if (b['s'] is! Map) b['s'] = <String, dynamic>{};
      }
    }
  }
  return x;
}

J freshLab(String name) => normalizeLab(<String, dynamic>{
      'id': uid(),
      'lab': name.isEmpty ? (isEn ? 'My lab' : 'Lab saya') : name,
      'units': <dynamic>[],
      'fields': <dynamic>[],
      'log': <dynamic>[
        {'t': DateTime.now().millisecondsSinceEpoch, 'm': 'Lab dibuat'}
      ],
    });

/// Salin dalam (deep copy) objek JSON.
dynamic deepCopy(dynamic v) {
  if (v is Map) return v.map<String, dynamic>((k, e) => MapEntry('$k', deepCopy(e)));
  if (v is List) return v.map<dynamic>(deepCopy).toList();
  return v;
}
