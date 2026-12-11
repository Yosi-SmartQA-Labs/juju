# Past Claude Code sessions: QA know-how digest (YosiCare / Yosihealth)

Built on 2026-12-08 from every transcript under `C:\Users\Jeevesh\.claude\projects\` (62 top-level session files, 45 subagent transcripts, and `~/.claude/history.jsonl`). The current session `6e62f6a2` is left out because it is already captured.
Session IDs are the first 8 characters of the `.jsonl` file name. Dates are UTC, taken from the transcript timestamps.
Credentials are never copied. Where a message contained one, the text says "(credential shared in chat — not copied)". Test patient IDs are kept. Patient names, phone numbers and real emails are left out.

---

## 0. Sources, memory and skills

**Project folders:** `C--Users-Jeevesh-Yosihealth` (49 sessions), `C--Users-Jeevesh-AdvancedMD` (6), `C--Users-Jeevesh-Claude` (5), `C--Users-Jeevesh-AI-projects` (2). `C--Users-Jeevesh` holds only `memory/`.

**Memory files** in `C--Users-Jeevesh/memory/`:
- `db-read-only.md`: QA and preprod MySQL (`mysql-qa` and `mysql-preprod` MCP) are SELECT/SHOW/DESCRIBE/EXPLAIN only. Never run DML or DDL, even though the tools allow it. If a test needs data changed, create it through the app or the athena-testdata skill, or ask the user. Stated by the user on 2026-12-08.
- `agent-juju-skill.md`: the skill lives in `~/.claude/skills/agent-juju`. Its env file is `~/.claude/agent-juju/.env`, and QA and preprod use the same credentials. To target preprod, swap `qainternal`→`preprodinternal` and `qaportal`→`preprodportal` (`load-env.ps1 -Target preprod`). Dashboard login per practice goes through the onboard users eye icon plus `/onboard/check_password.php`. Saved workflows are in `~/.claude/agent-juju/workflows`.

**QA-relevant skills** in `~/.claude/skills`:

| Skill | One-line purpose |
|---|---|
| `agent-juju` | End-to-end Jira-ticket QA: Jira → dev diff → CMS/onboard config → test plan → app run → read-only DB EMR-push check → Athena check → report. Has `reference/{db-cookbook,environments,lessons-cpt-2480}.md`, `scripts/{athena-dl-check.ps1,check-env.ps1,intake-runner.js,load-env.ps1,sync-repos.ps1}`, `report-template.md`, and workflows `athena-appointment-pull-cron`, `athena-test-appointment`, `dashboard-login`, `patient-intake-run`, `send-intake-invite-dashboard`. |
| `athena-testdata` | Creates athena sandbox (practice 1959031) data through PowerShell `scripts\athena.ps1 new|returning|reschedule|cancel|insurance|copay|claim|pastdue|privacy`. Cloned from `github.com/anbarasanv-yosi/athena-testdata-skills` on 12-07 (fb73cc1e). |
| `qa` / `qa-only` (gstack) | Web QA with a health score. `qa-only` reports without fixing. Used 08-07 and 08-17. |
| `cso` (gstack) | Security audit with parallel phases. Used 11-11 (83b2225b). |
| `browse`, `gstack`, `investigate`, `review`, `careful`/`guard` | Generic gstack helpers that are installed but rarely used here. |
| `skill-doc-delivery`, `anthropic-skills:docx`/`xlsx` | Used to deliver test cases, RTMs and checklists as DOCX/XLSX. |
| Product-owner plugin (`product-owner-agent-team-for-azure-devops`) | User-story reviewer agent, used 08-05 on AdvancedMD stories. |
| `caveman` (hooks, installed 07-17) | Terse output style. Later sessions' closing messages were "caveman style". |

**history.jsonl** covers sessions whose transcripts no longer exist:
- 2026-07-24, 10:22–11:39: many "connect QA DB" / `/mcp` / "show tables" retries. The user noted "its working via sqlyog", and the MySQL MCP was finally connected in 1f62e6f3.
- 2026-07-27: `/plugins`, `/reload-skills`.
- 2026-08-05: plugin marketplace install failed with "git not found / unsafe location", then "install git", then success.

---

## 1. Session index (chronological, earliest first)

Format: **#. dates | folder | session | ticket/topic → outcome**

1. 07-14→07-16 | Claude | 2a194855 | **CPT-2413** payment checklist xlsx → asked for test cases (interrupted). Switched to building a Node.js pen-test harness for local/staging in `D:\pen test\` (report-only, allowlist gate). Harness built; test cases not delivered.
2. 07-17 | Claude | 3bdcb0f5 | Installed the "caveman" plugin as standalone hooks.
3. 07-24 | Claude | 1f62e6f3 | Connected the QA DB MCP and listed the ~300 `yosi_emr` tables (`emr_*`, `practice*`, `athena_*`, `cerner_*`, `epic_*`, `advancedmd_*`, `post_visit_survey_*`). "connect Preprod" was requested.
4. 07-27 | AI-projects | 7be2dd5e | Added the open-agent-hub plugin at user level.
5. 07-27 | AI-projects | 1bc50639 | **Okta SSO epic** (Authentication & Identity Mgmt) → 92 test cases, 6 scenario suites and an RTM covering 22 ACs (AC3 gap noted), delivered as DOCX. Folders "QA findings" and "QA doc" created.
6. 07-31 | Yosihealth | 7a906a04 | Clone `bitbucket.org/yosicare/api_application` → blocked. The shell can't answer the git password prompt (credential shared in chat — not copied), so the user had to clone in their own terminal.
7. 08-03 | Yosihealth | e6d20a64 | First DB query: latest 5 `yosi_emr.emr_appointment` rows for practice 111001. The table is `emr_appointment`, not `EMR_appointments`. Needed a Claude restart for the MCP.
8. 08-03 | Yosihealth | c88936b0 | "restart" only.
9. 08-05 | Claude | 8eaeaca8 | Added the `chrriedel/product-owner-skills` marketplace and installed `product-owner-agent-team-for-azure-devops`.
10. 08-05 | AdvancedMD | 5de65ea6 | User-story reviewer started; empty.
11. 08-05 | AdvancedMD | 16d45fc2 | **AdvancedMD product stories** (SCHED/IDNT/INTK/ELIG/PAY…) → section-by-section QA review: INVEST, gaps, ambiguity, DoR.
12. 08-07→08-14 | AdvancedMD | 3a764820 | Non-QA: Independence Day quiz app (Apps Script, then Lovable). Load-test attempt was blocked by the host's anti-bot (403). Claude refused to bypass it and ran one real end-to-end user instead.
13. 08-12 | AdvancedMD | 3a423251 | Quiz load test: 100 users at concurrency 20, 0 failures, ~700 ms registration.
14. 08-12 | AdvancedMD | 3b889415 | Quiz app rebuilt with Next.js+Supabase via subagents. Blocked on the user's Supabase credentials.
15. 08-17 | Yosihealth | a052abdb | **OKTA-PU-237** (Okta SSO on YCC dashboard; repos app_ycc, api_ycc, configuration_app, branch `feature/okta-sso`) → created QA folders, ran `/qa-only` on qaportal, checked the DB. **BLOCKED**: column `okta_user_id` is missing from `yosi_emr.practice_staff`, and `okta-schema-setup.sql` was not run on QA. Filed BLOCKER-001.
16. 08-19 | Yosihealth | 6a2fa4a0 | "Create login web app": empty.
17. 08-28 | Yosihealth | 1e0cf1f5 | "update all repos" (git pull loop over 11 repos).
18. 09-02 | Yosihealth | 69f6488a | **Privia Payments: description replacement, scope 1** → test cases as XLSX/CSV. The patient-facing balance label must be exactly "Outstanding Balance" (scheduling, intake, walk-in, on-demand; web and iPad), with no raw EMR text.
19. 09-07 | Yosihealth | aceef930 | Repo update.
20. 09-07→09-08 | Yosihealth | 41f22f34 | **AdvancedMD QA plan** (HTML artifact) plus `AdvancedMD_QA_Test_Cases.xlsx` in `Yosihealth\AdvamcedMD\`, later merged with IMPLEMENTATION_PLAN.md (13 engineering-plan defects). The user said "use this folder for all advancedmd works".
21. 09-09 | Yosihealth | df2c1b83 | AdvancedMD: `/init`, then an "Architecture & QA Discovery Report", a long Senior-QA-Architect prompt, and 57 test cases in XLSX (P0/P1/P2, auto-filter, 10 columns).
22. 09-10 | Yosihealth | e87e0d3c | **Tebra (emr_id 21) walk-in** "identity could not be verified" → root cause: `patientEMRDataValidate` has no Tebra branch.
23. 09-11 | Yosihealth | 81ce7431 | AdvancedMD Gantt → QA schedule sheet for one QA resource: QA starts the next business day after dev ends, using WORKDAY formulas. Runs Sep 11 → Nov 4.
24. 09-15 | Yosihealth | e2fa59e9 | Tebra (21) walk-in "no available slots" on **preprod** → `EmrConnectionLayer::getEmrModelInstance()` has no case 21, so it falls to `default: null`.
25. 09-17 | Yosihealth | 6b49cc1f | AdvancedMD module-wise Jira task bodies (13 modules: description, requirements, ACs), matched to the EMRAPI-645 screenshot.
26. 09-28→10-09 | Yosihealth | 4c083e16 | Repo pull; then an AdvancedMD **live browser QA** on practice 500001 (walk-in `qaapp ?pid=500001`, intake scripts `walkin.js`/`intake.js`). Report at `.gstack/qa-reports/qa-report-qaapp-yosicare-com-2026-10-09.md`.
27. 09-28 | Yosihealth | d3c222f1 | **AdvancedMD 14 task docs** (INTK-6/11, MSG-1, PAY-2, PLAT-1-7, SCHED-5, APPT-3, CHK-1, CHK-3, ELIG-1/PAY-1…) → 6 parallel read-only code-review agents. Found 7 release blockers and 13 high bugs, written to `AdvamcedMD/AdvancedMD_Code_Level_QA_Review_2026-09-28.md`. Then a live walk-in/intake/self-schedule run on 500001. The user disabled the OTP passcode setting to unblock it. "Enable flag from DB": INSERT was denied for `claude_reader`, so Claude handed the SQL to the user.
28. 09-29 | Yosihealth | ac9f8b4e | 500001 AdvancedMD walk-in popup → emr_id 17 is not wired into the walk-in slot or verify branches (`TabletTable.php:1984`, `VerificationTable.php:2220`).
29. 10-05→11-11 | Yosihealth | 83b2225b | Long session:
    - 10-05: intake pages missing (only CC-on-file shown) → caused by self-check-in mode (`enable_cc_on_file=Y` + `patient_self_checkin=Y`).
    - 10-07: AdvancedMD emergency contact name and phone push but the address doesn't → QA branch uses `POST /api/demographic/patientcontact`, and AMD drops the address.
    - 10-28: PHP 7.2→8.5 upgrade payment regression checklist (owners: Jeevesh = Athena, UrgentIQ, AdvancedMD; Anbu = other EMRs + Athena Privia), delivered as Excel.
    - 11-11: security assessment of intake and dashboard APIs (user enters the DOB), then a CSO audit: 6 Critical / 6 High / 8 Medium.
30. 10-22 | Yosihealth | ad767039 | AdvancedMD walk-in patient (Yosi id 11314925, EMR id 5163) shows only as a responsible party, not as a patient → `addpatient` response handling is suspect (`Patient.php:166/213`).
31. 10-23 | Yosihealth | 15940d81 | **PHP vulnerability-update regression checklist** across 14 QA members: 199 cases, including a 93-case Upload Tests sheet (images, PDFs, bulk) and 22 PHP/security checks.
32. 10-26 | Yosihealth | 53198f78 | **Athena vs AdvancedMD parity**: 127 features in 13 areas, only 10 at parity, 23 P0. Live DB checks were added after the VPN was connected, and the result was published as a filterable artifact for the dev team.
33. 10-26 | Yosihealth | 93d86dbe | **Athena SSO** asks for username/password on prod → cookie SameSite=None, CSP frame-ancestors and the launch redirect were verified as fixed server-side. A true end-to-end check needs an Athena user.
34. 10-26→10-28 | Yosihealth | c62d2ec2 | QA Athena dept 145 = Belfast (practice 1959031). Listed staff users for 500203. Made 200-, 10- and 13-page copies of a 70-page PDF for upload tests.
35. 10-28→11-19 | Claude | bc631ca4 | Preprod Page CMS PDF config for practice 111221 (600 pages, 10,000-character limit). 11-19: remove the extra pain-diagram pages in QA.
36. 10-28→11-05 | Yosihealth | ddac1f7b | **Page CMS bulk PDF-page config**:
    - 722205 preprod: 599 pages; 722204 done in the UI.
    - 722205: PDF→Registration page mapping, 5 iterations.
    - 998601 on `preprodinternal.revintake.com`: max-character fill and restore; 603 pages total, 400 new created, 0 failures.
37. 10-29 | Yosihealth | 3ab1e4cb | Preprod scheduling widget: book 10 patients with random data; stopped early by the user.
38. 11-06→12-07 | Yosihealth | ae138dce | Repeated "pull all latest repo to QA".
    - E-sign block traced to **CPT-2501**: commit 49a74f0 queries `emr_invite` on the app DB instead of the EMR DB.
    - 2FA OTP not triggering: no code cause on the path. The only recent change was YSC-269 (Bandwidth OAuth).
    - "pull CPT-2332": already in qa.
    - Reported who raised the last PR to qa.
39. 11-13 | Yosihealth | 878750fa | **UrgentIQ 400501**: checked-in patients vanish from the dashboard → all 7 checked-in appointments were soft-deleted by the visit webhook (`UrgentiqtoyosiTable.php`). RCA md written.
40. 11-13 | Yosihealth | 163734f5 | **Tebra 204001** cron runs but no appointments → the mapping is likely missing in `ycc_dashboard.customer_location`, and `claude_reader` has no SELECT there.
41. 11-14 | AdvancedMD | 3a4843e1 | Non-QA: Tamil book quiz prep (OCR, subagents).
42. 11-17 | Yosihealth | fdb2c0dc | Empty.
43. 11-17→11-26 | Yosihealth | 0769ec70 | **CPT-2332 Pain Diagram**, the biggest session (QA then preprod).
    - Rounds 1–12 on QA practice 101201 (reskin, on-demand, CMS, PDFs, phone sizes).
    - Defects D-01…D-29, open-defects file for dev, 5 practices configured, ADA check, quality score.
    - Preprod E2E on 822201 (English and Spanish, on-demand, PDF).
    - Final deliverables: Jira-ready test cases and `PainDiagram_Test_Report_QA_and_Preprod.xlsx` (49 TCs, 27 defects).
44. 11-19 | Yosihealth | 298822a6 | Reformatted the user's 8 pain-diagram bugs into their Bug ID / Module / Title / Steps / Severity / Priority / Status table.
45. 11-21→11-23 | Yosihealth | dc01412d | CPT-2332: compared the "PDF Pages active" toggle with "Append Pain Diagram in PDF" (`page_cms.master_practice_setting.append_pain_diagram_pdf`). On-demand link `od/v9k5753pkp` shows the `painDiagramOptions` not_allowed error (7 checks in `OndemandPainDiagramTable::checkVisit()`).
46. 11-23 | Yosihealth | 5ab66963 | Patient 77336 (lambda source) has no `yosi_app.patient_detail` row: the row is created lazily, and `od_type=p` skips the self-schedule path.
47. 11-25 | Yosihealth | 98288555 | Preprod pain-diagram PDF not pushed for patient 77734 → no `emr_push_results` row. Another check-in (21805) pushed `PAIN_DIAGRAM` fine, so the config works.
48. 11-30 | Yosihealth | 39e637d1 | "How to build a QA AI agent" (non-IT explanation). Filled a single invite on qaportal (QATest Agent…) and stopped before SEND SMS because no phone or email was given.
49. 11-30 | Yosihealth | a781d786 | Agent ideas, then scaffolded a multi-agent E2E regression framework in `Yosihealth/e2e-agent` (selector, runner, triage, defect, reporter; host-allowlist guard; SELECT-only DB oracle).
50. 11-30 | Yosihealth | 0b4df293 | Orchestrator plus sub-agents pattern (PHP sketch).
51. 11-30→12-01 | Yosihealth | 8fae5c9a | Built the **qa-agents** app (FastAPI+SQLite+React) at `http://127.0.0.1:8000`. Tabs: Jira analysis → Code+unit → QA test cases (EMR dropdown, flows, URLs, practice ID) → API testing → Load (needs approval) → Sign-off. QA and preprod environments. Plus an explainer doc.
52. 12-01 | Yosihealth | 9872302e | QA Page CMS 101201: added "Driver's license state" dropdown (50 states; Custom, EMR question; API endpoint Patients, table `emr_patient_additional_fields`, field `driverslicensestateid`; encrypted, required).
53. 12-01 | Yosihealth | 7b9f37fe | On-demand ID-card upload error RCA md. Most likely cause: new 2 MB / image-type validation in `ajax/upload.php`. Not confirmed.
54. 12-01 | Yosihealth | 17992166 | Empty.
55. 12-01 | Yosihealth | 67770718 | **CPT-2480 Athena DL / insurance prefill** → user demonstrated athena patient creation. Test patients 77843, 77845, 77846, 77847. Intake push passed; on-demand needs a manual "Push EMR"; image upload partly blocked (`ERR_BLOCKED_BY_CLIENT`).
56. 12-02→12-07 | Yosihealth | c6e5d948 | **CTS-1367** ticket summary, user-story read, code-in-QA check. Chat exported to `CTS-1367_chat_export.md`.
57. 12-04 | Yosihealth | 6d01ce24 | Empty.
58. 12-04 | Yosihealth | defbddd6 | **CTS-1727** secondary-insurance copay (api_cron `fix/CTS-1727-secondary-insurance`) → verified on QA 101201: only the primary copay is used. Scenarios 1 and 2 pass in Start Registration; scenario 2 also passes in Make Payment. Remaining fix-doc cases untested.
59. 12-04→12-07 | Yosihealth | 6499a309 | **CTS-1367** unsupported-insurance handling (US1 data integrity; US2 Flow 1 eligibility Off, Flow 2 eligibility On/OCR) on QA 101201 and 500203 (RTE) → test cases, Figma compare, bug sheet. Retest of 5 Jira issues: all fixed, with new BUG-12 and BUG-13–17. Posted a Jira comment with md+xlsx, assigned to Murugavel M, status set to **QA Failed**.
60. 12-07 | Yosihealth | fb73cc1e | Installed the athena-testdata skill (setup asked for a client secret, which the user entered), fixed InvariantCulture date bugs. Created patient 77948 (dept 159 / provider 168) with appointments 24207612 and 24207613.
61. 12-07 | Yosihealth | d006db24 | Posted "QA testing has been completed successfully on the QA server. Please proceed with moving the changes to the PreProd server." on **CTS-1727, CPT-2480, CTS-1073** (QA passed).
62. 12-08 | Yosihealth | 9514abfa | **SSL update** check: QA now accepts TLS 1.2+1.3 (X.509 v3). Preprod's old-cert hosts are TLS 1.2 only; `preprod` and `preprodsecure` have the new cert.

