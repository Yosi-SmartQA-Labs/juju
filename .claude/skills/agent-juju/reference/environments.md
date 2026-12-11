# Environments, hosts, repos and test data

| Thing | QA | Preprod |
|---|---|---|
| Patient intake app | qaapp.yosicare.com (reskin) | preprodapp.yosicare.com (verify) |
| Short links / patient API | qaapi.yosicare.com/r/<code> | preprodapi.yosicare.com (verify) |
| Practice dashboard | qaportal.yosicare.com | preprodportal.yosicare.com |
| Internal (onboarding, CMS, check_password) | qainternal.yosicare.com/onboard/ | preprodinternal.yosicare.com/onboard/ |
| Cron API | qacronapi.yosicare.com | preprodcronapi.yosicare.com |
| Dashboard API | qadashboardapi.yosicare.com | (lambda URLs on preprod for many endpoints: see app-map-schedule-ycc-payment.md) |
| Scheduling widget | qaschedule.yosicare.com/<hash> | preprod equivalent |
| DB (MCP) | mysql-qa | mysql-preprod |

Same credentials on both (in `~/.claude/agent-juju/.env`; the user types passwords). The dashboard session times out after 15 min idle.
More hosts (schedule widget, on-demand, YCC…): see `app-map-*.md` and `past-qa-docs.md`.

## Git repos (pull before every ticket: SKILL.md §0)
Each top-level folder under `C:\Users\Jeevesh\Yosihealth` is its own git repo (Bitbucket remote), branches master / qa / preprod:
api_application, api_cron, api_internal, api_schedule, api_ycc, app_application, app_internal, app_schedule, app_ycc, configuration_app, payment. ("Privya payment" folder is empty, not a repo.)
To check whether a ticket is on preprod: `git -C <repo> log origin/preprod --oneline | grep <KEY>` and look at open PRs.

## EMR test data
- Athena sandbox practice **1959031** (athena-testdata skill; creds in ~/.claude/.athena.env + DPAPI secret).
  - Dept **396** ↔ Yosi practice **101201** (Atrium Health Wake Forest Baptist Medical Center, General_Practice). Provider 117, appt type 1609.
  - Dept 159 / provider 168 = the athena-testdata default (claims clean). Dept 310 claims go to HOLD.
  - Test patient 77845 (Yosi emr_patient 51151). Test email pattern `<name>.qa####@yopmail.com`.
- Yosi practice 111001 also appears in the cron examples (processbooked).

## Sample files
`D:\DL and ins`: DL front/back (front_matt.jpg, back_matt.jpg, DL front.jpg, dl 1 (*)), insurance (Aetna/Anthem front/back). These are sample IDs: keep screenshots local.

## Tooling
- Headed Playwright: `C:/Users/Jeevesh/Yosihealth/e2e-agent/node_modules/playwright` with executablePath `C:/Users/Jeevesh/AppData/Local/ms-playwright/chromium-1223/chrome-win64/chrome.exe`.
- Built-in browser pane: fine for the dashboard. It can't upload files, the CSP blocks localhost fetches, and the signature pad needs Playwright.
- Python not installed (Store alias). Use node / PowerShell.
- yopmail needs a CAPTCHA. Read links from `yosi_emr.short_url` instead.
- In bash, don't put backticks inside double-quoted `node -e` strings (command substitution eats them). Use the Write tool or a .js file.
