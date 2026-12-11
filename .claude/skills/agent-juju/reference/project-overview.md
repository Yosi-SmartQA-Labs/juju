# YosiCare / Yosihealth: project overview (product + code, end to end)

Read this first. It explains the product, maps every sub-project, and walks each business flow across services. The detail lives in the deeper references, and this file links to them instead of repeating them:

| Need | File |
|---|---|
| Patient intake, OD, walk-in, pushemr internals, patient flags | `app-map-patient.md` (cited below as **[PAT]**) |
| Onboard, Page CMS, customer support, form portals, configuration_app | `app-map-internal.md` (**[INT]**) |
| api_cron: EMR pulls, invite lifecycle, messaging, webhooks | `app-map-cron.md` (**[CRON]**) |
| Dashboard, scheduling widget, YCC portals, payment tier | `app-map-schedule-ycc-payment.md` (**[SYP]**) |
| Hosts, test practices, tooling | `environments.md` (**[ENV]**) |
| Read-only SQL recipes | `db-cookbook.md` |
| Click paths and defects from earlier QA runs, `master_emr` id list | `past-qa-docs.md` (**[PQD]**), `past-sessions.md` |
| Architecture and risk ranking (2026-09) | `C:\Users\Jeevesh\Yosihealth\Architecture_QA_Discovery_Report.md` (**[ARCH]**) |

Other agents are writing the deep dives on Page CMS, Onboard, dashboard/On-Demand flags and the DB catalog. This file only links to those areas.

Code facts were read from `origin/qa` of each repo on 2026-12-09 (`git -C <repo> show origin/qa:<path>`). Anything marked **(unverified)** is an inference I could not confirm in code. Repo prefixes in paths: `API_APP` = api_application, `APP_APP` = app_application, `API_INT`/`APP_INT` = api_internal/app_internal, `API_SCH`/`APP_SCH`, `API_YCC`/`APP_YCC`, `CRON` = api_cron, `CFG` = configuration_app, `PAY` = payment.

---

## 0. Product overview (user's view)

YosiCare is a **digital front door / patient-intake SaaS for medical practices**. A practice's EMR stays the source of truth for appointments and charts. Yosi:
1. pulls the practice's appointments from the EMR,
2. texts or emails each patient a link,
3. collects demographics, insurance, ID, health history, consents, e-signature and copay on the patient's phone or a clinic iPad,
4. builds a PDF packet and pushes the data and PDF back into the EMR,
5. gives front-desk staff a live dashboard (who is coming, who has finished paperwork, who owes money),
6. follows up after the visit with satisfaction or reputation surveys.

Around that core it offers self-scheduling, walk-in and queue management, on-demand forms, two-way texting (YosiChat), eligibility/OCR and payments.

### 0.1 Users and what each one uses

| User | Where (QA host) | What they do | Main screens / UI names |
|---|---|---|---|
| **Patient** | SMS/email short link `qaapi.yosicare.com/r/<code>` → `qaapp.yosicare.com` (reskin intake). Walk-in: `qaapp.yosicare.com/?pid=<practice_id>` (QR, web or iPad). Scheduling: `qaschedule.yosicare.com/<hash>`. OD: `qaapi.yosicare.com/od/<code>` → `qaapp.yosicare.com/ondemand/`. Payment: hosted page on `qasecure.yosicare.com`. Chat: `qachat.yosicare.com/yosichat/`. Survey: pv-webapp / patientsurvey | Confirm or cancel the appointment, verify identity (DOB, optional OTP/2FA), fill intake pages, upload ID/insurance card/selfie, run eligibility, sign, pay copay or past-due balance, save card on file, self check-in on arrival, book an appointment, answer OD forms and surveys, text the practice | Landing (language, Confirm / "Complete Intake process" / "Skip and proceed to self-check-in"), Patient Verification, paged intake ("Step n of N"), E-Sign, Payment, Card on File, Thank You. Walk-in: "I have an Appointment" / "I don't have an Appointment", Reason For Visit, "Continue as New Patient". Widget: location → provider → slot → Your info → insurance → payment ("I'll do this later") → consent → confirmation → "Complete registration" ([PQD] §2.5, §3.1, §3.3) |
| **Parent / guardian / someone else** | Same links | Fills intake or OD forms for a minor or dependant. The patient's identity is still verified by DOB | Walk-in "I'm registering for: Myself / other". OD send dialog "Who should fill: Patient / Parent-Guardian / Someone else". Guardian/Guarantor intake pages. MicroMD push carries guardian/custodian sections ([PQD] §2.1, §2.5; [PAT] §5.5) |
| **Front-desk / practice staff** | `qaportal.yosicare.com` (practice dashboard; login + OTP, or Okta / Azure AD / athena SSO) | See today's appointments and intake status, open PDFs, resend reminders, invite single or batch patients, send OD forms, collect payments (terminal, card on file, ad-hoc), manage the walk-in queue and wait time, text patients, read survey results and reports, push to EMR again | Menu (`APP_YCC dashboard/includes/menu.php`): **Today Patients** (tabs Yet to be Seen / Checked-In; columns intake icon, E&B $, $ Due, Copy intake link), **Payment** (Payment Summary, Bank Deposits, Card Agreement), **Referrals** (Incoming/Outgoing), **Invite Patients** (Single Invitation, Batch Invitation; Cerner "Upload"), **Queue**, **Surveys** (Completed Survey, Feedback/Reports), **Reports**, **On-Demand**, **Queue Management** (Queue Configuration, Add Walk-in, Patient Queue List), **YosiChat**, **Users** (super-admin only). On origin/master and origin/preprod there is also an **"AI Phone Agent Logs"** button (`fo-tab-manager.js`, `ajax/fo-generate-token.php` → `FO_API_BASE`) that opens an external "FO" app with a token. It is not on origin/qa. Tabs are feature-gated ([SYP] §2.1) |
| **Practice admin (super admin of a customer)** | Dashboard (`super_admin==1`) plus links from its header: **Settings Portal** (`qasettings.yosicare.com`, config-portal), **Survey Admin** (pvs-portal), **Scheduling Admin** (schedule-admin), **Scheduling configuration**, **COVID Schedule**, **Cancellation Rules**, **Current wait time** (header labels in `APP_YCC dashboard/themes/default/layouts/header.tpl`, origin/master) | Manage staff users and locations, configure surveys/reputation (branding, frequency, reminders, social links), self-scheduling providers/slots/visit reasons, queue configuration, cancellation/notification rules | [SYP] §2.6, §2.10, §4 |
| **Yosi internal ops: onboarding / implementation** | `qainternal.yosicare.com/onboard/` and `/page-cms/` | Create the customer, its practices (= locations/departments) and EMR credentials; turn on features; load practice metadata (providers, appointment types, insurances); build intake pages, workflows, messages, PDFs, payment, scheduling, OD, self check-in, eligibility, MRA; clone settings between locations; remove test patients | Onboard: dashboard, Onboard new practice, Modify practice, Features, Users, Practice Meta, Cross Location Practice Grouping, Settings tool, Remove Test Patients, iPad log, Logs, Zoho, Outlook/Telehealth calendar settings. Page CMS menu (`APP_INT page-cms/includes/config-menu.php`): **Practice settings, PDF Pages, Registration Settings, Messaging Settings, Patient Surveys, Scheduling / Enhanced scheduling, Payment Settings, Custom Data Transfer, On-Demand, Self-check-in settings, Eligibility and OCR / RTE eligibility, Multi-resource**, plus **Clone to another location** ([INT] §2, §3) |
| **Yosi customer support** | `qainternal.yosicare.com/customer-support/` | Read-only look-up of a patient's invite, messages, Bandwidth log, payments, survey, EMR push results, MicroMD web-service logs; regenerate PDF | [INT] §5.1 |
| **Yosi forms team** | `qainternal.yosicare.com/portal-developer-forms/`, `/portal-manager-forms/` (+ agreement variants) | Turn a practice's paper PDF forms into fillable, mapped forms: assign to a developer → map fields → manager review → move to production | [INT] §5.2 |
| **Yosi other internal** | `/capsuleportal/` (Capsule pharmacy enablement + impression reports), `/language-portal/` (Spanish strings), `/bulkinvite/` (ETL transmitter rules for bulk invite files) | | [INT] §5.2 |
| **Developers / DevOps** | Repos, `CFG` config files, DB migrations (`*/database/migrations`), one-off scripts (`CRON scripts/`), healthcheck endpoints | Deploy, run migrations, run cron URLs, debug | §5 below |
| **External systems acting as "users"** | api_cron webhooks (Elation, UrgentIQ, Epic, Outlook, SmartLink, AHN), Bandwidth inbound SMS (`APP_YCC dashboard/bandwidth_inbound.php`), Okta SCIM (`qadashboardapi.../scim/v2/okta`), outbound customer webhooks (Lambda) | | [CRON] §1; §4 below |

