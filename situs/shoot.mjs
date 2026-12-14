// CryoPeta situs: ambil screenshot aplikasi (data contoh palsu) untuk halaman situs, lalu susun gambar bagikan og.jpg.
//   node situs/shoot.mjs <url-aplikasi> <folder-situs>
// contoh: python3 -m http.server 8080 & node situs/shoot.mjs http://localhost:8080/ situs
// Butuh paket npm "playwright" dan Chromium-nya (npx playwright install --with-deps chromium).
// Cara kerjanya sama dengan manual/shoot.mjs (helper yang sama, kait __lab, tombol "Coba dengan data contoh").
// Hanya data contoh bawaan aplikasi (pemilik Andi, Rina, Dimas, Sari, Yusuf) yang dipakai. Jangan pakai data lab asli.
//
// Hasil di <folder-situs>/img/:
//   HP 390x844 @2x (780x1688), ID dan EN (akhiran -en):
//     hero-3d, unit, kotak, siapkan, qr, label, cari, data, sinkron, gelap
//   Laptop 1440x900: laptop, laptop-en
//   Gambar bagikan 1200x630: og
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';

const APP = process.argv[2] || 'http://localhost:8080/';
const DIR = path.resolve(process.argv[3] || 'situs');
const IMG = path.join(DIR, 'img');
fs.mkdirSync(IMG, { recursive: true });
const log = [], fails = [];
const say = m => { console.log(m); log.push(m); };

// Teks tombol yang diklik, per bahasa (sesuai kamus EN di src/app.html).
const TXT = {
  id: { skip: 'Lewati', demo: 'Coba dengan data contoh' },
  en: { skip: 'Skip', demo: 'Try with sample data' },
};
const QUALITY = 80;

const browser = await chromium.launch({
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
    '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'],
});

async function ctxPage({ phone = true, theme = 'light', lang = 'id' } = {}) {
  const loc = lang === 'en' ? 'en-US' : 'id-ID';
  const ctx = await browser.newContext(phone
    ? { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, serviceWorkers: 'block', locale: loc, timezoneId: 'Asia/Jakarta' }
    : { viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1, serviceWorkers: 'block', locale: loc, timezoneId: 'Asia/Jakarta' });
  await ctx.grantPermissions(['camera'], { origin: new URL(APP).origin });
  const p = await ctx.newPage();
  p.on('pageerror', e => { const m = 'pageerror: ' + e.message; say(m); fails.push(m); });
  p.on('console', m => { if (m.type() === 'error' && !/favicon|ERR_FILE_NOT_FOUND|404/.test(m.text())) say('console error: ' + m.text()); });
  await p.addInitScript(([theme, lang]) => {
    if (sessionStorage.getItem('shoot.init')) return;
    sessionStorage.setItem('shoot.init', '1');
    localStorage.clear();
    localStorage.setItem('cryopeta.lang', lang);
    localStorage.setItem('cryopeta.user', 'Rina');
    localStorage.setItem('cryopeta.theme', theme);
    localStorage.setItem('cryopeta.lastBackup', String(Date.now() - 2 * 864e5));
  }, [theme, lang]);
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
    await p.screenshot({ path: file, type: 'jpeg', quality: QUALITY });
    say('ok  ' + name);
  } catch (e) { const m = `GAGAL ${name}: ${e.message.split('\n')[0]}`; say(m); fails.push(m); }
}
async function step(name, fn) {
  try { await fn(); } catch (e) { const m = `GAGAL langkah ${name}: ${e.message.split('\n')[0]}`; say(m); fails.push(m); }
}
const lab = (p, js, arg) => p.evaluate(js, arg);
const click = async (p, sel) => { await p.locator(sel).filter({ visible: true }).first().click(); await wait(p, 600); };
const clickText = async (p, t) => { await p.getByText(t, { exact: true }).filter({ visible: true }).first().click(); await wait(p, 600); };

// kotak contoh: kotak pertama di freezer pertama; posisi terisi dan kosong
const pickBox = p => lab(p, () => {
  const S = __lab.S, u = S.units[0], b = u.racks[0].boxes[0];
  const ks = Object.keys(b.s); const names = []; for (let r = 0; r < b.rows; r++) for (let c = 0; c < b.cols; c++) names.push(String.fromCharCode(65 + r) + (c + 1));
  return { unit: u.id, box: b.id, full: ks[2] || ks[0], empty: names.find(n => !b.s[n]) || names[names.length - 1] };
});
const closeAll = p => lab(p, () => { const L = __lab; for (const f of ['closeHome', 'closeFind', 'closePrep', 'closeSet', 'closeDoc', 'closeWz']) try { L[f]() } catch (e) {} try { L.closeScan() } catch (e) {} });

