/**
 * CryoPeta: server Google Apps Script.
 * Data disimpan di tab-tab Google Sheet tempat skrip ini menempel.
 * Cara paling mudah: di aplikasi CryoPeta buka Pengaturan > Sinkron Google >
 * Salin kode Google Script, tempel di script.new (atau di Ekstensi > Apps
 * Script pada salinan template Sheet), lalu Terapkan > Deployment baru >
 * Aplikasi web. Google Sheet untuk data dibuat otomatis pada pembukaan pertama.
 */

var TABS = {
  Lab:     ['lab_id', 'nama', 'urutan', 'jenis_sampel', 'logo'],
  Kolom:   ['lab_id', 'kolom_id', 'label', 'tipe', 'pilihan', 'urutan'],
  Unit:    ['lab_id', 'unit_id', 'nama', 'kode', 'serial', 'tipe', 'suhu', 'kotak_per_rak', 'ukuran_kotak', 'ukuran_kustom', 'urutan', 'foto'],
  Rak:     ['unit_id', 'rak_id', 'nama', 'kapasitas', 'urutan', 'baris', 'tumpuk'],
  Kotak:   ['rak_id', 'kotak_id', 'nama', 'bentuk', 'baris', 'kolom', 'warna', 'urutan', 'asal_rak', 'keluar_sejak'],
  Sampel:  ['kotak_id', 'posisi', 'nama', 'jenis', 'pemilik', 'tanggal_simpan', 'kedaluwarsa', 'volume', 'catatan', 'kolom_tambahan', 'asal', 'keluar_sejak'],
  Riwayat: ['lab_id', 'waktu', 'pesan', 'oleh']
};
var LOG_KEEP = 300;

function jsonOut_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}
function syncTs_() { return Number(PropertiesService.getScriptProperties().getProperty('syncTs') || 0); }

/** Endpoint JSON untuk aplikasi CryoPeta mandiri (Pengaturan > Sinkron Google).
 *  GET  ?action=ping  -> uji koneksi
 *  GET  ?action=data  -> { ok, ts, version, db }
 *  POST {action:'sync', ts, db} -> versi terakhir menang berdasarkan ts;
 *       bila data server lebih baru, db server dikembalikan (newer:true). */
function doPost(e) {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(20000)) return jsonOut_({ ok: false, error: 'server sibuk, coba lagi' });
  try {
    var req = JSON.parse((e && e.postData && e.postData.contents) || '{}');
    if (req.action !== 'sync' || !req.db || !Array.isArray(req.db.labs)) {
      return jsonOut_({ ok: false, error: 'format tidak dikenali' });
    }
    var serverTs = syncTs_(), clientTs = Number(req.ts) || 0;
    if (clientTs < serverTs) {
      return jsonOut_({ ok: true, newer: true, ts: serverTs, version: version_(), db: readDb_() });
    }
    writeDb_(req.db);
    SpreadsheetApp.flush();
    var props = PropertiesService.getScriptProperties();
    props.setProperty('syncTs', String(clientTs));
    props.setProperty('version', String(version_() + 1));
    return jsonOut_({ ok: true, newer: false, ts: clientTs, version: version_() });
  } catch (err) {
    return jsonOut_({ ok: false, error: String(err && err.message || err) });
  } finally {
    lock.releaseLock();
  }
}

function doGet(e) {
  var action = e && e.parameter && e.parameter.action;
  if (action === 'ping') return jsonOut_({ ok: true, app: 'cryopeta', ts: syncTs_(), version: version_() });
  if (action === 'data') return jsonOut_({ ok: true, ts: syncTs_(), version: version_(), db: readDb_() });
  ss_();
  var page;
  if (typeof CRYO_HTML !== 'undefined') page = HtmlService.createHtmlOutput(CRYO_HTML);
  else {
    try { page = HtmlService.createHtmlOutputFromFile('index'); }
    catch (err) { /* Kode hasil salin dari aplikasi: hanya server sinkron, tanpa tampilan. */
      page = HtmlService.createHtmlOutput('<h1>CryoPeta — server sinkron aktif</h1>' +
        '<p>Web app ini dipakai aplikasi CryoPeta untuk sinkron data. ' +
        'Tempel URL /exec ini di Pengaturan &gt; Sinkron Google pada aplikasi.</p>');
    }
  }
  return page
    .setTitle('CryoPeta')
    .addMetaTag('viewport', 'width=device-width, initial-scale=1, viewport-fit=cover')
    .setXFrameOptionsMode(HtmlService.XFrameOptionsMode.ALLOWALL);
}

