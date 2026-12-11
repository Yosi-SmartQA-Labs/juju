// Agent-JUJU: open a patient intake/reminder link and do NOTHING else (CTS-1073 "link open must not confirm"). Added 2026-12-09.
// Usage: LINK=<short_url> SHOT=<png path> node open-link-only.cjs   (link never printed)
const { chromium } = require('C:/Users/Jeevesh/Yosihealth/e2e-agent/node_modules/playwright');
(async () => {
  const b = await chromium.launch({ headless: true, executablePath: 'C:/Users/Jeevesh/AppData/Local/ms-playwright/chromium-1223/chrome-win64/chrome.exe' });
  const p = await (await b.newContext({ viewport: { width: 1280, height: 900 } })).newPage();
  const t0 = new Date().toISOString();
  await p.goto(process.env.LINK, { waitUntil: 'networkidle', timeout: 60000 });
  await p.waitForTimeout(6000);
  const buttons = await p.locator('button:visible, a.btn:visible, input[type=button]:visible').allInnerTexts().catch(() => []);
  await p.screenshot({ path: process.env.SHOT, fullPage: true });
  console.log('opened at', t0, '| landed on', new URL(p.url()).pathname, '| title:', await p.title(), '| buttons:', JSON.stringify(buttons.map(s => s.trim()).filter(Boolean).slice(0, 8)));
  await b.close();
})().catch(e => { console.error('ERR', e.message); process.exit(1); });
