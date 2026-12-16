// Uji gulir di HP (sentuh): node uji/gulir.mjs <url> ; hasil ke stdout dan uji/gulir-log.txt
import { chromium } from 'playwright';
import fs from 'node:fs';
const APP = process.argv[2] || 'http://localhost:8080/';
const out = []; const say = m => { console.log(m); out.push(m); };
const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, serviceWorkers: 'block', locale: 'en-US' });
const p = await ctx.newPage();
p.on('pageerror', e => say('pageerror: ' + e.message));
await p.addInitScript(() => {
  if (sessionStorage.getItem('u.init')) return; sessionStorage.setItem('u.init', '1');
  localStorage.clear(); localStorage.setItem('cryopeta.lang', 'en'); localStorage.setItem('cryopeta.user', 'Rina'); localStorage.setItem('cryopeta.theme', 'dark');
  window.CryoAndroid = { version: () => '0.24.3', checkUpdate: () => {}, saveFile: () => 'ok', shareFile: () => true, print: () => {} };
});
const cdp = await ctx.newCDPSession(p);
const W = (ms = 800) => p.waitForTimeout(ms);
async function drag(x, y) {
  x = Math.round(x); y = Math.round(y);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
  for (let i = 1; i <= 12; i++) { await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x, y: y - i * 25 }] }); await p.waitForTimeout(16); }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await p.waitForTimeout(700);
}
// kontrol: halaman biasa harus bisa diusap
{ const q = await ctx.newPage(); const c2 = await ctx.newCDPSession(q);
  await q.setContent('<meta name=viewport content="width=device-width"><div style="height:3000px;background:linear-gradient(red,blue)">x</div>');
  const sw = async (cd) => { await cd.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 200, y: 500 }] }); for (let i = 1; i <= 12; i++) { await cd.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: 200, y: 500 - i * 25 }] }); await q.waitForTimeout(16); } await cd.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await q.waitForTimeout(700); };
  await sw(c2); say('KONTROL touch drag scrollY=' + await q.evaluate(() => scrollY));
  await q.evaluate(() => scrollTo(0, 0)); await c2.send('Input.synthesizeScrollGesture', { x: 200, y: 500, yDistance: -300, gestureSourceType: 'touch' }); await q.waitForTimeout(500);
  say('KONTROL synth scrollY=' + await q.evaluate(() => scrollY)); await q.close(); }
await p.goto(APP, { waitUntil: 'load' }); await W(2500);
const tapText = async t => { await p.getByText(t, { exact: true }).filter({ visible: true }).first().click(); await W(900); };
try { await tapText('Skip'); } catch (e) { try { await tapText('Lewati'); } catch (e2) { say('no skip') } }
try { await tapText('Try with sample data'); } catch (e) { try { await tapText('Coba dengan data contoh'); } catch (e2) { say('no sample btn') } }
await W(2500);

