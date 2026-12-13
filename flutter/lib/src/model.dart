// Pembungkus tipis atas Map JSON. Data disimpan apa adanya (Map/List) agar kolom yang tidak dikenal
// aplikasi ini tetap ikut tersimpan dan format cadangan/sinkron tetap sama dengan versi web.
import 'consts.dart';
import 'util.dart';

typedef J = Map<String, dynamic>;

String s(Object? v) => v == null ? '' : '$v';
int n(Object? v, [int fb = 0]) => v is num ? v.round() : (int.tryParse('${v ?? ''}') ?? fb);

class Lab {
  final J m;
  Lab(this.m);
  String get id => s(m['id']);
  String get name => s(m['lab']);
  set name(String v) => m['lab'] = v;
  List<Unit> get units => (m['units'] as List).map((e) => Unit(e as J)).toList();
  List get rawUnits => m['units'] as List;
  List<List<String>> get types => (m['types'] as List).map((t) => [s((t as List)[0]), s(t[1])]).toList();
  List get rawTypes => m['types'] as List;
  List<J> get fields => (m['fields'] as List).cast<J>();
  List get log => m['log'] as List;
  String? get logo => m['logo'] as String?;

  Iterable<BoxRef> boxes() sync* {
    for (final u in units) {
      for (final r in u.racks) {
        for (final b in r.boxes) {
          yield BoxRef(this, u, r, b);
        }
      }
    }
  }

  Iterable<SampleRef> samples() sync* {
    for (final x in boxes()) {
      final ps = x.b.samples.keys.toList()..sort(sortPos);
      for (final p in ps) {
        yield SampleRef(x, p, x.b.samples[p]!);
      }
    }
  }

  BoxRef? findBox(String id) {
    for (final x in boxes()) {
      if (x.b.id == id) return x;
    }
    return null;
  }

  Unit? findUnit(String id) {
    for (final u in units) {
      if (u.id == id) return u;
    }
    return null;
  }

  ({Unit u, Rack r})? findRack(String id) {
    for (final u in units) {
      for (final r in u.racks) {
        if (r.id == id) return (u: u, r: r);
      }
    }
    return null;
  }

  String typeColor(String t) {
    for (final x in types) {
      if (x[0] == t) return x[1];
    }
    return '#94a3b8';
  }
}

class Unit {
  final J m;
  Unit(this.m);
  String get id => s(m['id']);
  String get name => s(m['name']);
  String get type => s(m['type']);
  String get temp => s(m['temp']);
  String get code => s(m['code']);
  String get serial => s(m['serial']);
  String? get photo => m['photo'] as String?;
  String? get style => m['style'] as String?;
  int get rackCap => n(m['rackCap'], 5);
  String get boxSize => s(m['boxSize']);
  List<Rack> get racks => (m['racks'] as List).map((e) => Rack(e as J)).toList();
  List get rawRacks => m['racks'] as List;
  bool get isBench => type == 'bench';
  bool get hasDeep => const ['upright', 'small', 'fridge'].contains(type);
  bool get isTower => type == 'chest' || type == 'ln2';

  bool get isSemen {
    if (type != 'ln2') return false;
    if (style == 'semen') return true;
    if (style == 'cell') return false;
    if (kindByKey(boxSize)?.shape == 'straw') return true;
    return racks.any((r) => r.boxes.any((b) => b.kind == 'straw'));
  }

  /// Sebutan rak/kotak: tangki semen memakai kanister dan goblet.
  ({String r, String R, String b, String B}) get words => isSemen
      ? (r: 'kanister', R: 'Kanister', b: 'goblet', B: 'Goblet')
      : (r: 'rak', R: 'Rak', b: 'kotak', B: 'Kotak');

  int get filled => racks.fold(0, (a, r) => a + r.boxes.fold(0, (x, b) => x + b.count));
  int get capacity => racks.fold(0, (a, r) => a + r.boxes.fold(0, (x, b) => x + b.capacity));
  int get boxCount => racks.fold(0, (a, r) => a + r.boxes.length);
  String get sub => [if (code.isNotEmpty) 'No. $code', if (serial.isNotEmpty) 'SN $serial'].join(' · ');
}