async function mulai(p, lang) {
  await step(lang + ' lewati', () => clickText(p, TXT[lang].skip));
  await step(lang + ' data contoh', () => clickText(p, TXT[lang].demo));
  await wait(p, 2500);
}

for (const lang of ['id', 'en']) {
  const sfx = lang === 'en' ? '-en' : '';

  // ---------- HP, tema terang ----------
  {
    const { ctx, p } = await ctxPage({ lang });
    await mulai(p, lang);
    await shot(p, 'hero-3d' + sfx, { wait: 1500 });
    await step('laci', () => lab(p, () => __lab.openDrawer()));
    await shot(p, 'laci' + sfx, { wait: 900 });
    await step('tutup laci', () => lab(p, () => __lab.closeDrawer()));
    const B = await pickBox(p);
    say(lang + ' kotak contoh: ' + JSON.stringify(B));

    await step('unit', () => lab(p, id => __lab.openUnit(id), B.unit));
    await shot(p, 'unit' + sfx, { wait: 1500, top: true });

    await step('kotak', () => lab(p, ([id, pos]) => { __lab.openBox(id); __lab.selectCell(pos); }, [B.box, B.full]));
    await shot(p, 'kotak' + sfx, { wait: 1500, top: true });

    await step('label sampel', async () => { await lab(p, ([id, pos]) => { __lab.openBox(id); __lab.selectCell(pos); }, [B.box, B.full]); await click(p, '[data-act=label]'); });
    await shot(p, 'label' + sfx, { at: '.card.lbl' });

    await step('label QR kotak', async () => { await lab(p, id => __lab.openBox(id), B.box); await click(p, '[data-act=labelKotak]'); });
    await shot(p, 'qr' + sfx, { at: '.card.lbl' });

    await step('tutup', () => closeAll(p));
    await step('siapkan', () => lab(p, () => __lab.openPrep()));
    await shot(p, 'siapkan' + sfx);
    await step('tutup siapkan', () => closeAll(p));

    await step('cari', async () => { await lab(p, () => __lab.openFind()); await p.locator('#find .fq').fill('Serum'); await p.locator('#find .fq').dispatchEvent('input'); });
    await shot(p, 'cari' + sfx);
    await step('tutup cari', () => closeAll(p));

    await step('set data', () => lab(p, () => __lab.setTab('data')));
    await shot(p, 'data' + sfx, { top: true });
    await step('set sinkron', () => lab(p, () => __lab.setTab('sync')));
    await shot(p, 'sinkron' + sfx, { at: '#set .gsteps', block: 'center' });
    await step('tutup set', () => closeAll(p));
    await ctx.close();
  }

  // ---------- HP, tema gelap ----------
  {
    const { ctx, p } = await ctxPage({ theme: 'dark', lang });
    await mulai(p, lang);
    await shot(p, 'gelap' + sfx, { wait: 1500 });
    await ctx.close();
  }

  // ---------- Laptop ----------
  {
    const { ctx, p } = await ctxPage({ phone: false, lang });
    await mulai(p, lang);
    const B = await pickBox(p);
    await step('laptop kotak', () => lab(p, ([id, pos]) => { __lab.closeHome(); __lab.openBox(id); __lab.selectCell(pos); }, [B.box, B.full]));
    await shot(p, 'laptop' + sfx, { wait: 1500 });
    await ctx.close();
  }
}

