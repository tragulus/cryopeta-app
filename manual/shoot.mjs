// CryoPeta manual: ambil screenshot aplikasi (data contoh palsu) lalu cetak manual ke PDF.
//   node manual/shoot.mjs <url-aplikasi> <folder-manual>
// contoh: python3 -m http.server 8080 & node manual/shoot.mjs http://localhost:8080/ manual
// Butuh paket npm "playwright" dan Chromium-nya (npx playwright install --with-deps chromium).
// Hanya data contoh bawaan aplikasi (pemilik Andi, Rina, Dimas, Sari, Yusuf) yang dipakai. Jangan pakai data lab asli.
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';

const APP = process.argv[2] || 'http://localhost:8080/';
const DIR = path.resolve(process.argv[3] || 'manual');
const IMG = path.join(DIR, 'img');
fs.mkdirSync(IMG, { recursive: true });
const log = [], fails = [];
const say = m => { console.log(m); log.push(m); };

const browser = await chromium.launch({
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
    '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'],
});

async function ctxPage({ phone = true, theme = 'light', android = false } = {}) {
  const ctx = await browser.newContext(phone
    ? { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, serviceWorkers: 'block', locale: 'id-ID', timezoneId: 'Asia/Jakarta' }
    : { viewport: { width: 1366, height: 800 }, deviceScaleFactor: 1, serviceWorkers: 'block', locale: 'id-ID', timezoneId: 'Asia/Jakarta' });
  await ctx.grantPermissions(['camera'], { origin: new URL(APP).origin });
  const p = await ctx.newPage();
  p.on('pageerror', e => { const m = 'pageerror: ' + e.message; say(m); fails.push(m); });
  p.on('console', m => { if (m.type() === 'error' && !/favicon|ERR_FILE_NOT_FOUND|404/.test(m.text())) say('console error: ' + m.text()); });
  await p.addInitScript(([theme, android]) => {
    if (sessionStorage.getItem('shoot.init')) return;
    sessionStorage.setItem('shoot.init', '1');
    localStorage.clear();
    localStorage.setItem('cryopeta.lang', 'id');
    localStorage.setItem('cryopeta.user', 'Rina');
    localStorage.setItem('cryopeta.theme', theme);
    localStorage.setItem('cryopeta.lastBackup', String(Date.now() - 2 * 864e5));
    if (android) window.CryoAndroid = { version: () => '0.22.0', checkUpdate: () => {}, saveFile: () => 'Tersimpan', shareFile: () => true, print: () => {} };
  }, [theme, android]);
  await p.goto(APP, { waitUntil: 'load' });
  await p.waitForTimeout(2200);
  return { ctx, p };
}

const wait = (p, ms = 900) => p.waitForTimeout(ms);
async function shot(p, name, opt = {}) {
  try {
    if (opt.top) await p.evaluate(() => { window.scrollTo(0, 0); document.querySelectorAll('*').forEach(e => { if (e.scrollTop) e.scrollTop = 0; }); });
    if (opt.at) { await p.evaluate(([sel, block]) => { const e = document.querySelector(sel); if (e) e.scrollIntoView({ block }); }, [opt.at, opt.block || 'start']); }
    await wait(p, opt.wait ?? 700);
    const file = path.join(IMG, name + '.jpg');
    if (opt.el) await p.locator(opt.el).first().screenshot({ path: file, type: 'jpeg', quality: 84 });
    else await p.screenshot({ path: file, type: 'jpeg', quality: 84, fullPage: !!opt.full });
    say('ok  ' + name);
  } catch (e) { const m = `GAGAL ${name}: ${e.message.split('\n')[0]}`; say(m); fails.push(m); }
}
async function step(name, fn) {
  try { await fn(); } catch (e) { const m = `GAGAL langkah ${name}: ${e.message.split('\n')[0]}`; say(m); fails.push(m); }
}
const lab = (p, js, arg) => p.evaluate(js, arg);
const click = async (p, sel) => { await p.locator(sel).filter({ visible: true }).first().click(); await wait(p, 600); };
const clickText = async (p, t) => { await p.getByText(t, { exact: true }).filter({ visible: true }).first().click(); await wait(p, 600); };