### 0.2 Product modules (names as they appear in the UI) → where they live

| Module (UI name) | What it is for the user | Configured in | Runtime code | Deep ref |
|---|---|---|---|---|
| **Registration / Intake** ("Complete Intake process", "Registration Settings") | Patient pre-visit paperwork from an invite link | Page CMS Registration Settings (pages, sections, questions, workflow groups), PDF Pages | `APP_APP registration/reskin` ↔ `API_APP registration` | [PAT] §2 |
| **Messaging / Reminders** ("Messaging Settings", "Intake reminder") | Invite and reminder SMS/email series (MSG_1..n), transactional booked/rescheduled/cancelled notices, opt-out | Page CMS Messaging Settings (templates, timing per workflow) | `CRON Patientinvite`, `Bandwidth`, `Application/Plugin/TxnNotification*` | [CRON] §3 |
| **Arrival / Self check-in** ("Skip and proceed to self-check-in", "Self-check-in settings") | Patient says "I'm here" from the link or the arrival page. With athena it can check the patient in inside athena | Page CMS Self-check-in settings | `reskin/ajax/selfcheckin.php` → `pushemr/yosiathena/v1/athenaselfcheckin`. Arrival app (React, source not in repo, `qaarrival.yosicare.com`) | [PAT] §4.1, §5.1 |
| **Walk-in** ("I don't have an Appointment", Queue Management → Add Walk-in) | Patient with no appointment registers on web/QR/iPad and joins the queue | Practice settings (walk-in, visit types), Queue Configuration | `reskin/checkin_walkin.php`, `API_APP registration/module/Patient` (Walkin), Tablet v2, `CRON Walkin` (slot unfreeze) | [PAT] §3.2, [CRON] §4.1 |
| **Queue / wait time** ("Queue", "Patient Queue List", "Current wait time") | Urgent-care style queue, estimated wait | Dashboard Queue Configuration | `API_YCC dashboard/module/Queue(+QueueManagement)`, `API_SCH Selfschedule/v2/Model/QueueWaitTimeCalculationTable.php`, `CRON urgentiqtoyosi` wait time | [SYP] §2.10 |
| **On-Demand (OD)** ("On-Demand", "Send form to patient", "Push EMR") | Staff send any form (consent, questionnaire, pain diagram, past due) to any patient at any time, not tied to an appointment type | Page CMS On-Demand tab (forms + conditions) | `APP_APP ondemand` ↔ `API_APP registration/module/Ondemand`; DB `yosi_ondemand_forms` | [PAT] §3.1, [SYP] §2.8 |
| **Payment** ("Payment Settings", "Payment Summary", "Card Agreement", "Card on File") | Copay at intake or booking, past-due balances, card on file / payment plans, terminal (card present), deposits | Page CMS Payment Settings; practice gateway | `PAY api`/`PAY app` (PCI) + `API_APP registration/module/Payment` (non-PCI) + `API_YCC dashboard/module/Payment` + `CRON Payment` | [SYP] §5 |
| **Eligibility & OCR** ("Eligibility and OCR", "RTE eligibility", E&B $ column) | Insurance card photo → OCR fills policy fields → real-time eligibility (Orbit) | Page CMS Eligibility and OCR / RTE; Onboard Insurance Meta Update | `API_APP registration/module/Eligibility`, `CFG yosi_library/RTE`, `CFG front-end-config/orbit/orbitPlugin.php` | [PQD] §3.5 |
| **Surveys / PVS / Reputation** ("Patient Surveys", "Survey Admin", "Surveys" tab) | Post-visit NPS/feedback, then a route to Google/social reviews; intake-satisfaction survey | Page CMS Patient Surveys, pvs-portal | `CRON PostVisit` (send) → `APP_APP pv-webapp` ↔ `API_APP postvisit`; `APP_APP patientsurvey` | [PAT] §4.2-4.3, [CRON] §3.12, [SYP] §2.5, §4.2 |
| **Scheduling / Self-scheduling** ("Scheduling", "Enhanced scheduling", widget) | Patient books online. The slot is written to the EMR, then the intake invite follows | Page CMS Scheduling / Enhanced scheduling; schedule-configuration; schedule-admin (Yosi-native) | `APP_SCH schedule-widget` ↔ `API_SCH scheduling` (Selfschedule v1/v2, `EmrConnectionLayer`) | [SYP] §3 |
| **COVID schedule** | Legacy vaccine booking | schedule-admin `covid*` | `APP_SCH covid-schedule` | [SYP] §3.7 |
| **Multi-Resource Appointments (MRA)** ("Multi-resource") | Several appointments for one patient on one day (e.g. lab + doctor) get one combined invite | Page CMS Multi-resource | `CRON Application/Plugin/MultiResourceGroup.php`, table `yosi_emr.mra_cycle` | [CRON] §3.8 |
| **YosiChat** (two-way texting) | Staff ↔ patient SMS thread; patient web view after DOB verification | Feature `dashboard_two_way_communication_v2` | `APP_YCC dashboard` YosiChat + `APP_APP yosichat` + `API_APP yosichat` (short link) + Bandwidth inbound | [SYP] §2.9, [PAT] §4.4 |
| **Reports** | Practice metrics, survey reports, internal manual reports | — | `API_YCC dashboard/module/Reports`, `API_INT portal/module/Reports` | [SYP] §2.7 |
| **Referrals** (Incoming/Outgoing) | Referral tracking | flag `practice_refer_show` | `API_YCC dashboard/module/Referral` | [SYP] §2.1 |
| **iPad kiosk / Tablet** | Clinic iPad runs intake / walk-in. Practices get iPad "Yosi codes" | Onboard (iPad log) | Native iPad app **not in repo**; it calls `API_APP registration/module/Tablet` (v1, v2) and `CRON Tablet` (subscriptions, `yosi_practice.practice_ipad_yosicode`) | [CRON] §4.4 |
| **Pain diagram** (CPT-2332) | Body-map page in intake/OD; rendered in PDF; separate document to athena | Page CMS page category "Pain Diagram" | `reskin pain-diagram-action.php`, OD `ajax/pain-diagram.php`, `YosiathenaTable painDiagramDocument` | [PQD] §3.10, `Pain_Diagram_*` reports in repo root |
| **Health history** | Allergies, medications, PMH, surgical, family, social, ROS; prefilled from the EMR | Page CMS questions with EMR mapping | `reskin health-history-save.php`; pull `*toyosi/v1/patientmetadata/*`; push sub-steps | [PAT] §2.5, §5.4 |
| **Consents / E-Sign / PDF** | Signed consent pages → PDF packet (optionally split per page) filed in the EMR | PDF Pages, Practice settings (split) | `API_APP registration/module/Pdf` | [PAT] §2.8, §2.10 |
| **Capsule pharmacy** | Offer Capsule delivery pharmacy during intake (athena) | capsuleportal | `API_INT capsuleportal`, `YosiathenaTable capsuleUserPharmacyUpdate` | [INT] §5.2 |
| **Custom Data Transfer** | Per-practice custom rules that move answers to custom EMR fields / schedule query params | Page CMS Custom Data Transfer | `yosi_cms.practice_custom_data_transfer` | [INT] §3.5 |
| **Bulk / Batch invite** | Upload a patient list → invites (CSV practices, emr 100) | Dashboard Batch Invitation; ETL transmitter rules | `API_APP bulkinvite`, `CRON Csv/Csvyosi` | [PAT] §4.5 |
| **Outbound webhooks** (customer integrations) | Events pushed to a customer's system: `patient.registration_started`, `patient.registered`, `consent.signed`, `consent.all_complete`, `scheduling.started/completed/expired/telehealth_link_available` | `yosi_webhook.yosi_webhook_customer_config`, practice field `yosi_webhook_outbound_enable` | `CFG yosi_library/Webhook/EventPublisher.php` (posts to a delivery Lambda and never fails the caller) | §4.6 |
| **Telehealth / Outlook calendar** | Provider calendars (Outlook) feed Elation slots; telehealth link events | Onboard Outlook/Telehealth calendar settings | `CRON Outlook`, `Calendar` | [CRON] §1.5 |

