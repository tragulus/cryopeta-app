import 'package:cryopeta/src/item_sync.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> db(String aName, String bName, {int au = 0, int bu = 0}) => {
      'v': 2,
      'cur': 'lab1',
      'labs': [
        {
          'id': 'lab1', 'lab': 'Lab', 'fields': [], 'log': [], 'types': [],
          'units': [
            {
              'id': 'u1', 'name': 'Freezer', 'type': 'upright', 'rackCap': 5, 'boxSize': 'box9',
              'racks': [
                {
                  'id': 'r1', 'name': 'Rak 1', 'cap': 5, 'boxes': [
                    {'id': 'boxA', 'name': 'A', 'kind': 'box', 'rows': 9, 'cols': 9, 'color': '#111111',
                     's': {'A1': {'name': aName, 'type': 'Serum', '_u': au, '_by': 'Tuan'}}},
                    {'id': 'boxB', 'name': 'B', 'kind': 'box', 'rows': 9, 'cols': 9, 'color': '#222222',
                     's': {'A1': {'name': bName, 'type': 'Serum', '_u': bu, '_by': 'Anik'}}},
                  ]
                }
              ]
            }
          ]
        }
      ]
    };

String sampleName(Map<String, dynamic> d, int box) =>
    ((((((d['labs'] as List).first['units'] as List).first['racks'] as List).first['boxes'] as List)[box]['s']
        as Map)['A1']['name'] as String;

void main() {
  test('kotak A dan B diubah bersamaan: dua-duanya masuk', () {
    final mine = flattenDb(db('A-baru', 'B-lama', au: 200, bu: 100));
    final hers = flattenDb(db('A-lama', 'B-baru', au: 100, bu: 200));
    final merged = rebuildDb(mergeItems(mine, hers), cur: 'lab1');
    expect(sampleName(merged, 0), 'A-baru');
    expect(sampleName(merged, 1), 'B-baru');
  });

  test('item sama: terbaru menang', () {
    final merged = rebuildDb(mergeItems(
      flattenDb(db('baru', 'x', au: 300)),
      flattenDb(db('lama', 'x', au: 100)),
    ));
    expect(sampleName(merged, 0), 'baru');
  });

  test('hapus tidak bangkit dari salinan lama', () {
    final before = db('ada', 'x', au: 100);
    final after = db('ada', 'x', au: 100);
    (((((after['labs'] as List).first['units'] as List).first['racks'] as List).first['boxes'] as List).first['s']
        as Map).remove('A1');
    stampChanges(before, after, 500, 'Tuan');
    final merged = rebuildDb(mergeItems(flattenDb(after), flattenDb(before)));
    final boxA = (((((merged['labs'] as List).first['units'] as List).first['racks'] as List).first['boxes']
        as List).first);
    expect((boxA['s'] as Map).containsKey('A1'), isFalse);
  });

  test('stampChanges hanya mencap yang berubah', () {
    final before = db('a', 'b');
    final after = db('a2', 'b');
    stampChanges(before, after, 777, 'Anik');
    final items = flattenDb(after);
    final a = items.firstWhere((i) => i['id'] == 'boxA@A1');
    final b = items.firstWhere((i) => i['id'] == 'boxB@A1');
    expect(a['u'], 777);
    expect(a['by'], 'Anik');
    expect(b['u'], 0);
  });
}