class Rack {
  final J m;
  Rack(this.m);
  String get id => s(m['id']);
  String get name => s(m['name']);
  int get cap => n(m['cap'], 1);
  int get deep => n(m['deep'], 1);
  int get stack => n(m['stack'], 1);
  List<Box> get boxes => (m['boxes'] as List).map((e) => Box(e as J)).toList();
  List get rawBoxes => m['boxes'] as List;
  bool get full => rawBoxes.length >= cap;

  /// Lapisan tumpukan untuk kotak ke-j (0 = bawah).
  int layerOf(int j) {
    final st = stack < 1 ? 1 : stack;
    final nb = cap > rawBoxes.length ? cap : rawBoxes.length;
    final per = (nb / st).ceil();
    return per == 0 ? 0 : j ~/ per;
  }
}

String layerName(int lv, int st) =>
    lv == st - 1 ? 'Atas' : lv == 0 ? 'Bawah' : st == 3 ? 'Tengah' : 'Lapisan ${st - lv}';

class Box {
  final J m;
  Box(this.m);
  String get id => s(m['id']);
  String get name => s(m['name']);
  String get kind => s(m['kind']);
  int get rows => n(m['rows'], 1);
  int get cols => n(m['cols'], 1);
  String get color => s(m['color']);
  Map<String, dynamic> get raw => m['s'] as Map<String, dynamic>;
  Map<String, Sample> get samples => raw.map((k, v) => MapEntry(k, Sample(v as J)));
  int get count => raw.length;
  int get capacity => rows * cols;
  bool get isStraw => kind == 'straw';
  bool get isPlate => kind == 'plate';
  String? get home => m['home'] as String?;
  int? get outAt => (m['outAt'] as num?)?.toInt();
  String get code => id.toUpperCase();
  String get url => '$appUrl#k=${Uri.encodeComponent(id)}';
  String posLabel(String p) => isStraw && p.length > 1 ? 'Straw ${p.substring(1)}' : p;

  String get kindKey {
    for (final k in kinds) {
      if (k.rows == rows && k.cols == cols && k.shape == kind) return k.key;
    }
    return 'custom';
  }

  String get kindLabel {
    final k = kindByKey(kindKey);
    if (k != null) return k.label;
    if (isStraw) return 'Goblet $cols straw';
    return '${isPlate ? 'Plate' : 'Kotak'} $rows×$cols';
  }

  String? firstEmpty([String? from]) {
    var start = 0;
    final p = parsePos(from);
    if (p != null) start = p[0] * cols + p[1];
    for (var i = start; i < capacity; i++) {
      final q = posName(i ~/ cols, i % cols);
      if (!raw.containsKey(q)) return q;
    }
    return null;
  }

  List<String> filledPositions() {
    final o = <String>[];
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < cols; j++) {
        final p = posName(i, j);
        if (raw.containsKey(p)) o.add(p);
      }
    }
    return o;
  }
}

class Sample {
  final J m;
  Sample(this.m);
  String get name => s(m['name']);
  String get type => s(m['type']);
  String get owner => s(m['owner']);
  String get date => s(m['date']);
  String get exp => s(m['exp']);
  String get qty => s(m['qty']);
  String get notes => s(m['notes']);
  int get ft => n(m['ft']);
  int? get outAt => (m['outAt'] as num?)?.toInt();
  String get outBy => s(m['outBy']);
  J? get home => m['home'] as J?;
  J get x => (m['x'] is Map) ? (m['x'] as J) : <String, dynamic>{};
  bool get expired => exp.isNotEmpty && exp.compareTo(today()) < 0;
}

class BoxRef {
  final Lab lab;
  final Unit u;
  final Rack r;
  final Box b;
  BoxRef(this.lab, this.u, this.r, this.b);
  String get path => '${u.name} › ${r.name} › ${b.name}';
  bool get nearlyFull => !u.isBench && b.capacity > 0 && b.count / b.capacity >= .9;
}

class SampleRef {
  final BoxRef x;
  final String pos;
  final Sample s;
  SampleRef(this.x, this.pos, this.s);
  String get where => '${x.path} › ${x.b.posLabel(pos)}';
}