### 0.3 Glossary

| Term | Meaning (and where it is stored) |
|---|---|
| **Customer** | The paying organisation (a health system or group). It owns one or more practices. Its first super-admin user is created at onboarding in `yosi_emr.practice_staff` ([INT] §2.2). YCC/SSO customers use `ycc_dashboard.users` / `user_mapped_location`. |
| **Practice / Yosi practice_id** | Yosi's unit of configuration, e.g. **101201**. In practice it is **one location/department** of a customer. Almost every setting, page, workflow and message is keyed by this id. Table `yosi_emr.practice` (`practice_id`; its autoincrement `id` is a different number, used by `staff_multi_practice`). |
| **Location** | The UI word for a practice in the dashboard location switcher, Page CMS "Clone to another location" and YCC `yosi_location_code`. **Practice = location** in most screens. "Cross Location Practice Grouping" (Onboard) groups several Yosi practices that share one EMR practice. |
| **EMR practice id / tablespace** | The practice id inside the EMR, e.g. athena **1959031**. `practice.emr_practice_id`. One tablespace can serve several Yosi customers (Privia) ([CRON] migration `athena_department.sql`). |
| **Department / EMR location** | The EMR's department or location, e.g. athena dept 396 ↔ Yosi practice 101201. `practice.emr_department_id`. The Yosi practice is usually 1:1 with an EMR department. Cerner / HL7 practices map EMR locations via `practice_location`. |
| **emr_id** | The EMR vendor code on `practice.emr_id` (catalogue `yosi_cms.master_emr`, §3). It drives which pull cron, push module and scheduling class run. |
| **Appointment** | The EMR appointment copied into `yosi_emr.emr_appointment` by the pull cron (or created by the widget or Single Invitation). |
| **Invite** | Yosi's record that a patient should do intake for an appointment: `yosi_emr.emr_invite`. One per appointment; MRA siblings get their own rows. Carries `workflow`, `workflow_msg_key` (MSG_1..n = which reminder is next), `invite_status`, `yosi_checkin_flag/id`, `is_walkin`. |
| **Single Invitation / Batch Invitation** | Dashboard ways to create an invite by hand (one patient, or a file). |
| **Short link** | `<api host>/r/<code>` (intake), `/od/<code>` (on-demand), chat code. Tables `short_url`, `ondemand_short_url`, `yosichat_short_url`. |
| **Workflow** (messaging workflow) | The rule set that decides whether an appointment gets an invite and which message series it gets. Matched on appointment type / provider by a match filter: `yosi_cms.pms_practice_workflow*` ([CRON] §2.0 step 4). If nothing matches, `block_appointment='Y'`. |
| **Workflow group** (registration) | A set of appointment types and providers that decides **which intake pages** a patient sees ("Display page for"). Tables `workflow_group`, `work_flow_group_appointment`, `work_flow_group_provider` ([INT] §3.3, §7.1 recipe 4). Examples on 101201: Quick Wellness Check, Followup, Office Visit, Pain diagram. Don't confuse it with the messaging workflow. |
| **Page / section / question** | Intake building blocks in Page CMS (`yosi_cms.practice_page`, `page_question`, `master_question`). Question toggles: Required, Data pre-fill, Patient can edit, **EMR question** (`emr_question_flag` = will be pushed), Conditional. |
| **PDF page / PDF Pages** | Templates that render answers into the PDF packet (form-portal output, `practice_pdf_setting`, `page_pdf_page`). |
| **Split PDF** | Instead of one "Full package", the PDF is split per page or group into separate EMR documents. Configured in Onboard Modify practice "dashboard PDF split" (`yosi_emr.practice_dashboard_pdf_pages`) and the PDF page settings. Splits are tracked in `yosi_emr.pdf_download_tracking`. |
| **Check-in (Yosi check-in)** | The patient finished intake and pressed Complete: `yosi_app.patient_checkin` row; `emr_invite.yosi_checkin_flag='Y'`. Not the same as **EMR check-in / self check-in / arrival**, which mark the patient as arrived (in athena via `athenaselfcheckin`; dashboard "Checked-In" tab). |
| **Reskin** | The current intake UI (`registration/reskin/`). It is used when practice `reskin_flag=Y`. "Legacy" = `registration/` root pages. |
| **OD invite** | An on-demand form send: `yosi_ondemand_forms` schema plus OD short URL. `od_invite_id`, `od_type`. It has its own PDF (`ondemandgeneratePdf`) and push (`ondemandemrupdateDataPush`). |
| **Push EMR / emr push** | Sending intake data + PDF to the EMR after check-in (`pushemr`). Logged in `yosi_tracking.emr_push_results` (status, attempt_count, per-sub-push results). Intake: dashboard re-push re-triggers it. **On-Demand "Push EMR" button only regenerates the PDF (`emr_update_flag=N`), no push** — OD push is automatic after completion (see `flags-dashboard-ondemand.md` §2; confirmed CTS-1853). `CRON emrpushreconcile` retries failures. |
| **Pull / meta / prefill** | `*toyosi` = appointment pull. `*metatoyosi` = practice metadata (providers, appointment types, insurances, pharmacies). `patientmetadata/*` = patient demographics, insurance and history pulled at verification to **prefill** intake. |
| **Practice Meta** | Provider / appointment-type / insurance master lists per practice (`yosi_cms.master_*`), loaded by metatoyosi crons or the Onboard Excel import. |
| **Insurance Meta Update** | Onboard flag: Yes = insurance list from EMR meta; No = practice custom insurance list only ([PQD] §2.3). |
| **Eligibility / RTE / E&B** | Real-time insurance eligibility check (Orbit). Dashboard E&B $ column: yellow pending, green eligible, red not eligible. |
| **MRA** | Multi-Resource Appointment group: anchor + siblings, one message series (`mra_cycle`). |
| **Txn notification** | Transactional booked / rescheduled / cancelled message, as opposed to the reminder series ([CRON] §3.10). |
| **10DLC / Bandwidth app id / from number** | SMS sender registration per practice (`practice.messaging_bandwidth_appid`, `messaging_from_number`, `messaging_10dlc_enabled`). |
| **Opt-out / consent to text** | STOP handling and `is_consent_to_text` / athena consent to text ([CRON] §3.11). |
| **Preview** | A Page CMS preview run of intake; sets `practice_setting.preview_flag` and must not push to the EMR. |
| **YCC** | "Yosi Command Center": the newer dashboard/user model (`ycc_dashboard` schema, SSO, `ycc_feature_enable`). The suite repos are `app_ycc` / `api_ycc`. (unverified expansion of the acronym) |
| **PVS / PV** | Post-Visit Survey (reputation management). |
| **Privia customer** | Onboard checkbox for Privia-style multi-customer athena tablespaces. |
| **Past due** | Patient balance from the EMR (`practice_payment_pastdue`, `payment_category=2`); copay = `payment_category=1`. |

---

## 1. Sub-project inventory (every deployable)

Host pattern: QA = `qa<name>.yosicare.com`, preprod = `preprod<name>` or `pre-prod<name>`, prod = no prefix. Each app picks its env with a regex on `$_SERVER['HTTP_HOST']` (§4.5).