async function probe(name, sel) {
  await p.evaluate(() => window.scrollTo(0, 0)); await W(300);
  const info = await p.evaluate(sel => {
    const se = document.scrollingElement, b = document.body, h = document.documentElement;
    let x = innerWidth / 2, y = innerHeight * 0.45;
    if (sel) { const e = document.querySelector(sel); if (e && e.getClientRects().length) { const r = e.getBoundingClientRect(); x = r.left + r.width / 2; y = Math.min(innerHeight * 0.7, Math.max(120, r.top + r.height / 2)); } }
    const hit = document.elementFromPoint(x, y); const chain = []; let n = hit;
    while (n && n.nodeType === 1) { const cs = getComputedStyle(n); if (cs.touchAction !== 'auto' || /hidden|auto|scroll/.test(cs.overflowY) && n !== b && n !== h) chain.push((n.id ? '#' + n.id : n.tagName.toLowerCase() + '.' + [...n.classList].join('.')) + ` ta=${cs.touchAction} oy=${cs.overflowY} h=${n.clientHeight}/${n.scrollHeight}`); n = n.parentElement; }
    const hit0 = hit ? (hit.id ? '#' + hit.id : hit.tagName.toLowerCase() + '.' + [...hit.classList].join('.')) : 'null';
    return { x, y, sh: se.scrollHeight, ih: innerHeight, cls: b.className, bo: getComputedStyle(b).overflowY, ho: getComputedStyle(h).overflowY, bh: getComputedStyle(b).height, hit: hit0, chain };
  }, sel);
  const before = await p.evaluate(() => scrollY);
  await drag(info.x, info.y);
  const after = await p.evaluate(() => scrollY);
  const prog = await p.evaluate(() => { window.scrollTo(0, 200); const y = scrollY; window.scrollTo(0, 0); return y; });
  await p.mouse.move(info.x, info.y); await p.mouse.wheel(0, 300); await W(600);
  const wheel = await p.evaluate(() => scrollY); await p.evaluate(() => window.scrollTo(0, 0));
  info.chain.unshift(`prog=${prog} wheel=${wheel}`);
  // ada scroller dalam yang bergerak?
  const inner = await p.evaluate(() => [...document.querySelectorAll('*')].filter(e => e.scrollTop > 0).map(e => (e.id || e.className) + ':' + e.scrollTop).slice(0, 4).join(' '));
  say(`${after > before || inner ? 'OK   ' : 'BEKU '} ${name}: scrollY ${before}->${after} inner[${inner}] | dok ${info.sh}/${info.ih} body.oy=${info.bo} html.oy=${info.ho} body.h=${info.bh} | kelas="${info.cls}" | sentuh ${info.hit} @${Math.round(info.y)} | ${info.chain.join(' < ')}`);
  await p.evaluate(() => { window.scrollTo(0, 0); document.querySelectorAll('*').forEach(e => { if (e.scrollTop) e.scrollTop = 0 }) });
}
const L = (fn, a) => p.evaluate(fn, a);
const B = await L(() => { const S = __lab.S, u = S.units[0], b = u.racks[0].boxes[0]; return { unit: u.id, box: b.id, pos: Object.keys(b.s)[0] } });
say('B=' + JSON.stringify(B));
await probe('lab (kartu)', '#cards');
await probe('lab panel', '#panel');
await L(id => __lab.openUnit(id), B.unit); await W(1500);
await probe('unit (3D)', '#stage'); await probe('unit panel', '#panel');
await L(id => __lab.openBox(id), B.box); await W(1500);
await probe('kotak: usap di peta', '#bmap .bm'); await probe('kotak: usap di panel', '#panel');
await L(pos => __lab.selectCell(pos), B.pos); await W(1200);
await probe('kotak+sel: usap di peta', '#bmap .bm');
// tap sungguhan pada sel kosong
try { const c = p.locator('#bmap .pc:not(.f)').first(); await c.tap(); await W(1200); await probe('kotak tap sel kosong: peta', '#bmap .bm'); } catch (e) { say('tap gagal ' + e.message.split('\n')[0]) }
// alur nyata: kembali ke lab, ketuk kartu unit, ketuk kotak di 3D, lalu usap peta
try {
  await p.locator('#tabs [data-tab=store]').first().tap(); await W(1500);
  await p.locator('#cards .ucard').first().tap(); await W(2500);
  await probe('unit lewat ketuk kartu: usap di 3D', '#stage');
  const xy = await L(id => __lab.boxXY(id), B.box); say('boxXY=' + JSON.stringify(xy));
  if (xy) { await p.touchscreen.tap(xy.x, xy.y); await W(2000); }
  say('view=' + await L(() => __lab.V.view));
  await probe('kotak lewat ketuk 3D: usap di peta', '#bmap .bm');
  await probe('kotak lewat ketuk 3D: usap di caption', '#bmap .bmcap');
} catch (e) { say('alur nyata gagal ' + e.message.split('\n')[0]) }
// unit 3D: usap samping memutar?
try {
  await L(id => __lab.openUnit(id), B.unit); await W(1500);
  const th = () => L(() => { const c = __lab.controls, o = c.object.position.clone().sub(c.target); return Math.atan2(o.x, o.z).toFixed(3) });
  const a = await th();
  const x = 120, y = 300; await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
  for (let i = 1; i <= 10; i++) { await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x + i * 15, y: y + i }] }); await p.waitForTimeout(16); }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await W(700);
  say(`PUTAR unit usap samping: azimut ${a} -> ${await th()} scrollY=${await L(() => scrollY)}`);
  await L(() => scrollTo(0, 0));
  await L(id => __lab.openBox(id), B.box); await W(1200);
  say('TINGGI kotak: stage=' + await L(() => document.getElementById('stage').clientHeight) + ' bm=' + await L(() => Math.round(document.querySelector('#bmap .bm').getBoundingClientRect().bottom)) + ' panel.top=' + await L(() => Math.round(document.getElementById('panel').getBoundingClientRect().top)) + ' vh=' + await L(() => innerHeight));
  await p.screenshot({ path: 'uji/kotak-390.jpg', type: 'jpeg', quality: 80 });
} catch (e) { say('putar gagal ' + e.message.split('\n')[0]) }
// laci lalu buka kotak
await L(() => __lab.openDrawer()); await W(900); await L(() => __lab.closeDrawer()); await W(700);
await L(id => __lab.openBox(id), B.box); await W(1200); await probe('kotak setelah laci', '#bmap .bm');
// tab cari, siapkan, pengaturan, kembali ke kotak
for (const [t, nm] of [['find', 'cari'], ['prep', 'siapkan'], ['set', 'pengaturan']]) {
  try { await p.locator(`#tabs [data-tab=${t}]`).first().tap(); await W(1200); await probe('halaman ' + nm, null); } catch (e) { say('tab ' + t + ' gagal ' + e.message.split('\n')[0]) }
  try { await L(() => { for (const f of ['closeFind', 'closePrep', 'closeSet', 'closeDoc']) try { __lab[f]() } catch (e) {} }); } catch (e) {}
  await W(500);
  try { await p.locator('#tabs [data-tab=store]').first().tap(); await W(1000); } catch (e) {}
  await L(id => __lab.openBox(id), B.box); await W(1200); await probe('kotak setelah ' + nm, '#bmap .bm');
}
// pilih lab lalu buka lab
try { await L(() => __lab.showLaunch()); await W(900); await probe('pilih lab', null); await p.locator('#home [data-h=open]').first().tap(); await W(1500); await probe('lab setelah pilih lab', '#cards'); await L(id => __lab.openBox(id), B.box); await W(1200); await probe('kotak setelah pilih lab', '#bmap .bm'); } catch (e) { say('launch gagal ' + e.message.split('\n')[0]) }
// Panduan
try { await L(() => __lab.showDoc && __lab.showDoc()); await W(900); await probe('panduan', null); } catch (e) {}
// tombol kembali fisik android
try { await L(id => __lab.openBox(id), B.box); await W(900); await L(() => window.__cryoBack && __cryoBack()); await W(1000); await probe('setelah tombol kembali', null); } catch (e) {}
fs.writeFileSync('uji/gulir-log.txt', out.join('\n') + '\n');
await browser.close();
