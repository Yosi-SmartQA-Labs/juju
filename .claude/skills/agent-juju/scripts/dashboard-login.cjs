// Agent-JUJU: per-practice dashboard login (workflow: agent-juju/workflows/dashboard-login.md, demo 2026-12-09).
// Onboard -> Modify Existing Practice -> search pid -> User -> staff email (or Super Admin) -> check_password -> qaportal login
// -> location popup. Credentials come from process env (load-env.ps1). Never prints a password.
// Usage: node dashboard-login.js --pid 100602 --location "Rome Office" --out <dir> [--email x] [--headed]
const { chromium } = require('C:/Users/Jeevesh/Yosihealth/e2e-agent/node_modules/playwright');
const path = require('path');
const arg = n => { const i = process.argv.indexOf('--' + n); return i > 0 ? process.argv[i + 1] : undefined; };
const PID = arg('pid'), LOC = arg('location') || '', OUT = arg('out') || '.', HEADED = process.argv.includes('--headed');
let EMAIL = arg('email');
const ONB = new URL(process.env.ONBOARDING_URL || 'https://qainternal.yosicare.com/onboard/').origin + '/onboard/';
const CHK = process.env.JUJU_CHECK_PASSWORD_URL || ONB + 'check_password.php';
const DASH = new URL(process.env.DASHBOARD_URL || 'https://qaportal.yosicare.com/').origin + '/';
const mask = s => (s || '').replace(/^(.{3})[^@]*@/, '$1***@');
if (!PID) { console.error('need --pid'); process.exit(2); }
(async () => {
  const browser = await chromium.launch({ headless: !HEADED, executablePath: 'C:/Users/Jeevesh/AppData/Local/ms-playwright/chromium-1223/chrome-win64/chrome.exe' });
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 } });
  const page = await ctx.newPage();
  // 1. onboarding
  await page.goto(ONB + 'index.php', { waitUntil: 'domcontentloaded' });
  await page.fill('#username', process.env.ONBOARDING_USERNAME);
  await page.fill('#password', process.env.ONBOARDING_PASSWORD);
  await Promise.all([page.waitForURL(/dashboard\.php/, { timeout: 30000 }), page.keyboard.press('Enter')]);
  // 2-4. find user page
  if (!EMAIL) {
    await page.goto(ONB + 'modify_practice.php', { waitUntil: 'networkidle' });
    await page.fill('#search_practice', PID);
    await page.click(`.ui-menu-item-wrapper:has-text("- ${PID}")`);
    const userLink = page.locator('a:has-text("User")').first();
    await userLink.waitFor({ timeout: 20000 });
    await page.goto(new URL(await userLink.getAttribute('href'), page.url()).href, { waitUntil: 'networkidle' });
    const row = page.locator('tr', { has: page.locator('td', { hasText: new RegExp('^\\s*' + PID + '\\s*$') }) }).first();
    await row.locator('.view-button').click();
    await page.waitForTimeout(3000);
    const modal = await page.locator('.view-modal').innerText().catch(() => '');
    const staff = (modal.match(/[\w.+-]+@[\w.-]+\.\w+/g) || []);
    if (staff.length) { EMAIL = staff[0]; console.log('user: practice staff', mask(EMAIL)); }
    else {
      const top = await page.innerText('body');
      const m = top.match(/Super Admin[\s\S]{0,200}?Email:\s*([\w.+-]+@[\w.-]+\.\w+)/);
      if (!m) throw new Error('no staff and no Super Admin email found');
      EMAIL = m[1]; console.log('user: Super Admin', mask(EMAIL));
    }
  } else console.log('user: given', mask(EMAIL));
  // 6. check_password
  await page.goto(CHK, { waitUntil: 'networkidle' });
  await page.fill('#search_email', EMAIL);
  await page.keyboard.press('Enter');
  await page.waitForFunction(() => /Password\s*:\s*\S+/.test(document.body.innerText), null, { timeout: 20000 });
  const pw = (await page.innerText('body')).match(/Password\s*:\s*(\S+)/)[1];
  // 7. dashboard login
  await page.goto(DASH, { waitUntil: 'domcontentloaded' });
  await page.fill('input[type=email]', EMAIL);
  await page.fill('input[type=password]', pw);
  await Promise.all([page.waitForURL(/\/index/, { timeout: 45000 }), page.getByRole('button', { name: 'Login', exact: true }).click()]);
  await page.waitForTimeout(4000);
  // 8. location
  if (LOC) {
    const popup = page.locator('text=Select Your Location').first();
    const header = async () => (await page.innerText('body')).slice(0, 300);
    if (!(await header()).includes(LOC)) {
      await popup.click({ timeout: 10000 }).catch(() => {});
      await page.waitForTimeout(1000);
      await page.locator(`li:has-text("${LOC}"), .select2-results__option:has-text("${LOC}"), option:has-text("${LOC}")`).first().click({ timeout: 10000 });
      await page.waitForTimeout(5000);
    }
  }
  const head = (await page.innerText('body')).replace(/\s+/g, ' ').slice(0, 220);
  console.log('dashboard:', page.url(), '|', head);
  await ctx.storageState({ path: path.join(OUT, `dash_state_${PID}.json`) });
  await page.screenshot({ path: path.join(OUT, `dash_${PID}.png`) });
  await browser.close();
})().catch(e => { console.error('ERR', e.message.replace(/Password\s*:\s*\S+/g, 'Password : ***')); process.exit(1); });