(63. 12-08 | 6e62f6a2: current session, excluded.)

**Subagent transcripts (45)** belong to:
- 16d45fc2: story review.
- 3a4843e1: book OCR (non-QA).
- 3b889415: quiz build (non-QA).
- 1bc50639: Okta deliverables.
- 8eaeaca8: GitHub marketplace.
- 41f22f34: implementation-plan extraction.
- 53198f78: 6 parity audits.
- 83b2225b: payment/PHP upgrade audits plus 4 CSO phases.
- 8fae5c9a: qa-agents backend and UI.
- d3c222f1: 6 AdvancedMD code reviews plus a traceability matrix.
- df2c1b83: architecture discovery.
- e2fa59e9 and e87e0d3c: Tebra searches.

All the code-review agents were briefed **READ-ONLY** (no edit, checkout, reset or push; only `git show origin/<branch>:path` and `git log`).

---

## 2. Workflows the user instructed or demonstrated

### 2.1 Environments and hosts

| Purpose | QA | Preprod |
|---|---|---|
| Practice dashboard (staff) | `https://qaportal.yosicare.com/` (`/index`, `/login`, `/ondemand_dashboard_list`, `/batch_invite`, `/payment_summary`, `/patient_chat`, `/survey`, `/survey_report`, `/metrics_reports`, `/users`) | `https://preprodportal.yosicare.com/` (same paths) |
| Internal: Page CMS / onboard | `https://qainternal.yosicare.com/page-cms/{login,index,dashboard,registration,on-demand,pdf,practice,rte_eligibility}`, `/onboard/practice_edit.php?pid=<pid>` | `https://preprodinternal.yosicare.com/page-cms/...`. RevIntake brand: `https://preprodinternal.revintake.com/page-cms/pdf` |
| Patient app (walk-in) | `https://qaapp.yosicare.com/?pid=<practice_id>` | `https://preprodapp.yosicare.com/?pid=<practice_id>` |
| Intake app | `qaapp.yosicare.com/reskin/index.php`, landing `qaapp.yosicare.com/landing.php?action=[confirmed|cancelled|]&invite_id=<hash>&lang=en|sp&source=Email|SMS|selfschedule` | `preprodapp...` (same) |
| Short links | Intake `https://qaapi.yosicare.com/r/<code>[?s=Email&key=MSG_1]`, on-demand `https://qaapi.yosicare.com/od/<code>` | `https://preprodapi.yosicare.com/r/<code>`, `/od/<code>` |
| Self-schedule widget | `https://qaschedule.yosicare.com/<32-hex key>` (append `?lang=es` for Spanish); API `qascheduleapi` | `https://preprodschedule.yosicare.com/<key>` |
| Cron API | `https://qacronapi.yosicare.com/athena/v1/processchanged?practice_id=<pid>` | `https://preprodcronapi.yosicare.com/athena/v1/processchanged?practice_id=<pid>` |
| Other APIs | `qasecure.yosicare.com/api/payment/v1/`, `qasecure.../api/ajax/getstatelist`, `qadashboardapi`, `qasettingsapi`, `qainternalapi.yosicare.com/onboard/logs/v1/logs` | — |
| Prod (SSO check only) | `https://dashboard.yosicare.com/login.php?launch=…&iss=…` | — |
| Athena sandbox | `https://preview.athenahealth.com/1/2/login.esp` (practice 1959031; app frameset `/1959031/2/globalframeset.esp`) | same |
| AdvancedMD API | `https://providerapi.advancedmd.com/api/api-801/YOSI`, `https://wc-api-801.advancedmd.com/api/` | — |
| Jira | `https://yosicare.atlassian.net/browse/<KEY>` | — |
| Figma (CTS-1367) | `figma.com/design/KldQ3jBE3nfDdB0oaOtDFH/CPT-CTS` | — |
| DB | `yosi-qa-cluster…us-west-2.rds.amazonaws.com:3306` through MCP `mysql-qa` (user `claude_reader`, read-only). **VPN (OpenVPN) required.** | MCP `mysql-preprod` |

