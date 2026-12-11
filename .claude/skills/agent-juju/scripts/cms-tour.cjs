// READ-ONLY tour of Page CMS / Onboard: logs in with .env creds (run load-env.ps1 -Target qa first), opens the given
// pages, saves a full-page screenshot + a dump of visible controls per page. Never clicks Save/Submit/Delete.
// node cms-tour.cjs --app pagecms|onboard --out <dir> [--pid 100602] [--pages "practice,pdf,registration,on-demand"]
const { chromium } = require('C:/Users/Jeevesh/Yosihealth/e2e-agent/node_modules/playwright');
const fs = require('fs');
const arg = k => { const i = process.argv.indexOf('--' + k); return i > 0 ? process.argv[i + 1] : undefined; };
// Page CMS tabs that WRITE on view (reference/page-cms.md gotcha 8): messaging (default workflow), selfcheckin (seeds settings),
// on-demand (bulk clone when the practice has no OD pages). Refused unless --allow-seeding-tabs is passed with the user's OK.
const SEEDING = /^(messaging|selfcheckin|on-demand)$/;
const APP = arg('app') || 'pagecms', OUT = arg('out'), PID = arg('pid'), PAGES = (arg('pages') || '').split(',').filter(Boolean)
  .filter(p => { if (APP === 'pagecms' && SEEDING.test(p) && !process.argv.includes('--allow-seeding-tabs')) { console.log('SKIP seeding tab', p); return false; } return true; });
if (!OUT) { console.error('--out required'); process.exit(2); }
fs.mkdirSync(OUT, { recursive: true });
const BASE = APP === 'pagecms'
  ? new URL(process.env.PAGE_CMS_URL || 'https://qainternal.yosicare.com/page-cms/').origin + '/page-cms/'
  : new URL(process.env.ONBOARDING_URL || 'https://qainternal.yosicare.com/onboard/').origin + '/onboard/';