| Dir / sub-dir | Stack | Audience | QA host | Main entry points | Calls (API) | Covered in ref? |
|---|---|---|---|---|---|---|
| `APP_APP registration/` (+`reskin/`) | Plain PHP + jQuery, Gulp | Patient | `qaapp.yosicare.com` (`/`, `/reskin/`, `?pid=` walk-in) | `index.php`, `landing.php`, `reskin/index.php`, `reskin/checkin_walkin.php`, `ajax/*.php` | `qaapi…/registration/*`, `qaapi…/pushemr/*` (self check-in), `qasecure` (payment), `qascheduleapi`, `qacronapi`, Orbit `qav.api.orbithc.net` | yes [PAT] |
| `APP_APP ondemand/` | Plain PHP + jQuery, Gulp | Patient | `qaapp.yosicare.com/ondemand/` | `index.php`, `landing.php`, `walkin_visit.php`, `ajax/*` | `qaapi…/registration/ondemand/v1` | yes [PAT] §3.1 |
| `APP_APP yosichat/` | Plain PHP, Gulp | Patient | `qachat.yosicare.com/yosichat/` | `index.php`, `verifyDOB.php` | registration API, chat short link | yes [PAT] §4.4 |
| `APP_APP patientsurvey/` | Plain PHP | Patient | survey host (unverified) | `index.php?inviteid=`, `thankyou.php` | `registration/ondemand/v1/surveyDataGet|Update` | yes [PAT] §4.3 |
| `APP_APP pv-webapp/` | Plain PHP + jQuery | Patient | prod `survey.yosicare.com`; QA unverified | `index.php`, `r/` resolver | `qasurveyapi…/postvisit/` | yes [PAT] §4.2 |
| `APP_APP arrival-app/` | Placeholder (`.gitignore` only); React build lives elsewhere | Patient | `qaarrival.yosicare.com` | n/a | `qaapi`, `qacronapi` (`CFG front-end-config/arrival-app/config.php`) | yes (placeholder) |
| `API_APP registration/` | Zend MVC | Patient apps, dashboard, iPad | `qaapi.yosicare.com/registration/` | `/practice|patient|payment|pdf|ondemand|eligibility|search|tablet/v1|v2/*` | DB, S3, pushemr (curl), cron | yes [PAT] |
| `API_APP pushemr/` | Zend MVC, 17 modules | Internal (async) | `qaapi.yosicare.com/pushemr/` | `/yosiemrupdate/v1/emrupdateDataPush` → `/yosi<emr>/v1/*` | EMR APIs, S3 | yes [PAT] §5 |
| `API_APP r/`, `od/`, `yosichat/` | Plain PHP | Patient | `qaapi…/r/<c>`, `/od/<c>` | `index.php?c=` | DB only | yes |
| `API_APP postvisit/` | Zend | Patient + dashboard | `qasurveyapi.yosicare.com/postvisit/` | `/postvisit/v1/*` | DB | yes |
| `API_APP pmp-api/` | Zend (trimmed postvisit) | Admin/cron | unverified | `/postvisit/v1/*` | DB | brief [PAT] §4.5 |
| `API_APP yosiapi/` | Zend (legacy) | eMD HL7 sender | legacy host | `/v1/emd/newsiu|newadt` | DB | brief |
| `API_APP bulkinvite/` + `APP_INT bulkinvite/` | ZF2 `Etl` | Yosi ops | `qainternal…/bulkinvite/etl/transmitter` | `/etl`, `/login` | bulk-invite DB | brief [INT] §5.2 |
| `APP_INT onboard/` | Plain PHP + jQuery | Yosi onboarding | `qainternal.yosicare.com/onboard/` | `index.php` → `dashboard.php`, `onboard.php`, `practice_edit*.php`, `features.php`, `user.php` | `qainternalapi…/onboard/*`, `/portal/*`, `qasettingsapi` | yes [INT] §2 (deep dive by other agent) |
| `APP_INT page-cms/` | Plain PHP | Yosi onboarding | `qainternal…/page-cms/<page>` | `index.php?p=`, `ajax/*` | `qainternalapi…/portal/<module>/v1` | yes [INT] §3 (deep dive by other agent) |
| `APP_INT customer-support/` | Plain PHP | Yosi support | `qainternal…/customer-support/` | `search-patient.php`, `emr-activity.php` | `qainternalapi…/customersupport/user/v1` | yes [INT] §5.1 |
| `APP_INT capsuleportal/` | Plain PHP (page-cms clone) | Yosi ops | `qainternal…/capsuleportal/` | `index.php?p=` | `qainternalapi…/capsuleportal/practice/v1` | brief |
| `APP_INT language-portal/` | Plain PHP | Yosi ops | `qainternal…/language-portal/` | `List.php`, `add.php`, `edit.php` | onboard DB config | brief |
| `APP_INT portal-{developer,manager}-{forms,agreementforms}/` | Plain PHP | Yosi forms team | `qainternal…/portal-*/` | `index.php`, `mybucket.php`, `approve.php` | `qainternalapi…/formportal(agreement)/*` | brief [INT] §5.2 |
| `APP_INT portal-admin-forms/` | Plain PHP (legacy) | Yosi ops | `qainternal…/portal-admin-forms/` | `addproviders.php` | mock API | brief (low value) |
| `API_INT onboard/ portal/ capsuleportal/ customersupport/ formportal/ formportalagreement/` | Zend | Internal UIs | `qainternalapi.yosicare.com/<sub>/` | `/<module>/v1/<action>` | DB, S3, cron | yes [INT] §1 |
| `API_INT database/` | SQL | Dev | n/a | migrations/scripts (CTS-1612 athena consent) | — | **no** (§5) |
| `APP_YCC dashboard/` | Plain PHP + jQuery, bootstrap-table | Practice staff | `qaportal.yosicare.com` (env `qa`), `qadashboard…` (env `qa_ycc`) | `index.php?q=<page>`, `login*.php`, `ajax/*` | `qadashboardapi`, `qacronapi`, `qasurveyapi`, `qaapi`, `qainternalapi`, `qasecure`, AWS websocket | yes [SYP] §2 |
| `API_YCC dashboard/` | Zend (+SCIM) | Dashboard | `qadashboardapi.yosicare.com` | `/<module>/v1/*`, `/scim/v2/okta` | DB, cron, registration | yes [SYP] §2 |
| `APP_YCC config-portal/` + `API_YCC config-portal/` | Plain PHP / Zend | Practice admin | `qasettings…` / `qasettingsapi…` | `login.php`, `landing.php` | settings API | yes [SYP] §4.1 |
| `APP_YCC pvs-portal/` | Plain PHP | Practice admin | `qaportal…/pvs-portal/` | `branding.php`, `question.php` … | `qasurveyapi`, `qadashboardapi` | yes [SYP] §4.2 |
| `APP_YCC schedule-admin/` | Plain PHP | Practice admin | `qaportal…/schedule-admin/` | `location.php`, `timeslot.php` | `qascheduleapi…/portal/v1` | yes [SYP] §4.3 |
| `APP_YCC schedule-configuration/` | Plain PHP | Practice admin | `qaportal…/schedule-configuration/` | `index.php` | `qadashboardapi…/schedule/v1` | yes [SYP] §4.4 |
| `API_YCC database/` | SQL | Dev | n/a | CPT-2568 copy-link migration | — | **no** (§5) |
| `APP_SCH schedule-widget/` | Plain PHP + jQuery | Patient | `qaschedule.yosicare.com/<hash>` | `index.php`, `prefill-link.php` | `qascheduleapi`, `qasecure`, `qacronapi`, `qainternalapi`, Orbit, **`qaapipy.yosicare.com/api/advancedmdtoyosi/`** (Python AMD service, not in repo) | yes [SYP] §3 |
| `APP_SCH covid-schedule/` | Plain PHP | Patient | `qacovidvaccine.yosicare.com` | `index.php` | `qascheduleapi…/schedule/v1` | yes (legacy) |
| `API_SCH scheduling/` | Zend (Schedule v1, Selfschedule v1/v2, Portal) | Widget, admin | `qascheduleapi.yosicare.com` | `/selfschedule/v2/*` | EMR APIs, payment, cron | yes [SYP] §3 |
| `CRON` (api_cron) | Zend, 43 modules | External scheduler + other services | `qacronapi.yosicare.com` | `/<module>/v1/<action>` | EMR APIs, Bandwidth, Mandrill, S3, pushemr | yes [CRON] |
| `CRON scripts/`, `CRON database/` | PHP CLI / SQL | Dev | n/a | CTS-1240, CTS-1540 scripts; MRA, athena_department, provider_address migrations | — | **no** (§5) |
| `PAY api/` | Zend | PCI tier | `qasecure.yosicare.com/api/` | `/payment/v1/*`, `public/js/paymentform.js` | CardConnect, WorldPay, athena | yes [SYP] §5 |
| `PAY app/` | Plain PHP | Patient | `qasecure…` | `index.php?params=<enc>` | PAY api, registration payment | yes [SYP] §5 |
| `CFG back-end-config/` | PHP library + config | All APIs | n/a | `yosi_library/*`, `yosi-config/<svc>/` | — | yes [INT] §4 |
| `CFG front-end-config/` | PHP config | All apps | n/a | `<app>/config.php`, `orbit/`, `prod-secret/` (do not open) | — | yes |
| `Privya payment/` | Empty folder | — | — | — | — | yes (empty) |
| `*/healthcheck/` | PHP | LB | `<host>/healthcheck/` | `index.php` | — | trivial |
| **Not in any repo** | — | — | — | iPad app; arrival-app source; `qaapipy` Python AMD service; AWS Lambdas (dashboard endpoints on preprod/prod, webhook delivery, websocket; names in `CFG yosi_library/Database/aws_lambda_function_names.php`); external cron scheduler; "FO" AI Phone Agent app; `qasearch.yosicare.com` (commented out in registration config) | | §5 |