### 2.2 Login and credential handling (shown repeatedly)
- The user's pattern: "u open the page, I will enter username and password". Claude opens the login page in the built-in Browser pane, the user types, and the user replies "Logged in" / "Signed in".
  - Seen in 0769ec70, ddac1f7b, 67770718, defbddd6 and 6499a309.
- Dashboard logins are yopmail-style users per practice, e.g. `500000qa@yopmail.com` (09-28) and `nonadminstaff@yopmail.com` (preprod, 11-24). Their passwords were pasted in chat (credential shared in chat — not copied). In the current setup the agent-juju `.env` holds them.
- Sessions expire often:
  - The dashboard logs out after about 15 minutes idle.
  - Page CMS returns HTTP 500 on a stale session.
  - When the Browser pane closes while waiting on the user, the session ends.
  - In each case, ask the user to log in again. Never type passwords.
- OTP or passcode codes (patient 2FA, athena):
  - Claude does not type them, even when the user pastes one (09-28).
  - The user enters the code in the pane, or turns off the practice's passcode option ("i have turned off the passcode option now retry all", 09-28).
  - "I'll solve CAPTCHA" / "i will enter the otp" (12-01): the user handles CAPTCHA and OTP themselves.
- Patient DOB entry on intake or on-demand links: the user gives the DOB with the link (e.g. `01011990`, `10/05/1982`, `04/18/1994`). Claude types it into the masked field.

### 2.3 Repo sync ("pull all latest repo to QA")
- Asked about 15 times (08-28, 09-07, 09-28, 10-05, 10-12, 10-21, 10-26, 10-28, 11-06, 11-11, 11-17, 11-21, 11-23, 12-01, 12-02, 12-07).
- The 11 repos under `C:\Users\Jeevesh\Yosihealth`: `api_application api_cron api_internal api_schedule api_ycc app_application app_internal app_schedule app_ycc configuration_app payment`. Also `Privya payment`.
- Branches: `qa` is the QA working branch; `master` is live. `payment` uses `yosi_master`. AdvancedMD feature work was on `feature/advancedmd-integration`.
- Loop: `for d in …; do GIT_TERMINAL_PROMPT=0 git -C $d pull --ff-only; done`.
- Remote `qa` gets rebuilt periodically (11-06, 11-17, 12-01), so the local branch diverges and `--ff-only` fails.
  - 11-06 recovery:
    - Saved the old branch as `backup/qa-local-YYYYMMDD`.
    - Stashed local edits (app_ycc `dashboard/login.php`, `dashboard/sso/athenaSso.php`; configuration_app `front-end-config/dashboard/config.php`).
    - `git reset --hard origin/qa`.
  - Later the permission check blocked the hard reset. Claude gave the user the command to run themselves:
    `for r in …8 repos…; do git -C $r reset --hard origin/qa; done`
- After a pull, the report always includes:
  - a per-repo table: new commits, HEAD hash, ticket/PR, age;
  - any migrations that need action;
  - "who raised the last PR to qa" via `git log origin/qa --format='%h %ad %an %s'`.