// kotak contoh: kotak gliserol pertama di freezer pertama; posisi terisi dan kosong
const pickBox = p => lab(p, () => {
  const S = __lab.S, u = S.units[0], b = u.racks[0].boxes[0];
  const ks = Object.keys(b.s); const names = []; for (let r = 0; r < b.rows; r++) for (let c = 0; c < b.cols; c++) names.push(String.fromCharCode(65 + r) + (c + 1));
  return { unit: u.id, box: b.id, full: ks[2] || ks[0], empty: names.find(n => !b.s[n]) || names[names.length - 1] };
});
const closeAll = p => lab(p, () => { const L = __lab; for (const f of ['closeHome', 'closeFind', 'closePrep', 'closeSet', 'closeDoc', 'closeWz']) try { L[f]() } catch (e) {} try { L.closeScan() } catch (e) {} });

// ---------- HP, tema terang ----------
{
  const { ctx, p } = await ctxPage();
  await shot(p, '01-pengenalan');
  await step('lewati', () => clickText(p, 'Lewati'));
  await shot(p, '02-mulai');
  await step('data contoh', () => clickText(p, 'Coba dengan data contoh'));
  await wait(p, 2500);
  await shot(p, '03-lab-3d', { wait: 1500 });
  await step('laci', () => lab(p, () => __lab.openDrawer()));
  await shot(p, '03b-laci', { wait: 900 });
  await step('tutup laci', () => lab(p, () => __lab.closeDrawer()));
  await step('panel lab', async () => { await p.evaluate(() => { const c = document.querySelector('#panel'); if (c) c.scrollIntoView(); }); });
  await shot(p, '04-lab-panel', { at: '#panel' });
  await step('pilih lab', () => lab(p, () => __lab.showLaunch()));
  await shot(p, '05-pilih-lab');
  await step('tutup pilih lab', () => closeAll(p));

  const B = await pickBox(p);
  say('kotak contoh: ' + JSON.stringify(B));
  await step('unit', () => lab(p, id => __lab.openUnit(id), B.unit));
  await shot(p, '06-unit', { wait: 1500, top: true });
  await shot(p, '07-unit-panel', { at: '#panel' });
  await step('kotak', () => lab(p, id => __lab.openBox(id), B.box));
  await shot(p, '08-kotak', { wait: 1500, top: true });
  await shot(p, '09-kotak-panel', { at: '#panel' });
  await step('sampel', () => lab(p, pos => __lab.selectCell(pos), B.full));
  await shot(p, '10-sampel', { at: '#panel .card' });
  await step('ubah', async () => { await click(p, '[data-act=edit]'); });
  await shot(p, '11-sampel-ubah', { at: '#panel form' });
  await step('posisi kosong', () => lab(p, ([id, pos]) => { __lab.openBox(id); __lab.selectCell(pos); }, [B.box, B.empty]));
  await shot(p, '12-sampel-baru', { at: '#panel form' });
  await step('label sampel', async () => { await lab(p, ([id, pos]) => { __lab.openBox(id); __lab.selectCell(pos); }, [B.box, B.full]); await click(p, '[data-act=label]'); });
  await shot(p, '13-label-sampel', { at: '.card.lbl' });
  await step('label QR kotak', async () => { await lab(p, id => __lab.openBox(id), B.box); await click(p, '[data-act=labelKotak]'); });
  await shot(p, '14-label-qr-kotak', { at: '.card.lbl' });

  await step('cari', async () => { await lab(p, () => __lab.openFind()); await p.locator('#find .fq').fill('Serum'); await p.locator('#find .fq').dispatchEvent('input'); });
  await shot(p, '15-cari');
  await step('tutup cari', () => closeAll(p));
  await step('scan', () => lab(p, () => __lab.openScan()));
  await shot(p, '16-scan', { wait: 2000 });
  await step('tutup scan', () => closeAll(p));

  await step('siapkan', () => lab(p, () => __lab.openPrep()));
  await shot(p, '17-siapkan');
  await step('siapkan 2', async () => { await p.locator('#prep [data-p][data-v]').filter({ visible: true }).first().click(); await wait(p, 600); });
  await shot(p, '18-siapkan-2');
  await step('tutup siapkan', () => closeAll(p));

  await step('wizard', () => lab(p, () => __lab.openWz()));
  await shot(p, '19-tambah-unit');
  await step('wizard 2', async () => { await p.locator('#wz [data-w=cat]').filter({ visible: true }).first().click(); await wait(p, 700); });
  await shot(p, '20-tambah-unit-2');
  await step('tutup wizard', () => closeAll(p));

  for (const [k, n] of [['display', '21-set-tampilan'], ['user', '22-set-lab'], ['data', '23-set-data'], ['sync', '24-set-sinkron'], ['tools', '25-set-bantuan']]) {
    await step('set ' + k, () => lab(p, k => __lab.setTab(k), k));
    await shot(p, n, k === 'sync' ? { at: '#set .gsteps', block: 'center' } : { top: true });
  }
  await step('tutup set', () => closeAll(p));
  await step('panduan', () => lab(p, () => __lab.showDoc('man')));
  await shot(p, '26-panduan');
  await step('tentang', () => lab(p, () => __lab.showDoc('about')));
  await shot(p, '27-tentang');
  await step('tutup doc', () => closeAll(p));

  // cetak: halaman A4 yang dibuat aplikasi (window.print dimatikan)
  await step('cetak QR', async () => {
    await p.evaluate(() => { window.print = () => {}; });
    await p.setViewportSize({ width: 794, height: 1123 });
    await p.emulateMedia({ media: 'print' });
    await lab(p, id => __lab.printQrSheet(id), B.unit);
    await wait(p, 600);
  });
  await shot(p, '28-cetak-qr-kotak');
  await step('cetak peta', async () => { await lab(p, id => __lab.printBox(id), B.box); await wait(p, 600); });
  await shot(p, '29-cetak-peta-kotak', { full: true });
  await ctx.close();
}