// ---------- Gambar bagikan og.jpg (1200x630): judul + screenshot HP ----------
await step('og', async () => {
  const dataUrl = f => fs.existsSync(f) ? 'data:image/' + (f.endsWith('.png') ? 'png' : 'jpeg') + ';base64,' + fs.readFileSync(f).toString('base64') : '';
  const hero = dataUrl(path.join(IMG, 'hero-3d.jpg'));
  const icon = dataUrl(path.join(DIR, '..', 'icon-192.png')) || dataUrl(path.join(DIR, '..', 'pwa', 'icon-192.png'));
  if (!hero) throw new Error('img/hero-3d.jpg belum ada');
  const html = `<!DOCTYPE html><html><head><meta charset="utf-8"><style>
    *{box-sizing:border-box}html,body{margin:0;width:1200px;height:630px;overflow:hidden}
    body{font-family:system-ui,"Segoe UI",Roboto,"DejaVu Sans",Arial,sans-serif;color:#fff;
      background:radial-gradient(110% 100% at 88% 110%,#1b7a94 0%,#13416b 32%,#0b1b33 64%,#071226 100%);position:relative}
    .grid{position:absolute;inset:0;background-image:linear-gradient(rgba(103,232,249,.07) 1px,transparent 1px),linear-gradient(90deg,rgba(103,232,249,.07) 1px,transparent 1px);background-size:30px 30px}
    .txt{position:absolute;left:80px;top:0;bottom:0;width:640px;display:flex;flex-direction:column;justify-content:center}
    .brand{display:flex;align-items:center;gap:18px;margin-bottom:26px}
    .brand img{width:72px;height:72px;border-radius:18px}
    .brand b{font-size:58px;font-weight:800;letter-spacing:-1px}
    h1{font-size:46px;line-height:1.12;margin:0 0 22px;font-weight:800;letter-spacing:-.5px}
    h1 em{font-style:normal;color:#67e8f9}
    p{font-size:24px;line-height:1.45;margin:0;color:rgba(255,255,255,.82)}
    .tag{margin-top:30px;font-size:19px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:#67e8f9}
    .hp{position:absolute;right:96px;top:46px;width:290px;height:628px;border-radius:44px;padding:11px;background:#020812;
      box-shadow:0 40px 80px -20px rgba(0,0,0,.75),inset 0 0 0 2px rgba(255,255,255,.1)}
    .hp img{display:block;width:100%;height:100%;object-fit:cover;object-position:top;border-radius:34px}
  </style></head><body><div class="grid"></div>
  <div class="txt">
    <div class="brand">${icon ? `<img src="${icon}" alt="">` : ''}<b>CryoPeta</b></div>
    <h1>Peta penyimpanan dingin <em>lab Anda</em></h1>
    <p>Freezer, rak, kotak, sampai posisi tabung. QR per kotak, label, Excel, dan sinkron Google Sheet.</p>
    <div class="tag">Android · iPhone · Laptop</div>
  </div>
  <div class="hp"><img src="${hero}" alt=""></div>
  </body></html>`;
  const ctx = await browser.newContext({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 });
  const p = await ctx.newPage();
  await p.setContent(html, { waitUntil: 'load' });
  await p.waitForTimeout(300);
  await p.screenshot({ path: path.join(IMG, 'og.jpg'), type: 'jpeg', quality: 86 });
  say('ok  og');
  await ctx.close();
});

// ---------- Periksa: semua gambar yang dipakai index.html ada ----------
await step('periksa situs', async () => {
  const html = fs.readFileSync(path.join(DIR, 'index.html'), 'utf8');
  const names = [...html.matchAll(/data-shot="([^"]+)"/g)].map(m => m[1]);
  const missing = [];
  for (const n of names) for (const f of [n + '.jpg', n + '-en.jpg']) if (!fs.existsSync(path.join(IMG, f))) missing.push(f);
  if (!fs.existsSync(path.join(IMG, 'og.jpg'))) missing.push('og.jpg');
  if (missing.length) throw new Error('gambar belum ada: ' + missing.join(', '));
  say('ok  semua gambar situs ada (' + names.length + ' x 2 bahasa + og)');
});

// ---------- Pratinjau halaman situs (untuk diperiksa, tidak dipakai situs) ----------
await step('pratinjau situs', async () => {
  const PV = path.join(DIR, 'pratinjau'); fs.rmSync(PV, { recursive: true, force: true }); fs.mkdirSync(PV, { recursive: true });
  for (const [nm, vp, dsf] of [['hp', { width: 390, height: 844 }, 2], ['laptop', { width: 1280, height: 800 }, 1]]) {
    for (const q of ['', '?lang=en']) {
      const ctx = await browser.newContext({ viewport: vp, deviceScaleFactor: dsf });
      const p = await ctx.newPage();
      await p.goto(new URL('situs/' + q, APP).href, { waitUntil: 'networkidle' });
      await p.evaluate(async () => {
        document.querySelectorAll('.muncul').forEach(e => e.classList.add('tampak'));
        document.querySelectorAll('img[loading=lazy]').forEach(i => { i.loading = 'eager'; });
        const h = document.querySelector('header.top'); if (h) h.style.position = 'relative';
        const st = document.createElement('style'); st.textContent = '*{transition:none!important;animation:none!important}'; document.head.appendChild(st);
        await Promise.all([...document.images].map(i => i.complete ? 0 : new Promise(r => { i.onload = i.onerror = r; })));
      });
      await p.waitForTimeout(800);
      const H = await p.evaluate(() => document.documentElement.scrollHeight);
      let k = 0;
      for (let y = 0; y < H && k < 30; y += vp.height, k++) {
        await p.evaluate(yy => window.scrollTo(0, yy), y);
        await p.waitForTimeout(250);
        await p.screenshot({ path: path.join(PV, nm + (q ? '-en' : '') + '-' + String(k + 1).padStart(2, '0') + '.jpg'), type: 'jpeg', quality: 70 });
      }
      say('ok  pratinjau ' + nm + (q ? '-en' : ''));
      await ctx.close();
    }
  }
});

await browser.close();
fs.writeFileSync(path.join(DIR, 'shoot-log.txt'), log.join('\n') + '\n');
say(`selesai: ${fails.length} masalah`);
process.exit(fails.length ? 1 : 0);