QA tooling that ships in the workspace (not product): `C:\Users\Jeevesh\Yosihealth\e2e-agent` (Playwright), `qa-agents` (Jira→tests pipeline), `juju-runs`, `AdvamcedMD/` (AMD QA plan).

---

## 2. End-to-end business flows

Each step lists the actor, then the repo file or route, then the deep reference.

### 2.1 Core scheduled-appointment journey

1. **Practice onboarding** (Yosi ops) → `APP_INT onboard/onboard.php` → `API_INT onboard/module/Practice/src/v1/Model/PracticeTable.php` (`onboard`, `updatePracticeDetail`). This creates `yosi_emr.practice` (emr_id, emr_practice_id, emr_department_id, Bandwidth app/from number), `practice_staff` (customer super admin) and EMR credential tables, and seeds defaults through portal `mapping/v1/defaultSetting`. Features: `features.php` → `practiceFeatures`. → [INT] §2.
2. **Practice meta** (providers, appointment types, insurances) → Onboard Practice Meta or `CRON <emr>metatoyosi/v1/updatePracticeMeta` → `yosi_cms.master_*`. → [CRON] §1.2/§1.5.
3. **Configuration** (Yosi ops, sometimes practice admin):
   - Page CMS (`APP_INT page-cms`, API `API_INT portal`): practice settings, intake pages/workflow groups, PDF pages, messaging templates + workflows (`pms_practice_workflow*`), payment, OD, self check-in, eligibility, MRA, scheduling. Clone to other locations: `portal practice/v1 practiceClone`. → [INT] §3.
   - Settings portal (`APP_YCC config-portal`), pvs-portal, schedule-configuration / schedule-admin for practice-admin-owned settings. → [SYP] §4.
   - Onboard `settings_tool.php` for bulk setting changes (unverified scope; see [INT] §2.1).
   - Static per-env constants: `CFG front-end-config/<app>/config.php`, `CFG back-end-config/yosi-config/<svc>/`.
4. **EMR appointment pull** (external scheduler → `qacronapi`): `CRON <Vendor>toyosi/v1/bookedAppointments` (API pulls) or webhooks (Elation, UrgentIQ, Epic, SmartLink, AHN) or HL7/CSV files (Cerner, eMD, MDoffice, MicroMD, CSV). Shared skeleton `CRON module/Application/src/Controller/Plugin/CommonQuery.php` `executequery` → patient/appointment upsert → workflow match → `processAppointments` → `invitePatient` (`yosi_emr.emr_invite`). → [CRON] §2.0, §3.2-3.3.
5. **Invite / messaging**: `CRON /patientinvite/v1/processInvite?environment=live` (`Patientinvite/src/v1/Model/PatientTable.php`). It writes `invite_tracking` first, builds the short URL, sends email via Mandrill (`CFG yosi_library/Mandrill`) and SMS via Bandwidth (`CFG yosi_library/Bandwidth/BandwidthPlugin.php`), then moves `workflow_msg_key` to the next MSG. Delivery callbacks go to `invite_sms_status`; opens/clicks to `/tracking/v1/open|click`. Transactional notices: `TxnNotification*`. → [CRON] §3.5-3.12.
6. **Patient intake / registration**: `API_APP r/index.php?c=` → `APP_APP registration/index.php` (redirects to `reskin/` when `reskin_flag=Y`) → `landing.php` (confirm/cancel) → DOB verification `API_APP registration/module/Practice/src/v1/Controller/VerificationController.php`. That controller has a 5-attempt lockout (CPT-2544), issues a Cognito IdToken and triggers EMR prefill (`pushemr/yosiemrupdate/v1/getPatientDetails` → `CRON athenatoyosi|elationtoyosi|cerneryosi|advancemdtoyosi .../patientmetadata/*`). Pages are built from CMS config; answers are saved by `SaveAnswerTable` (mid-intake insurance pushes); uploads go to S3. → [PAT] §2.1-2.8.
7. **Eligibility / OCR** (optional, inside intake): card upload → OCR → Orbit RTE. → [PQD] §3.5.
8. **Check-in (complete)**: `reskin/ajax/completecheckin.php` → `/patient/v1/completeCheckIn` (`API_APP registration/module/Patient/src/v1/Model/PatientTable.php` l.117) → `yosi_app.patient_checkin`, `emr_invite.yosi_checkin_flag='Y'`, webhook `patient.registered`. → [PAT] §2.10.
9. **PDF generation**: async `/pdf/v1/generatePdf` (`API_APP registration/module/Pdf/src/v1/Model/PdfTable.php` l.145). Output goes to the S3 PDF bucket, `patient_checkin.pdf_path`, split PDFs (`pdf_download_tracking`), the email after check-in, and the practice notification through `CRON patientinvite/v1/practiceReminder`. → [PAT] §2.10.
10. **EMR push**: from `PdfTable` → `pushemr/yosiemrupdate/v1/emrupdateDataPush` → per-emr_id module (§3). Result in `yosi_tracking.emr_push_results`. Retry with `CRON /emrpushreconcile/v1/athenaIntake|urgentiqIntake`. → [PAT] §5.
11. **Dashboard** (front desk): Today Patients row shows the intake icon (complete, N forms), "View completed forms" → Full package PDF, E&B, $ Due, reminders, Push EMR. → [SYP] §2.2.
12. **Payment**: intake payment page / widget / dashboard terminal / pay link → `PAY api /payment/v1/paymentProcess` (PCI) → `API_APP registration payment/v1/storePayment` (non-PCI DB write) → optional `<emr>/v1/postPayment` push; deposits through `CRON /payment/v1/updateDeposits`. → [SYP] §5.3.
13. **Post-visit survey / PVS**: `CRON /postvisit/v1/...` (`PostVisit/src/v1/Model/PostVisitsTable.php`, `environment=live` only) → SMS/email → `APP_APP pv-webapp` ↔ `API_APP postvisit` → social review redirect; results appear in dashboard Surveys. → [CRON] §3.12, [PAT] §4.2.
14. **Reporting**: dashboard Reports (`API_YCC dashboard/module/Reports`), Page CMS/internal reports (`API_INT portal/module/Reports`, `/manual`), customer-support logs, `yosi_tracking.*`. → [SYP] §2.7, [INT] §5.1.

### 2.2 Other flows