// ---------- HP, tema gelap, tampilan aplikasi Android ----------
{
  const { ctx, p } = await ctxPage({ theme: 'dark', android: true });
  await step('gelap lewati', () => clickText(p, 'Lewati'));
  await step('gelap contoh', () => clickText(p, 'Coba dengan data contoh'));
  await wait(p, 2500);
  await shot(p, '30-gelap-lab', { wait: 1500 });
  await step('android panduan', () => lab(p, () => __lab.showDoc('man')));
  await shot(p, '31-android-panduan');
  await ctx.close();
}

// ---------- Laptop ----------
{
  const { ctx, p } = await ctxPage({ phone: false });
  await step('laptop lewati', () => clickText(p, 'Lewati'));
  await step('laptop contoh', () => clickText(p, 'Coba dengan data contoh'));
  await wait(p, 2500);
  await shot(p, '32-laptop-beranda', { wait: 1500 });
  const B = await pickBox(p);
  await step('laptop kotak', () => lab(p, ([id, pos]) => { __lab.closeHome(); __lab.openBox(id); __lab.selectCell(pos); }, [B.box, B.full]));
  await shot(p, '33-laptop-kotak', { wait: 1500 });
  await ctx.close();
}

// ---------- PDF ----------
await step('pdf', async () => {
  const ctx = await browser.newContext();
  const p = await ctx.newPage();
  await p.goto('file://' + path.join(DIR, 'index.html'), { waitUntil: 'load' });
  await p.waitForTimeout(800);
  const missing = await p.evaluate(() => [...document.images].filter(i => !i.complete || !i.naturalWidth).map(i => i.getAttribute('src')));
  if (missing.length) say('gambar tidak ada di manual: ' + missing.join(', '));
  await p.pdf({
    path: path.join(DIR, 'CryoPeta-Manual.pdf'), format: 'A4', printBackground: true,
    margin: { top: '16mm', bottom: '18mm', left: '16mm', right: '16mm' }, displayHeaderFooter: true,
    headerTemplate: '<div></div>',
    footerTemplate: '<div style="font:8px Arial;color:#667;width:100%;padding:0 16mm;display:flex;justify-content:space-between"><span>Manual CryoPeta</span><span><span class="pageNumber"></span> / <span class="totalPages"></span></span></div>',
  });
  say('ok  CryoPeta-Manual.pdf ' + Math.round(fs.statSync(path.join(DIR, 'CryoPeta-Manual.pdf')).size / 1024) + ' KB');
  await ctx.close();
});

await browser.close();
fs.writeFileSync(path.join(DIR, 'shoot-log.txt'), log.join('\n') + '\n');
say(`selesai: ${fails.length} masalah`);
process.exit(fails.length ? 1 : 0);
