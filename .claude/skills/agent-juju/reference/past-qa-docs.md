# Past QA Digest — YosiCare / Yosihealth (process knowledge, not results)

Compiled 2026-12-08 from the QA engineer's past artifacts under `C:\Users\Jeevesh\Yosihealth`.
Source citations are short names. All paths below are relative to `C:\Users\Jeevesh\Yosihealth` unless absolute.
Secrets/PHI policy: no passwords, tokens, API keys, client secrets or real patient data are copied. Test patients are referred to by Yosi/EMR id or naming pattern only.
- `OKTA-PU-237/docs/pilot/OKTA-Creds.md`: credential present, not copied (file not opened).
- `qa-agents/.env`: not read. `.env.example` files were read for key names only.
- `OKTA-PU-237/Test_Data/okta-customer-onboard.sql`: holds placeholder slots for client_secret and scim_secret_token. No values were copied.

Short source keys used below:
- [E2E-QA] YosiCare_E2E_QA_Test_Report.md
- [E2E-BUG] YosiCare_E2E_Bug_Report.md
- [PP-QA] YosiCare_Preprod_E2E_QA_Test_Report.md
- [PP-BUG] YosiCare_Preprod_E2E_Bug_Report.md
- [PD-RPT] Pain_Diagram_QA_Test_Report.md
- [PD-PF] Pain_Diagram_Pass_Fail_Report.md
- [PD-DEF] Pain_Diagram_Open_Defects_for_Dev.md
- [PD-BUGS] Pain_Diagram_Open_Bugs_for_Dev.md
- [PD-TC] PainDiagram_Test_Cases_QA_and_Preprod.md
- [PD-ADA] Pain_Diagram_ADA_Accessibility_Report.md
- [CPT2480] CPT-2480_QA_report.md
- [CTS-CHAT] CTS-1367_chat_export.md
- [CTS-ISS] CTS-1367-QA/CTS-1367_QA_Issues.md
- [CTS-TC] CTS-1367-QA/CTS-1367_test_cases.csv
- [CTS-AUTO] CTS-1367-QA/auto/{sched.js,intake.js,figma.js,mkcard.py}
- [ARCH] Architecture_QA_Discovery_Report.md
- [AMD-PLAN] AdvancedMD_QA_Strategy_and_Test_Plan.md
- [GS-0928] .gstack/qa-reports/qa-report-qaapp-yosicare-com-2026-09-28.md
- [GS-1009] .gstack/qa-reports/qa-report-qaapp-yosicare-com-2026-10-09.md
- [OD-RCA] Ondemand_ID_Card_Upload_Error_RCA.md
- [UIQ-RCA] RCA_400501_UrgentIQ_CheckedIn_Patient_Vanishes.md
- [OKTA-GUIDE] OKTA-PU-237/Test_Plan/09-qa-okta-testing-guide.md
- [OKTA-ARCH] OKTA-PU-237/Test_Plan/00-current-auth-architecture.md
- [OKTA-LOG] OKTA-PU-237/docs/pilot/pilot-log.md
- [OKTA-DB] OKTA-PU-237/Test_Data/05-okta-db-setup-and-prerequisites.md
- [OKTA-RUN] OKTA-PU-237/Sign-off/07-deployment-runbook.md
- [OKTA-TC] OKTA-PU-237/Test_Cases/okta-sso-scim-test-cases.md
- [OKTA-REG] OKTA-PU-237/Regression_Checklist/okta-regression-checklist.md
- [OKTA-DEF] OKTA-PU-237/Defects_Bugs/*.md
- [OKTA-EVID] OKTA-PU-237/Test_Evidence/qa-report-qaportal-2026-08-17.md
- [E2EA] e2e-agent/ (package.json, playwright.config.ts, .env.example, config/impact-map.json, oracles/db.ts, src/guard.ts, src/orchestrator.ts, src/agents/triage.ts, tests/smoke.spec.ts)
- [QAA] qa-agents/ (config/*.yaml, docs/QA_SETUP_CONTRACT.md, src/qa_agents/qa/urls.py, agents/prompts/tests.md)

---

## 1. Environments & URLs

### 1.1 QA environment hosts
| Host | What it is | Source |
|---|---|---|
| `https://qaportal.yosicare.com/` | YCC clinic **dashboard** (staff login, Today Patients, On-Demand, etc.). Also the Okta login screen and `callback_okta.php` | [E2E-QA], [OKTA-GUIDE] |
| `https://qadashboardapi.yosicare.com` | Dashboard backend API (`api_ycc/dashboard`). Okta SCIM base is `/scim/v2/okta` | [OKTA-GUIDE], [QAA] qa.yaml |
| `https://qaapp.yosicare.com/?pid=<practice_id>` | Patient **walk-in** app (reskin registration) | [E2E-QA], [GS-1009] |
| `https://qaapp.yosicare.com/ondemand/` | On-demand form app (OD) | [OD-RCA] |
| `qaapp.yosicare.com/reskin/...` | Reskin intake (e.g. `/reskin/ajax/verification.php`, `completecheckin.php`) | [GS-0928], [PD-DEF] |
| `https://qaapi.yosicare.com/r/<token>?s=Email&key=MSG_1` | Short **intake/invite link** (redirects to landing/intake) | [PD-RPT], [GS-0928] |
| `https://qaapi.yosicare.com/od/<token>` (path `/od/<token>`) | Short **on-demand form link** | [PD-PF] |
| `https://qaschedule.yosicare.com/<32-hex practice hash>` | **Self-schedule widget** link, one hash per practice/config | [CTS-AUTO] sched.js, [GS-0928] |
| `qascheduleapi.yosicare.com` | Scheduling API (seen reachable, HTTP 200) | [GS-1009] |
| `https://qainternal.yosicare.com/page-cms/registration` | Page CMS, registration pages | [E2E-QA] 5f |
| `https://qainternal.yosicare.com/page-cms/on-demand` | Page CMS, on-demand forms | [QAA] qa.yaml |
| `qa.yosicare.com` | Did NOT respond (HTTP 000) on 2026-10-09; don't rely on it | [GS-1009] |
| cron API (`qacronapi`) | **Not seen in any source.** api_cron is invoked over HTTP by an external scheduler; there is no in-repo crontab | [ARCH] |

QA allowed-host list used by the qa-agents tool: qaportal, qadashboardapi, qaapp, qaschedule, qainternal, qaapi (all `.yosicare.com`) [QAA qa.yaml].

### 1.2 Preprod environment hosts
| Host | What | Source |
|---|---|---|
| `https://preprodportal.yosicare.com` | Dashboard | [PP-QA] |
| `https://preprodapp.yosicare.com/?pid=<pid>` | Walk-in. In preprod this is a check-in by DOB/phone for an existing appointment only, with **no new-patient path** (PP-01) | [PP-QA] |
| `https://preprodschedule.yosicare.com/<hash>` | Scheduling widget | [PP-QA] |
| `https://preprodinternal.yosicare.com/page-cms/on-demand` | Page CMS | [PP-QA] |
| Preprod API host | Not seen in reports (qa-agents preprod.yaml has `api: ""`) | [QAA] |

Preprod policy in the qa-agents config: `require_approval: true`, `allow_writes: false`, `mask_sensitive_data: true`. Load profiles are limited to smoke and baseline, with max 10 users [QAA preprod.yaml].

### 1.3 Production / other hosts (reference only, never test)
- `dashboard.yosicare.com/login.php` is hard-coded as the athena SSO redirect URI. Athena SSO therefore can't work in test/preprod without a code change [OKTA-ARCH].
- `dashboardapi.yosicare.com/practice/v1/login` is production [OKTA-ARCH].
- `uatportal.yosicare.com/callback.php` is the Azure callback seen in the design doc [OKTA-PU-237/Test_Plan/2026-07-13-design-okta-sso.md].

### 1.4 Practices / test tenants used
| Env | Practice | EMR | Notes | Source |
|---|---|---|---|---|
| QA | **101201**, Atrium Health Wake Forest Baptist Medical Center (CMS name "General_Practice - 101201") | Athena | Main E2E/pain-diagram practice. Insurance Meta Update = No (eligibility Off). Custom insurance group 2143 | [E2E-QA], [PD-RPT], [CTS-ISS] |
| QA | **500203**, Lombardi | — | Eligibility On (Orbit + OCR). Insurance group 2209. Location "Lombardi -03" | [CTS-ISS], [CTS-AUTO] |
| QA | **500001**, Advaita Integrated Medicine | AdvancedMD (emr_id 17) | emr_practice_id 991569, dept 94 | [GS-0928], [GS-1009] |
| QA | **400501** | UrgentIQ (emr_id 19) | emr_practice_id / clinic 1118 | [UIQ-RCA] |
| QA | "564 QA practices" with Meta=Yes | — | Used for the Meta=Yes regression baseline | [CTS-TC] TC-01 |
| Preprod | **822201**, shown as "Adventist Health Glendale". CMS calls it "Athena Testing (QA Dept)", dept "Practice 001, New York" | Athena | Name mismatch is a known observation | [PP-BUG] PP-34 |
| athena preview | **practice 1959031** ("Atrium Health Wake Forest" in the sandbox), provider "Frasier Crane" | Athena sandbox | Used in CPT-2480 bidirectional sync tests | [CPT2480] |

---

## 2. Portals and how to navigate them

### 2.1 YCC Dashboard (qaportal / preprodportal)
- Login: the user signs in themselves. The agent never enters passwords [E2E-QA §3], [PP-QA], [GS-0928].
- Non-admin menus: Today Patients, Payment, Invite Patients, Surveys, Reports, On-Demand, YosiChat, AI Phone Agent Logs. Non-admin users have no Users menu [PP-QA].
- The dashboard displays **ET**. The tester's browser was IST, so expect timezone confusion [PP-QA], [PP-BUG] PP-20/PP-33.
- Tabs include Yet to be Seen and **Checked-In** (`multi_view_status='check_in'`) [UIQ-RCA].
- **Finding a patient row:** Today Patients → pick the date in the date picker. Re-select the date if the list still shows yesterday (PP-20). A new walk-in may need a full reload (OBS-004) [E2E-QA], [PP-BUG].
- **Intake status:** the row's intake icon shows green with a popup "Complete, N forms" listing the forms [E2E-QA 5c], [PD-TC] PD-DASH-001.
- **PDF:** row → "View completed forms" → "Full package" opens the PDF in the viewer. On-demand: On-Demand row → View → "Access PDF". Expect "PDF is being generated" for ~15–40 s; OD has been stuck in the past [E2E-QA], [PD-BUGS] #2.
- **Per-row on-demand:** hover the patient name → On-demand → "Send form to patient" dialog. Fields: form selector, "Who should fill" (Patient / Parent-Guardian / Someone else), Delivery (iPad, Phone, Email, Alternate contact) → Review (EN/ES, editable message) → Submit → "Email is successfully sent." [E2E-QA 5e].
- **Page-level** On-Demand → "Send on-demand form" → Patient search is broken (BUG-015/PP-17). Use the per-row send or a Single Invitation instead [E2E-BUG], [PP-QA].
- **On-Demand list:** columns include status (Incomplete with Resend / Completed with View and Push EMR) [E2E-QA 5e].
- **Single Invitation:** Invite Patients creates a patient + appointment + intake invite. The row's "Intake reminder" → Send email lets you pick the message language (EN/ES) [PP-QA].
- **Message log:** shows sent emails and subjects [E2E-QA 5e].
- **E&B column** ($ icon) appears only when Eligibility = On. Yellow = pending, green = eligible, red = not eligible, empty = no card or no check [CTS-CHAT].
- **"$ Due"** on the row is the sum of payment line items (e.g. $10 + $150 = $160). It may differ from the amount shown at booking (OBS-009) [E2E-QA].

### 2.2 Page CMS (qainternal/preprodinternal `/page-cms/...`)
- Select the practice by Practice ID. The header shows "Yosi settings for <name> - <pid>" [PP-BUG], [E2E-QA 5f].
- **Registration pages:** open the classic "Registration Settings" view and expand page rows to read values. The classic view can be slow or empty in preprod [E2E-QA 5f], [PP-BUG].
- Page attributes: Page Category (e.g. "Pain Diagram", locked after creation), Spanish name, and **"Display page for"** multiselect of appointment types/workflow groups. Other filters: gender (Female only), age (Adults only), device ("disable on iPad", "Disabled on web"), active. Questions have Required / Data pre-fill / Patient can edit / EMR question / Conditional question toggles, plus "Add new question" [PD-RPT CMS-01..12], [PD-DEF].
- Gotcha: age/gender/active settings **did not save when set by script**. Set them through the UI toggles [PD-DEF].
- **On-Demand CMS tab:** a checkbox list of forms enabled for on-demand, with conditions (e.g. Guarantor age ≤ 18; Social History age ≥ 18 and returning ≤ 30 days; GYN age ≥ 18 and female; ROS ≤ 21 days) [PP-BUG].
- Workflow groups seen for 101201: Quick Wellness Check, Followup, Office Visit, Clinic visit, Pain diagram. Physical Exam is appointment type id 4. QWC is 1609, Primary Care 1291 [E2E-QA 5f].
- Pain-diagram test pages PD-01..PD-13 exist on 101201 [PD-BUGS] #3.
- **Rule: CMS is read-only in QA runs.** Expand rows only. Never Save, Publish or Delete [E2E-QA 5f], [PP-BUG].
- The **Preview** button was disabled for the pain-diagram page [PD-RPT CMS-10].

### 2.3 Onboarding / Edit Practice
- "Edit Practice (Onboarding)" has an option to turn off metadata-based insurance ("Insurance Meta Update" = No) and show only the practice's custom insurance list [CTS-CHAT].
- Onboarding (`api_internal/onboard`) holds feature flags, exports, audit logs and user provisioning. Mis-onboarding cascades downstream [ARCH].

### 2.4 Config portal / schedule admin / schedule-configuration (app_ycc)
- Config-portal backend modules: Document, Email, Message, Payment, Product, Registration, Schedule, Summary, Survey, User [ARCH].
- Frontends: config-portal, dashboard (+SSO), pvs-portal, schedule-admin, schedule-configuration [ARCH].
- No click-paths for these are documented in the sources.

### 2.5 Walk-in app (qaapp `?pid=`)
- Click path [E2E-QA §5]: choose language (English/Español; the select value for Spanish is "sp") → Continue → "I have an Appointment" / "I don't have an Appointment" → Reason For Visit (visit type + provider, if configured) → demographics ("I'm registering for": Myself / other, name, DOB, sex, mobile, email).
- Patient lookup popup: "couldn't locate your patient details" → **Continue as New Patient** → paged intake (step counter "Step: n of N") → E-Sign → (Card on File) → Thank you.
- Walk-in has **no Payment step** [E2E-QA 5d].
- Without a visit type the record is stored as "Office Visit", and the pain pages shown come from that group (PD-01/PD-10) [E2E-QA].
- AdvancedMD walk-in path: Reason for Visit → patient details (`/reskin/ajax/verification.php`, response_path `postVerifyPatient`) → 1/10 Reason → Demographics → Guarantor → Care Team → Insurance-Primary → Health History (3 sub-pages + summary) → Privacy Notice → E-Sign (`completecheckin.php`) → Card on File → Thank you [GS-1009].

### 2.6 On-demand (OD) patient flow
- Link → language chooser (asked again even if picked at send, OBS-018) → start page ("Click to Start"; contains admin placeholder text, BUG-014) → DOB verification. A wrong DOB is blocked with an identity message → form steps (e.g. Pain Diagram "Step 1 of 2") → E-Sign → Thank you [E2E-QA 5e], [PP-QA].
- OD upload/E-Sign JS: `app_application/ondemand/templates/assets/js/main_v2.0.js`. Upload endpoint: `app_application/ondemand/ajax/upload.php` [OD-RCA].

### 2.7 Arrival app / chat
- `arrival-app` is a kiosk check-in. `yosichat` is patient/provider chat with S3 attachments [ARCH].
- YosiChat is a dashboard menu item [PP-QA].
- No tested click paths for either in the sources.

---

## 3. Workflows (step-by-step as documented)

### 3.1 Scheduling widget booking (qaschedule link)
[E2E-QA 5b], [GS-0928], [CTS-AUTO] sched.js
1. Open the practice scheduling link. You get screening questions such as "Have you previously received care…" (Yes/No), reason list, appointment-type/insurance screening, or "I am looking for an In-Person appointment".
2. "Select a Clinic Location" → (provider) → slot list. Slots show as `HH:MM AM/PM` buttons. If none, click "Next available appointment is on …".
3. Your info: first/last, DOB, gender, mobile, email, address. Consent + signature appear on some practices.
   - Gotcha BUG-002: filling DOB/gender **after** phone/email triggers a patient lookup that **wipes phone and email**. Enter DOB/gender first, or re-check the contact fields.
4. Lookup popup → "Continue as New Patient".
5. Insurance Yes/No.
6. Payment step. Skip with **"I'll do this later"**. Never enter card data.
7. Consent page → Schedule Appointment → confirmation (provider/date/time/name/phone/email; visit type is not shown, OBS-007) → "Complete registration" opens a ~17-step intake.
- Preprod differs: no "Complete registration"/consent/payment after booking (PP-04) [PP-BUG].
- AMD duplicate-booking check: `patientDuplicateBooking.php`. If `show_popup_prompt_flag` is `N` there is no prompt and the booking goes through as a double booking [GS-0928 ISSUE-011].
- Booking endpoint: `savebooking.php`. Patient match: `scheduling_restriction.php` [GS-0928].
- Language: the scheduling link has **no language control**. `?lang=es` is ignored and the language follows the browser setting (hidden `browser_language`), so Spanish testing needs a Spanish browser profile (OBS-015) [E2E-QA].
- Slot availability can block testing (preprod QWC had no slots for 2 weeks, PP-03). False "Sorry, this time is no longer available" can appear on open slots [CPT2480].

### 3.2 Walk-in / on-demand
- Walk-in: see 2.5. Check the dashboard Checked-In tab afterwards (needs a full reload) [E2E-QA].
- Patient-initiated on-demand: see 2.6.
- Staff-sent on-demand: see 2.1 per-row send. Verify the row status goes Incomplete → Completed, then Access PDF [E2E-QA 5e].
- **Not tied to appointment type:** on-demand forms are sent per patient, so appointment-type matrix cases (PE/QWC) don't apply [E2E-QA 5e].

### 3.3 Single invite / intake (reminder link)
[PP-QA], [GS-0928], [PD-RPT]
1. Dashboard → Invite Patients (Single Invitation) → patient/appointment created → row "Intake reminder" → Send email (pick language).
2. Patient opens the `/r/<token>` link → landing (language select; shows raw `<div>English</div>` markup in its text) → Confirm / "Iniciar registro" / "Complete Intake process" / "Skip and proceed to self-check-in".
3. Patient Verification (DOB + "Myself"). 2FA may be turned off for testing → Complete Check-In → steps.
- **Opening the reminder link fires `landing.php?action=confirmed` automatically** (AMD ISSUE-002). Cancel is `landing.php?action=cancelled&invite_id=…` and cancels on GET with no confirmation [GS-0928].
- After the intake is completed, the same invite link skips the forms and goes straight to Payment [CPT2480].
- A real page reload ends the session ("Your session expired… progress has been saved… use the link in your email or text"). Keep the link to resume. Reopening restarts at step 1, but saved answers are retained (OBS-008, PP-29) [E2E-QA], [PP-BUG].

### 3.4 Intake / registration flow pages (as configured in CMS)
Typical page order on 101201, from CMS and runs [E2E-QA], [PD-RPT], [GS-1009]:
Reason For Visit → Demographics (consent-to-call/text required) → Additional Patient Information → Government Issued ID (driver's license image/number/state/expiry) → Insurance (primary/secondary) → Guarantor → Care Team → Health History (past medical conditions, allergies, medications, summary; each "No" asks to confirm) → Pain diagram → GYN → Social History → PSC-17 / PHQ-9 / GAD-7 / ROS (requires weight gain/loss lbs) / HPI → Consent Forms (each box required) → E-Sign → Payment → Card on File → Thank You.
- The CMS page order decides the position. Pain diagram was step 14 of 17 on one invite and step 8 on another [PD-RPT], [PD-PF].
- The step counter is off on the Payment page (shows E-Sign's number, "Next: payment") [E2E-BUG] OBS-011, [PD-BUGS] #9.
- Health History save endpoint: `health-history-save.php`. Pain diagram endpoint: `pain-diagram-action.php` (reskin) and `ajax/pain-diagram.php` (OD) [GS-1009], [PD-RPT], [PD-DEF].

### 3.5 Insurance / eligibility (CTS-1367 pattern)
[CTS-CHAT], [CTS-ISS], [CTS-TC]
- Flags: practice `insurance_meta_update` (Meta Update Yes/No) and `insurance_unsupported_settings`. Eligibility source e.g. `eligibility_source = "orbit"`.
- **Flow 1 (Eligibility Off):** supported + complete goes through. Unsupported or missing fields opens a popup listing the problems.
  - Allow=Disable: Yes proceeds without insurance; No stays and scrolls to the first problem.
  - Allow=Enable: No proceeds with the unsupported insurance, saved to the patient only and flagged for review (`unsupported_review_flag='Y'`).
- **Flow 2 (Eligibility On):** upload card front/back → OCR fills policy #/group → Continue → "Checking your insurance eligibility…" (~20 s) → eligible/not-eligible popup. Allow is ignored.
- Verify the **custom insurance list is unchanged** (row count/max id per group) before and after each run.
- Orbit test card always returns Not eligible. An eligible member must come from dev.

### 3.6 EMR appointment pull (inbound)
- **Athena:** appointment metadata flows into Yosi. Insurance from Athena appointments was auto-added to the practice custom list (CPT-1053), which CTS-1367 guards [CTS-CHAT]. Driver's license data is bidirectional (Yosi intake → athena chart, athena deletion → fresh Yosi intake not prefilled) [CPT2480].
- **AdvancedMD:** poll-only, **no webhooks**. `api_cron/module/AdvanceMDtoyosi` (MasterAppointments, MasterMeta) calls `getupdatedvisits` / `getupdatedpatients` / `getdatevisits` [AMD-PLAN §6.3].
- **UrgentIQ:** **webhooks**, stored in `yosi_emr.urgentiq_webhook_requests` and handled by `api_cron/module/Urgentiqtoyosi/.../UrgentiqtoyosiTable.php` [UIQ-RCA].
- Template test cases for EMR appointments (EA-01..EA-13) [QAA flow_templates.yaml]:
  - appears on Today Patients
  - row shows type/provider/time
  - status mapping
  - cancel in EMR reflects
  - time change
  - patient match (existing patient / DOB mismatch)
  - two appointments in one day
  - unmapped appointment type
  - intake icon
  - booking confirmed on screen present on the dashboard (PP-05)
  - timezone
  - checked-in patient stays visible after the next sync

### 3.7 Payment / card-on-file
- QA rule in every run: payment is **skipped** with the app's own deferral ("I'll do this later", "Pay Later", "Pagar Durante el Check-in", "I will pay later"). Card on File is skipped with "No thanks, I don't want to add my card on file". **No card data is ever entered on a non-local site** [E2E-QA], [PP-QA], [GS-1009].
- Payment modes in `payment/api`: App Manual, Dashboard Manual, CC-on-file token, Dashboard Adhoc token, Auth Terminal, Pay Terminal [ARCH].
- Gateways: CardConnect (REST + Bolt), WorldPay, athenacollector [ARCH].
- Line items come from `practice_payment_pastdue.payment_category` (e.g. "Scan — $10" and "Consulting Fee") [GS-0928], [E2E-QA].
- AMD payment posting is record-only (`/transaction/Payments`). AMD is never the processor [AMD-PLAN §6.5].

### 3.8 Surveys
- `patientsurvey` and `postvisit / pv-webapp` exist. "Surveys" is a dashboard menu item [ARCH], [PP-QA].
- No executed survey workflow is documented.

### 3.9 Okta SSO + SCIM login (OKTA-PU-237)
[OKTA-GUIDE], [OKTA-TC], [OKTA-LOG]
- **Model:**
  1. "Login with Okta" → enter work email.
  2. The email domain is matched to a customer in `okta_sso_email_domains` → redirect to that customer's Okta org (org auth server, `/oauth2/v1/authorize` + `/token`).
  3. Callback goes to `https://qaportal.yosicare.com/callback_okta.php` → backend code exchange → dashboard.
- A user **must be SCIM-provisioned first**. There is no auto-create.
- **Setup:**
  - Part A: Okta OIDC Web App, Authorization Code flow, redirect URI = callback, assign yopmail.com test users.
  - Part B: run `okta-schema-setup.sql` (once per env) and `okta-customer-onboard.sql` (once per customer, same connection, because of `LAST_INSERT_ID()`).
  - Part C: configure SCIM on a **separate SAML/SWA app or the "SCIM 2.0 Test App (OAuth Bearer Token)"**. OIDC apps have no Provisioning tab. Settings: base URL `.../scim/v2/okta`, unique id `userName`, Bearer token = the seeded scim token. Enable Create/Update/Deactivate.
- **Login cases:** L1 success; L2 unregistered domain shows inline "We couldn't sign you in with Okta"; L3 malformed email gives inline validation with no request; L4 not provisioned; L5 deactivated ("Your access has been removed"); L6 zero practices ("No locations assigned yet"). Each failure is a distinct message. Note the `okta_error=` code in the URL.
- **SCIM cases:**
  - S1 push → 201, `users` row with `okta_user_id`, `role_code 0004` (or `0001` if listed in admin_emails), `user_mapped_location` rows
  - S2 group of 5+ (Assignments tab, not "Push Groups") → none dropped
  - S3 disallowed domain → 200 with `"urn:yosi:scim:provisioned": false` and no row
  - S4 update → role preserved
  - S5 department → mapped practices
  - S6 deactivate → `delete_flag='Y'` on users + locations
  - S7 log in after provisioning
- **Multi-tenant:** M1/M2 route yopmail.com vs mailinator.com to different orgs. M3: tokens are not interchangeable.
- **Regression (shared login changed):** R1 username/password incl. a user with `user_code ≠ id`; R2 Azure SSO; R3 athena SSO; R4 Azure SCIM `/scim/v2/users` [OKTA-REG].
- **Direct SCIM curl checks** (no Okta needed): POST `/scim/v2/okta/users` (201 / 200-filtered); PATCH deactivate; bad token → 401; discovery `ServiceProviderConfig`, `ResourceTypes`, `Schemas` → 200 [OKTA-GUIDE §9].
- **Kill switch:** `UPDATE <EMR_DB>.okta_sso_credentials SET is_enabled='N'` [OKTA-RUN].
- **Existing auth paths:** local, Azure and athena all converge on `doLogin()` in `ycc_app/dashboard/config/config.php` → `POST practice/v1/login` [OKTA-ARCH].
  - The local path has an IP allow-list, device cookie and OTP gate. SSO paths skip it.
  - Session lasts 24 h.
  - Athena SSO is an iframe SMART-on-FHIR launch (`login.php?launch=&iss=`). CSP `frame-ancestors` allows `*.athenahealth.com`.

### 3.10 Pain diagram (CPT-2332) interaction model
[PD-RPT], [PD-TC], [PD-ADA]
- Tap a region → dialog: "Where exactly?" (checkbox, required), severity 0–10 slider labelled Mild/Moderate/Severe, pain type multi-select (Other → required text ≤ 250) → "Add pain area" (disabled until complete).
- Front/Back toggle with counts. Left/right follow the **patient's own side** ("YOUR RIGHT/YOUR LEFT"). ↔ choices link across views.
- Edit by tapping the area or the pencil icon. Delete has a confirm dialog and a 10 s "Area removed · Undo" toast.
- "I don't have any pain or injury" / "None of the above" is shown only with 0 areas and has a confirm popup.
- Empty Continue gives validation: EN "Tap where it hurts…/Please add a pain area…", ES "Agregue una zona de dolor…".

---

## 4. DB knowledge (read-only verification)

**Rule: QA/preprod MySQL is SELECT only, never write** (user memory; [E2EA] oracles/db.ts enforces SELECT-only, single statement). Use `eventually()` polling for async EMR sync, not fixed sleeps [E2EA].
Example UPDATE statements in RCAs are "not run, review before running" proposals for dev/DBA only. QA never runs them [UIQ-RCA].

### 4.1 Schemas
- `yosi_emr`: EMR-synced data. Holds `emr_appointment`, `emr_invite`, `emr_patient`, `visits`, `urgentiq_webhook_requests`, `advancedmd_appointment_slots`, `okta_sso_credentials`, `okta_sso_email_domains`, `practice_staff` (has `azure_user_id`, `azure_tenant_id`, `sso_user_id`, role, staff_status). Dev may use a suffixed name like `yosi_emr_test4` [UIQ-RCA], [GS-1009], [OKTA-DEF], [OKTA-DB].
- `yosi_app`: patient-app data. `patient_pain_area`, `pain_diagram_page_event`, `relationship`, `patient_checkin`, `patient_insurance` [PD-RPT], [GS-1009], [CTS-TC].
- `yosi_cms`: CMS/master config. `master_pain_body_part`, `master_pain_where_option`, `pain_diagram_default_question`, `pain_diagram_default_option`, `master_emr` [PD-RPT], [QAA emrs.yaml].
- `ycc_dashboard`: dashboard users. `users` (with `okta_user_id`, `user_code`, `role_code`, `delete_flag`) and `user_mapped_location` [OKTA-DB], [OKTA-LOG].
- `yosi_tracking`: `emr_push_results`, the audit of EMR pushes [AMD-PLAN].
- Other referenced tables: `insurance_master` (custom insurance lists by group), `practice_payment_pastdue`, `patient_twofa_otp`, `advancedmd_client_secrets`, `advancedmd_appointment_freeze`, `advancedmd_custom_templates`, `advancedmd_blocksandholds`, `emr_field_mapping`, `master_endpoint`, `master_question` [CTS-TC], [GS-0928], [AMD-PLAN].

### 4.2 Verification queries and what they prove
| Query / check | Verifies | Source |
|---|---|---|
| `emr_appointment` rows for practice/date with `delete_flag`, `appointment_status` (2 = checked in), plus join `emr_invite ON ei.appointment_ref_id = ea.id` for `ei.delete_flag` | Why a patient vanishes from the dashboard. The list excludes `ea.delete_flag='Y'`, `appointment_status='z'`, `ei.delete_flag='Y'` (INNER join), a changed date, or a broken `emr_patient` join | [UIQ-RCA] |
| `SELECT ... FROM yosi_emr.urgentiq_webhook_requests WHERE clinic_id=? AND appointment_id=?` ordered by time | Webhook order (appointment.created/updated → visit.updated → appointment.deleted → visit.created) and per-event handling text | [UIQ-RCA] |
| `yosi_emr.visits WHERE appointment_ref_id IN (...)` | Visit-table persistence after UrgentIQ check-in (was empty, a secondary bug) | [UIQ-RCA] |
| `SELECT a.appointment_status, i.appointment_status FROM emr_appointment a JOIN emr_invite i ON i.appointment_ref_id=a.id WHERE a.id=?` | Dual-write consistency: raw EMR status vs Yosi label after each transition (illustrative, confirm columns with dev) | [AMD-PLAN §9.6] |
| `yosi_tracking.emr_push_results` for the invite/appointment | An audit row exists for every push action | [AMD-PLAN] |
| `yosi_app.patient_pain_area` by invite/page (`od_invite_id` for OD): ids, `delete_flag`, `area`/`details` | One row per area per visit. Soft delete (`delete_flag='Y'`) on removal. **Encrypted hex** in `area`/`details`. OD saves with `od_invite_id` | [PD-RPT DB-01/02], [PD-BUGS] |
| `yosi_app.pain_diagram_page_event` | Events opened / toggle_front / toggle_back / completed with session, invite, page, practice, language | [PD-RPT DB-03] |
| `yosi_cms.master_pain_where_option WHERE active_flag='Y'` per view | Expected "Where exactly?" options per region/view (used to close D-15) | [PD-DEF] |
| `yosi_app.relationship WHERE emr_id=17 AND ref_type IN ('guarantor','emergency')` | Relationship dropdown source. Found duplicates (Foster Child mapped twice) and emergency rows copied from X12 guarantor codes | [GS-1009] |
| Saved ids on the patient: `emergency_relationship_id`, `guarantor_relationship_id`, `race_id`, `ethnicity_id` | Demographic mapping correctness | [GS-1009] |
| `yosi_app.patient_checkin` (id, invite) | Check-in row created on E-Sign/complete. **`emr_push_flag` is always `N`** (unusable for push status; check the dashboard or the EMR sandbox) | [GS-1009] |
| `yosi_emr.advancedmd_appointment_slots` count | Cached AMD slots. 0 rows in QA blocks slot-based self-schedule tests | [GS-1009] |
| `insurance_master` by group (2143 for 101201, 2209 for 500203): count, max id, `custom_flag`, `delete_flag` | Custom insurance list not polluted by EMR insurance (baseline before/after). `custom_flag='Y'` rows are hidden from the dropdown | [CTS-TC] |
| `yosi_app.patient_insurance` with `unsupported_review_flag` | Unsupported insurance saved to the patient only, flagged for review | [CTS-TC] |
| `information_schema.COLUMNS WHERE COLUMN_NAME='okta_user_id'` (and the `practice_staff` variant) | Schema migration actually applied in the env (found missing → BLOCKER-001) | [OKTA-DEF] |
| Okta seed verify (Step 3 of the onboard SQL): `secret_set`, `scim_token_set` = 1, `domains` list | Customer onboarded correctly without displaying secrets | [OKTA-GUIDE] |
| `ycc_dashboard.users` (`okta_user_id`, `role_code`, `delete_flag`, `user_code` vs `id`) + `user_mapped_location.delete_flag` | SCIM create/update/deactivate results. Rule: **match on `user_code`, never PK `id`** | [OKTA-LOG], [OKTA-TC] |
| `yosi_cms.master_emr` (id, name, access_name; non-deleted) | EMR id catalogue (see §5.1) | [QAA emrs.yaml] |

---

## 5. EMR integrations knowledge

### 5.1 EMR id catalogue (`yosi_cms.master_emr`, QA, 2026-12-02) [QAA emrs.yaml]
| id | EMR | id | EMR |
|---|---|---|---|
| 1 | Athena | 13 | Elation |
| 2 | MD-Office | 14 | Epic |
| 3 | Allscript | 15 | MicroMD |
| 4 | Greenway | 16 | SIS |
| 5 | eMD | 17 | AdvancedMD |
| 6 | Practice velocity | 18 | Patagonia |
| 7 | Cerner | 19 | UrgentIQ |
| 8 | MtSinai | 20 | ModMed |
| 9 | RevolutionEHR | 21 | Tebra |
| 11 | Smartlink | 22 | Eclipse |
| 12 | AHN | 100 | Yosi |

### 5.2 Code map
- **Push:** `api_application/pushemr` has 17 adapters. The AdvancedMD one is `Yositoadvancedmd/.../YositoAdvancedMDTable.php` with actions `advancedMDPush`, `patientInsurance`, `consentsPushFromScheduling`, `postPayment`, `ondemandadvancedMDPush` [ARCH], [AMD-PLAN].
- **Self-scheduling dispatch:** `api_schedule/scheduling` `EmrConnectionLayer` routes to Athena / Elation / Cerner / MicroMD / AdvancedMD / UrgentIQ per practice config. `PaymentHelperPlugin` handles copay at booking. Selfschedule v2 models include `AdvancedMDTable` and `ScheduleTable` [ARCH], [AMD-PLAN].
- **Inbound crons:** `api_cron` has ~40 modules (`<Vendor>toyosi`, `<Vendor>metatoyosi`, `*selfschedule`), invoked over HTTP by an external scheduler [ARCH].
- **Shared library:** `configuration_app/back-end-config/yosi_library`. This is a single point of failure for all EMR, comms, AWS and crypto [ARCH].
- **Walk-in:** `api_application/registration/module/Patient/.../WalkinTable.php`. Tablet v1 and v2 both exist [AMD-PLAN].

### 5.3 Athena
- Sandbox: athena preview **practice 1959031**, provider Frasier Crane. Test patients are created through the schedule link (athena patient ids like 778xx) [CPT2480].
- athena requires Language, Race, Ethnicity, address and Usual provider before a new chart can be saved (athena behaviour) [CPT2480].
- Yosi never deletes EMR data. Removing a field in Yosi does not clear it in athena (product confirmation pending) [CPT2480].
- Athena is the regression baseline pattern most AMD code mirrors [AMD-PLAN].
- Athena SSO into the dashboard: SMART-on-FHIR iframe launch, hard-coded prod redirect [OKTA-ARCH].
- The `athena-testdata` skill (practice 1959031) is the sanctioned way to create sandbox patients/appointments (skill listing).

### 5.4 AdvancedMD (emr_id 17; QA practice 500001)
[AMD-PLAN], [GS-0928], [GS-1009]
- **API surfaces, all via `AdvancedMDApiPlugin`:** PPMD XML/JSON (`ppmdmsg`), REST Scheduler (`/scheduler/appointments/{id}/{action}`), EHR REST, PM REST, `wc-api` (consent status, mis-wired), Telehealth REST. Test the auth of each surface separately.
- **Optimistic concurrency:** old/new pairs (`@o_field`/`@field`). Conflict `-2147217398` → re-read and retry once. **Never** auto `@force="1"`.
- **Rate limits per office key:**
  - Tier 1 (`getupdatedvisits` / `getupdatedpatients`): 1/min, 6a–6p MT weekdays
  - Tier 2: ~12/min
  - Tier 3 (`lookup*`): 24/min
  - No load tests against the sandbox without engineering sign-off.
- **Appointment lifecycle:** book / checkin / checkout / cancel / move / noshow / confirm. Dual-write to `emr_appointment` (raw) and `emr_invite` (label). Cancel must never default to reason **"23"**. Move must preserve the AMD appointment id.
- **2FA/patient match** (shared by all EMRs): `schedule.js` focusout → `patientEMRDataValidate.php` → `lookuppatient` → `patient_twofa_otp` → `verifyOtp.php`.
  - Known bugs: full record returned to the browser, OTP keyed on practice+phone, `$patient_id` never assigned.
  - The security remediation blocks sign-off.
- **Duplicated push paths:** `advancedMDPush` vs `ondemand*`. Run every intake/guarantor/consent test on both (PLAT-5).
- **Live findings to recheck:** DOB format Y-m-d vs MM/DD/YYYY breaks walk-in match; insurance/selfie/ID steps skipped despite `completecheckin.php` returning `selfie/id_card/insurance_card = Y`; slot sort key `data-sorting_time` encodes only time of day; emergency relationship list built from X12 subscriber codes.
- **Sandbox verification:** AMD Audit History per appointment (confirm/cancel attempts); chart checks for emergency contact, demographics, PDF filed, guarantor link, no ledger entries when pay-later.

### 5.5 UrgentIQ (emr_id 19; QA practice 400501, clinic 1118)
[UIQ-RCA]
- Webhook driven. Events: `appointment.created`, `appointment.updated`, `visit.updated` (empty appointment_id), `appointment.deleted`, `visit.created` (carries appointmentId, arrives ~4 s after deleted).
- On check-in UrgentIQ converts the appointment to a visit and sends `appointment.deleted`. The handler soft-deletes unless a visit webhook with that appointment_id already exists, so there is a race.
- Retest: create an appointment for clinic 1118 today → Yet to be Seen → check in → it must stay on Checked-In with both delete_flags `N`. Regression: a real cancel with no visit still soft-deletes.
- UrgentIQ is the AMD analogue for record-only payment posting (`savePaymentInfoByToken`) [AMD-PLAN].

### 5.6 Others
- Cerner (REST + HL7; `Cernerhl7yosi` has one of only 3 real tests), Elation, Epic, MicroMD (emr_id 15 branch is the template for AMD check-in), Allscripts, RevolutionEHR (`RevolutionEHRConnection`), Emdyosi, Smartlink, Patagonia, InteraSystems, MedPod [ARCH], [AMD-PLAN].
- Treat each of the 17 push adapters and 6 scheduling integrations as **separate smoke targets** [ARCH].

### 5.7 EMR test practices
- Pick a **known test practice per EMR** (table in §1.4).
- Treat any EMR record created during testing as test data left behind and list it in the report: patient id, appointment ids, anything added such as an insurance policy [CPT2480].

---

## 6. Test design conventions

### 6.1 Report formats (as consistently used)
- **Header block:** Date, Environment (hosts), Practice (id + name), Test patient/invite ids, Browser + viewport, Sources (user story versions, tech doc, mapping doc), Evidence folder [PD-RPT], [E2E-QA].
- **Status line up front:** e.g. "NOT READY – PARTIAL PASS / BLOCKED" or "PARTIAL COVERAGE", with the statement "Every Pass/Fail below was observed; nothing is assumed" [E2E-QA], [PD-RPT].
- **Executive summary table** of counts (Pass / Fail / Partial / Blocked / Not tested) [E2E-QA], [PD-RPT].
- **Coverage matrix:** ID | Entry | Lang | Appt type | Pain | Result [E2E-QA §4].
- **Step tables:** Step | Expected | Actual | Result [E2E-QA]. Requirement-mapped tables: ID | Story/AC | Scenario | Expected | Actual | Result [PD-RPT].
- Mandatory closing sections:
  - "Not tested" / "Blocked / Incomplete" with reasons
  - "Inputs not reviewed" (e.g. image-only PDFs)
  - "Test data created / left behind"
  - "Recommendations"
  - "Final QA assessment"
  - "Next steps" split by owner (Developer / QA)
  [E2E-QA], [PP-QA], [CPT2480].
- **Report vs bug file split:** `<Scope>_QA_Test_Report.md` plus `<Scope>_Bug_Report.md`. For dev handoff use `*_Open_Defects_for_Dev.md` (blockers/high/medium) and `*_Open_Bugs_for_Dev.md` (only bugs that still reproduce on retest, plus a "Needs PM/spec decision" section) [PD-DEF], [PD-BUGS].
- **AC-vs-ticket gap analysis:** the "Gaps to raise with the BA" list (mismatch with Jira, dangling references, conflicting ACs, undefined combos, missing design for one flow, cleanup with no owner) [CTS-CHAT].
- **"Not ready for QA" verdict** when the API, CMS or flag isn't delivered. Static review against the ACs plus `node --check` on JS; PHP lint is skipped if PHP isn't installed [CTS-CHAT].
- **gstack report format:** Date / Mode (report-only) / Target / Test patient / Browser / Framework.
  - Summary table, Health score out of 100 (Functional, UX, Content, Console, Links, Visual, Perf, A11y), "Top 3 things to fix".
  - ISSUE-NNN blocks with Severity · Category, Steps, Expected, Actual (incl. network response JSON), "Links to code review", "To verify in EMR".
  - Then "Console health" and "Not covered / needs tester". A `baseline.json` stores the score and issue list for regression comparison [GS-0928], [GS-1009], [OKTA-EVID].

### 6.2 ID styles
| Kind | Pattern | Source |
|---|---|---|
| E2E matrix | TC-001..TC-016 | [E2E-QA] |
| Bugs per run | BUG-001.. ; observations OBS-001.. (an OBS can be "explained/withdrawn") | [E2E-BUG] |
| Preprod findings | PP-01..PP-35 (cross-referenced "= BUG-0xx" when duplicate) | [PP-BUG] |
| Feature defects | D-01..D-24 (pain diagram), with round IDs R2-01.., OD-01.. (on-demand), CMS-01.., INT-01.., DB-01.., OUT-01.. | [PD-RPT], [PD-PF] |
| Jira-importable TCs | `PD-<AREA>-NNN` where AREA = FUNC, LOC, FLOW, PDF, DASH, CMS, E2E | [PD-TC] |
| Ticket TCs | TC-01..TC-39 with "Maps to" = US1 AC1 B7 etc. | [CTS-TC] |
| Ticket bugs | BUG-12.. (continuing numbering across rounds) | [CTS-ISS] |
| Okta | L1–L6, S1–S7, M1–M3, R1–R4; defects `DEFECT-00X-<slug>.md`, `BLOCKER-00X-<slug>.md`, `RISK-n` | [OKTA-TC], [OKTA-DEF] |
| AMD plan | TC-APT-001.., requirement keys CHK-1, SCHED-4/5, RSCH-1, INTK-n, PLAT-n, ELIG-1, PAY-1/2 | [AMD-PLAN] |
| gstack | ISSUE-001.. per report | [GS-0928] |
| ADA | ADA-PD-01.. with the WCAG criterion | [PD-ADA] |
| qa-agents flow templates | EA-nn, SC-nn, ... (P1/P2/P3) | [QAA] |

### 6.3 Severity scheme
- Defect levels: **Blocker / Critical / High / Medium / Low**, with a separate Priority. "Severity index" lines at the top of bug files [E2E-BUG], [PP-BUG].
- "Blocker (test)" marks environment/data gaps that block testing (e.g. no slots, no new-patient path) [PP-BUG].
- AMD-specific rules [AMD-PLAN §18]:
  - Incorrect patient/guarantor mapping = **Critical minimum**.
  - **Any PHI exposure = Blocker**.
  - 2FA bypass = Blocker.
  - Cancel recorded as no-show or payment to the wrong ledger = Critical.
- Result vocabulary: PASS, FAIL, PARTIAL, BLOCKED, NOT TESTED / NOT EXECUTED, PASS WITH DEFECTS, NEEDS DECISION, DEVIATION (build differs from story but matches tech doc), OBSERVATION [PD-TC], [PD-RPT].
- Retest outcomes: "NOT REPRODUCIBLE on <date> retest (treat as fixed/closed)" [PD-DEF].
- "Needs confirmation / confirm intent" when the expected result is unclear (e.g. Spanish patient PDF in English) [E2E-BUG] BUG-012.

### 6.4 Jira / Xray import format
[PD-TC], CSV headers
- `PainDiagram_TestCases_Jira_Xray_Import.csv` has one row per **step**, grouped by `Issue ID`.
- Columns: `Issue ID, Summary, Description, Issue Type(=Test), Priority, Labels (semicolon list e.g. PainDiagram;CPT-2332;Functional), Component, Environment, Test Type(=Manual), Step No, Action, Data, Expected Result`.
- Continuation rows leave Summary..Test Type blank.
- Use the Xray Test Case Importer and map the columns in its wizard.
- Without Xray, import only the first row per test via the standard CSV import.
- Execution status goes in Description and a separate `*_Test_Execution_Status.csv` with columns `Test ID, Summary, Module, Environment, Priority, Execution Status, Linked Defects, Evidence / Notes`. Set it as a Test Execution result after import.
- Ticket TC CSV columns: `ID, Maps to, Area, Scenario, Preconditions, Steps, Expected result, Priority, Status, Actual / notes` [CTS-TC].

### 6.5 Evidence conventions
- Folder `<Feature>_QA_Evidence/` with numbered screenshots `NN_short_desc.jpg`, referenced in reports as `[E##]` [PD-RPT].
- Okta: `Test_Evidence/<date>-<screen>/` PNGs named by case (`L2-unregistered-domain.png`) [OKTA-TC].
- gstack: `.gstack/qa-reports/screenshots/<run><letter>-NN-<Step>.png`. A `-STUCK-` suffix marks where a run stopped [.gstack listing].
- When screenshots can't be saved (hidden pane), the evidence is **captured network responses + DOM state**. Say so explicitly [GS-0928], [E2E-QA §14].
- Always record test data ids (patient id, appointment id, invite id, OD id) so the record can be found in the env.
- Never put DOB/phone in shared summaries beyond the minimal test data (they are fake anyway: example.com / yopmail.com emails, 555-01xx phones) [PP-QA].

### 6.6 ADA / accessibility approach
[PD-ADA], [GS-1009] ISSUE-007
- Benchmark is **WCAG 2.1 AA**, with 2.2 items marked "2.2 / best practice". State clearly that it is a targeted technical check, **not a certified audit or legal advice**.
- Method: DOM + accessibility tree, a real keyboard (Tab order, Enter/Space/Arrows, Escape, focus trap and return), computed contrast ratios (brand green `#00A665` on white = 3.16:1 fails 4.5:1), viewport emulation (320 px reflow), `prefers-reduced-motion`, viewport meta (`user-scalable=0` blocks pinch zoom), page title per step, focus after delete, live regions/`role=alert`, `aria-pressed`/`aria-checked` state, target size (2.5.8).
- List what was **not** tested: real screen readers, forced colors, 200% zoom, real devices, PDFs.
- Comparison scoring: per page 0–10 on Keyboard / Names-roles / Focus visible / Contrast / Resize, averaged across registration pages.
- Recurring: 14 px inputs cause iOS zoom (needs ≥16 px) [PD-BUGS] #8. Custom radio tiles don't update `aria-checked` [GS-1009].

### 6.7 Security assessment approach
- Files: `QA_Dashboard_Security_Assessment_2026-11-11.xlsx` and `QA_Intake_Security_Assessment_2026-11-11.xlsx` (not parsed).
- Architecture-level risk ranking: payment `shell_exec(curl …pciLog &)` injection/silent failure, raw card data before encoding, PHI-heavy internal portal, PMP crypto, Cognito/SSO, duplicate vendor trees [ARCH].
- Code-level findings recorded for auth: hard-coded athena client secret in source, unvalidated OAuth `state` in Azure callback, async `shell_exec` curl of token result, CSP frame-ancestors allow-list [OKTA-ARCH]. Report these as findings only; never copy the secret value.
- Upload validation: `validate_patient_upload()` limits files to 2 MB (30 MB for document_type) and real image/jpeg|png|gif. It fails silently [OD-RCA].
- 2FA/OTP and GET-triggered state changes (confirm/cancel on link open) are treated as security plus idempotency issues [AMD-PLAN], [GS-0928].
- e2e-agent guard: hard host allow-list (`ALLOWED_HOSTS`) and a PHI `redact()` (SSN, email, phone, dates, bearer/token/password) before anything goes to an LLM [E2EA guard.ts].
- qa-agents URL rule: https only, exact allowed host, no IP, no localhost, no userinfo, no custom port, ≤ 2048 chars. Credentials are kept in memory only (vault), never written to disk or logs [QAA urls.py, vault.py, contract].

### 6.8 Regression checklist approach
- Files: `Regression_Checklist_PHP_Vulnerability_Update_Oct2026.xlsx` (PHP vuln update) and `PHP85_Payment_Impact_Regression_Report.xlsx` (PHP 8.5 payment impact). Not parsed.
- **Regression is driven by the shared code changed:** when a shared function changes (e.g. `login_ycc()` practice_count gate), list every consumer path (local, Azure, athena, Azure SCIM) and pick data that actually exercises the change (user with `user_code ≠ id`) [OKTA-REG], [OKTA-DEF] RISK-1.
- **EMR shared-dispatcher changes** (check-in, cancel, addPayment) need a regression run against live baselines (Athena, MicroMD/UrgentIQ) on every PR, not just before release. AMD suites: critical, full, AMD-specific, post-deploy smoke [AMD-PLAN §16].
- **Meta=Yes / feature-off regression:** verify existing behaviour is unchanged when the new flag is off or the default applies (CTS-1367 TC-01/02) [CTS-TC].
- **Impact map** (path prefix → test tags): registration → @registration; pushemr → @registration @emr; api/app_schedule → @scheduling; api_cron → @cron @emr; payment → @payment; arrival → @arrival; post-visit → @postvisit [E2EA impact-map.json].

### 6.9 Core QA principles evidenced
- Never invent expected behaviour. If the story or tech doc doesn't define it, the case is **blocked with a question**. Expected results are filled only from reports or tickets [QAA tests.md, flow_templates.yaml, contract], [AMD-PLAN §23].
- Never mark PASS without evidence. "Nothing in the setup counts as PASS" [QAA contract].
- Reconcile User Story vs Tech Doc vs Mapping doc. Flag DEVIATION when the build follows one and not the other [PD-RPT].
- Read-only CMS/config. No deletion of records. Consents ticked only with the user's approval. The user signs E-Sign when machine signatures fail [PP-QA], [E2E-QA].
- Check the Jira status first (e.g. "Dev In Prog" means not in QA). Confirm the code delivered covers all ACs and surfaces (Intake and Scheduling, API, CMS) before live testing [CTS-CHAT].

---

## 7. Tooling

### 7.1 e2e-agent (Playwright + agent pipeline) [E2EA]
- Path: `C:\Users\Jeevesh\Yosihealth\e2e-agent`. TypeScript ESM.
- Scripts: `npm run agent` (`tsx src/cli.ts`), `agent:dry`, `typecheck`, `test` (`playwright test`).
- Dependencies: @playwright/test ^1.49, mysql2, @anthropic-ai/sdk, dotenv, tsx.
- `playwright.config.ts`: testDir `./tests`, fullyParallel, retries 1, workers 4 (2 on CI), `baseURL = process.env.BASE_URL`, trace on-first-retry, screenshot only-on-failure, video retain-on-failure, one project chromium (Desktop Chrome).
- `.env` keys (names only): ANTHROPIC_API_KEY, AGENT_MODEL, BASE_URL, ALLOWED_HOSTS, QA_DB_HOST/USER/PASSWORD/NAME (**read-only DB user**), MAX_TRIAGE_PER_RUN=15, TRIAGE_CONCURRENCY=4, RUNNER_CONCURRENCY=3.
- Pipeline: Selector (impact map → tags) → Runner shards in parallel → Triage (LLM only on failure; categories locator / flaky / real_bug / env / data / unknown with confidence; actions patch / defect / rerun / alert / human) → Defect **drafts** → Reporter. A memory module records run history.
- Tests: `tests/smoke.spec.ts` (home loads @smoke). `@registration` is a skipped TODO outlining: UI with synthetic patient tagged `QA_AUTO_*` → API schema → DB oracle `eventually(select emr_sync_flag …)` → cleanup.
- No page objects exist yet.

### 7.2 Ad-hoc Playwright scripts (CTS-1367) [CTS-AUTO]
- Run with `node sched.js <scenario>` / `node intake.js <scenario>`. Playwright is required from `C:/Users/Jeevesh/node_modules/playwright` (global install, not per-project).
- `chromium.launch({headless:true})`, viewport 1280x900.
- Logs go to `log_*.json` / `out_*.txt`. Screenshots go to `shots/<scenario>_<step>.png`.
- Scenarios are named: f1_complete, f1_no_yes, f2_missing, f2_ocr, f2_ocr2, mobile, allow_no, answer_no, explore.
- Per-practice config map: scheduling URL hash, screening answers, location, provider.
- `mkcard.py` (Pillow) generates **synthetic insurance card images** labelled "TEST CARD - QA ONLY" for upload/OCR tests.
- `figma.js` screenshots Figma frames (view-only, logged out, WebGL flags; declines cookies) for design comparison.

### 7.3 gstack browse / qa-only
- `/qa-only` (report-only) and gstack headless browse were used for walk-in runs. The Claude built-in browser pane was used for the dashboard where the user signs in [GS-1009], [OKTA-EVID].
- Gotcha: screenshots **time out when the browser pane is hidden**. Fall back to network/DOM evidence [GS-0928].
- `navigator.onLine` is unreliable in headless browsers. A "No internet connection" banner may be a headless false positive, so confirm in a real browser [OKTA-DEF] DEFECT-001.

### 7.4 qa-agents (Jira→requirements→test cases pipeline) [QAA]
- Path: `qa-agents/`. Python FastAPI, SQLite run store (`qa_agents.db`), React/Vite web UI, `start.ps1`, pytest tests.
- Agents: requirements, testcase, comment, explain. Jira integration. Gates are enforced in code (`orchestrator/gates.py`).
- Config: `config/emrs.yaml` (EMR list, flows emr_appointments / scheduling / walk_in / invite_intake / on_demand, languages en/es, url_fields), `config/environments/{qa,preprod}.yaml`, `config/flow_templates.yaml`.
- Plan building runs nothing against a website. Execution is not built (`can_execute=false`).

### 7.5 Known automation gotchas
| Gotcha | Workaround | Source |
|---|---|---|
| **select2** dropdowns (insurance company, on-demand language) | Click `select[name=X] + .select2`, type into `.select2-container--open input.select2-search__field`, click `.select2-results__option` by text. Or `jQuery(sel).val(v).trigger('change')` for plain selects. The OD language option list sits close to the control, so mis-picks are easy | [CTS-AUTO] intake.js, [PP-QA] PP-19 |
| Insurance form field names | `page_details[patient_insurance][0][...]`, e.g. `[insured_relationship_id][answer][answer]`, `[insured_gender][answer][answer]` (radio; click its label) | [CTS-AUTO] |
| **Signature pad / E-Sign** | Submit requires `#ctlSignature_status` text "Signature OK". Simple straight or small strokes are rejected **silently** (empty `label.Signature_error`). Canvas data must be large (accepted ~11.6k–18k, rejected 7.8k–10.3k). Draw a large multi-stroke signature inside the pad, or ask the user to sign. Setting the status by script was a QA-only workaround, labelled as such. Hidden `ctlSignature_data_canvas` holds the data | [PD-BUGS] #1, [PP-BUG] PP-13/30, [GS-0928] ISSUE-008, [E2E-QA] |
| "Please wait…" / loading overlays | Poll the DOM for `role=alert/dialog` containing "Please wait / finishing update / checking if you have / Checking your insurance eligibility" before acting. One overlay hung ~3 min, and a JS click went through when a real click was swallowed | [CTS-AUTO] waitIdle, [PP-BUG] PP-11 |
| Text-based clicks | A helper that finds the smallest visible element whose innerText equals the label and clicks its closest label/button/li. Custom tiles aren't native buttons | [CTS-AUTO] clickText |
| **File upload** (ID/insurance cards) | `locator('.front_side_img input[type=file]').setInputFiles(...)` then `.back_side_img`, then handle the **crop dialog** by clicking its "Save" (`.common-action-btn.save`). Server limit 2 MB and real jpeg/png/gif; HEIC/WEBP fail silently | [CTS-AUTO], [OD-RCA] |
| DOB masked inputs | `input[placeholder="MM/DD/YYYY"]`, click then `pressSequentially(digits, {delay:50})`. The mask blocks years >current and <1900 | [CTS-AUTO], [GS-1009] |
| Patient lookup wipes contact fields | Fill DOB/gender before phone/email, or re-verify after "Continue as New Patient" | [E2E-BUG] BUG-002 |
| Page reload ends session | Don't F5. Reopen via the invite link; answers persist, step restarts | [E2E-QA] OBS-008 |
| Language | Walk-in: language select ("sp" = Español). Scheduling: browser locale only. Invite landing may carry `lang=sp` | [E2E-QA], [PP-BUG] PP-14 |
| CSP | Dashboard sends `Content-Security-Policy: frame-ancestors 'self' https://*.athenahealth.com https://*.yosicare.com`. Embedding/iframe tests must respect it | [OKTA-ARCH] |
| CAPTCHA / bot checks | None documented in these flows. Policy: never bypass. 2FA/OTP was turned off by the tester for verification runs | [GS-0928] |
| Narrow viewports | At 742 px the patient search dialog is clipped. At ~1024 px with sidebar the pain areas panel is squeezed. Test 375 / 742 / 1024 / 1280 | [E2E-BUG] OBS-021, [PD-PF] D-09 |
| Viewport emulation ≠ real device | Android UA emulation only; real iOS Safari not covered. Declare it | [PD-DEF] |
| Accessibility tree gaps | Some consent checkboxes are not exposed in the a11y tree. Use DOM queries | [PP-BUG] PP-08 |
| Async EMR sync | Poll with `eventually()`; never fixed sleeps | [E2EA] db.ts |
| Credentials | The agent never types passwords. The user logs in to the dashboard/Jira/Okta in the browser pane. Jira site may need approval in the browser pane or the Atlassian connector | [CTS-CHAT], [E2E-QA] |

---

## 8. Known recurring defects / risk areas / RCA lessons

- E-Sign submit silent with small or simple signatures; intake stays "In progress" — [PD-BUGS] #1, [PP-BUG] PP-13/30, [GS-0928] ISSUE-008
- Patient lookup popup wipes mobile phone/email (BUG-002/PP-07) — [E2E-BUG]
- Pain area review card hides "Where exactly?" (`.pd-card-where` display:none); PDF shows it (BUG-004) — [E2E-BUG], [PD-PF]
- Spanish localization gaps: blank walk-in start page, "Paso 1 of N", English PHQ-9/thank-you/consents, raw tokens `##APPOINTMENT_DATE##`, `##PCT_ALTERNATE_TIMEZONE##` — [E2E-BUG], [PP-BUG]
- PDFs always English for Spanish patients; many near-empty or blank pages; wrong practice logo — [E2E-BUG] BUG-012, [PP-BUG] PP-09/10/31/32
- Practice name/branding mismatch across CMS, dashboard, patient pages, consents ("Bluesky Telepsych", "Onduo PC", "Atrium Health" logo on another practice) — [E2E-BUG], [PP-BUG]
- On-demand: admin placeholder text on start page; email subject wrong practice + "default"; page-level patient search non-functional — [E2E-BUG] BUG-013/014/015
- Per-row on-demand list omits Pain Diagram and Card on File although enabled in CMS (PP-16/PP-35) — [PP-BUG]
- On-demand PDF slow (~40 s) or never generated — [E2E-QA] OBS-019, [PD-BUGS] #2
- OD pain areas not saved when `window.PainDiagramSave` is undefined (later fixed) — [PD-PF] D-14
- CMS page filters (gender/device/Display-for) not honoured — [PD-BUGS] #3
- Custom question field types (number/date/email/SSN…) render as plain text — [PD-BUGS] #6
- Step counter wrong on Payment page — [E2E-BUG] OBS-011, [PD-BUGS] #9
- Dashboard timezone confusion (ET vs browser); opens on the previous day's list — [PP-BUG] PP-20/33
- Booking confirmed on screen but missing from the dashboard (PP-05, unconfirmed) — [PP-BUG]
- UrgentIQ check-in soft-deletes appointment + invite due to webhook order; visit handler never resets `delete_flag` — [UIQ-RCA]
- On-demand ID card upload "unable to upload your id_card": silent 2 MB/type validation or S3 bucket config — [OD-RCA]
- AMD: walk-in returning-patient match fails silently (DOB format) — [GS-0928] ISSUE-001
- AMD: reminder link auto-confirms on GET; cancel on GET with no confirmation or idempotency — [GS-0928] ISSUE-002/012
- AMD: insurance/ID/selfie steps skipped despite practice flags; eligibility never runs — [GS-0928] ISSUE-003/009
- AMD: same-day duplicate booking not prompted (`show_popup_prompt_flag=N`) — [GS-0928] ISSUE-011
- AMD: duplicate master-data options and emergency relationships built from X12 subscriber codes — [GS-1009] ISSUE-004/005
- AMD: cancel reason hard-coded "23"; cancel response discarded; no-show mislabeling — [AMD-PLAN]
- AMD: duplicated `ondemand*` push paths, so a fix on one doesn't apply to the other — [AMD-PLAN]
- `patient_checkin.emr_push_flag` always `N`, so it is not a push-status signal — [GS-1009]
- `advancedmd_appointment_slots` empty in QA blocks slot tests — [GS-1009]
- Debug text leaking into validation ("…email address - test"); wrong DOB format hint "MM/YYYY"; missing apostrophes ("I m", "Patients relationship") — [GS-1009], [E2E-BUG]
- Health History "No" asks to confirm four times; tiles keep aria-checked=false — [GS-1009]
- Phone number on booking replaced by another test patient's number; false "time no longer available" on open slots — [CPT2480]
- Yosi never deletes EMR data (license/insurance); test records accumulate in athena — [CPT2480]
- CTS-1367: preselected AETNA treated as missing; OCR banner wording; internal note shown to patients; not-eligible popup differs from Figma — [CTS-ISS]
- CTS-1367 lesson: UI shipped before API keys (`insurance_meta_update`, `insurance_unsupported_settings`) existed, so the feature can't turn on; verify the backend contract before UI QA — [CTS-CHAT]
- Okta: schema migration not applied in QA while the seed was (BLOCKER-001); always verify `information_schema` first — [OKTA-DEF]
- Okta: SCIM group push dropped ~1 user per batch (MAX(user_code)+1 race under parallel pushes); always test group push of 5+ — [OKTA-LOG]
- Okta: login gated on `a.id` instead of `user_code`; rule is "match on user_code, never id"; regression-test all login paths — [OKTA-LOG]
- Okta: SCIM returned 200 for real failures, so Okta never retried; check 4xx/5xx semantics — [OKTA-LOG]
- Okta: one generic error message masked distinct failure causes; require a distinct message per case — [OKTA-LOG]
- Okta: "No internet connection" banner overlaps the Continue button (possibly a headless artefact) — [OKTA-DEF] DEFECT-001
- Near-zero automated coverage repo-wide (3 real tests); manual E2E on payment, EMR sync, registration chain, scheduling dispatch, internal portal first — [ARCH]
- "Privya payment" directory empty; confirm status before scoping — [ARCH]
- 2FA/patient-match endpoints return the full record to the browser; OTP not bound to the patient — [AMD-PLAN §6.4]

---

## 9. Index of sources

| File | One-line description |
|---|---|
| CPT-2480_QA_report.md | Driver's-license bidirectional athena↔Yosi sync QA: AC table, not-tested list, defects, test data left behind |
| PainDiagram_Test_Cases_QA_and_Preprod.md | 49 Pain Diagram test cases (PD-FUNC/LOC/FLOW/PDF/DASH/CMS/E2E) with steps and status; Jira/Xray import instructions |
| PainDiagram_TestCases_Jira_Xray_Import.csv | Xray step-per-row import file for the above (not parsed deeply) |
| PainDiagram_Test_Execution_Status.csv | Execution summary per test id: status, linked defects, evidence |
| PainDiagram_Test_Report_QA_and_Preprod.xlsx | Spreadsheet version of the pain-diagram test report (not parsed) |
| Pain_Diagram_QA_Test_Report.md | CPT-2332 round 1–2 report: CMS, intake, DB/encryption/events, defects D-01..D-09 |
| Pain_Diagram_Pass_Fail_Report.md | Multi-round pass/fail (R2, OD, Round 4 mapping vs Mapping v3, ↔ carry rule) |
| Pain_Diagram_Open_Defects_for_Dev.md | Blocker/High/Medium dev handoff, incl. E-Sign root cause and CMS filter issues |
| Pain_Diagram_Open_Bugs_for_Dev.md | Retest (11-18) list of still-reproducing bugs plus PM-decision items |
| Pain_Diagram_ADA_Accessibility_Report.md | WCAG 2.1 AA targeted check of the pain diagram and comparison scoring vs other pages |
| Pain_Diagram_QA_Evidence/ | 18 numbered JPG screenshots (CMS settings → intake → E-Sign stuck → PDF 0 pages); no md/txt/js |
| YosiCare_E2E_QA_Test_Report.md | QA E2E (101201): walk-in EN/ES, scheduling QWC, on-demand, CMS read-only, PDFs |
| YosiCare_E2E_Bug_Report.md | BUG-001..015 and OBS-001..024 from the QA E2E run |
| YosiCare_Preprod_E2E_QA_Test_Report.md | Preprod E2E (822201): single-invite intake EN/ES, on-demand, PDFs, flow differences |
| YosiCare_Preprod_E2E_Bug_Report.md | PP-01..PP-35 preprod findings plus a CMS read-only check |
| Architecture_QA_Discovery_Report.md | Whole-repo architecture, module inventory, integration map, coverage snapshot, top-10 risks |
| AdvancedMD_QA_Strategy_and_Test_Plan.md | Full AMD QA strategy: data flows, API surfaces, rate limits, DB checks, test data, severity, TC-APT cases, execution model |
| AdvancedMD_QA_Test_Cases.xlsx | AMD test cases spreadsheet (not parsed) |
| Ondemand_ID_Card_Upload_Error_RCA.md | RCA for the OD "unable to upload your id_card" popup: validation/S3 causes, confirm steps |
| RCA_400501_UrgentIQ_CheckedIn_Patient_Vanishes.md | RCA: UrgentIQ webhook race soft-deletes checked-in appointments; fix options and retest |
| CTS-1367_chat_export.md | Ticket analysis session: Jira summary, user-story gaps for BA, static code review, "not ready for QA" verdict |
| CTS-1367-QA/CTS-1367_QA_Issues.md | CTS-1367 retest: passes, BUG-12..17, blocked items needing dev data |
| CTS-1367-QA/CTS-1367_test_cases.csv | TC-01..TC-39 mapped to US1/US2 ACs with DB baselines |
| CTS-1367-QA/CTS-1367_Bug_Sheet.xlsx, _v2.xlsx | Bug sheets for CTS-1367 (not parsed) |
| CTS-1367-QA/auto/sched.js, intake.js | Playwright scripts for self-schedule and reskin insurance flows (select2, upload+crop, overlays) |
| CTS-1367-QA/auto/figma.js, mkcard.py | Figma frame capture; synthetic insurance-card image generator |
| CTS-1367-QA/auto/*.json, *.txt, shots/ | Run logs and screenshots per scenario |
| OKTA-PU-237/Test_Plan/09-qa-okta-testing-guide.md | Okta SSO+SCIM QA guide: env, setup parts A–D, scenarios, troubleshooting, curl appendix |
| OKTA-PU-237/Test_Plan/00-current-auth-architecture.md | Current dashboard auth (local/Azure/athena) routes, flows, sessions, shared-code risk inventory |
| OKTA-PU-237/Test_Plan/02-solution-document.md, 2026-07-13-design-okta-sso.md | Okta solution and design docs (skimmed) |
| OKTA-PU-237/Test_Cases/okta-sso-scim-test-cases.md | L/S/M case table with results |
| OKTA-PU-237/Regression_Checklist/okta-regression-checklist.md | R1–R4 shared-login regression |
| OKTA-PU-237/Defects_Bugs/BLOCKER-001-..., DEFECT-001-..., known-risk-areas-... | Env blocker (schema not applied), banner overlap defect, eng-review risk map |
| OKTA-PU-237/Test_Evidence/qa-report-qaportal-2026-08-17.md + PNGs | Pre-auth login QA report with health score |
| OKTA-PU-237/Test_Data/05-okta-db-setup-and-prerequisites.md, *.sql | DB setup/seed/rollback for Okta tables (secrets placeholders only) |
| OKTA-PU-237/Sign-off/06-okta-rebuild-handoff.md, 07-deployment-runbook.md, eng-review | Handoff, deploy/rollback/kill-switch runbook, engineering review |
| OKTA-PU-237/docs/pilot/pilot-log.md | Chronological pilot log with root causes and fixes (SCIM race, user_code rule, error messages) |
| OKTA-PU-237/docs/pilot/04-multi-customer-scalability-note.md | Multi-tenant scalability note (not detailed here) |
| OKTA-PU-237/docs/pilot/OKTA-Creds.md | Credential present, not copied (not opened) |
| OKTA-PU-237/docs/pilot/*.docx, *.pdf, okta-login-designs/ | Story doc, solution docx, Azure SSO guide PDF, login mockups (not parsed) |
| OKTA-PU-237/Automation_Scripts/03-okta-developer-setup-guide.md | Dev setup guide (duplicate of docs/pilot/03) |
| e2e-agent/ | Playwright + Claude agent pipeline scaffold: config, guard, DB oracle, impact map, smoke test |
| qa-agents/ | Jira→requirements→test-case agent app with env configs, EMR catalogue, flow templates, URL/credential safety |
| .gstack/qa-reports/qa-report-qaapp-yosicare-com-2026-09-28.md | AMD (500001) report-only browser QA, ISSUE-001..013, health 58 |
| .gstack/qa-reports/qa-report-qaapp-yosicare-com-2026-10-09.md | AMD feature-branch QA: walk-in 10-step results, DB evidence, ISSUE-001..008 |
| .gstack/qa-reports/baseline.json | Health-score/issue baseline for the 09-28 run |
| .gstack/qa-reports/screenshots/ | intakeA–E step screenshots, with `-STUCK-` markers |
| QA_Dashboard_Security_Assessment_2026-11-11.xlsx | Dashboard security assessment (not parsed) |
| QA_Intake_Security_Assessment_2026-11-11.xlsx | Intake security assessment (not parsed) |
| Regression_Checklist_PHP_Vulnerability_Update_Oct2026.xlsx | Regression checklist for the PHP vulnerability update (not parsed) |
| PHP85_Payment_Impact_Regression_Report.xlsx | PHP 8.5 payment-impact regression report (not parsed) |
| AdvamcedMD/ (not in assigned scope) | Also holds AdvancedMD_Code_Level_QA_Review_2026-09-28.md, SelfScheduling_Athena_vs_AdvancedMD_Gap_Analysis_2026-10-26.md, QA plan HTML. Worth reading next for AMD/Athena scheduling detail |