- **On-Demand**: staff → dashboard On-Demand / row hover "Send form to patient" (`API_YCC dashboard/module/Ondemand`) → OD short link `API_APP od/` → `APP_APP ondemand` → `API_APP registration/module/Ondemand` → `/pdf/v1/ondemandgeneratePdf` → `pushemr/yosiemrupdate/v1/ondemandemrupdateDataPush` → dashboard OD list (Completed → View / Push EMR). The patient-initiated variant uses `ondemand/walkin_visit.php`. → [PAT] §3.1, [SYP] §2.8.
- **Walk-in / arrival**: QR / web / iPad `qaapp…/?pid=` → `reskin/checkin_walkin.php` → patient lookup (`reskin/ajax/verification.php`, `postVerifyPatient`; AMD/MicroMD lookups, 2FA OTP) → new or existing patient → for athena `tablet/v2/startCheckinAthena` → same intake engine with **no Payment step** → Queue / Checked-In on the dashboard. UrgentIQ walk-ins are webhook-driven (`CRON urgentiqtoyosi`). Slot freeze/unfreeze: `CRON /walkin/v1/appointmentunfreeze`. → [PAT] §3.2, [CRON] §4.1-4.2, [PQD] §2.5.
- **Self check-in / arrival**: invite link "Skip and proceed to self-check-in" → `reskin/ajax/selfcheckin.php` → `pushemr/yosiathena/v1/athenaselfcheckin` (`self_checkin_status`). Arrival app is a separate React build (`qaarrival`). MicroMD `arrivalInvite` points at a missing route ([CRON] §1.5).
- **Self-scheduling (widget)**: practice link `qaschedule…/<hash>` → `APP_SCH schedule-widget/index.php` → `API_SCH scheduling/module/Selfschedule/src/v2/Controller` → `Model/EmrConnectionLayer.php` → `{Athena,AdvancedMD,Cerner,Elation,Micromd,UrgentIQ,Yosi}Table.php` writes the appointment to the EMR. Copay is authorized at booking (`PaymentHelperPlugin`). Then intake: "Complete registration" or an invite through cron `emrtoyosi/v1/getwepapplink`. Webhooks fire `scheduling.*`. → [SYP] §3.
- **COVID schedule**: `APP_SCH covid-schedule` → `schedule/v1/getCovidSlots|bookCovidAppointment|generateCovidpdf`. Legacy. → [SYP] §3.7.
- **YosiChat**: staff dashboard YosiChat tab ↔ Bandwidth SMS; inbound `APP_YCC dashboard/bandwidth_inbound.php`; patient web link `API_APP yosichat/` → `APP_APP yosichat` (DOB verify); AWS websocket pushes live updates. → [SYP] §2.9, [PAT] §4.4.
- **Customer support**: `APP_INT customer-support` → `API_INT customersupport/module/User/src/v1/Model/UserTable.php`. Read-only joins over invite/tracking/push tables; Regenerate PDF calls `registration/pdf/v1`. → [INT] §5.1.
- **Capsule portal**: enable Capsule per practice, impression reports, `updateCapsuleEligibility` (zip deliverability, athena only). In intake, pharmacy goes to Capsule and the athena push skips the default pharmacy. → [INT] §5.2, [PAT] §5.4.
- **Form portals**: paper PDF → developer bucket → map variables (`formportal/variables/v1`) → manager approve → `movetoproduction` (`yosi_forms.practice_form`) → it becomes a PDF page available in Page CMS. → [INT] §5.2.
- **Bulk invite**: dashboard Batch Invitation or ETL transmitter rules (`API_APP bulkinvite`) / CSV practices (`CRON csv/v1/bookedAppointments` → `csvyosi/v1/csvImport`) → standard invite pipeline. → [PAT] §4.5, [CRON] §1.5.
- **Clone module**: `CRON /clonemodule/v1/*` copies workflow / messaging / provider config between practices. **It writes config.** → [CRON] §1.6.

---

## 3. EMR integration matrix

emr_id values come from `yosi_cms.master_emr` (QA, captured in [PQD] §5.1) and were cross-checked against literals in `CRON` and `API_APP pushemr/module/Yosiemrupdate/src/v1/Model/YosiemrupdateTable.php` (l.100-340 scheduled, l.406-626 OD). "Prefill" = patient metadata pulled at verification by `getPatientDetails` (l.658+) or `API_APP registration/module/Tablet/src/v2/Model/TabletTable.php` (~l.3120-3140).

