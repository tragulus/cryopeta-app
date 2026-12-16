// Uji sementara (dihapus sebelum terbit): jadwal sinkron Google + Pengaturan otomatis, dengan server Apps Script tiruan.
import { chromium } from 'playwright';
const APP = process.argv[2] || 'http://localhost:8080/';
const URL_GS = 'https://script.google.com/macros/s/UJI123/exec';
const fails = [], ok = m => console.log('lulus: ' + m), bad = m => { console.log('GAGAL: ' + m); fails.push(m); };
const expect = (c, m) => c ? ok(m) : bad(m);
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ver = 7, pings = 0, posts = 0, keep = 0;
const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, serviceWorkers: 'block', locale: 'id-ID' });
await ctx.route('https://script.google.com/**', async (route, req) => {
  const h = { 'Access-Control-Allow-Origin': '*', 'Content-Type': 'application/json' };
  if (req.method() === 'GET') { pings++; return route.fulfill({ status: 200, headers: h, body: JSON.stringify({ ok: true, app: 'cryopeta', ts: 1, version: ver }) }); }
  posts++;
  let body = {}; try { body = JSON.parse(req.postData() || '{}'); } catch (e) {}
  ver++;
  return route.fulfill({ status: 200, headers: h, body: JSON.stringify({ ok: true, ts: Date.now(), version: ver, items: body.items || [] }) });
});
const p = await ctx.newPage();
p.on('pageerror', e => bad('pageerror: ' + e.message));
p.on('request', r => { if (r.url().startsWith('https://script.google.com') && r.method() === 'POST') { try { if (r.headers()) {} } catch (e) {} } });
await p.addInitScript(u => {
  window.__updH = [];
  window.CryoAndroid = { version: () => '0.25.0', checkUpdate: () => {}, setUpdateHours: h => window.__updH.push(h), lastUpdateCheck: () => String(Date.now() - 3600e3), saveFile: () => 'ok', shareFile: () => true, print: () => {} };
  if (sessionStorage.getItem('uji.init')) return; sessionStorage.setItem('uji.init', '1');
  localStorage.clear();
  localStorage.setItem('cryopeta.lang', 'id'); localStorage.setItem('cryopeta.user', 'Rina'); localStorage.setItem('cryopeta.intro', '1');
  localStorage.setItem('cryopeta.gsync.url', u); localStorage.setItem('cryopeta.auto.deb', '5'); localStorage.setItem('cryopeta.auto.per', '1');
}, URL_GS);

await p.goto(APP, { waitUntil: 'load' }); await sleep(5000);
expect(posts === 1 && pings === 0, `buka pertama: sinkron penuh (post ${posts}, ping ${pings})`);
expect(await p.evaluate(() => localStorage.getItem('cryopeta.gsync.sv')) === URL_GS + '|8', 'versi server tersimpan');
expect(await p.evaluate(() => window.__updH.includes(24)), 'jam cek pembaruan dikirim ke Android (24)');

await p.reload({ waitUntil: 'load' }); await sleep(5000);
expect(posts === 1 && pings === 1, `buka lagi tanpa perubahan: hanya ping (post ${posts}, ping ${pings})`);

await p.evaluate(() => mutate('uji 1', () => { S.lab = S.lab + ' a' }));
await sleep(2000);
expect(posts === 1, `perubahan: belum dikirim sebelum jeda (post ${posts})`);
await p.evaluate(() => mutate('uji 2', () => { S.lab = S.lab + ' b' }));
await sleep(7000);
expect(posts === 2, `perubahan beruntun: satu kiriman sesudah jeda 5 dtk (post ${posts})`);
expect(await p.evaluate(() => localStorage.getItem('cryopeta.gsync.dirty')) === null, 'tanda perubahan dihapus sesudah sinkron');

await p.evaluate(() => mutate('uji 3', () => { S.lab = S.lab + ' c' }));
await p.evaluate(() => cryoLife(0)); await sleep(2500);
expect(posts === 3, `tutup aplikasi: perubahan langsung dikirim (post ${posts})`);
const pb = pings;
await p.evaluate(() => cryoLife(1)); await sleep(1500);
expect(pings === pb && posts === 3, 'kembali < 1 menit: tidak cek lagi');

ver += 5; // perangkat lain menyinkron
const p0 = posts, g0 = pings;
await sleep(75000);
expect(pings > g0 && posts === p0 + 1, `berkala 1 menit: ping lalu tarik data server yang berubah (ping +${pings - g0}, post +${posts - p0})`);
const g1 = pings, p1 = posts;
await sleep(65000);
expect(posts === p1 && pings === g1 + 1, `berkala tanpa perubahan: hanya ping (ping +${pings - g1}, post +${posts - p1})`);

await p.evaluate(() => { SETTAB = 'sync'; showSet(); });
await sleep(800);
const vals = await p.evaluate(() => ['deb', 'per', 'upd'].map(k => { const e = document.querySelector(`#set [data-auto="${k}"]`); return e && !e.closest('[hidden]') ? e.value : null }));
expect(vals[0] === '5' && vals[1] === '1' && vals[2] === '24', 'Pengaturan › Sinkron menampilkan tiga angka: ' + vals.join(','));
expect(await p.evaluate(() => !!document.querySelector('#set [data-s="updNow"]')), 'tombol Cek pembaruan sekarang ada');
expect(await p.evaluate(() => !!document.querySelector('#set [data-s="gsyncNow"]')), 'tombol Sinkron sekarang ada');
const stat = await p.evaluate(() => (document.getElementById('gs-stat') || {}).textContent || '');
expect(/Sinkron terakhir/.test(stat), 'status: ' + stat);
await p.fill('#set [data-auto="upd"]', '12'); await p.dispatchEvent('#set [data-auto="upd"]', 'change');
await p.fill('#set [data-auto="per"]', '999'); await p.dispatchEvent('#set [data-auto="per"]', 'change');
await sleep(300);
expect(await p.evaluate(() => window.__updH.includes(12) && localStorage.getItem('cryopeta.auto.upd') === '12'), 'ubah jam cek pembaruan: tersimpan dan dikirim ke Android');
expect(await p.evaluate(() => localStorage.getItem('cryopeta.auto.per') === '240' && document.querySelector('#set [data-auto="per"]').value === '240'), 'batas atas sinkron berkala 240 menit');
await p.screenshot({ path: 'uji/set-sinkron.png', fullPage: false });
await p.evaluate(() => { const e = document.querySelector('#set [data-auto="per"]'); e.scrollIntoView({ block: 'center' }); });
await p.screenshot({ path: 'uji/set-sinkron-2.png' });
await browser.close();
console.log(fails.length ? `${fails.length} gagal` : 'semua lulus');
process.exit(fails.length ? 1 : 0);
