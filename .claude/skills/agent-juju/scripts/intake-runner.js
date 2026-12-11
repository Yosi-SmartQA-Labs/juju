// Agent-JUJU reusable patient-intake runner (registration reskin, qaapp/preprodapp).
// Headed Playwright so the user can watch. Learned on CPT-2480 (2026-12-08).
//
// Usage (bash):
//   LINK=https://qaapi.yosicare.com/r/XXXX DOB=MMDDYYYY SHOTS=C:/.../screenshots/tc01_ \
//   FRONT="D:/DL and ins/front_matt.jpg" BACK="D:/DL and ins/back_matt.jpg" DL=clear \
//   node "%USERPROFILE%/.claude/skills/agent-juju/scripts/intake-runner.js"
//
// Env vars:
//   LINK   (required) intake short_url (yosi_emr.short_url, invite_type 1=email)
//   DOB    (required) patient DOB as MMDDYYYY (used on the verification page)
//   SHOTS  screenshot path prefix (default: scratch ./shot_)
//   FRONT / BACK   ID image files for #selectedFile / #selectedFile1 (optional)
//   DL     keep (default) | clear | set:NUMBER|ST-Name|MMDDYYYY   e.g. set:QA2480D1|NY-New York|12312030
//   INSURANCE  skip (default: answers "Yes" to "proceed without insurance?")
//   ABORT_ON_REOPEN  1 (default) -> stop if Demographics shows again after it was submitted
//   RESUME  1 -> treat Demographics as already done (for resuming an in-progress intake)
// Output: log lines with DL field state (SET/EMPTY) and image state (IMAGE/BLANK) on open,
// after upload and after edit; POST responses to upload endpoints; final page text.
// Never logs field VALUES (PII). Screenshots may contain ID images -> keep local.
const { chromium } = require('C:/Users/Jeevesh/Yosihealth/e2e-agent/node_modules/playwright');
const E = process.env;
if (!E.LINK || !E.DOB) { console.error('LINK and DOB env vars required'); process.exit(2); }
const SHOTS = E.SHOTS || './shot_';
const DL = E.DL || 'keep';
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);
const vis = (p, t) => p.getByText(t).first().isVisible().catch(() => false);