/* ---------- helpers ---------- */
var SS_ = null;
/** Sheet data: Sheet tempat skrip menempel, atau Sheet yang dibuat otomatis untuk skrip mandiri. */
function ss_() {
  if (SS_) return SS_;
  try { SS_ = SpreadsheetApp.getActiveSpreadsheet(); } catch (e) { SS_ = null; }
  if (SS_) return SS_;
  var p = PropertiesService.getScriptProperties(), id = p.getProperty('sheetId');
  if (id) { try { SS_ = SpreadsheetApp.openById(id); } catch (e) { SS_ = null; } }
  if (SS_) return SS_;
  var lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    id = p.getProperty('sheetId');
    if (id) { SS_ = SpreadsheetApp.openById(id); return SS_; }
    SS_ = SpreadsheetApp.create('CryoPeta - data sampel');
    var first = SS_.getSheets()[0];
    Object.keys(TABS).forEach(sheet_);
    if (first && SS_.getSheets().length > 1) SS_.deleteSheet(first);
    p.setProperty('sheetId', SS_.getId());
  } finally { lock.releaseLock(); }
  return SS_;
}
/** Alamat Google Sheet tempat data disimpan (ditampilkan di aplikasi, menu Data). */
function sheetUrl_() { try { return ss_().getUrl(); } catch (e) { return ''; } }
function tz_() { return ss_().getSpreadsheetTimeZone() || Session.getScriptTimeZone() || 'Asia/Jakarta'; }
function sheet_(name) {
  var sh = ss_().getSheetByName(name);
  if (!sh) {
    sh = ss_().insertSheet(name);
    sh.getRange(1, 1, 1, TABS[name].length).setValues([TABS[name]]).setFontWeight('bold');
    sh.setFrozenRows(1);
  }
  return sh;
}
function str_(v) {
  if (v === null || v === undefined) return '';
  if (Object.prototype.toString.call(v) === '[object Date]') return Utilities.formatDate(v, tz_(), 'yyyy-MM-dd');
  return String(v).trim();
}
function num_(v, d) { var n = parseInt(str_(v), 10); return isNaN(n) ? d : n; }
function rows_(name) {
  var sh = sheet_(name), last = sh.getLastRow(), cols = TABS[name];
  if (last < 2) return [];
  var head = sh.getRange(1, 1, 1, sh.getLastColumn()).getValues()[0].map(str_);
  var vals = sh.getRange(2, 1, last - 1, head.length).getValues();
  return vals.filter(function (r) { return r.some(function (c) { return str_(c) !== ''; }); }).map(function (r) {
    var o = {};
    cols.forEach(function (c) { var i = head.indexOf(c); o[c] = i < 0 ? '' : r[i]; });
    return o;
  });
}
function write_(name, data) {
  var sh = sheet_(name), cols = TABS[name];
  sh.getRange(1, 1, 1, cols.length).setValues([cols]);
  var last = sh.getLastRow();
  if (last > 1) sh.getRange(2, 1, last - 1, Math.max(sh.getLastColumn(), cols.length)).clearContent();
  if (!data.length) return;
  var rng = sh.getRange(2, 1, data.length, cols.length);
  rng.setNumberFormat('@');
  rng.setValues(data.map(function (r) { return r.map(function (v) { return v === undefined || v === null ? '' : String(v); }); }));
}
function version_() { return Number(PropertiesService.getScriptProperties().getProperty('version') || 0); }