const USER = APP === 'pagecms' ? process.env.PAGE_CMS_USERNAME : process.env.ONBOARDING_USERNAME;
const PASS = APP === 'pagecms' ? process.env.PAGE_CMS_PASSWORD : process.env.ONBOARDING_PASSWORD;
if (!USER || !PASS) { console.error('creds missing in env (run load-env.ps1)'); process.exit(2); }
const BLOCK = /save|submit|delete|remove|reset|update|publish|clone|create|send|activate|deactivate/i;
const dump = async (p, tag) => {
  await p.screenshot({ path: `${OUT}/${APP}_${tag}.png`, fullPage: true });
  const ctl = await p.$$eval('input,select,textarea,button,a.nav-link,a.btn,.onoffswitch-checkbox', es => es
    .filter(e => e.offsetParent || e.classList.contains('onoffswitch-checkbox'))
    .map(e => { const lab = (e.id && document.querySelector(`label[for="${e.id}"]`)) || e.closest('.form-group,.row')?.querySelector('label');
      return `${e.tagName.toLowerCase()}${e.id ? '#' + e.id : ''} name=${e.name || ''} type=${e.type || ''} ${(e.type === 'checkbox' || e.type === 'radio') ? 'chk=' + e.checked : ''} label="${(lab?.innerText || '').trim().slice(0, 40)}" txt="${(e.innerText || (e.type === 'password' ? '' : e.value) || '').trim().replace(/\s+/g, ' ').slice(0, 40)}"`; }));
  const txt = (await p.innerText('body')).replace(/\s+/g, ' ').slice(0, 1500);
  fs.writeFileSync(`${OUT}/${APP}_${tag}.txt`, `URL ${p.url()}\nTEXT ${txt}\n\n${ctl.join('\n')}\n`);
  console.log(`[${tag}] ${p.url().replace(/\?.*/, '')} controls=${ctl.length}`);
};
(async () => {
  const b = await chromium.launch({ headless: true, executablePath: 'C:/Users/Jeevesh/AppData/Local/ms-playwright/chromium-1223/chrome-win64/chrome.exe' });
  const ctx = await b.newContext({ viewport: { width: 1440, height: 900 } });
  const p = await ctx.newPage();
  p.on('dialog', d => { console.log('DIALOG:', d.message().slice(0, 120)); d.dismiss(); });
  // guard: abort any POST that is not login/search/read
  await p.route('**/*', r => { const q = r.request();
    if (q.method() === 'POST' && BLOCK.test(q.url()) && !/login|search|get|list|fetch|view/i.test(q.url())) { console.log('BLOCKED POST', q.url().replace(/\?.*/, '')); return r.abort(); }
    return r.continue(); });
  await p.goto(BASE, { waitUntil: 'domcontentloaded' });
  if (APP === 'pagecms') {
    await p.fill('input[name=user_email]', USER); await p.fill('input[name=user_password]', PASS);
    await Promise.all([p.waitForLoadState('domcontentloaded'), p.click('#login_submit')]);
  } else {
    await p.fill('#username', USER); await p.fill('#password', PASS);
    await Promise.all([p.waitForLoadState('domcontentloaded'), p.keyboard.press('Enter')]);
  }
  await p.waitForTimeout(4000);
  await dump(p, '00_landing');
  if (PID && APP === 'pagecms') {
    const s = p.locator('input[type=search]:visible, input[name*=search i]:visible, input[id*=search i]:visible, input[placeholder*=practice i]:visible').first();
    if (await s.count()) { await s.click(); await s.type(PID, { delay: 80 }); await p.waitForTimeout(3000); await dump(p, '01_search');
      const opt = p.getByText(new RegExp('\\(' + PID + '\\)\\s*$')).last();
      if (await opt.count()) { await opt.click(); await p.waitForTimeout(5000); await dump(p, '02_selected'); } else console.log('no option for pid');
    } else console.log('no search box on landing');
  }
  if (PID && APP === 'onboard') {
    await p.goto(BASE + 'modify_practice.php', { waitUntil: 'domcontentloaded' }); await p.waitForTimeout(2000);
    await p.click('#search_practice'); await p.type('#search_practice', PID, { delay: 80 }); await p.waitForTimeout(3000);
    const opt = p.locator('.ui-menu-item-wrapper:visible').filter({ hasText: '- ' + PID }).first();
    if (await opt.count()) { await opt.click(); await p.waitForTimeout(4000); await dump(p, '02_selected');
      const links = await p.$$eval('a:visible', as => as.map(a => `${a.innerText.trim().replace(/\s+/g, ' ')} -> ${a.getAttribute('href')}`).filter(s => !s.startsWith(' ->')));
      console.log('LINKS:\n' + links.join('\n'));
    } else console.log('no onboard option for pid');
  }
  for (const [i, pg] of PAGES.entries()) {
    await p.goto(BASE + pg, { waitUntil: 'domcontentloaded' }).catch(e => console.log('goto fail', pg, e.message));
    await p.waitForTimeout(5000);
    await dump(p, `${String(10 + i)}_${pg.replace(/[^\w-]/g, '_')}`);
    // --expand "Health History" : open that form/page panel (button click only) and dump it
    const ex = arg('expand');
    if (ex) {
      const btn = p.locator('button:visible, a:visible, .page_title:visible, .card-header:visible').filter({ hasText: new RegExp('^\\s*' + ex + '\\s*$') }).first();
      if (await btn.count()) { if (BLOCK.test(await btn.innerText())) { console.log('refuse to click', ex); } else { await btn.click(); await p.waitForTimeout(4000); await dump(p, `${String(10 + i)}_${pg.replace(/[^\w-]/g, '_')}_x`); } }
      else console.log('no expand target on', pg);
    }
  }
  await ctx.storageState({ path: `${OUT}/${APP}_state.json` });
  await b.close();
})().catch(e => { console.error('ERR', e.message); process.exit(1); });