| emr_id | Vendor | Pull (api_cron) | Push (pushemr; scheduled route) | OD push route | Self-schedule class (API_SCH v2) | Intake PDF to EMR | Discrete data pushed | Prefill at verification |
|---|---|---|---|---|---|---|---|---|
| 1 | athenahealth | `Athenatoyosi` (API pull + patientmetadata), `Athenametatoyosi`, `Athena`, `Athenaselfschedule`, `Walkin`, `EmrServiceToYosi` (optional) | `yosiathena/v1/athenaDataPush` (patient-only: `patient/athenaPatientDataPush`) | `ondemand/athenaOndemandDataPush` + `ondemandencounter/athenaEncounterPush` | `AthenaTable` | yes (CLINICALDOCUMENT, split, pain diagram separate) | demographics, insurance + card image, DL, selfie, pharmacy, PCP, custom fields, health history, consents/privacy, notes, encounter/ROS | yes (insurance, PCP/pharmacy, health history, custom fields/photo) |
| 2 | MD-Office | `Mdoffice` → `Mdofficeyosi/importSiu` (HL7 SIU, S3 `s3-qa-mdoffice`) | none in dispatcher (unverified: no push) | none | — | no (unverified) | — | — |
| 3 | Allscripts (Unity) | `Allscriptyosi`, `Allscriptmetatoyosi` | `yosiallscript/v1/pushAllscript` | same route | — | yes (pdf refs in module) | single push action | — |
| 4 / 6 / 8 / 16 | Greenway / Practice Velocity / MtSinai / SIS | none found | none | none | — | — | — | — (catalogue rows only; PaymentHelperPlugin has `case '4'`, `'6'`) |
| 5 | eMD | `Emdyosi` (HL7 SFTP/S3, `s3-qa-emd`), `API_APP yosiapi` `/v1/emd/newsiu|newadt` | `yositoemd/v1/emdDataPush` | same | — | yes (file drop, unverified) | limited | — |
| 7 | Cerner | `Cernerhl7yosi` (SIU/ADT files/SFTP), `Cerneryosi` (FHIR R4 + patientmetadata) | `yositocerner/v1/pushCerner` **and** `yositocernerhl7/v1/cernerDataPush` | same routes | `CernerTable` | yes (XHTML document) | demographics, insurance, health history | yes (`getDemographicsMeta`, `getPatientHealthHistoryMeta`) |
| 9 | RevolutionEHR | `Revehryosi` (SOAP), `Revehrschedule`, `Revehrmetatoyosi` | `yosirevehr/v1/revehrDataPush` | same | widget has a revehr template ([ARCH]) | yes | single push | — |
| 11 | SmartLink | `Smartlinkyosi/bookedAppointments` (inbound push) | `yosismartlink/v1/pushData` | same | — | yes (unverified) | single push | — |
| 12 | AHN | `Ahntoyosi/appointmentdata` (inbound; code treats as emr 15 family) | — | — | — | — | — | — |
| 13 | Elation | `Elation` (webhooks), `Elationtoyosi`, `Elationmetatoyosi`, `Elationselfschedule`, `Outlook` | `yosielation/v1/elationDataPush` (+ `/encounter`) | same route | `ElationTable` | yes (`UploadIntakePDF`, `UploadOdIntakePDF`) | demographics, history, care team, insurance card, licence, ROS, consents, payment | yes (`updateDetails`, `healthHistory`) |
| 14 | Epic | `Epic` (`changedAppointments` webhook, JWT token) | `yositoepic/v1/epicDataPush` (+ `/encounter`) | same | — | yes | patient, metadata, PMH, allergy | — |
| 15 | MicroMD | `Micromdtoyosi` (HL7/XML/API, SFTP), `Micromdmetatoyosi`, `Marathon` | `yosimicromd/v1/sendMessaging` (only if `practice_setting.webservice_enable_flag='Y'`) | `ondemandsendMessaging` | `MicromdTable` | yes | CCD-like sections incl. guardian/custodian | — (MMD lookups during verification) |
| 17 | AdvancedMD | `AdvanceMDtoyosi`, `EmrServiceToYosi`; widget also calls Python `qaapipy…/advancedmdtoyosi/` | `yositoadvancedmd/v1/advancedMDPush` (self-schedule: `patientInsurance`) | `ondemandadvancedMDPush` | `AdvancedMDTable` | yes | patient, emergency, guarantor, insurance, licence, allergy/PMH, pharmacy, PCP, consents, payment | yes (`updatePatientDemographic`) |
| 18 | Patagonia | none in cron (unverified) | `yosipatagonia/v1/pushPatagonia` | same | — | yes (FTP/web) | CCD sections, payment | — |
| 19 | UrgentIQ | `Urgentiqtoyosi` (webhooks, wait time, OCR/eligibility), `Emrpushreconcile/urgentiqIntake` | `yositourgentiq/v1/emrDataPush` | `ondemandEmrDataPush` | `UrgentIQTable` | yes | patient, guarantor, insurance, licence, photo, history, visit | — |
| 20 | ModMed | **no cron module** on origin/qa; `TabletTable.php` curls `modmedyosi/v1/updatePatientMetadata` (route missing → likely 404, unverified); lib `CFG yosi_library/ModMed/ModMedApiPlugin.php` | none | none | — | — | — | intended only |
| 21 | Tebra | `EmrServiceToYosi` (`CFG yosi_library/EmrServiceLayer`, `ServiceLayerConstant::EMR_MAP`) | `yositoemr/v1/emrpush` (generic, `Emr/EmrPlugin.php`) | `yositoemr/v1/ondemandEmrDataPush` | — | yes (`PdfUpdateService`) | Patient, PCP, Emergency, Guarantor, Insurance | — |
| 22 | Eclipse | `EmrServiceToYosi` | generic `yositoemr` (dispatcher's final `else`, unverified that 22 reaches it) | same | — | yes (unverified) | as Tebra | — |
| 100 | Yosi / CSV | `Csv`, `Csvyosi` (S3 `s3-qa-csv`) | none (no EMR) | — | `YosiTable` (Yosi-native slots, schedule-admin) | n/a | n/a | — |
| adjuncts | Intera, MedPod | n/a (feature flags, not emr_id) | `yosiintera/v1/interaDataPush` at check-in (`practice_features.enable_intera`); `yosimedpod/v1/updateMedpodQuestionnaire` (medpod=Y) | — | — | — | questionnaire/consent | — |

Notes:
- **OD caveat**: only Athena, MicroMD, AdvancedMD, UrgentIQ and generic have dedicated OD routes. Allscripts, eMD, Cerner, RevEHR, SmartLink, Elation, Epic and Patagonia get the **scheduled-intake route** for OD forms. Whether those modules handle OD payloads correctly is untested (unverified).
- Push is fire-and-forget `shell_exec("curl ... &")` / curl. An HTTP 200 from the dispatcher proves nothing, so always check `emr_push_results`.
- Code comments in the dispatcher swap the "Epic" and "Elation" labels for 13/14. The ids above follow `master_emr`.

---

## 4. Cross-cutting concerns

### 4.1 Auth / session per app

| App | Login | Session / token | Pointer |
|---|---|---|---|
| Patient intake / OD / chat | No password. The short-link code is the entry; identity is proven by DOB (and optional OTP/2FA) | PHP session (`session_id` can come from `user_unique_id`), then an AWS **Cognito IdToken** + refresh token issued after verification (`$this->aws_auth->accessToken`) and sent as header `Yosi-Access-Token: Bearer …`. 5 failed DOB attempts lock out (CPT-2544, `claimDobVerificationAttempt`). A page reload ends the session ("progress saved") | `API_APP registration/module/Practice/src/v1/Controller/VerificationController.php` ~l.140-165; `APP_APP registration/config/settings.php` (session l.8-110, `getData` ~l.210-410, `session_expired`) |
| AJAX guard (all plain-PHP apps) | — | `ajax/*` rejected unless `X-Requested-With` is set (403) | `APP_APP registration/config/settings.php` l.74; dashboard `.htaccess` |
| Practice dashboard | email+password → OTP; Okta (`login_okta.php`), Azure AD (`login_azure.php`, env vars `AZURE_AD_CLIENT_*`), athena SSO (`sso/athenaSso.php`, prod redirect hard-coded), Cerner SMART launch | `$_SESSION['_DASHBOARD_STAFF_ID'/'_DASHBOARD_PRACTICE_ID'/'_PRACTICE_EMR_ID']`, 15-min idle timeout (`yosi_cms.session_timeout`), 401 "Session expired" from `getData`. SCIM provisioning `/scim/v2/okta` | [SYP] §2.1, [PQD] §3.9 |
| Settings / pvs / schedule portals | Through the dashboard links (`?pid=`) or own `login.php` | per-app session | [SYP] §4 |
| Onboard | Yosi staff login `AjaxContents/user_login.php` → `user/v1/login`; `_auth_guard.php` | session | [INT] §2.1 |
| Page CMS | `pages/login.php` → portal `practice/v1/login` (`yosi_cms.cms_portal_user`, practice visibility from `cms_portal_user_practice_list`) | `PRACTICE_LOGIN`, `CONFIG_PRACTICE_ID` | [INT] §3.1 |
| Customer support | `ajax/login.php` + `ajax/_auth_guard.php` | session | [INT] §5.1 |
| Form portals / capsule / language / bulkinvite | own login pages | session | [INT] §5.2 |
| Internal APIs | No user token visible. They rely on encrypted params plus network placement (unverified). `RequestGuard` request signing exists but stays inactive until a signing secret env var is set (commit ccf636c8) | — | [INT] §4.1 |
| api_cron | **No auth**. Plain HTTP routes on `qacronapi`; many send real SMS/email or write to EMRs | — | [CRON] §6, §7.5 |
| Webhooks in | SmartLink: key checked against `practice_smartlink_authentication`. Elation/UrgentIQ/Epic/Outlook: vendor payloads (validation varies) | — | [CRON] §1 |
| PCI payment | Encrypted `params` (MCrypt) into the hosted page; gateway creds in an external config dir | — | [SYP] §5.1 |

### 4.2 Encryption / crypto helper
- **Transport encryption of request params**: front ends call `enc()` / `encrypt()` (libsodium `crypto_secretbox`, hex-encoded) and send one `params=` value. APIs decode with `$this->cryptography_obj->decode()`. Library: `CFG back-end-config/yosi_library/Cryptography/CryptographyPlugin.php` (`encode`/`decode`, `sym_encode`/`sym_decode` with padding). Front copy: `APP_APP registration/config/settings.php` `encrypt()`/`decrypt()` ~l.499-545. Consequence: **you can't replay API calls with plain form posts**. Drive the UI ([SYP] §1).
- **PHI at rest**: names, email, phone, DOB and similar are stored encrypted (and upper-cased for `emr_patient`), so query by id, not by name. `master_question.encrypt_flag` marks encrypted answer fields. CTS-1540 extended this to `post_visit_survey_invites`. Ciphertext is all hex and ≥ 34 chars (`CRON scripts/cts-1540-encrypt-survey-invites.php` header).
- Legacy pieces: `Cryptography/RSA.php`, `Rijndael.php`, MCrypt in `PAY app`. **Key material files are committed** (`Cryptography/*.pri|*.pub|secret_*key.txt`, `front-end-config/prod-secret/`). Never open or copy them. Report only that they exist.
- Separate: `pmp-api` crypto ([ARCH] §5 item 6), `Athena/JwtPlugin.php`, `PHPJwt` (Epic/Athena tokens).

### 4.3 S3 buckets (QA names; preprod/prod follow `s3-<env>-*` / `s3dev-*` patterns)
Seen in code and config on origin/qa (counts of references in brackets give a sense of how widely each is used):
`s3-qa-portal` (19: logos, portal assets), `s3-qa-general` (13), `s3-qa-pdf` (12: intake PDFs), `s3-qa-signature` (10), `s3-qa-provider` (10: provider photos), `s3-qa-insurance` (7: insurance cards), `s3-qa-csv` (7: batch/CSV invites), `s3-qa-selfie` (6), `s3-qa-idproof` (6: driver's licence), `s3-qa-formcollection` (6), `s3-qa-payment` (5), `s3-qa-chat` (4: YosiChat attachments), `s3-qa-agreement-pdf` / `s3-qa-agreement-form` (card agreements), `s3-qa-questions-images` (3), `s3-qa-form` (form portal), `s3-qa-phtml`, `s3-qa-mdoffice`, `s3-qa-emd`, `s3-qa-cerner` (HL7 drops). All are suffixed `.yosicare.com` except the agreement buckets. Patient-app constants: `Bucket_Idproof|Bucket_Insurance|Bucket_Selfie|Bucket_Signature` in `CFG front-end-config/{registration,self-scheduling}/config.php`. Dashboard: `S3_{BATCH,PORTAL,PRODUCT,SIGNATURE,PDF,AGREEMENT_PDF}_BUCKET_NAME` in `CFG front-end-config/dashboard/config.php`. AWS keys come from env vars `AWS_ACCESS_KEY_ID_S3` / `AWS_SECRET_ACCESS_KEY_S3`.

### 4.4 Logging / tracking tables (where to look)

| Concern | Table(s) |
|---|---|
| Invite sends / reminder history | `yosi_tracking.invite_tracking`, `email_tracking`, `bandwidth_apicall_logs`, `bandwidth_sms_tracking`, `yosi_emr.dashboard_communication(_en)` |
| Opens / clicks | `yosi_tracking.invite_open_click_tracking` |
| EMR push | `yosi_tracking.emr_push_results` (+ UrgentIQ own tracking); `yosi_emr.pdf_download_tracking` |
| EMR pull | `yosi_tracking.emr_patient_tracking`, `emr_appointment_tracking`, `cron_tracking`, `cerner_siu_import_logs`, `emd_file_process`, `micromd_api_process`, `micromd_file_process`, `smartlink_appointment_tracking` |
| Scheduling | `yosi_tracking.selfscheduling_log`, `selfscheduling_tracking`; `yosi_emr.practice_scheduler_logs` |
| Payment | `yosi_tracking.pci_server_log`, `registration_tracking`, `emr_payment_reminder_tracking`; `practice_payment_reminder_log` |
| Dashboard / reports audit | `yosi_tracking.dashboard_tracking`, `reporting_tracking` |
| Surveys | `yosi_tracking.postvisit_tracking`, `yosi_emr.post_visit_survey_invites` |
| Config change audit | `yosi_customer_config.data_change_log`; Onboard `logs/v1/logs` (written by `CFG yosi_library/Log/LogPlugin.php`); `yosi_cms.portal_log` |
| UrgentIQ tokens | Mongo (`CFG yosi_library/Mongo`, CTS-1959) |
| iPad | `yosi_app.ipad_version_history` |

API exceptions come back as HTTP 202/203 with a stack trace in the body ([CRON] §0). Front-end `getData` failures often show only as `session_expired` or an empty UI.

### 4.5 Environment selection by HTTP_HOST
- Every plain-PHP app includes `CFG front-end-config/<app>/config.php` (via `CONFIG_DIR`) or its own `config/settings.php`. Each one regex-matches `$_SERVER['HTTP_HOST']` to set `$environment`, which then picks API bases and buckets. Dashboard example (`CFG front-end-config/dashboard/config.php` ~l.96-105): `test1`, `test2`, `localportal`→development, `preprodportal`→preprod, `qaportal`→qa, `qadashboard`→qa_ycc, any other `qa`→qa, else production. pvs-portal is similar (l.74-81).
- **Traps**: `APP_YCC config-portal/config/settings.php` has no `qa` branch, so a QA host may fall through to production ([SYP] §1). Preprod/prod dashboard keys point at **Lambda URLs** where QA points at Zend modules ([SYP] §2), so the same click hits different code per env. `localhost` short-circuits in most configs.
- Back-end APIs load `CFG back-end-config/yosi-config/<svc>/{global,local,config}.php` through `config/application.config.php` globs, chosen by the deploy rather than the host (unverified for each service). DB schema names may carry env suffixes (e.g. `yosi_emr_test4`).
- api_cron sends messages **only when the request has `environment=live`** for invites and surveys ([CRON] §3.5, §3.12).

### 4.6 Other shared services
- **Bandwidth** SMS (OAuth 2.0, YSC-269): `CFG yosi_library/Bandwidth/BandwidthPlugin.php`. **Mandrill** email: `CFG yosi_library/Mandrill`. Twilio is mentioned for bulkinvite in [ARCH], but I found no Twilio references in the current maps (unverified).
- **AWS**: Cognito (`AwsOauthPlugin/src/CognitoClient.php`), S3 (`Aws/AwsPlugin.php`), API-Gateway websocket (`AwsWebSocket`), Lambdas (`Database/aws_lambda_function_names.php`, e.g. provider availability sync), webhook delivery Lambda (`Webhook/EventPublisher.php`, gated by `_WEBHOOK_OUTBOUND_CONFIG['ENABLED']` and per-customer `yosi_webhook_customer_config`).
- **Orbit** (eligibility/OCR): `CFG front-end-config/orbit/orbitPlugin.php`, QA `qav.api.orbithc.net`.
- **Google Translate** (`GoogleTranslator`), **Zoho CRM** (onboard), **MS Graph/Outlook** (`CRON Outlook`), **Capsule** API.
- **Table-name registry**: `CFG yosi_library/Database/*.php` maps logical → physical (`yosi_emr`, `yosi_app`, `yosi_cms`, `yosi_practice`/`yosi_data`, `yosi_tracking`, `yosi_ondemand`, `yosi_selfschedule`, `yosi_webhook`, `yosi_customer_config`, `ycc_dashboard`, `yosi_dashboard`, `yosi_forms`, `yosi_forms_card_aggrement`). The DB catalog deep dive is being written by another agent.

---

## 5. Gaps: areas no existing reference covers (or covers only in one line)

**`api_cron/scripts/` (one-off maintenance scripts)**
- `cts-1240-cleanup-duplicates.php`: one-time cleanup of Cerner (emr 7) appointments duplicated across two locations of one customer. It keeps the row with the newest HL7 MSH-7 time and retires the rest (`emr_appointment.delete_flag='Y', status='MOVED'`, `emr_invite` Cancelled) with `emr_appointment_tracking.modified_by='cts_1240_cleanup_script'`. Scoped by `practice.emr_practice_id`.
- `cts-1540-encrypt-survey-invites.php`: backfills encryption of `patient_name/email/phone` in `post_visit_survey_invites`. It is idempotent: anything all-hex and ≥ 34 chars counts as already encrypted.
- QA use: a ticket touching these needs before/after row counts (read-only) and must not be run by QA.

**`*/database/migrations` (schema changes not tracked elsewhere)**
- `api_cron/database/migrations/2026_09_17_mra_cycle_schema.sql`: new `yosi_emr.mra_cycle` (one row per group+practice+patient+date episode, `cycle_no`). It replaces `emr_mra_hold_window`. The header notes that `mra_groups*` tables have no tracked schema.
- `2026_10_05_athena_department.sql`: `yosi_emr.athena_department` cache (tablespace + department → provider group, `active_flag`, `refresh_source` bulk|import). It lets past-due payment work for athena departments not onboarded in Yosi. Writers: `Athenametatoyosi syncAthenaDepartments` (when Page CMS payment settings opens) and `Athenatoyosi paymentUpdate`.
- `2026_10_16_cts1743_provider_address.sql`: `yosi_cms.master_provider.provider_address`, `use_provider_address` for `##PROVIDER_ADDRESS##` (falls back to practice address). Maintained only in Onboard Practice Metadata → Provider.
- `api_ycc/database/migrations/2026_12_03_cpt2568_enable_copylink_dashboard(.sql|_rollback.sql)`: "Copy intake link" dashboard column.
- `api_internal/database/`: CTS-1612 athena consent category migrations, patches and an in-place policy-page conversion script, each with a rollback.
- QA use: when a ticket ships a migration, confirm the columns exist in the QA DB (`information_schema`, read-only) before testing. Rollback files tell you the intended reversible scope.

**Services outside the repos that QA still touches**
- **iPad app**: native client of `registration/module/Tablet` v1/v2 and `CRON tablet/v1/subscriptions`. Version history is in Onboard `ipad_log.php`. There is no source to read, so test it black-box.
- **Arrival app**: React build served at `qaarrival.yosicare.com`, config `CFG front-end-config/arrival-app/config.php` (`API_URL_BASE`, `API_URL_CHECKIN`, cron base). Only a `.gitignore` is in `APP_APP arrival-app/`.
- **`qaapipy.yosicare.com/api/advancedmdtoyosi/`**: a Python AdvancedMD service called by the scheduling widget (`CFG front-end-config/self-scheduling/config.php` l.13, `API_URL_BASE_ADMD`). It is not in any repo here, so AMD widget bugs may live there.
- **AWS Lambdas**: preprod/prod dashboard endpoints, webhook delivery, websocket, provider-availability sync. Behaviour can differ from the QA Zend code.
- **"AI Phone Agent Logs" / FO app**: dashboard button on origin/master and origin/preprod only. It gets a token from `ajax/fo-generate-token.php` (`FO_API_BASE`) and opens an external app in a tab. It is absent on origin/qa, so a QA run cannot see it.

**EMRs with thin or no coverage**
- ModMed (20): library plugin exists and walk-in prefill curls `modmedyosi/v1/updatePatientMetadata`, but no cron module exists, so the route is likely broken (unverified).
- Tebra (21) / Eclipse (22): only through `EmrServiceLayer` (`CFG yosi_library/EmrServiceLayer/EmrServices/Eclipse/*`, `EmrConnector/Emrs/TebraEmr.php`) + `CRON EmrServiceToYosi` + generic `yositoemr` push. They have no self-schedule class.
- Patagonia (18): push only, no pull module found.
- Greenway / Practice Velocity / MtSinai / SIS (4, 6, 8, 16) appear only in the catalogue and in `PaymentHelperPlugin` cases. Treat them as dormant.

**Product areas without click-path docs**
- Settings portal (`qasettings`), schedule-admin, schedule-configuration: code is mapped in [SYP] §4, but no tested click paths exist ([PQD] §2.4).
- Referrals (Incoming/Outgoing), Reports, Queue Management: menu gating is documented, flows are not.
- Language portal, capsule portal, bulkinvite ETL, `portal-admin-forms`: one paragraph each in [INT] §5.2.
- Outbound customer webhooks (`EventPublisher`): event names are listed in §0.2. Customer config lives in `yosi_webhook`. No QA recipe exists for checking delivery, because it goes through a Lambda.