/* ---------- Sheet -> DB ---------- */
function readDb_() {
  var byOrder = function (a, b) { return num_(a.urutan, 0) - num_(b.urutan, 0); };
  var labs = rows_('Lab').sort(byOrder).map(function (r) {
    var types = str_(r.jenis_sampel).split('\n').map(function (x) {
      var i = x.lastIndexOf('='); var n = (i > 0 ? x.slice(0, i) : x).trim(), c = i > 0 ? x.slice(i + 1).trim() : '';
      return n ? [n, /^#[0-9a-fA-F]{6}$/.test(c) ? c : '#94a3b8'] : null;
    }).filter(Boolean);
    var lab = { id: str_(r.lab_id), lab: str_(r.nama) || 'Lab', units: [], fields: [], log: [] };
    var lg = str_(r.logo); if (lg) lab.logo = lg;
    if (types.length) lab.types = types;
    return lab;
  });
  var labById = {}; labs.forEach(function (l) { labById[l.id] = l; });
  rows_('Kolom').sort(byOrder).forEach(function (r) {
    var l = labById[str_(r.lab_id)]; if (!l) return;
    var f = { id: str_(r.kolom_id), label: str_(r.label), type: str_(r.tipe) || 'text' };
    if (f.type === 'select') f.options = str_(r.pilihan).split(',').map(function (x) { return x.trim(); }).filter(String);
    l.fields.push(f);
  });
  var unitById = {};
  rows_('Unit').sort(byOrder).forEach(function (r) {
    var l = labById[str_(r.lab_id)]; if (!l) return;
    var u = { id: str_(r.unit_id), name: str_(r.nama), code: str_(r.kode), serial: str_(r.serial), type: str_(r.tipe) || 'upright',
      temp: str_(r.suhu), rackCap: num_(r.kotak_per_rak, 5), boxSize: str_(r.ukuran_kotak) || 'box9', racks: [] };
    var cs = str_(r.ukuran_kustom).match(/^(box|plate|straw)\s+(\d+)x(\d+)$/);
    if (cs) u.custom = { kind: cs[1], rows: +cs[2], cols: +cs[3] };
    var ph = str_(r.foto); if (ph) u.photo = ph;
    l.units.push(u); unitById[u.id] = u;
  });
  var rackById = {};
  rows_('Rak').sort(byOrder).forEach(function (r) {
    var u = unitById[str_(r.unit_id)]; if (!u) return;
    var k = { id: str_(r.rak_id), name: str_(r.nama), cap: num_(r.kapasitas, u.rackCap), deep: Math.min(4, Math.max(1, num_(r.baris, 1))), stack: Math.min(6, Math.max(1, num_(r.tumpuk, 1))), boxes: [] };
    u.racks.push(k); rackById[k.id] = k;
  });
  var boxById = {};
  rows_('Kotak').sort(byOrder).forEach(function (r) {
    var k = rackById[str_(r.rak_id)]; if (!k) return;
    var b = { id: str_(r.kotak_id), name: str_(r.nama), kind: /^(plate|straw)$/.test(str_(r.bentuk)) ? str_(r.bentuk) : 'box',
      rows: num_(r.baris, 9), cols: num_(r.kolom, 9), color: str_(r.warna) || '#94a3b8', s: {} };
    if (str_(r.asal_rak)) { b.home = str_(r.asal_rak); b.outAt = Number(str_(r.keluar_sejak)) || Date.now(); }
    k.boxes.push(b); boxById[b.id] = b;
  });
  rows_('Sampel').forEach(function (r) {
    var b = boxById[str_(r.kotak_id)], pos = str_(r.posisi).toUpperCase(); if (!b || !pos) return;
    var x = {}; try { x = JSON.parse(str_(r.kolom_tambahan) || '{}') || {}; } catch (e) { x = {}; }
    b.s[pos] = { name: str_(r.nama), type: str_(r.jenis) || 'Lainnya', owner: str_(r.pemilik), date: str_(r.tanggal_simpan),
      exp: str_(r.kedaluwarsa), qty: str_(r.volume), notes: str_(r.catatan), x: x };
    var asal = str_(r.asal).split('|'); if (asal.length === 2) { b.s[pos].home = { box: asal[0], pos: asal[1] }; b.s[pos].outAt = Number(str_(r.keluar_sejak)) || Date.now(); }
  });
  rows_('Riwayat').forEach(function (r) {
    var l = labById[str_(r.lab_id)]; if (!l) return;
    var t = r.waktu, ms = Object.prototype.toString.call(t) === '[object Date]' ? t.getTime() : Number(t) || Date.parse(str_(t)) || 0;
    var g = { t: ms, m: str_(r.pesan) }; if (str_(r.oleh)) g.u = str_(r.oleh); l.log.push(g);
  });
  labs.forEach(function (l) { l.log.sort(function (a, b) { return b.t - a.t; }); });
  return { v: 2, labs: labs };
}

/* ---------- DB -> Sheet ---------- */
function writeDb_(db) {
  var T = { Lab: [], Kolom: [], Unit: [], Rak: [], Kotak: [], Sampel: [], Riwayat: [] };
  (db.labs || []).forEach(function (l, li) {
    var lg2 = String(l.logo || ''); if (lg2.length > 49000) lg2 = ''; // batas 50.000 karakter per sel
    T.Lab.push([l.id, l.lab, li, (l.types || []).map(function (t) { return String(t[0]).replace(/[\r\n]+/g, ' ').trim() + ' = ' + t[1]; }).join('\n'), lg2]);
    (l.fields || []).forEach(function (f, fi) { T.Kolom.push([l.id, f.id, f.label, f.type, (f.options || []).join(', '), fi]); });
    (l.units || []).forEach(function (u, ui) {
      var cs = u.boxSize === 'custom' && u.custom ? u.custom.kind + ' ' + u.custom.rows + 'x' + u.custom.cols : '';
      var ph = String(u.photo || '');
      if (ph.length > 49000) ph = ''; // batas 50.000 karakter per sel
      T.Unit.push([l.id, u.id, u.name, u.code || '', u.serial || '', u.type, u.temp, u.rackCap, u.boxSize, cs, ui, ph]);
      (u.racks || []).forEach(function (r, ri) {
        T.Rak.push([u.id, r.id, r.name, r.cap, ri, r.deep || 1, r.stack || 1]);
        (r.boxes || []).forEach(function (b, bi) {
          T.Kotak.push([r.id, b.id, b.name, b.kind, b.rows, b.cols, b.color, bi, b.home || '', b.outAt || '']);
          Object.keys(b.s || {}).forEach(function (p) {
            var s = b.s[p], x = s.x && Object.keys(s.x).length ? JSON.stringify(s.x) : '';
            T.Sampel.push([b.id, p, s.name, s.type, s.owner || '', s.date || '', s.exp || '', s.qty || '', s.notes || '', x, s.home ? s.home.box + '|' + s.home.pos : '', s.outAt || '']);
          });
        });
      });
    });
    (l.log || []).slice(0, LOG_KEEP).forEach(function (g) {
      T.Riwayat.push([l.id, Utilities.formatDate(new Date(g.t), tz_(), "yyyy-MM-dd HH:mm:ss"), g.m, g.u || '']);
    });
  });
  Object.keys(T).forEach(function (k) { write_(k, T[k]); });
}

/* ---------- API untuk aplikasi ---------- */
function getData() {
  return JSON.stringify({ db: readDb_(), version: version_(), user: userEmail_(), sheet: sheetUrl_() });
}
function getVersion() { return version_(); }

function saveData(json, baseVersion) {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(20000)) return JSON.stringify({ ok: false, busy: true });
  try {
    var cur = version_();
    if (Number(baseVersion) !== cur) {
      return JSON.stringify({ ok: false, conflict: true, db: readDb_(), version: cur });
    }
    var db = JSON.parse(json);
    if (!db || !Array.isArray(db.labs)) throw new Error('Format data tidak dikenali');
    writeDb_(db);
    SpreadsheetApp.flush();
    var props2 = PropertiesService.getScriptProperties();
    props2.setProperty('version', String(cur + 1));
    props2.setProperty('syncTs', String(Date.now()));
    return JSON.stringify({ ok: true, version: cur + 1 });
  } finally {
    lock.releaseLock();
  }
}

function userEmail_() {
  try { return Session.getActiveUser().getEmail() || ''; } catch (e) { return ''; }
}

/** Jalankan sekali dari editor (opsional) untuk membuat semua tab. */
function setup() {
  Object.keys(TABS).forEach(sheet_);
  return 'Tab siap: ' + Object.keys(TABS).join(', ');
}
