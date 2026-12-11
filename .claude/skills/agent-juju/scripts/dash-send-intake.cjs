// Agent-JUJU: dashboard -> search patient -> Intake icon -> Resend -> Send email (workflow send-intake-invite-dashboard.md).
// Added 2026-12-09 (preprod Dec-10 run). Sends ONLY when the recipient is an @yopmail.com test address. --dry stops before Send.
// Usage: node dash-send-intake.cjs --state <dash_state.json> --host https://preprodportal.yosicare.com --patient 78055 --invite 333956 --out <dir> [--dry]
const { chromium } = require('C:/Users/Jeevesh/Yosihealth/e2e-agent/node_modules/playwright');
const arg = n => { const i = process.argv.indexOf('--' + n); return i > 0 ? process.argv[i + 1] : undefined; };
const STATE = arg('state'), HOST = arg('host') || 'https://preprodportal.yosicare.com', PT = arg('patient'), INV = arg('invite'), OUT = arg('out') || '.';
const DRY = process.argv.includes('--dry');
const mask = s => (s || '').replace(/^(.{3})[^@]*@/, '$1***@');
(async () => {
  const b = await chromium.launch({ headless: true, executablePath: 'C:/Users/Jeevesh/AppData/Local/ms-playwright/chromium-1223/chrome-win64/chrome.exe' });
  const ctx = await b.newContext({ storageState: STATE, viewport: { width: 1440, height: 900 } });
  const p = await ctx.newPage();
  await p.goto(HOST + '/index', { waitUntil: 'networkidle' });
  if (/login/i.test(p.url())) throw new Error('session expired: re-run dashboard-login.cjs');
  const box = p.locator('input[placeholder*="patient name or patient ID" i]').first();
  await box.fill(PT); await box.press('Enter');
  const icon = p.locator(`button.intake_status_icon.pdfchange_${INV}`);
  await icon.waitFor({ timeout: 30000 });
  await icon.click(); await p.waitForTimeout(2500);
  await p.screenshot({ path: `${OUT}/send_${INV}_1_popover.png` });
  await p.locator('button:visible, a:visible', { hasText: /^\s*Resend\s*$/i }).first().click();
  await p.waitForTimeout(3000);
  await p.screenshot({ path: `${OUT}/send_${INV}_2_history.png` });
  await p.locator('button:visible, a:visible', { hasText: /Send email/i }).first().click();
  await p.waitForTimeout(3000);
  await p.screenshot({ path: `${OUT}/send_${INV}_3_dialog.png` });
  const dlg = p.locator('.modal:visible').last();
  const vals = await dlg.locator('input:visible, select:visible, textarea:visible').evaluateAll(els => els.map(e => ({ n: e.name || e.id, v: e.tagName === 'SELECT' ? e.options[e.selectedIndex]?.text : e.value })));
  const to = (vals.find(v => /@/.test(v.v || '')) || {}).v || '';
  console.log('dialog fields:', JSON.stringify(vals.map(v => ({ n: v.n, v: /@/.test(v.v || '') ? mask(v.v) : (v.v || '').slice(0, 40) }))));
  if (!/@yopmail\.com$/i.test(to.trim())) { console.log('ABORT: recipient is not a yopmail test address'); await b.close(); process.exit(3); }
  if (DRY) { console.log('DRY: not sending'); await b.close(); return; }
  await dlg.locator('button:visible', { hasText: /Send Email/i }).last().click();
  await p.waitForTimeout(4000);
  await p.screenshot({ path: `${OUT}/send_${INV}_4_sent.png` });
  console.log('SENT to', mask(to), 'invite', INV);
  await b.close();
})().catch(e => { console.error('ERR', e.message); process.exit(1); });
