// Screenshot layar CryoPeta Flutter (build web) untuk dicek di CI.
import { chromium } from 'playwright';
import fs from 'node:fs';

const base = process.argv[2], out = process.argv[3];
fs.mkdirSync(out, { recursive: true });
const shots = [
  ['01-intro', 'lang=id'],
  ['02-home', 'demo=1'],
  ['03-home-dark', 'demo=1&theme=dark'],
  ['04-home-en', 'demo=1&lang=en'],
  ['05-cari', 'demo=1&tab=1'],
  ['06-sampel', 'demo=1&tab=2'],
  ['07-set-tampilan', 'demo=1&tab=3&set=0'],
  ['08-set-lab', 'demo=1&tab=3&set=1'],
  ['09-set-lab-dark', 'demo=1&tab=3&set=1&theme=dark'],
  ['10-set-data', 'demo=1&tab=3&set=2'],
  ['11-set-sinkron', 'demo=1&tab=3&set=3'],
  ['12-set-bantuan', 'demo=1&tab=3&set=4'],
  ['13-set-en', 'demo=1&tab=3&set=1&lang=en'],
  ['14-siapkan', 'demo=1&shot=prep'],
  ['15-siapkan-dark', 'demo=1&shot=prep&theme=dark'],
  ['16-tambah', 'demo=1&shot=quick'],
  ['17-kotak', 'demo=1&shot=box'],
  ['18-kotak-dark', 'demo=1&shot=box&theme=dark'],
  ['19-sampel-detail', 'demo=1&shot=sample'],
  ['20-unit', 'demo=1&shot=unit'],
  ['21-unit-form', 'demo=1&shot=unitform'],
  ['22-label', 'demo=1&shot=label'],
  ['23-riwayat', 'demo=1&shot=history'],
  ['24-jenis', 'demo=1&shot=types'],
];
const browser = await chromium.launch();
let fail = 0;
for (const [name, q] of shots) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
  const page = await ctx.newPage();
  const logs = [];
  page.on('console', (m) => { if (m.type() === 'error') logs.push(m.text()); });
  page.on('pageerror', (e) => logs.push(String(e)));
  try {
    await page.goto(`${base}?${q}`, { waitUntil: 'load', timeout: 60000 });
    await page.waitForSelector('flutter-view, flt-glass-pane', { timeout: 60000 });
    await page.waitForTimeout(5000);
    await page.screenshot({ path: `${out}/${name}.png` });
    console.log('ok', name);
  } catch (e) {
    fail++;
    console.log('GAGAL', name, String(e));
  }
  if (logs.length) fs.writeFileSync(`${out}/${name}.log`, logs.join('\n'));
  await ctx.close();
}
await browser.close();
if (fail) process.exitCode = 1;
