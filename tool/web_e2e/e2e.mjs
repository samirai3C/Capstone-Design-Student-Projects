// BorrowSafe web end-to-end test (Chrome via Playwright).
// Usage:
//   flutter build web --dart-define-from-file=env.json
//   (cd build/web && python3 -m http.server 8080) &
//   cd tool/web_e2e && npm install && node e2e.mjs
// Requires Google Chrome and local Supabase with demo data: run tool/reset_demo.sh first.
import { chromium } from 'playwright-core';

import fs from 'fs';
const OUT = new URL('./screenshots/', import.meta.url).pathname;
fs.mkdirSync(OUT, { recursive: true });
const URL_ = 'http://localhost:8080/';
const log = (...a) => console.log('•', ...a);

const browser = await chromium.launch({ channel: 'chrome', headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 860 } });
const errors = [];
page.on('pageerror', (e) => { errors.push(e.message); console.log('!! PAGEERROR at step', step); });
let step = 'start';
page.on('console', (m) => { if (m.type() === 'error') { errors.push(m.text()); console.log('!! CONSOLE ERROR after step:', step); } });

async function enableSemantics() {
  // Flutter web exposes its accessibility tree after this placeholder is clicked.
  const ph = page.locator('flt-semantics-placeholder');
  await ph.waitFor({ state: 'attached', timeout: 30000 });
  await ph.evaluate((el) => el.click());
  await page.waitForTimeout(800);
}
const text = (t) => page.getByText(t, { exact: false }).or(page.getByLabel(t, { exact: false })).filter({ visible: true }).first();
async function click(t) {
  await text(t).click();
  await page.waitForTimeout(900);
}
async function expectText(t, timeout = 10000) {
  await text(t).waitFor({ timeout });
  log('saw:', t); step = t;
}

await page.goto(URL_);
await enableSemantics();
await expectText('Borrow what you need');
await page.screenshot({ path: OUT + 'w1-login.png' });

// Type the credentials (demo chips are hidden unless ENABLE_DEMO_MODE=true).
// Each attempt re-enters both fields: on a freshly loaded page Flutter may
// still be attaching its text inputs, and early keystrokes can be lost.
async function typeInto(index, value) {
  const input = page.locator('input').nth(index);
  for (let attempt = 0; attempt < 5; attempt++) {
    await input.click();
    await page.keyboard.press('ControlOrMeta+a');
    await page.keyboard.press('Backspace');
    await input.fill(value);
    await page.waitForTimeout(150);
    if ((await input.inputValue()) === value) return; // verified
  }
  throw new Error(`Could not enter text into field ${index}`);
}
for (let i = 0; i < 6; i++) {
  await typeInto(0, 'seoyeon@borrowsafe.demo');
  await typeInto(1, 'BorrowSafe123!');
  await page.getByRole('button', { name: 'Log in' }).click();
  try { await expectText('Recently available', 8000); break; } catch (e) { if (i === 5) throw e; log('retrying login'); }
}
await page.screenshot({ path: OUT + 'w2-home-desktop.png' });

// Explore search
await page.getByLabel(/Explore/).first().click();
await page.waitForTimeout(800);
await page.locator('input').first().fill('camera');
await page.waitForTimeout(1500);
await expectText('1 item');

// Item details -> request
await click('Canon EOS 200D Camera');
await expectText('Request to Borrow');
await page.screenshot({ path: OUT + 'w3-item.png' });
await click('Request to Borrow');
await expectText('Choose your dates');

// Pick 3 free days after the seeded reservation (+3..+6): +8..+10 (may be next month)
const fmt = (d) => d.toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' });
const kstNow = new Date(Date.now() + 9 * 3600 * 1000);
const base = new Date(Date.UTC(kstNow.getUTCFullYear(), kstNow.getUTCMonth(), kstNow.getUTCDate(), 12));
const day = (n) => new Date(base.getTime() + n * 86400000);
const start = day(8), end = day(10);
if (start.getUTCMonth() !== base.getUTCMonth()) await page.getByRole('button', { name: /chevron_right|Next/ }).first().click().catch(() => {});
await text(fmt(start)).click();
await page.waitForTimeout(400);
await text(fmt(end)).click();
await page.waitForTimeout(800);
await expectText('₩35,000');
await page.screenshot({ path: OUT + 'w4-request.png', fullPage: false });
await page.getByRole('button', { name: 'Send Request' }).click();
await expectText('Request sent!', 15000);
await click('OK');
await page.getByRole('button', { name: 'Back' }).first().click();
await page.waitForTimeout(800);

// Chat
await page.getByLabel(/Chats/).first().click();
await expectText('Minjun Kim');
await click('Canon EOS 200D Camera');
await page.locator('input, textarea').last().fill('Hello from the web app!');
await page.waitForTimeout(300);
await page.getByRole('button', { name: 'Send' }).click();
await expectText('Hello from the web app!');
await page.screenshot({ path: OUT + 'w5-chat.png' });

// Phone-sized browser window
step = 'resize'; await page.setViewportSize({ width: 390, height: 844 });
step = 'goBack'; await page.goBack().catch(() => {});
await page.waitForTimeout(1200);
await page.screenshot({ path: OUT + 'w6-mobile-width.png' });

console.log(errors.length ? 'CONSOLE ERRORS:\n' + errors.join('\n') : 'no console errors');
await browser.close();
console.log('WEB E2E PASSED');