(async () => {
  const browser = await chromium.launch({ headless: false, slowMo: 150,
    executablePath: E.CHROME || 'C:/Users/Jeevesh/AppData/Local/ms-playwright/chromium-1223/chrome-win64/chrome.exe' });
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  const shot = (n) => page.screenshot({ path: SHOTS + n + '.png', fullPage: true }).catch(() => {});
  const cont = async () => { await page.locator('button:visible', { hasText: /Continue|Submit/ }).last().click({ timeout: 10000 }).catch(e => log('cont click:', String(e.message).slice(0, 80))); await page.waitForTimeout(7000); };
  const dlState = () => page.evaluate(() => {
    const ans = [...document.querySelectorAll('input[name*="patient_custom_page_answer"][name$="[answer][answer]"], select[name*="patient_custom_page_answer"][name$="[answer][answer]"]')]
      .map(e => ((e.closest('.form-group') || e.parentElement).innerText.split('\n')[0] || '').trim().slice(0, 30) + '=' + (e.value ? 'SET' : 'EMPTY'));
    const img = [...document.querySelectorAll('img.confirm-img,img.confirm-img1,img.front-crop-img,img.merge-card')]
      .map(i => i.className.split(' ')[0] + ':' + (/blank\.png/.test(i.getAttribute('src') || '') || !i.getAttribute('src') ? 'BLANK' : 'IMAGE'));
    return JSON.stringify({ ans, img });
  });
  const upload = async (sel, file, label) => {
    await page.setInputFiles(sel, file); await page.waitForTimeout(3000);
    const save = page.locator('.save-modal:visible');           // crop modal
    if (await save.count()) { await save.first().click(); log(label, 'crop saved'); } else log(label, 'no crop modal');
    await page.waitForTimeout(4000);
  };
  const stateSel = () => page.locator('select[name*="patient_custom_page_answer"]').filter({ has: page.locator('option', { hasText: 'NY-New York' }) }).first();
  const expiry = () => page.locator('input[name*="patient_custom_page_answer"][type="tel"]').first();

  let demoDone = E.RESUME === '1', signed = false; const tries = {};
  if (E.NETLOG === '1') { const st = new Map(); page.on('request', q => { if (['xhr','fetch','document'].includes(q.resourceType())) st.set(q, Date.now()); }); page.on('requestfinished', async q => { if (!st.has(q)) return; const r = await q.response().catch(() => null); const ms = Date.now() - st.get(q); st.delete(q); if (/E-Sign|Payment/.test(await page.title().catch(() => '')) || ms > 5000 || (r && r.status() >= 400)) log('NET', q.method(), r ? r.status() : '-', ms + 'ms', new URL(q.url()).pathname.slice(-90)); }); page.on('requestfailed', q => { st.delete(q); log('NET FAILED', q.method(), q.url().split('?')[0].slice(-90), q.failure() && q.failure().errorText); }); setInterval(() => { for (const [q, t0] of st) if (Date.now() - t0 > 20000) { log('NET PENDING >20s', q.method(), q.url().split('?')[0].slice(-90)); st.set(q, Date.now() + 1e9); } }, 5000).unref(); }
  page.on('response', r => { if (/upload|image|licen|photo/i.test(r.url()) && r.request().method() === 'POST') log('POST', r.status(), r.url().split('?')[0].slice(-80)); });
  try {
    await page.goto(E.LINK);
    for (let i = 0; i < 60; i++) {
      const t = await page.title();
      const proceed = page.getByText(/Yes, I want to proceed/i).first();
      if (await proceed.isVisible().catch(() => false)) { await proceed.click({ timeout: 5000 }).catch(() => {}); log('confirm modal: Yes, proceed'); await page.waitForTimeout(4000); continue; }
      if (/Landing/.test(t) && await vis(page, 'Select Language')) {                    // select2 language picker
        await page.locator('.select2-selection').first().click({ timeout: 5000 }).catch(() => {});
        await page.locator('.select2-results__option', { hasText: /^\s*English\s*$/ }).first().click({ timeout: 5000 }).catch(() => {});
        await page.waitForTimeout(3000);
      } else if (await vis(page, 'Complete Check-In') || await vis(page, 'Start Registration')) {
        if (E.MAKE_PAYMENT === '1') { await page.getByText('Make Payment').first().click(); await page.waitForTimeout(8000);
          if (await page.locator('input[placeholder="MM/DD/YYYY"]:visible').count()) { await page.locator('input[placeholder="MM/DD/YYYY"]:visible').first().pressSequentially(E.DOB); await page.getByText('Myself', { exact: true }).click().catch(() => {}); await page.locator('button:visible', { hasText: 'Continue' }).last().click(); await page.waitForTimeout(12000); }
          const body = (await page.locator('body').innerText()).replace(/s+/g, ' ');
          log('MAKE PAYMENT page:', await page.title(), '| amounts:', JSON.stringify((body.match(/[A-Za-z][A-Za-z ()-]{0,40}$s?d[d,]*(.dd)?/g) || []).slice(0, 12)));
          await shot('00_make_payment'); break; }
        if (E.STOP_AT === 'checkin') { await shot('00_checkin_btn'); log('STOP_AT checkin: button visible, not clicked'); break; }
        await page.getByText(/Complete Check-In|Start Registration/).first().click(); await page.waitForTimeout(3000);
      } else if (await page.locator('input[placeholder="MM/DD/YYYY"]:visible').count() && /Verification/.test(t)) {
        if (E.STOP_AT === 'dob') { await shot('00_dob'); log('STOP_AT dob: verification page, DOB not entered'); break; }
        await page.locator('input[placeholder="MM/DD/YYYY"]:visible').first().pressSequentially(E.DOB);
        await page.getByText('Myself', { exact: true }).click();
        await page.locator('button:visible', { hasText: 'Continue' }).last().click();
        await page.waitForTimeout(10000);
        if (E.STOP_AT === 'verified') { await shot('00_verified'); log('STOP_AT verified: DOB accepted, now on', await page.title()); break; }
      } else if (/Demographics/.test(t) && demoDone) {
        tries['demoWait'] = (tries['demoWait'] || 0) + 1;
        if (tries['demoWait'] <= 12) { log('Demographics still showing: waiting for save', tries['demoWait']); await page.waitForTimeout(10000); continue; }
        if (E.ABORT_ON_REOPEN !== '0' && E.RESUME !== '1') { log('ABORT: Demographics reappeared (reopen)'); break; }
        await page.waitForTimeout(6000); log('ON REOPEN', await dlState()); await shot('01_reopen'); log('form page', t); await cont(); demoDone = true;
      } else if (/Demographics/.test(t)) {
        await page.getByText('License Number').first().waitFor({ timeout: 90000 }).catch(() => {});
        await page.waitForTimeout(4000);
        log('ON OPEN', await dlState()); await shot('01_open'); if (E.STOP_AT === 'demo') { log('STOP_AT demo: Demographics viewed, nothing saved'); break; }
        if (E.FRONT) await upload('#selectedFile', E.FRONT, 'front');
        if (E.BACK) await upload('#selectedFile1', E.BACK, 'back');
        if (E.FRONT || E.BACK) { log('AFTER UPLOAD', await dlState()); await shot('02_uploaded'); }
        if (DL === 'clear') {
          await page.getByLabel('License Number').fill('');
          const x = expiry(); await x.click(); await x.press('Control+a'); await x.press('Backspace'); await x.fill('');
          await stateSel().selectOption({ index: 0 }).catch(e => log('state clear fail', e.message.split('\n')[0]));
          await stateSel().evaluate(s => s.dispatchEvent(new Event('change', { bubbles: true }))).catch(() => {});
        } else if (DL.startsWith('set:')) {
          const [num, st, exp] = DL.slice(4).split('|');
          await page.getByLabel('License Number').fill(num);
          const x = expiry(); await x.click(); await x.fill(''); await x.pressSequentially(exp);
          await stateSel().selectOption({ label: st });
        }
        if (DL !== 'keep') { await page.waitForTimeout(1000); log('AFTER EDIT', await dlState()); await shot('03_edited'); }
        demoDone = true; await cont();
        const err = (await page.locator('.error:visible, .invalid-feedback:visible, .parsley-required:visible').allInnerTexts().catch(() => [])).filter(Boolean);
        if (err.length) log('VALIDATION', JSON.stringify(err.slice(0, 5)));
        log('->', await page.title());
      } else if (await page.getByText('Do you wish to proceed without insurance?').isVisible().catch(() => false)) {
        await page.locator('button:visible', { hasText: /^Yes$/ }).first().click(); await page.waitForTimeout(8000);
      } else if (/E-Sign/.test(t) && !signed) {
        // Signature pad needs a real multi-point pointer path; status must read "signature ok"
        const box = await page.locator('#ctlSignature_Container canvas, #ctlSignature_Container').first().boundingBox();
        const x0 = box.x + 30, y0 = box.y + box.height / 2;
        await page.mouse.move(x0, y0); await page.mouse.down();
        for (let k = 0; k <= 60; k++) await page.mouse.move(x0 + k * 6, y0 + Math.sin(k / 3) * 25, { steps: 2 });
        await page.mouse.up();
        await page.mouse.move(x0 + 40, y0 - 30); await page.mouse.down();
        for (let k = 0; k <= 20; k++) await page.mouse.move(x0 + 40 + k * 3, y0 - 30 + k * 3, { steps: 2 });
        await page.mouse.up(); await page.waitForTimeout(1000);
        log('signature:', await page.locator('#ctlSignature_status').innerText().catch(() => 'n/a'));
        await shot('04_esign'); signed = true; await cont(); await page.waitForTimeout(30000); log('->', await page.title());
      } else if (await page.getByText(/No thanks/i).first().isVisible().catch(() => false)) {   // card on file
        await page.getByText(/No thanks/i).first().click(); await page.waitForTimeout(8000); log('no thanks ->', await page.title());
      } else if (/Payment/.test(t)) {
        const amounts = ((await page.locator('body').innerText()).match(/[A-Za-z][A-Za-z ]{0,30}:?\s*\$\s?\d[\d,]*(\.\d\d)?/g) || []).slice(0, 10);
        log('PAYMENT PAGE amounts:', JSON.stringify(amounts)); await shot('04b_payment');
        await page.locator('button:visible, a:visible, label:visible', { hasText: /Pay Later|Pay During Check-in/i }).first().click().catch(() => {});
        await page.waitForTimeout(3000);
        const c = page.locator('button:visible', { hasText: /Continue|Submit|Done/i }).last();
        if (await c.count()) await c.click();
        await page.waitForTimeout(8000);
      } else if (/Thank/i.test(t)) {          // title only: "Thank You" also appears in the step nav
        log('reached', t); break;
      } else if (/Insurance|Care Team|E-Sign/.test(t) && !/Additional/.test(t)) {
        if (/Insurance/.test(t) && E.INSURANCE_NO !== '0') { const no = page.getByText('No', { exact: true }).first(); if (await page.getByText(/using your insurance/i).first().isVisible().catch(() => false) && await no.count()) { await no.click({ timeout: 5000 }).catch(e => log('no-click fail', String(e.message).slice(0, 120))); await page.waitForTimeout(1500); log('insurance: answered No'); } }
        tries[t] = (tries[t] || 0) + 1; if (tries[t] > 4) { log('ABORT: stuck on', t); await shot('98_stuck'); break; }
        log('form page', t); await cont(); log('->', await page.title());
      } else if (/^Yosi - /.test(t) && await page.locator('button:visible', { hasText: /Continue|Submit/ }).count()) {
        // generic form page (added 2026-12-09): Continue; if blocked by validation, fill required fields with test answers
        tries[t] = (tries[t] || 0) + 1; if (tries[t] > 3) { log('ABORT: stuck on', t); await shot('98_stuck'); break; }
        if (tries[t] > 1) await page.evaluate(() => {
          const vis = e => !!(e.offsetWidth || e.offsetHeight || e.getClientRects().length);
          const groups = {}; document.querySelectorAll('input[type=radio]').forEach(r => { if (vis(r) || vis(r.closest('label') || r)) (groups[r.name] = groups[r.name] || []).push(r); });
          Object.values(groups).forEach(g => { if (!g.some(r => r.checked)) { const r = g.find(x => /^no$/i.test((x.closest('label')||x.parentElement).innerText.trim())) || g[0]; r.click(); r.dispatchEvent(new Event('change', { bubbles: true })); } });
          document.querySelectorAll('input[type=checkbox][required], input[type=checkbox].required').forEach(c => { if (!c.checked) c.click(); });
          document.querySelectorAll('input[type=text][required], textarea[required], input.required[type=text], textarea.required').forEach(i => { if (vis(i) && !i.value) { i.value = 'NA'; i.dispatchEvent(new Event('input', { bubbles: true })); i.dispatchEvent(new Event('change', { bubbles: true })); } });
          document.querySelectorAll('select').forEach(s => { if ((vis(s) || s.classList.contains('select2-hidden-accessible')) && !s.value && s.options.length > 1 && (s.required || s.classList.contains('required'))) { s.selectedIndex = 1; s.dispatchEvent(new Event('change', { bubbles: true })); } });
        });
        if (tries[t] > 1) {
          const none = page.getByText(/I don.t have any|None of the above|No known/i).first();
          const box = none.locator('xpath=ancestor-or-self::*[.//input[@type="checkbox"]][1]//input[@type="checkbox"]').first();
          if (await none.isVisible().catch(() => false) && !(await box.isChecked().catch(() => false))) { await none.click({ timeout: 5000 }).catch(() => {}); log('clicked none-option'); }
          const agree = page.getByText(/By agreeing/i); for (let k = 0; k < await agree.count(); k++) { const g = agree.nth(k); const cb = g.locator('xpath=ancestor-or-self::*[.//input[@type="checkbox"]][1]//input[@type="checkbox"]').first(); if (await g.isVisible().catch(() => false) && !(await cb.isChecked().catch(() => true))) await g.click({ timeout: 3000 }).catch(() => {}); }
          const noBtn = page.getByText('No', { exact: true });
          for (let k = 0; k < await noBtn.count(); k++) { const b = noBtn.nth(k); if (await b.isVisible().catch(() => false)) await b.click({ timeout: 3000 }).catch(() => {}); }
        }
        log('generic page', t, 'try', tries[t]); await cont(); log('->', await page.title());
      } else if (/^Yosi - /.test(t) && await page.getByText('No', { exact: true }).first().isVisible().catch(() => false)) {
        tries['yn:' + t] = (tries['yn:' + t] || 0) + 1; if (tries['yn:' + t] > 40) { log('ABORT: yes/no loop on', t); await shot('98_stuck'); break; }
        await page.getByText('No', { exact: true }).first().click({ timeout: 5000 }).catch(() => {}); log('yes/no page', t, ': clicked No'); await page.waitForTimeout(3000);
      } else {
        if (i % 15 === 5) log('idle on', JSON.stringify(t), 'buttons:', JSON.stringify((await page.locator('button:visible').allInnerTexts().catch(() => [])).map(s => s.trim()).slice(0, 10)));
        await page.waitForTimeout(1500);
      }
    }
    log('page:', await page.title());
    await shot('05_final');
    log('FINAL:', (await page.locator('body').innerText()).replace(/\s+/g, ' ').slice(0, 250));
  } catch (e) { log('ERROR', e.message.split('\n')[0]); await shot('99_error'); }
  await page.waitForTimeout(4000);
  await browser.close();
})();