- To find which ticket or developer caused a regression: `git log origin/qa --grep=<ticket>` and `git diff <c>~1 origin/qa -- <file>`, then name the ticket, commit, PR and developer (11-06: CPT-2501, PR #179).

### 2.4 Creating test patients and appointments
- **Dashboard Single Invitation** (QA/preprod portal), the most reliable path on preprod:
  1. Menu `#menu-invite` → `a.singleinvite` → modal `#collection_singleinvite`.
  2. Fields: `fname`, `lname`, `dob_datepicker`, `gender`, `phone` (valid NANP, not 555), `email` (yopmail), `invite_datetimepicker` (must be **future**, in ET), `appointmentType` (e.g. Quick Wellness Check = 1609 on preprod; "YOSI TEST Appointment" on QA), `provider` (required).
  3. Send. Type the date text and blur, because the picker overlays the Send button; click Send with JS if needed.
  4. Ask before clicking SEND SMS. The user must supply a phone/email they control (11-30).
- **Self-schedule widget**:
  - QA 101201: `qaschedule.yosicare.com/5b417b5f3a8f364bd923b5326ed3f447`, booking a **Quick Wellness Check**. User rule: "always skip payment", "use new patient details".
  - Flow: Screening → Location → Schedule → Your info (insurance on this page). Then payment, which is skipped.
  - 500203 (RTE): `qaschedule.yosicare.com/e341250016e964f90c4378a18eb65f53`. Its screening differs by session. The default provider benci_ben has no slots, so pick another provider.
  - Preprod 822201: `preprodschedule.yosicare.com/167088738f2146715796a9893ee684b69af8` had **no QWC slots** (11-24), so Single Invitation was used instead.
- **Walk-in**: `qaapp.yosicare.com/?pid=<pid>` (Reason for visit → provider → demographics → verification).
  - Returning patients hit OTP verification ("I do not recognize this phone or email" creates a new patient).
  - Preprod walk-in cannot create new patients (11-24).
- **Athena sandbox patient** (CPT-2480, CTS-1727):
  - The user demonstrated in `preview.athenahealth.com`: Patient Registration → Add Policy (member ID, copay, click **Add Policy**) → Calendar provider tab (Crane_Frasier, QWC15 slots) → Book Appointment (search patient by ID → Review).
  - Rule: "dont do any changes in insurance page just add member id, add copay amount and click policy".
  - The pane auto-cancels athena's member-ID `confirm()`, so the user added the policy from another browser.
  - Athena 403 "Error code 201303" after Book Appointment clears after re-login. Don't bypass it.
  - The **athena-testdata skill** (since 12-07) replaces UI creation:
    - `athena.ps1 new -DepartmentId 159 -ProviderId 168`
    - `athena.ps1 returning -PatientId N`
    - plus `reschedule`, `cancel`, `insurance`, `copay` (UI/Playwright), `claim`, `pastdue`, `privacy`.
- **Pull athena appointment into Yosi**: after booking in athena, hit the cron `…cronapi.yosicare.com/athena/v1/processchanged?practice_id=<pid>`. The user said this on 12-04: "once app created run this cron". Then check the dashboard or DB.
  - Gotcha: the insurance/copay update path (`patientInsuranceUpdate`) only fires for **new** appointments (`AthenatoyosiTable.php` ~line 1000). Every retest needs a NEW appointment.
- **AdvancedMD**: QA practice 500001 (office key 991569). Use test patients that already exist in the AMD sandbox (e.g. ADAM TESTPATIENT, DOB 12/12/1990, 09-28). New charts come from walk-in.

### 2.5 Getting the intake link
- User-demonstrated (12-01 and 12-04): on the dashboard, **hover the patient name** → popup → **Intake reminder** → message history (Send email / Send text) → take the link from the sent message.
  - Or the row's `.reminder-btn` (`data-inviteid` = landing hash). Language radio `send_patient_lang` (1 = EN, 2 = ES); send with `.send_template_btn`.
- Take the DOB from the patient-name hover ("use patient from dashboard and take dob from patient name hover", 12-04).
- The landing page offers Complete Check-In / Make Payment / Re-schedule. `action=confirmed` gives "Start Registration"; Spanish shows "Iniciar registro".
- Opening a `/r/` link redirects to `landing.php?action=confirmed`, which **confirms the appointment on load** (09-28 side effect).
- `/r/<hash>` 404 fallback: use `landing.php?...&invite_id=<hash>`.
- DB alternative (read-only): `yosi_emr.emr_invite.invite_web_app_link` / `invite_email_link` / `invite_sms_link` / `payment_web_app_link`, joined `emr_invite.appointment_ref_id = emr_appointment.id`.

### 2.6 Intake (reskin) run
- Steps: about 17, e.g. Demographics … ROS/Health History … Consent Forms → **Pain Diagram (step 14)** → E-Sign → Payment.
- Blockers and fixes:
  - ROS required: tick "I do not have any of these symptoms" and enter 0 for weight gain/loss.
  - Health History confirm: "Yes, I want to proceed".
  - Consents: tick the boxes. Consent to call/text are **patient consents**, so leave them to the user (12-01).
  - The state field takes 2 characters (NY).
  - E-Sign "Submit & Continue" stays silent unless `#ctlSignature_status` = "Signature OK". Strokes must land inside `#ctlSignature` (re-measure after scroll) with enough stroke data (about 11.5k+). Otherwise the user signs ("You sign manually" → "Signed, continue").
- Payment: "Skip payment" / "Pay Later". Never enter card details. The user does any real pay step.
- Refreshing the intake page ends the session ("Your session expired"). Reopen the link and DOB. Never run the same invite in parallel.
- After completion, verify on the dashboard: intake status popover → "See History", and "View completed forms" (pdf.js iframe `#view_form_pdf_iframe`; text via `PDFViewerApplication`). The PDF generates in about 30 s–2 min.

### 2.7 On-demand flow
- The dashboard on-demand list sends a form (e.g. Demographics or Pain Diagram) to an **existing** patient.
  - The patient-search widget is two-part (field: Last Name / Patient Id, then text) and unreliable. The user sends the form, or Claude uses Single Invitation instead.
- Link `qaapi.yosicare.com/od/<code>` → Language → Click to Start → DOB → pages → E-Sign → Thank You.
- Completed on-demand forms need a **manual "Push EMR"** button click to reach athena. Intake pushes automatically (12-01).
- On-demand PDF: `button.ondemand_view[data-inviteid]` → `#ondemand_view_form` → "Access PDF" triggers generation.

### 2.8 Page CMS configuration (classic Registration Settings)
1. Log in, then pick the practice at `/page-cms/index`: type the ID into select2 and click the match.
2. `/page-cms/registration`:
   - Workflow Groups (`#collapseOne`, "+ Add workflow group", toggles for Appt Type/ID and Provider).
   - Registration Pages accordion: `select2_workflow_N` (Display page for), `select2_page_category_N` (category 47 = Pain Diagram, which auto-creates 3 default questions), `.singlepgsave` "Update Changes", trash plus `#delpg-ok-btn`, `#add_new_reg_page` → Create (`.create_btn`).
   - Questions are added through the `#configure_question` modal with type Custom.
3. Cloning a page: use the clone option, then send a single invite and verify the flow (11-19).
4. Gotchas:
   - Selects load asynchronously (wait 8–10 s).
   - "Display page for" works only after a reload once the category is set.
   - Header active toggle OFF opens a modal; it needs a real click plus confirm.
   - Age/gender filters need `additional_filter_flag` toggled first.
   - "Display page for" is required. A new workflow group with no appt types or providers shows the page in no real patient flow.
5. PDF pages (`/page-cms/pdf`, or Additional Settings → PDF Pages):
   - Bulk config pattern: user configures page 1, then Claude applies the same to all pages (random unique name, Folder, File Name, Notes, Active).
   - Test a batch of 3 first, then batches of about 20 with a no-double-send guard. Stop at the first error, then verify by re-reading the list from the server.
   - New pages have no IDs until saved (998601).
   - Character-limit tests: fill each field to max (10,000 per page), save, then restore.
6. Practice settings (`/page-cms/practice`), Intake section:
   - CTS-1367 settings ids 6180–6198 (`ins_unsup_*`); "Allow continue with unsupported" = 6185.
   - `/page-cms/rte_eligibility` (500203: Orbit location 5922, Eligibility Source Orbit, insurance-card OCR ON).
7. Onboard (`/onboard/practice_edit.php?pid=…`): Insurance Meta Update Yes/No, eligibility check. The user said "Check Onboard first" (12-04).
8. EMR question example (12-01): API Endpoint Patients, table `emr_patient_additional_fields`, field `driverslicensestateid`, Encryption ON, Required ON.

### 2.9 EMR verification patterns
- **Athena**:
  - After the intake push, check `yosi_tracking.emr_push_results` (results JSON, `PAIN_DIAGRAM: {"status":"sent","document_id":…}`, `$.athena_patient_details_response[0].patientid`).
  - Then check in the athena UI (patient chart / documents / insurance).
  - The pain PDF push runs only after the main PDF push. It needs the S3 file `<checkin_id>/Pain_Diagram_<checkin_id>.pdf` and `pain_diagram_emr_setting` active (location clinical).
- **AdvancedMD**:
  - Check Audit History in AMD for "YOSIAPI".
  - Responses are logged in Mongo (encrypted), not readable from MySQL.
  - Emergency contact goes via `POST /api/demographic/patientcontact` (qa branch).
  - Cancel sends reason `23` by default (blocker B1).
- **UrgentIQ** (400501): webhook rows `yosi_emr.urgentiq_webhook_requests`, `yosi_tracking.emr_appointment_tracking`.
- **Tebra** (21): `yosi_emr.tebra_credentials`, `ycc_dashboard.customer_location` (yosi_location_id → customer_code 10102/10103).
- **SSO checks** (Athena SSO, 10-26): verify with curl:
  - cookie `SameSite=None; Secure; HttpOnly`;
  - CSP `frame-ancestors 'self' https://*.athenahealth.com https://*.yosicare.com`;
  - `login.php?launch=&iss=` returns 302 to athena `/authorize`.
  - State that the true end-to-end check needs a real athena user.
- **SSL/TLS check** (12-08): per host, certificate X.509 version, accepted TLS versions and default cipher. QA vs preprod in a table.

### 2.10 Ticket workflow (Jira)
1. Read the ticket. The user logs in to Jira in the pane, or connects Jira; earlier Claude needed the user to paste details.
2. Read the attached user-story docx, md, pdf and Figma. Extract docx with PowerShell ZipFile because Python is missing.
3. Check the code has moved to QA: `git log origin/qa --grep=<KEY>` across repos ("is this task is moved to QA? check the repos and do a code testing").
4. Create test cases from story, ACs and comments ("create testcase using the user story and if needed read the comments and acceptance criteria").
5. Execute on QA. "If any bug, create bug sheet with dashboard in it" (an xlsx with a summary dashboard).
6. Retest when dev says it's fixed ("I have posted an issue in the jira ticket and dev informed they fixed").
7. **Before posting to Jira, show the draft and wait**: "what u will post show me once i approved then u post" (12-07).
8. Post the comment, tag the developer, attach the md and xlsx ("comment as find the below issues and post this issues as an md file in the comments with xl sheet"), assign, and transition (QA Failed). On pass, post the standard text: "QA testing has been completed successfully on the QA server. Please proceed with moving the changes to the PreProd server."
9. Reload and verify the comment shows exactly once. Report any accidental side effects (an accidental 👍 reaction on CPT-2480, 12-07).

### 2.11 Pain Diagram (CPT-2332) specifics
- QA practice 101201. Hosts: reskin and `/ondemand`, CMS `qainternal`, PDFs on `qaportal`. Preprod practice 822201.
- Feature branch `feature/CPT-2332-pain-diagram` (Micheal J), in 5 repos.
- Front end: `pain-diagram.js`, `pain-diagram-body.js`, `pain-diagram.css`; endpoint `reskin/ajax/pain-diagram-action.php`.
  - Regions are `.pd-svg g[role=button]` (17 per view, 11 regions).
  - Popover `#pd-sheet` / `#pd-sheet-body`, buttons `#pd-sheet-save` (disabled until valid), `#pd-sheet-close`, `#pd-sheet-cancel`.
  - Cards `.pd-card` / `.pd-card-where`, toggle `.pd-toggle-btn`, delete confirm `.pd-btn-danger`, Undo toast 10 s.
- Spec (Mapping v3):
  - ↔ choices carry to the other view.
  - Whole head / Whole neck exclusive.
  - Patient's own left/right side.
  - Fingers and Toes open a text box.
  - Up to 5 choices plus Other.
- Test rounds the user asked for:
  - full UI scenarios;
  - all body parts (parent/side/children) vs the doc;
  - the ↔ flow;
  - 2 pain pages;
  - custom questions of all field types plus PDF;
  - 10–15 pain pages with different configs;
  - single invite plus phone view (iPhone/Android/Safari sizes via `resize_window`);
  - on-demand;
  - ADA/a11y;
  - a score out of 10 vs existing pages;
  - QA then preprod E2E (English and Spanish, PDF, dashboard, CMS read-only).
- Deliverables: `Pain_Diagram_QA_Test_Report.md`, `Pain_Diagram_Pass_Fail_Report.md` (rounds), `Pain_Diagram_Open_Defects_for_Dev.md`, `Pain_Diagram_QA_Evidence\`, `PainDiagram_Test_Report_QA_and_Preprod.xlsx`.

### 2.12 CTS-1367 and CTS-1727 specifics
- **CTS-1367** (Insurance Meta Update; go-live 12-10; assignee Murugavel M; author of the story Sivaranjitha V):
  - US1: when Meta Update = No, patient/EMR insurance must never enter the practice custom list (`insurance_master` group).
  - US2: CMS "Allow" setting, Flow 1 (eligibility Off) / Flow 2 (eligibility On, OCR, E&B column).
  - Hidden popups `cts1367_ins_popup` and `cts1367_elig_result_popup`, `.cts1367-pinned` (sticky on mobile 375).
  - Practices: 101201 = insurance group 2143; 500203 = group 2209 (RTE).
- **CTS-1727** (api_cron `AthenatoyosiUpdateDetailsTable.php` `insuranceupdate()` uses primary `sequencenumber` 1 only, plus `resetAppointmentCopay()`):
  1. Athena patient with primary/secondary copays.
  2. Book QWC with Frasier Crane.
  3. Run the processchanged cron.
  4. Dashboard Co-Pay.
  5. Intake via **Start Registration** and via **Make Payment**.
  6. DB `emr_appointment.copay_amount` plus `practice_payment_pastdue` (category 1 = copay).
  - Test data:

    | Scenario | Patient | Primary | Secondary | Appt id | Expected copay |
    |---|---|---|---|---|---|
    | 1 | 77932 | $0 | $12 | 21651706 | $0 |
    | 2 | 77932 | $20 | $12 | 21651704 | $20 |
    | Make Payment | 77933 | $20 | $12 | — | $20 + $150 consulting = $170; $12 nowhere |

### 2.13 Document deliverable patterns
- Test cases in XLSX or CSV with QA columns: TC ID, Requirement, Scenario, Preconditions, Steps, Test Data, Expected, Priority (P0/P1/P2, colour-coded), Type, Automation, Status, Linked defect, Evidence. Auto-filter on.
- RTM and scenarios in DOCX, written for "QA understandable" readers.
- Jira-ready test-case docs; Google Sheet requests are delivered as `.xlsx` with import steps.
- Bug tables use the user's exact columns: `Bug ID | Module | Title | Steps to Reproduce | Severity | Priority | Status`.
  - Severity scale: Critical / Major / Moderate / Minor / Trivial.
  - Priority: P0 Blocker / P1 High / P2 Medium / P3 Low.
  - All start as Open.
- RCA as an `.md` in `Yosihealth\` ("give me md file for this issue", "give as a md file", "open the file folder"):
  - evidence;
  - timeline;
  - root cause with file:line;
  - fix options;
  - recovery SQL that is **not run**;
  - retest and regression steps.
- QA plans for a single resource: dates from the dev Gantt, with QA starting the next business day.
- Team regression checklists: owners assigned by QA team member, with sheets Instructions / Team / Module Assignment / Checklist / Upload Tests / Test Data / PHP & Security / Bug Log.
- Reports for the dev team are published as private claude.ai artifacts (the user shares them).

---

## 3. SQL used for verification (de-duplicated, read-only)

All queries were run through `mcp__mysql-qa__execute_sql` / `mcp__mysql-preprod__execute_sql`. **The parameter is `query`, not `sql`.** Explore unknown columns with `information_schema.COLUMNS` first. Table names below are `schema.table`.

### 3.1 Practice / EMR config
- `yosi_emr.practice`: practice_id, practice_name, emr_id, emr_practice_id, emr_department_id, emr_department_name, active_status, reskin_flag, practice_user_verify_type, meta_insurance_update, invite_eligible_check, insurance_update_cron, practice_insurance_group_id, practice_timezone_id, delete_flag. Used to identify the EMR of a practice (500001, 500203, 400501, 204001, 101201).
  `SELECT practice_id, emr_id, emr_practice_id, emr_department_id FROM yosi_emr.practice WHERE practice_id='400501';`
- `yosi_cms.master_emr` (id, emr_name, emr_access_name): EMR id list. See 6.2.
- `yosi_cms.master_practice_setting` (id, setting_access_name, setting_name, setting_type) ⟷ `yosi_cms.practice_setting` (practice_id, setting_id, setting_value, required_flag, default_show_flag, delete_flag). Used for flag checks: `payment_gateway`, `collect_payment`, `enable_cc_on_file`, `cc_on_file_gateway`, `update_cancel_to_emr`, `update_confirm_to_emr`, `allow_appointment_cancellation_yosi`, `ins_unsup*`, `append_pain_diagram_pdf` (in `page_cms.master_practice_setting`).
  `SELECT m.id, m.setting_name, p.setting_value FROM yosi_cms.master_practice_setting m LEFT JOIN yosi_cms.practice_setting p ON p.setting_id=m.id AND p.practice_id=500203 WHERE m.id BETWEEN 6180 AND 6198;`
  - Setting ids differ by environment: the AMD "cancel" flag is id 449 on QA and 444 on preprod; "Can Yosi Read Cancel Details from EMR" is 448 on QA.
- `yosi_emr.athena_department` (emr_practice_id, emr_department_id, department_name, provider_group_name, active_flag): dept 145 lookup.
- `yosi_emr.practice_staff` (id, practice_id, name, email, role, super_admin, staff_status); `yosi_emr.staff_multi_practice`, `staff_multi_practice_ycc` (staff_id, practice_id, staff_is_admin); `yosi_customer_config.practice_user`. Used to find dashboard users for a practice.
- `yosi_customer_config.practice_detail`, `practice_cron_stop_log`, `practice_location`; `yosi_emr.practice_emr_detail`, `practice_location`; `yosi_emr.athena_cron_practices`. Used to debug a cron that isn't fetching.
- `ycc_dashboard.customer_location` (yosi_location_id → customer_code), `ycc_dashboard.master_customer`, `yosi_emr.tebra_credentials` (yosi_customer_code, wsdl_url, last_cron_run_at, cron_in_progress): Tebra cron. `claude_reader` is denied on ycc_dashboard.
- `yosi_emr.emr_appointment_status` (emr_id, appointment_status_value, emr_invite_appointment_status, validate_checkin_flag), `yosi_emr.emr_invite_status` (emr_id, field_operator, field_condition, field_map, field_value): status mapping parity between Athena (1) and AMD (17).
- `yosi_cms.master_endpoint` ⟷ `yosi_cms.emr_field_mapping` (endpoint_id, emr_id, emr_key, emr_field_name, emr_table_name) ⟷ `yosi_cms.master_question` (yosi_field_name, yosi_table_name); also in `page_cms.*`. Used to check which questions push to the EMR.
- `yosi_emr.advancedmd_custom_templates` (office_key='991569', template_type, yosi_field_name, template_id, field_id); `advancedmd_appointment_slots` (practice_id, start_date, appointment_status='O', delete_flag); `advancedmd_columns`, `advancedmd_blocksandholds`, `advancedmd_changed_cron`; `yosi_selfschedule.advancedmd_appointment_freeze` (selected_flag, schedule_id): AMD slot freshness and double holds.

### 3.2 Patients, invites, appointments
- `yosi_emr.emr_patient`: id, practice_id, emr_id, emr_practice_id, patient_id, patient_id_external, first_name, last_name, dob (**encrypted but deterministic**: the same DOB gives the same ciphertext, so you can match on it), gender, source (e.g. lambda), delete_flag, date_created.
  Duplicate-chart check:
  `SELECT COUNT(*) dup_groups, SUM(n) FROM (SELECT COUNT(DISTINCT ep.patient_id) n FROM yosi_emr.emr_patient ep JOIN yosi_emr.practice p ON p.practice_id=ep.practice_id AND p.emr_id=17 WHERE ep.delete_flag='N' AND ep.patient_id<>'' GROUP BY ep.emr_practice_id, ep.first_name, ep.last_name, ep.dob HAVING n>1) x;`
- `yosi_emr.emr_patient_tracking` (patient_id, appointment_id, source): how a patient was created.
- `yosi_emr.emr_appointment`: id, appointment_id, practice_id, patient_ref_id, appointment_date, appointment_time, appointment_status (f = future, x = cancelled…), emr_appointment_status, copay_amount, delete_flag, date_created, date_modified.
- `yosi_emr.emr_invite`: id, practice_id, patient_ref_id, appointment_ref_id (= emr_appointment.id), yosi_patient_id, old_yosi_patient_id, appointment_status, invite_status, dashboard_status, is_walkin, yosi_checkin_id, invite_web_app_link, invite_email_link, invite_sms_link, payment_web_app_link, invite_unique_id, delete_flag.
  Latest invites for a practice:
  `SELECT id, practice_id, patient_ref_id, appointment_ref_id, invite_web_app_link, invite_status, date_created FROM yosi_emr.emr_invite WHERE practice_id IN (101201,500203) ORDER BY id DESC LIMIT 15;`
- `yosi_app.patient_detail`: yosi_patient_id, invite_id, od_invite_id, patient_source, patient_type, patient_insurance_id, names, dob, emergency_* and guarantor_* fields. Created lazily (5ab66963).
- `yosi_app.patient_checkin`: id, patient_id, practice_id, invite_id, emr_patient_id, emr_appointment_id, eligible_check_flag, emr_push_flag (N/Y), emr_push_date, encounter_id, signature_path, pdf_path.
  Push health by EMR:
  `SELECT e.emr_id, c.emr_push_flag, COUNT(*) n, MAX(c.emr_push_date) FROM yosi_app.patient_checkin c JOIN yosi_emr.practice e ON e.practice_id=c.practice_id WHERE c.date_created > NOW() - INTERVAL 30 DAY GROUP BY 1,2;`
- `yosi_app.patient_invite_page_mapping`; `yosi_app.relationship` (id, emr_id, name): AMD relationship codes.
- `yosi_emr.visits`, `yosi_emr.urgentiq_webhook_requests` (event_type, appointment_id, visit_id, yosi_status, request), `yosi_tracking.emr_appointment_tracking` (appointment_id, appointment_status, delete_flag, source, trigger_event): UrgentIQ vanishing patients. Also checked `information_schema.TRIGGERS` on emr_appointment, emr_invite and visits.

### 3.3 EMR push / logs
- `yosi_tracking.emr_push_results`: id, yosi_checkin_id, invite_id, emr_id, status, failure_reason, results (JSON text), created_date / date_created.
  `SELECT id, yosi_checkin_id, invite_id, status, failure_reason, LOCATE('PAIN_DIAGRAM',results) pain_pos, LEFT(results,1200) FROM yosi_tracking.emr_push_results WHERE yosi_checkin_id IN (SELECT id FROM yosi_app.patient_checkin WHERE practice_id=822201 AND id>=21790) ORDER BY id;`
  AMD emergency: `JSON_EXTRACT(results,'$.emergency')` with `emr_id=17`.
- `yosi_tracking.cron_api_log`: was empty on QA. `yosi_tracking.pci_server_log` (api_action, paid_via, response_json $.respstat/$.resptext, yosi_response_json): CardConnect/PCI.
- `page_cms.pain_diagram_emr_setting` / `yosi_cms.pain_diagram_emr_setting` ⟷ `master_pdf_location` (emr_pdf_location_id, location_access_name): pain PDF push config.

### 3.4 Pain diagram (CPT-2332)
- `yosi_app.patient_pain_area`: id, patient_id, invite_id, od_invite_id, page_id, practice_id, entry_uid, entry_type, view, area (encrypted), details (encrypted), sort_order, delete_flag (soft delete), date_created, date_modified.
- `yosi_app.pain_diagram_page_event` (session_uid, invite_id, od_invite_id, practice_id, event_type, created_at).
- `yosi_cms.master_pain_body_part`, `yosi_cms.master_pain_where_option` (body_part_key, view_side, label, sort_order, active_flag, practice_id 0 = global), `pain_diagram_default_question`, `pain_diagram_default_option`.
  `SELECT body_part_key, view_side, GROUP_CONCAT(label ORDER BY sort_order) opts FROM yosi_cms.master_pain_where_option WHERE active_flag=1 AND (practice_id IS NULL OR practice_id IN (0,101201)) GROUP BY 1,2;`
- CMS pages: `yosi_cms.practice_page` (id, page_category_id, page_active_flag, page_required_flag), `yosi_cms.page_question` (page_id, question_id, question_name, question_order, delete_flag), `yosi_cms.page_workflow_appttype_provider` (page_id, delete_flag), `yosi_cms.practice_workflow`, `yosi_cms.master_page_category` (page_access_name='pain_diagram').
- On-demand: `yosi_ondemand_forms.invite` (id, practice_id, emr_invite_id, yosi_user_ref_id, patient_ref_id, delete_flag), `yosi_ondemand_forms.invite_pages` (od_invite_id, page_id), `yosi_ondemand_forms.practice_page`, `yosi_ondemand_forms.page_question`, `yosi_emr.ondemand_short_url` (short_url, od_invite_id, long_url containing `od_type=`), `yosi_emr.aws_resgistration_app_urls` (api_name, yosi_api_url).

### 3.5 Insurance / copay / payments
- `yosi_emr.insurance_master`: id, name, friendly_name, group_id, custom_flag, other_flag, status, delete_flag, date_created. This is the practice's custom list by group.
  `SELECT group_id, custom_flag, COUNT(*) n, MAX(id), MAX(date_created) FROM yosi_emr.insurance_master WHERE group_id IN (2143,2209) AND delete_flag='N' GROUP BY 1,2;`
- `yosi_emr.emr_insurance_details`: id, appointment_id (EMR master appt id), emr_patient_id, member_id, company_name, policy_number, payer_id, insurance_id, primary_flag, insurance_copay (blank or encrypted), delete_flag.
- `yosi_app.patient_insurance`: id, patient_id, invite_id, insurance_company, payer_id, policy_number, image_path, **unsupported_review_flag, insurance_review_reason** (new in CTS-1367), delete_flag.
- `yosi_emr.practice_payment_pastdue`: ppp_appointment_id, yosi_appointment_id, payment_category (**1 = copay, 3 = adhoc, 4 = RTE**), ppp_copay_id, ppp_copay_amount, ppp_total_amount, adhoc_amount, ppp_payment_status, block_edit, practice_payment_pastdue_delete_flag.
  CTS-1727 check:
  `SELECT a.appointment_id, a.copay_amount, p.payment_category, p.ppp_copay_amount, p.ppp_payment_status, p.practice_payment_pastdue_delete_flag FROM yosi_emr.emr_appointment a LEFT JOIN yosi_emr.practice_payment_pastdue p ON p.ppp_appointment_id=a.appointment_id WHERE a.appointment_id IN ('21651704','21651706');`
- Payment tables (PHP-upgrade regression, 10-28):
  - `yosi_emr.practice_payment` (practice_payment_created_on, payment_method, payment_transaction_type, payment_status, payment_completed);
  - `yosi_emr.practice_payment_mapping` (ppm_gateway, ppm_trans_type, ppm_trans_status, ppm_emr_update_flag, ppm_emr_update_response, ppm_ref_payment_id);
  - `yosi_emr.practice_payment_athena_push` (push_status, error_message, push_type);
  - `yosi_emr.practice_payment_cc_agreement`; `yosi_app.patient_athena_cc_payment`;
  - `yosi_emr.adhoc_payment_history`, `practice_payment_user`;
  - `yosi_selfschedule.schedule_payment` (emr_id, payment_success_flag, payment_failed_flag, payment_initiate_flag, payment_failed_count, yosi_appointment_id);
  - `yosi_tracking.emr_payment_tracking` (payment_amount, claim_details JSON);
  - `yosi_cms.master_payment_gateway`, `master_payment_gateway_cc_onfile`, `payment_error_code`.
  - Also a PCI check that card numbers are not stored in plain digits (`card_number REGEXP '^[0-9]{13,19}$'`, counts only).

### 3.6 Okta (OKTA-PU-237)
- `okta_sso_credentials` (okta_domain, okta_issuer, is_enabled, practice_ids, emr_id), `okta_sso_email_domains` (okta_credential_id, email_domain), `yosi_app.users` (okta_user_id). Expected `yosi_emr.practice_staff.okta_user_id`, which was missing.

### 3.7 Utility
- `SELECT NOW(), UTC_TIMESTAMP(), @@session.time_zone`: QA DB clock is UTC, about 5 h ahead of local ET display. The browser runs in IST.
- `information_schema.TABLES/COLUMNS` with `LIKE '%pain%'` / `'%insur%'` / `'%okta%'` for discovery. `SHOW DATABASES`: schemas include yosi_emr, yosi_app, yosi_cms, page_cms, yosi_tracking, yosi_selfschedule, yosi_ondemand_forms, yosi_customer_config, yosi_practice, ycc_dashboard, app_db.
- **Write attempt (do not repeat):** 09-28 (d3c222f1) the user asked "enable it from db". `INSERT INTO yosi_cms.practice_setting (...) VALUES ('500001', 449, 'Y', 'N', 'Y', 'N', NOW())` was rejected: "INSERT command denied to user 'claude_reader'". The correct handling is to give the SQL to the user or toggle it in the portal. Since 12-08 the memory rule forbids even trying.

---

## 4. User preferences and rules stated

- **DB is read-only** (12-08 memory, plus `claude_reader` grants). SELECT only. Never fake EMR push statuses. Give write SQL to the user, or create data through the app or the athena-testdata skill. Recovery SQL in RCAs is "not run".
- **Credentials:** the user types passwords and OTPs in the pane. Claude never types them, even if pasted. The user handles CAPTCHA.
- **Payments:** "always skip payment". Never enter card numbers. Use Pay Later.
- **Testing-only E2E rule** (user's E2E prompt, 11-23 and 11-24): "This is a testing-only exercise. Do not make any application, code, configuration, CMS, or business logic changes." CMS checks are **read-only** unless the user explicitly asks to configure.
- **Jira:** show the comment before posting ("show me once i approved then u post"). Tag and assign only when told. Move status only when told (QA Failed). On pass, use the standard comment text (2.10).
- **Ask-first actions:** sending SMS/email invites (needs a user-controlled phone/email), submitting walk-ins or forms that create or cancel appointments in QA or the EMR sandbox (the user said "yes all" on 09-28), cancelling appointments ("cancel all the appointments" was explicit).
- **Patients:** use new or random test patient details ("use random test patient details", "use new patient details"). Use yopmail emails and Testpatient-style last names. Report the IDs created. Leave patient consents (call/text) to the user.
- **Scope control:** the user stops runs abruptly ("stop", "enough stop", "no need to test this flow stop here pdf need to be work by dev team"). Stop immediately and summarise state.
- **Report formats:**
  - Pass/fail md reports per round.
  - "give only pain diagram related issues": filter to the ticket's scope.
  - Open-defects file for dev.
  - Bug sheet XLSX with a dashboard tab.
  - Jira-ready test cases.
  - "elaborated test case report in QA and preprod as a google sheet" (xlsx substitute).
  - Score out of 10 vs existing pages.
  - Explain defects in detail when asked ("what ur saying in D-15 can you explain in details").
  - Retest and list only still-open bugs.
- **Folders:** AdvancedMD work goes in `C:\Users\Jeevesh\Yosihealth\AdvamcedMD\` ("use this folder for all advancedmd works"). Ticket folders like `OKTA-PU-237\` with Test_Plan / Test_Cases / Test_Data / Test_Evidence / Defects_Bugs. RCA and report md files go in `Yosihealth\`.
- **Root-cause questions:** "check in the code and DB and say why", "give me the exact reason". The user wants evidence, not guesses (Claude said "I won't guess" when the DB was unreachable). Give file:line plus DB evidence, and name the ticket, commit and developer when asked "which ticket caused it / who is the developer".
- **Non-technical explanations** on request ("treat me as a non IT person").
- **Prefers localhost / defaults** ("go with defaults and run on my laptop at localhost").
- The user often types tersely with typos. They answer AskUserQuestion prompts with short labels ("Yes, scheduling", "Use on-demand", "CMS read-only check", "Final summary").

---

## 5. Gotchas and fixes discovered

**Environment / connectivity**
- QA/preprod DB needs **OpenVPN**. Symptoms: `getaddrinfo failed` (Errno 11001) or a `yosi-qa-cluster… timed out` error. Ask "connect VPN", then retry. The VPN also drops mid-session (12-04).
- MCP connection woes on day 1 (07-24): MCP showed connected with 0 tools. Debugged by running `start-mysql-mcp.ps1 QA` in the foreground. The script holds credentials; a read was blocked once (10-05), so don't read it.
- After MCP changes, Claude Code needs a restart (08-03).
- `claude_reader` lacks SELECT on `ycc_dashboard.*` and `page_cms.master_practice_setting` (it does have `yosi_cms`).
- Git: the shell can't answer HTTPS credential prompts. Set `GIT_TERMINAL_PROMPT=0`, and have the user clone or authenticate first.
- Hard `git reset` is blocked by the permission layer. Hand the user the command and back up the branches first.
- No PHP, no Python (`python -I` fails; `py` exists later with PIL/openpyxl), no `pdftoppm`, broken LibreOffice recalc.
  - Read docx via PowerShell `[IO.Compression.ZipFile]` or `unzip`/`sed`.
  - XLSX formulas recalc when opened in Excel.
- Playwright is at `C:/Users/Jeevesh/node_modules/playwright`. Node exists. `rg` was missing in one subagent, so `git grep` was used instead.
- Windows locale broke athena scripts' date formatting. Fixed with `ToString('MM/dd/yyyy',[cultureinfo]::InvariantCulture)` (12-07).
- PowerShell: run `.ps1` via `powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\...\x.ps1"`. A bare `$env:USERPROFILE\...` path is a parse error.

**Browser pane (built-in) quirks**
- The screenshot coordinate frame is 800 px wide and differs from the JS viewport (~742). Scale clicks by `800/innerWidth`. Screenshots lag, so verify state via JS or `read_page`.
- JS calls over 45 s time out (they keep running). Use background jobs plus polling, or IIFEs. Top-level `return` gives undefined. Guard concurrent loops with a RUNID.
- select2, nice-select and xdsoft/jQuery-UI pickers: `form_input` fails, and `.val().trigger('change')` is often not registered by the app. Use real clicks on option coordinates.
- SVG elements have no `.click()`. Use `dispatchEvent(new MouseEvent('click'))`. For pain regions use **real** taps: synthetic clicks open edit instead of the delete confirm.
- The pane auto-cancels `confirm()` (athena member-ID) and blocks some uploads (`ERR_BLOCKED_BY_CLIENT` on `upload.php` with two images). File pickers can't be driven, so the user uploads images.
- The pane closing while waiting for the user ends sessions. Keep working without long pauses. The dashboard has a 15-minute idle logout.
- `resize_window` widths under 768 emulate Android Chrome (Pixel) with touch. iOS Safari can't be emulated, so say so.
- Orphan `modal-backdrop` blocks taps. Remove via JS and log as an observation.
- Figma is blocked headless (CloudFront). A user-agent spoof was denied, so **never bypass bot protection**. In the pane: use the zoom menu and the layers panel to get node-id URLs.
- The athena preview login sometimes renders blank or navigation is denied; retry or use `preview_start` with the URL. Jira opened fine with `preview_start` plus the user's login.
- Claude in Chrome extension: an alternative when the pane is hidden (the user had to show the Browser pane to enter an OTP).
- Lovable/hosted sites return 403 to scripted load tests. Don't bypass; run real UI users instead (08-14).

**App behaviours (not defects, or known)**
- Intake refresh ends the session by design. Re-open the link plus DOB. Never share one invite between parallel runs (they got stuck on Demographics).
- Opening a `/r/` reminder link auto-confirms the appointment.
- Booked landing links lose content after the appointment time passes. Get new links.
- The dashboard default list shows the previous ET day. Re-pick the date.
- Single invitation: the date defaults to a past time ("Current Date & Time" error). Pick a future ET time; Provider is required.
- Invalid 555 phone numbers are rejected. Use a valid NANP format. The athena mobile number must be valid too (no 555; area/exchange digit not 0/1).
- Self-check-in links (`enable_cc_on_file=Y&patient_self_checkin=Y`) skip all intake pages and show only Card on File (10-05).
- An on-demand invite with only a pain page never creates `patient_detail`. `od_type=p` skips self-schedule creation.
- Preprod walk-in can't create new patients, and preprod scheduling had no QWC slots. Use Single Invitation.
- The athena insurance/copay update only runs for NEW appointments. Book a new one per retest.
- Athena claims always land in HOLD. Releasing a claim or transferring a balance is a UI-only action with no API.
- `emr_insurance_details.appointment_id` is the EMR master appointment id.
- E-Sign silent submit:
  - Root behaviour: `#ctlSignature_status` must read "Signature OK".
  - Machine strokes need about 11.5k+ of data inside the canvas bounds.
  - In 11-06 a real regression (CPT-2501, commit 49a74f0 using the app DB for `emr_invite`) also blocked it.
- Single-click DOB masked inputs garble typing. Click and type the digits, or Playwright `fill('MM/DD/YYYY')` plus a change event.
- The crop-image modal Save is a DIV (`div.common-action-btn.save`).
- The "Self" relationship requires the policy holder to equal the patient's details.
- Fixed popups have `offsetParent` null; use `getClientRects`.
- Classifier "no verdict" transient errors happen on some clicks; the action usually still applied, so re-check state.
- The safety classifier stopped one response when a pasted prompt asked for "full security assessment of every API" (11-11). Rephrase as the user's own-app testing with the user entering the DOB.

**Code facts found (useful for future RCAs)**
- EMR adapters switch on `emr_id` in many places:
  - `EmrConnectionLayer::getEmrModelInstance()` (api_schedule `Selfschedule/src/v2/Model/EmrConnectionLayer.php:79-98`) handles 1, 13, 17, 15, 7, 19. **21 (Tebra) is missing.**
  - Walk-in slots `TabletTable.php:1984-2042` handle 1, 15, 19 (**17 missing**).
  - Walk-in verify `VerificationTable.php:2220` handles 1, 13, 15, 19.
  - Walk-in check `$emr_id = 19` is an assignment, not a comparison (live bug, 10-26).
- The walk-in "no slots" text comes from practice setting `walkin_no_slot_available_ipad` (`reskin/ajax/walkin_slots.php:61`). Error texts come from `language_dynamic_fields` (e.g. `pvp_unable_to_create_appointment_msg`).
- AdvancedMD (09-28 blockers):
  - cancel reason hardcoded `23` (`Appointment.php:372`);
  - cancel always "success" (`YositoAdvancedMDTable.php:2067`);
  - SCHED-5 `cancel_appointment_id` unescaped (SQL injection / cross-patient);
  - walk-in DOB `Y-m-d` vs AMD `MM/DD/YYYY` causes duplicate charts;
  - `WalkinTable.php:1105` missing `use DateTime`;
  - `eligibility_source` not read (`LandingPageTable.php:125`, always orbit);
  - Mongo `catch(Exception)` missing the backslash;
  - RateLimiter `getappts` case mismatch.
- UrgentIQ 400501: the visit webhook soft-deletes checked-in appointments (`delete_flag`). The fix option is to restore `delete_flag='N'` when the visit links.
- On-demand pain `not_allowed` comes from 7 checks in `OndemandPainDiagramTable::checkVisit()`. The QA API response is encrypted, so use the DB to see which check fails.
- OTP path: `ajax/sendVerificationCode.php` → api_schedule `ScheduleTable::createOtp` (~line 8001) → `CommonLibrary\BandwidthPlugin::sendsms()`.
- Security audit (11-11), 6 Critical:
  - SQLi in `od/index.php`;
  - SQLi in `SearchTable` `PracticeId`;
  - staff-login SQLi in the capsule portal;
  - committed secrets in configuration_app;
  - constant libsodium nonce;
  - `shell_exec` curl injection.
  - Highs include the unauthenticated Bandwidth callback (SSRF) and the app_ycc `remove_pdf_files.php` path traversal.

---

## 6. Reusable IDs

### 6.1 Practices
| Env | Practice | EMR | Notes |
|---|---|---|---|
| QA | **101201** General_Practice | Athena (1), athena practice 1959031 | Main test practice: Pain Diagram, CTS-1367, CTS-1727, CPT-2480. Insurance group 2143. Schedule key `5b417b5f3a8f364bd923b5326ed3f447`. Walk-in `?pid=101201`. Cron `qacronapi…processchanged?practice_id=101201`. Provider Crane Frasier, appt type Quick Wellness Check (QWC15 slots) / PHYSICAL EXAM. |
| QA | **500203** Yosi Health (Lambardi) | Athena (1), dept 145 | RTE enabled (Orbit loc 5922). Group 2209. Schedule key `e341250016e964f90c4378a18eb65f53`. |
| QA | **500001** ST MARY 01 (Advaita Integrated Medicine) | AdvancedMD (17), office key 991569 | AMD testing. Walk-in `?pid=500001`. Schedule key `0b0e373ae724a6fab996a6f9de92d205`. Dashboard user `500000qa@yopmail.com`. 500000 is also AMD. |
| QA | **400501** UrgentIQ main | UrgentIQ (19) | Checked-in vanish RCA. |
| QA | **204001** | Tebra (21) | Cron not fetching. |
| QA | **111001** | — | First appointment query (Cardiology appointments). |
| QA | 200001 Hallsville Medical Clinic – Poland Office; 400100 Aveon Health QA; 300001 Elation Test (One To One Health, Elation 13) | various | Pain diagram page configured on 11-19. |
| QA | 100601 Dreampath Wellness; 290001 Privia Yosi (Bellfast); 151000 | Athena (dept 145 / Privia) | Payment-gateway checks. |
| QA | 400500 | — | PDF page-count test files `400500_{10,13,70,200}_pages.pdf`. |
| Preprod | **822201** | Athena (1) | Pain diagram preprod E2E. Schedule key `167088738f2146715796a9893ee684b69af8`. Walk-in `?pid=822201`. Cron `preprodcronapi…processchanged?practice_id=822201`. QWC appt type 1609, provider Abricker 101. |
| Preprod | **966601** | AdvancedMD | Source of the AMD cancel flags (setting 444). |
| Preprod | 722205, 722204, 111221 | — | Page CMS PDF-page bulk config (600 pages). |
| Preprod (RevIntake) | 998601 | — | 603 PDF pages, IDs 12366–12765 created. |
| Preprod | schedule key `262028991afe2ac05e11a6f6234d2eaa` | — | 10-patient booking run (10-29). |

### 6.2 EMR ids (`yosi_cms.master_emr`)
1 Athena · 7 Cerner · 13 Elation · 15 MicroMD · 17 AdvancedMD · 19 UrgentIQ · 21 Tebra/Kareo. Other adapters exist (Epic, Allscript, Revehr, Emdyosi, Eclipse).

### 6.3 Athena sandbox (practice 1959031)
- Departments:
  - **159** Lombardi Office (default, clean), provider **168**;
  - **310** athena Testing_1 QA (claims HOLD; only provider 71 works for claims);
  - **145** Belfast (7 Hills Provider Group), mapped to 500203, 100601 and 290001.
- Appointment types: 1291 Primary Care, 2 Office Visit, 6 Surgery, 5 Lab Works, 862 Colonoscopy, 1290 Urgent Care.
- Insurance package 1352 AETNA. Claim defaults: proc 99213, dx Z00.00, fee 175.
- Test patients:

  | Patient id | Ticket | Details |
  |---|---|---|
  | 77843 | CPT-2480 | — |
  | 77845 | CPT-2480 | Aetna policy |
  | 77846 | CPT-2480 | Dlcheck Alpha |
  | 77847 | CPT-2480 | Dlcheck Bravo |
  | 77932 | CTS-1727 | Appts 21651704, 21651706 |
  | 77933 | CTS-1727 | Appt 196635 (Yosi id) |
  | 77948 | athena-testdata | Appts 24207612, 24207613; dept 159 / prov 168 |
  | 77734, 77756 | Preprod pain push | Check-in 21805 pushed OK |

### 6.4 Yosi-side test artefacts
- **CPT-2332 CMS pages** (QA 101201): "Pain diagram test" = 18502225, plus PD-01…PD-13 = 18502226–238. Pain pages 18502224/18502225.
- **CPT-2332 invites**: 194551, 194674 (iPhone), 194675, 194679 (Safari).
  - Intake links: `r/AFa120571P1c`, `r/ovp1157534rh` (DOB 10/05/1982), `r/bpY120943wR0`, `r/4HB115978n1a`.
  - On-demand links: `od/8ue5705UfB`, `od/bPy5713bED`, `od/v9k5753pkp`, `od/qBA5759jX3`.
  - On-demand uid 12382; od_invite 2819 / 2880.
- **CTS-1367 patients**:
  - 77847, 77387, 77914, 77915, 77922, 77924, 77925; 51527, 51564, 51570, 51592, 51603.
  - Invites: 196154, 196536, 196537, 196589, 196590, 196594, 196748.
  - Insurance rows: 6006 (APS HEALTHCARE – COVENTRY, custom on 2209), 6017 (pollution suspect). Base 2209 rows: 3312–3320.
- **AdvancedMD**:
  - Appointment 11508217 (Yosi patient 11145947).
  - Walk-in patient Yosi 11314925 / AMD 5163 / resp party 13261232.
  - Relationship ids 2098, 2099, 2129, 2130.
- **UrgentIQ 400501**: appts 22468 / 22467 / 22445, emr_appointment 81079 / 81075 / 81024, invites 194283 / 194279 / 194234.
- **Practice-setting ids**:

  | Setting | QA id | Preprod id |
  |---|---|---|
  | AMD cancel flag | 449 | 444 |
  | Can Yosi Read Cancel Details from EMR | 448 | — |
  | CTS-1367 settings | 6180–6198 | — |
  | CTS-1367 Allow | 6185 | — |

### 6.5 Team / ownership (for routing)
- QA team (10-23 regression sheet): Kamalanathan V, Abirami Soundarya Selvaraj (Yosi chat), Naveen K, Ganesh Govindarajan, Preethi V P, **Jeevesh K** (user), Kesavan Sridhar, Anbarasan V ("Anbu": author of athena-testdata; owns non-Athena/UrgentIQ/AMD payment EMRs plus Athena Privia), Hariharan R R, Vaishnu Raj D, Madhan Ravi, Suruthy Selvakumar, Senguttuvan C, Susmitha P.
- Devs seen on tickets:
  - Murugavel M (CTS-1367 assignee);
  - Micheal J (CPT-2332);
  - Soundararajan / "MSR" (CPT-2501, CPT-2473; CPT-2480 comment);
  - Sivamani M (CPT-2573);
  - Kanagaraj Palanivel (CTS-1927);
  - Thirugnanam V (MDU-12);
  - Vignesh (YSC-269 Bandwidth OAuth);
  - Karthikeyan Nagaraj (CTS-1367 reporter);
  - Sivaranjitha V (CTS-1367 stories; asked for RTE validation review).
- Ticket keys seen:
  - CPT-2413, CPT-2332, CPT-2473, CPT-2480, CPT-2501, CPT-2544 (DOB verification grep), CPT-2573;
  - CTS-1073, CTS-1367, CTS-1727, CTS-1743, CTS-1927, CTS-2026, CTS-853;
  - MDU-12, YSC-269, EMRAPI-645, OKTA-PU-237;
  - AdvancedMD story ids SCHED-1..7, IDNT-1..3, INTK-1..11, ELIG-1..3, PAY-1..3, APPT-3, CHK-1/3, MSG-1, PLAT-1..7.
