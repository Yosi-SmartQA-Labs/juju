# YosiCare patient-facing knowledge map (app_application + api_application)

Source of truth for this map: `origin/qa` of `app_application` (tip ae3956a, 2026-12-04) and `api_application` (tip a6ec4d3e, 2026-12-04),
exported read-only. Local `qa` branches diverge (app_application: 45 files / +3687 lines differ, e.g. `registration/yosi-script/*`).
All paths below are relative to the repo named in the prefix (`APP:` = app_application, `API:` = api_application,
`CFG:` = configuration_app). `vendor/`, `node_modules/`, minified JS excluded. No secret values are copied.

Conventions used throughout the code:
- Flags are almost always `'Y'`/`'N'` strings, defaulting to `'N'` when missing.
- Frontend PHP pages talk to the API via `getData($url, $params, 'get'|'post', ...)` in `APP:registration/config/settings.php` (~l.210-300):
  params are url-encoded, then encrypted with `enc()` into a single `params=` query value, plus `device_type` (web/mobileweb),
  `platform=web`, `version=v1`, `browser_name/version`; header `Yosi-Access-Token: Bearer <session access_token>`.
- Invite/patient ids travel encrypted (`enc()`/`dec()`), so DB ids are not directly visible in URLs.

---------------------------------------------------------------------------------------------------

## 1. Sub-project inventory

### 1a. app_application (frontends; plain PHP + jQuery, PHP 8.2 handler per `.htaccess`)

| Folder | Purpose | Stack | Entry point | Host pattern |
|---|---|---|---|---|
| `APP:registration/` | Legacy patient intake ("webapp") for scheduled appointments / invites. Stores GET params into session, then redirects to `reskin/` when practice `reskin_flag=Y`. | Plain PHP, jQuery, Gulp (`package.json`, `gulpfile.js`), Smarty-like `.tpl` layouts | `index.php` (bootstrap/redirect), `landing.php` (language/landing), `ajax/*.php` via rewrite `^ajax/([a-z_]+)$ -> ajax/$1.php` (`.htaccess`) | `webapp.yosicare.com` (prod, see `webapp.yosicare.com/completed` refs), `qaapp.yosicare.com` (QA) |
| `APP:registration/reskin/` | **Current intake UI** ("reskin"/new branding). Same page engine as legacy, plus walk-in self check-in, OTP, OCR insurance, health history, Orbit, pain diagram. | Plain PHP + jQuery; uses parent `../config/settings.php` and `../config/config.php` (`reskin/config11/` is an unused copy) | `reskin/index.php` -> `reskin/landing.php` -> `reskin/ajax/*.php`; `reskin/checkin_walkin.php` for walk-in | same host, path `/reskin/index.php` |
| `APP:ondemand/` | On-demand (OD) intake: patient-initiated visit without pre-existing appointment (`od_invite_id`, `od_type`). Fork of registration with license/insurance upload endpoints and `walkin_visit.php`. | Plain PHP + jQuery, Gulp | `index.php`, `landing.php`, `ajax/*.php` | OD short links resolved by `API:od/index.php` |
| `APP:yosichat/` | Two-way SMS chat web view; patient opens link from SMS, verifies DOB, sees chat (`chat_type.php`, `verifyDOB.php`, `yosichatpostVerifyPatient.php`). | Plain PHP + jQuery, Gulp | `index.php` (reads `$_SESSION['YOSI_CHAT']` / request params `practice_id, sms_application_id, chat_ref_id, url_id, link_type, patient_ref_id, prefered_lang`) | chat short links resolved by `API:yosichat/index.php` |
| `APP:patientsurvey/` | Patient satisfaction survey (questions + thank-you). | Plain PHP | `index.php`, `thankyou.php`, `assets/ajax/*` | survey host |
| `APP:pv-webapp/` | Post-visit (PV) web app: questions, NPS/feedback, "text us" feedback, visit update. Has its own short-link resolver in `pv-webapp/r/`. | Plain PHP + jQuery | `index.php`, `ajax/getquestions.php`, `ajax/updateVisit.php`, `ajax/patientemail.php`, `ajax/textusfeedback.php` | `survey.yosicare.com` (`API:r/index.php` rewrites `dashboard.yosicare.com/pv-webapp/` -> `survey.yosicare.com`) |
| `APP:arrival-app/` | **Placeholder only** on `origin/qa` — contains just a CRA-style `.gitignore` (commit 92d6ed8). Real arrival-app source is not in this repo; its config lives at `CFG:front-end-config/arrival-app/config.php` (QA host `qaarrival.yosicare.com`). | (React build, not in repo) | n/a | `*arrival.yosicare.com` |
| `APP:healthcheck/` | LB health check | PHP | `index.php` | n/a |

### 1b. api_application (backends; Zend/Laminas MVC unless noted)

| Folder | Purpose | Stack | Entry point / routes | Host pattern |
|---|---|---|---|---|
| `API:registration/` | **Main intake API** consumed by registration/reskin/ondemand frontends. Modules: Practice, Patient, Payment, Pdf, Ondemand, Eligibility, Search, Tablet (+Application plugins). | Zend MVC, modules in `module/` | `public/index.php`; routes `/practice/v1[/:action]`, `/patient/v1[/:action]`, `/payment/v1/...`, `/pdf/v1/...`, `/ondemand/v1/...`, `/eligibility/v1/...`, `/search/v1/...`, `/tablet/v1|v2/...` (each `module/*/config/module.config.php`) | prod `apinew.yosicare.com/registration/...`; QA `qaapi.yosicare.com` (`CFG:front-end-config/registration/config.php`); others `pre-prodapi`, `demoapi`, `test1api`, `test2api`, `devapi1`, `localapi` |
| `API:pushemr/` | Push completed intake to EMR/PMS. One Zend module per EMR: Yosiathena, Yosielation, Yositocerner, Yositocernerhl7, Yositoepic, Yositoadvancedmd, Yosimicromd, Yosiallscript, Yosirevehr, Yosimedpod, Yosiintera, Yosipatagonia, Yosismartlink, Yositoemd, Yositourgentiq, Yositoemr (generic), Yosiemrupdate. | Zend MVC | `public/index.php`; routes `/yosiathena/v1[/:action]`, `/yosiathena/v1/encounter|patient|ondemand|ondemandencounter[/:action]`, `/yosielation/v1[/encounter]`, `/yositoepic/v1[/encounter]`, `/yosi<emr>/v1[/:action]` (`module/*/config/module.config.php`) | `apinew.yosicare.com/pushemr/...` (e.g. `.../pushemr/yosiathena/v1/athenaselfcheckin`, `APP:registration/config/config.php`) |
| `API:r/` | Short-link resolver for intake/invite links (`short_url`). Plain PHP. | Plain PHP + mysqli wrapper (`connection.php` includes `CFG:back-end-config/yosi-config/r/connection.php`) | `index.php?c=<code>` | `<host>/r/<code>` |
| `API:od/` | Short-link resolver for on-demand (`ondemand_short_url`). | Plain PHP | `index.php?c=<code>` | `<host>/od/<code>` |
| `API:yosichat/` | Short-link resolver for chat (`yosichat_short_url`), appends `&url_id=<row id>`. | Plain PHP | `index.php?c=<code>` | chat short host |
| `API:postvisit/` | Post-visit/survey API: config (frequency/reminder/communication/branding/social), questions, answers, scoring, verifyPatient. | Zend MVC | `/postvisit/v1[/:action]` + named routes (`module/Postvisit/config/module.config.php`) | postvisit API host |
| `API:pmp-api/` | Slim copy of postvisit API ("PMP" = practice messaging/post-visit config): AdminApi/Api/Cron controllers, config routes only. | Zend MVC | `/postvisit/v1[...]` (`module/Postvisit/config/module.config.php`) | pmp api host |
| `API:yosiapi/` | Small legacy API: `Emd` module receiving HL7-style SIU/ADT (`/v1/emd/newsiu`, `/v1/emd/newadt`) plus Athena/RevolutionEHR connection plugins. | Zend MVC | `public/index.php` | legacy api host |
| `API:bulkinvite/` | Staff ETL tool for bulk invites ("transmitter"/"loader"/"exclude" rules, practice invite download). | ZF2-style (`init_autoloader.php`, module `Etl`) with login | `/`, `/etl`, `/login`, `/[:action][/:id[/:page]]` | internal |
| `API:healthcheck/` | LB health check | PHP | `index.php` | n/a |

Related config (outside scope, read-only references): `CFG:front-end-config/registration/config.php` defines `API_URL_BASE`,
`awsApiList_API_URL_BASE`, `landingPage_API_URL_BASE`, `LANGUAGE_API_URL_BASE`, `SEARCH_API_URL_BASE`, S3 bucket constants
`Bucket_Idproof|Bucket_Insurance|Bucket_Selfie|Bucket_Signature`, payment `INI_PAYMENT_*`, `ORBIT_*`, `selfcheckin_API_URL_BASE`
(values: secret/env specific in that file — not copied). Host CSP allow-list (PCI iframes `pci.yosicare.com`, `pci1secure`,
`qasecure`, `preprodsecure`, `uatsecure`; Orbit `api.orbithc.net`; S3 us-west-2; allowed `frame-ancestors` for embedding customers) is in `APP:registration/.htaccess`.

---------------------------------------------------------------------------------------------------

## 2. Patient intake flow (scheduled invite) end to end

### 2.1 Short link -> landing -> intake bootstrap
1. **SMS/email short link** `https://<host>/r/<code>` -> `API:r/index.php`:
   - `SELECT long_url, invite_id, invite_type, counter, DATE(appointment_date) FROM short_url LEFT JOIN emr_invite LEFT JOIN emr_appointment WHERE short_code='<code>'`
     (raw string concat of `$_GET['c']` — SQL-injection surface; note for security QA).
   - `invite_type = 17` = **walk-in consent link**: shows `API:r/link_unavailable.php` when `short_url.counter >= 3` (OTP lockout) or appointment date < today; appends `&sc=<code>` and whitelisted `&display_type=iframe` (pod iframe).
   - Appends `cancel_flag`, `source`; if `?s=&key=` present, appends `source`/`msg_key` and fires async click tracking `GET <cron base_url>tracking/v1/click?invite_id&source&key` (api_cron).
   - Rewrites `dashboard.yosicare.com/pv-webapp/` -> `survey.yosicare.com` (post-visit links). Unknown code -> plain "Not Found" HTML (HTTP 200, not 404).
   - Short codes are created by `API:registration/module/Application/src/Controller/Plugin/UrlShortnerPlugin.php` (`yosi_emr.short_url`, `<host>r/<code>`) and `.../Plugin/v2/UrlShortnerPlugin.php` (`yosi_emr.ondemand_short_url`, `<host>od/<code>`). Invite links are mostly created by api_cron (out of scope).
2. **Landing page** (invite links usually resolve to `APP:registration/landing.php?invite_id=<enc>&lang=&action=&payment=&cancel_flag=&patient_self_checkin=`):
   - Calls `landingPage_API_URL_BASE` = `/practice/v1/landingPage` (`LandingPageController::landingPageAction` -> `LandingPageTable::landingPage`, `API:registration/module/Practice/src/v1/Model/LandingPageTable.php` l.665).
   - Renders Confirm / Reschedule / Cancel (with reason list) / Save-to-calendar / Bookmark / "Start registration" / "Pay" / "Card on file" buttons driven by `landing_page_details.<lang>` keys `enable_confirmation`, `enable_reschedule`, `enable_cancel` (hidden when `emr_push_cancel=Y`), `enable_registration`, `enable_payment`, `enable_cc_on_file`, `hide_payment_landing`, `display_appointment_details`, `display_location_details`, `enable_save_to_calendar`, `enable_bookmark` (`APP:registration/reskin/landingajax.php`).
   - Button clicks post to `landingajax.php` (`action`=Confirmed/Rescheduled/Cancelled + `reason_id`/`reason_text`), which re-calls landingPage with `action`; status logic in `LandingPageTable.php` l.~2180-2240 (`allow_cancel_reschedule_after_arrival`, `checked-in` handling, CTS-1927 self check-in Cancel/Reschedule texts).
   - Language picker -> `APP:registration/reskin/landinglang.php` -> `/practice/v1/languageUpdate` (`LandingPageTable::languageUpdate` l.3626) updates `emr_invite.selected_lang` and related `short_url` rows.
   - Registration button URL = webapp `?pid=<practice_id>&pname=&psource=&invite_id=<enc>&paper=start&emr=<enc emr_id>&name=<enc>&patient_id=&appointment_id=&paperwork_status=&lang=&reskin_flag=&patient_self_checkin=` (built `LandingPageTable.php` l.2206; similar l.2282-2869 for payment URLs).
3. **Bootstrap** `APP:registration/index.php` + `APP:registration/config/settings.php` l.90-112: any request with `?pid=` destroys the PHP session, optionally pins `session_id(user_unique_id)`, stores all GET params in `$_SESSION['choose-practice']`, and 302s to itself without the query string.
   - `index.php` calls `awsApiList_API_URL_BASE` (`/practice/v1/awsApiList`, `LandingPageController::awsApiListAction`) -> per-practice API URL list (`$_SESSION['AwsApiList']`, consumed by `APP:registration/config/config.php`) + flags (`reskin_flag`, `collect_payment`, `walkin_self_checkin_flag`, `instructionspage.{intake_flag,payment_flag,card_on_file_flag}`, `orbit_location_id`...). If `reskin_flag=Y` -> 302 to `reskin/index.php` (`APP:registration/index.php` l.98-110).
   - `reskin/index.php` repeats awsApiList with `reskin_flag=Y`, sets ~40 session keys (`webyosiPracticeID`, `webyosiInviteId` (encrypted), `webyosiemr`, `lang`, `webyosiPayment`, `webyosiCConFile`, `webyosiPaymentId`, `appointmenttype`, `patient_self_checkinflag`, `intake_checkin_skip` = Y when `enable_cc_on_file=Y` AND `patient_self_checkin=Y`), reads feature flags (§8), loads language strings (`LANGUAGE_API_URL_BASE` -> `$_SESSION['lang_data']`), preview data (`previewpage_API_URL_BASE`), customer embed origins (`/practice/v1/customerEmbedSettings`, `PracticeTable::customerEmbedSettings` l.15145, used by `yosi-script/client-events.js`).
   - **Re-entry guard**: if `$_SESSION['webyosiSession']=='Y'` the page redirects to `../reload` -> `leave.php?p=reload` (`.htaccess` rewrite). Re-opening the bare index in the same browser session lands on reload/leave; a new `?pid=` link resets the session.
   - No invite id => treated as walk-in (`localStorage YOSI_practiceSource='walkin'`, `reskin/index.php` ~l.190).
   - Spanish selector shown only when no invite, `langsel=N`, no schedule_id, not self-schedule, and practice `spanish_enabled=Y` (`reskin/index.php` ~l.142).

### 2.2 Menu / verification components
- JS `APP:registration/reskin/templates/assets/js/main_v2.0.js` loads `ajax/main.php` -> `getVerifyComponents_API_URL_BASE` (`/practice/v1/getVerifyComponents`, `VerificationController::getVerifyComponentsAction` -> `VerificationTable::getVerifyComponents`, `API:registration/module/Practice/src/v1/Model/VerificationTable.php` l.490).
  - If `payment_id` is given and all listed `practice_payment_pastdue` rows have `ppp_payment_completed=1` -> meta 203 + `language_dynamic_fields.payment_completed` text (payment link already paid).
  - Language fallback: `emr_invite.selected_lang`.
  - Returns `pagesList` (`$_SESSION['DYNAMICPAGES']`), `practiceDetails` (logo, timezone, `validation_source`, `emr_id`, `emr_practice_id`, `emr_department_id`, `enable_capsule_flag`, branding color, `session_expired_message`), `awsBucketDetails` (S3 credentials + bucket names, kept in PHP session only), `practiceWalkinDetail` (walk-in hours, 2FA flags, `allow_only_existing_patients_flag`, `allow_inactive_patient_book_appointment`, localized messages), `Zipcode_details` (5/9-digit).
  - Walk-in hours gate in `ajax/main.php`: when `walkin_calendar_flag=Y` and no invite, uses `business_days` and `<day>_hour_start/_end` in practice timezone; outside hours => `stopflow=Y` with `walk_in_scheduler_stop_message`, `location_link`, `global_link`, `walk_in_reset_link`.

### 2.3 Patient verification (DOB etc.)
- Front `APP:registration/reskin/ajax/verification.php` posts verification-page answers to `postVerifyPatient_API_URL_BASE` (`/practice/v1/postVerifyPatient`), adding `validation_source`, `yosi_second_verify`, `walkin_appointmenttype`, `payment_id`, `source`, `msg_key`; merges `$_SESSION['Walkinvisit']`/`DirectWalkin` for walk-ins. Stores raw answers in `$_SESSION['patientVerifyDetails']` (re-sent as `patient_verify_details` on every page/save call).
- Controller `API:registration/module/Practice/src/v1/Controller/VerificationController.php` l.186-216 (on-demand twin l.143-149):
  1. `claimDobVerificationAttempt` (CPT-2544) — table `yosi_emr.emr_invite_dob_attempt` via `API:.../Practice/src/v1/Model/DobVerificationAttemptTable.php` (`MAX_FAILED_ATTEMPTS=5`, `ATTEMPT_WINDOW_MINUTES=15`, `LOCKOUT_MINUTES=30`; columns `invite_id, active_invite_id, failed_attempts, first_failed_at, last_failed_at, locked_until, delete_flag, deleted_at, delete_reason`). Locked => meta 400 with `language_dynamic_fields` `pvp_dob_verification_locked_msg` (same response for correct and wrong DOB while locked). Fails open on DB error, logging `CPT2544_DOB_LOCK_UNAVAILABLE`.
  2. `VerificationTable::postVerifyPatient` (l.2673): builds the patient match WHERE clause dynamically from the practice's verification page questions (`yosi_cms.practice_page` + `page_question` + `master_question` (`emr_table_name/emr_field_name`, `yosi_table_name/yosi_field_name`, `encrypt_flag`) + `page_section_mapping`; `practice_page.data_validation` = `yosi`|`emr`|`csv`). DOB normalized to Y-m-d, phones formatted, encrypted fields compared encrypted+uppercased, gender MALE/FEMALE -> M/F. Address fields are excluded from matching.
     - Invite flow: matches `yosi_emr.emr_patient` (alias `ep`) for the practice; mismatch => meta 400 + `dob_verify_failed=Y` (counts as a failed attempt).
     - Walk-in, `validation_source=yosi`: two-step — first call may return `check_yosi_rules=Y` + rules (ask mobile/email), second call has `yosi_second_verify=Y`; >1 matching profile => meta 409; no match => new `emr_patient` row inserted.
     - On success updates `emr_invite` (yosi user ref, paperwork/summary percentage), returns `access_token`/`refresh_token` (session; then sent as `Yosi-Access-Token` header), `yosi_patient_id`, `yosi_user_id`, `invite_id`, `summary_percentage`, `insurance_required_to_proceed_flag`, `insurance_page_id`, slot info, `survey_details`, `first_time_user*`/`existing_patients_*` messages on failure.
     - Side effects inside verify: past-due/copay updates in `practice_payment_pastdue`; MicroMD (emr 15) patient/appointment webservices; Capsule pharmacy zipcode API; UrgentIQ address update.
  3. `finishDobVerificationAttempt`: success => row closed (`delete_reason='verified'`); data mismatch => keeps the attempt (5th => lockout message); other errors => attempt released.
- After a walk-in verification without invite, the front calls `/tablet/v2/startCheckinAthena` (`verification.php` tail).

### 2.4 Page/form building from CMS config
- Menu: `ajax/dynamic.php` -> `pagesDetails_API_URL_BASE` (`/practice/v1/pagesDetails`, `API:.../Practice/src/v1/Controller/IndexController.php` l.40-60). Controller uses `PracticeTable::pagesDetailsNew` (l.6314) when `insurance_enhancement_flag=Y` (`yosi_emr.practice.insurance_enhancement_flag` or insurance rows in `yosi_cms.question_conditional_question`; `PracticeTable::insuraceNewScript` l.6249), else legacy `pagesDetails` (l.252). Self-schedule / `schedule_id` flows first fetch a token via `pagesToken_API_URL_BASE`.
- Per page: `ajax/page.php` -> `pageDetailsForId_API_URL_BASE` (`/practice/v1/pageDetailsForId`), HTML loaded into `#frmWebPage` (`main_v2.0.js` l.1057, 3862, 4342, 4770). `edit_flag=Y` re-renders from `$_SESSION['DYNAMICPAGES']`; `edit_flag=yes` = back/edit navigation (`$_SESSION['back_page_array']`). Summary/edit: `ajax/edit-page.php`, `ajax/pre-summary.php`, `ajax/summary.php` (`/patient/v1/summaryPage` -> `API:.../Patient/src/v1/Model/SummaryPageTable.php`).
- Page selection logic (`PracticeTable::pagesDetails(New)`):
  - Pages = `yosi_cms.practice_page` (`page_active_flag='Y'`, `delete_flag='N'`, `page_order`) + `master_page_category` (`page_access_name`: verification, demographics, insurance, healthhistory, careteam, policy/consent, esign, summary, custom...), sections `page_section_mapping` (`section_active_flag`), questions `page_question` (`question_order`, `required_flag`, `emr_question_flag`, `disable_web_flag`, `disable_ipad_flag`) -> `master_question` (`question_access_name`, field type via `master_field_type`, storage `yosi_table_name/yosi_field_name`, EMR source `emr_table_name/emr_field_name`, `encrypt_flag`) -> options `question_option` (`answer_value`, `rules` JSON with `hide`).
  - Workflow targeting: invite's appointment type/provider -> `workflow_group`, `work_flow_group_appointment`, `work_flow_group_provider`, `page_workflow_appttype_provider`; selected workflow ids written to `emr_invite` (PracticeTable comments ~l.880-930). Mismatch behaviour from practice setting `registration_workflow_mismatch(_spanish)`; other settings read together: `insurance_title_type`, `appointment_type`, `provider_type`, `race_source`, `ethnicity_source`, `language_source`, `pediatrics_practice`, `max_insurance_in_yosi`, `all_consent_on_one_page` (`PracticeTable.php` l.~590).
  - Conditions: age, gender, returning patient (`checkReturningCondition`), device type, conditional questions (`question_conditional_question`, `question_option_rules_mapping`), "I can't answer" rules, guardian section toggled by `registering_for` (S self / D dependent), insurance hidden when `patient_insurance_used_flag`.
  - **Returning-patient page skip** (CTS-1166, `PracticeTable.php` l.~1287): a page counts as previously completed only if an earlier invite of the same `patient_ref_id` has a `patient_invite_page_mapping` row AND (`patient_checkin` + `patient_invite_processed_pages`) OR a completed On-Demand invite (`yosi_ondemand_forms.invite.invite_status IN ('Completed','Agreement Added','Paid')`). Also `VerificationTable::dropReturningPatientPages` / `dropValidConsentPages` / `isReturningPaperworkDisabled` (l.7897-8015) and `yosi_emr.return_patient_page_block_list`.
  - Athena consent (CTS-1612, `PracticeTable::athenaConsentPageExistsSql` l.201): an active Athena Consent page in the location means old PIV policy pages no longer act as consent.
  - Mapping writes: shown pages -> `yosi_app.invite_page` (PDF page list) and `yosi_app.patient_invite_page_mapping` (`page_shown_date`, `od_invite_id`, `expired_page`); paperwork start/completion timestamps on `emr_invite` (comments ~l.4700); walk-in link gate ~l.4740 (CTS consent link).
  - E-sign + Thank You pages appended last ("Query to get the E-sign and Thank you page", ~l.4200; thank-you text replaces logout field).
- Field types rendered by `ajax/page.php`: textbox, date, future_date, zipcode, radio, checkbox, dropdown, searchdropdown/search_select (PCP/pharmacy/insurance/metadata via `ajax/pcpsearch.php`, `pharmacysearch.php`, `insurancesearch.php`, `employeeinsurancesearch.php`, `metadatasearch.php` -> `/search/v1/*` `SearchTable`), html, button, signature, selfie, id_card/idcard, insurance_card/insurancescan. Health history: `ajax/health-history*.php` + `savemetadata.php`. Pain diagram: `ajax/pain-diagram*.php` -> `/patient/v1/loadPainDiagram|savePainArea|deletePainArea|savePainNone|completePainDiagram|logPainDiagramEvent` (`PainDiagramTable`).

### 2.5 Prefill (EMR vs Yosi) and resume / reopen
- Per question in `pagesDetails` (`PracticeTable.php` l.~1430-1700 and l.4812-4830):
  - `page_question.emr_question_flag='Y'` and patient known => read `yosi_emr.<emr_table_name>` (`emr_patient`, `emr_insurance_details` (all rows), `emr_pcp`, `emr_pharmacy`, `emr_referring_provider`, `emr_allergy`, `emr_medication`, `emr_medical_history`, `emr_surgical_history`, `emr_family_history`, `emr_vaccinations`, `emr_social_history`, `emr_obgyn_history`, `emr_patient_additional_fields`) keyed by `patient_ref_id` (= yosi_patient_id) or `emr_patient.id`; latest row (`ORDER BY id DESC LIMIT 1`) except insurance. These EMR tables are filled by api_cron `<emr>toyosi` syncs (out of scope). Social/OBGYN without `emr_question_id` never prefill.
  - Otherwise — and **as soon as the page is in `patient_invite_processed_pages` for this invite** — read the Yosi answer from `yosi_app.<yosi_table_name>` (`patient_detail` by `id=yosi_user_id`, `patient_custom_page_answer` by `patient_id+question_id+page_id`, `patient_metadata` (health history, `ref_type`), `patient_insurance`, `patient_guardian`...). => First open = EMR prefill; reopen after saving = patient's own answers.
  - Exception: Athena driver's-licence fields (`emr_patient_additional_fields.driverslicensenumber|driverslicenseexpirationdate|driverslicensestateid`, `emr_patient.licence_front_image`) stay EMR-driven on reopen; for Athena (`emr_id=1`) every full-menu load of an existing invite async-calls `<cron_url>athenatoyosi/v1/patientmetadata/customfieldsPhotoUpdate`, throttled 300 s per invite by a temp stamp file (`PracticeTable::refreshAthenaLicenceOnReopen` l.6040, called l.7376).
  - Reschedule carry-over (practice setting `transfer_intake_to_rescheduled_appointment`, `PracticeTable.php` l.~6895-7010): if `yosi_app.rescheduled_appointment_invites.email_sms_send_status IN (2,4)` for the new appointment, only pages tagged `expired_page='Y'` are re-asked (`paperwork_status=2` => all expired); pages that gained questions after completion are also re-asked (CPT-2501).
- Summary percentage: `VerificationTable::summary_percentage_calculation` (l.7112) — stored on `emr_invite`. Front `verification.php` hard-codes `$summary_percentage=65` before the `>=70` pre-summary check => pre-summary path is effectively disabled for non-CC-on-file links.

### 2.6 Saving answers
- Front: `ajax/apifunction.php` (entry points l.117/245/400/621) -> `saveAnswer_API_URL_BASE` (`/patient/v1/saveAnswer`); health history -> `savemetadata.php`, `health-history-save.php` -> `/patient/v1/saveMetaAnswer`.
- API `API:registration/module/Patient/src/v1/Controller/SaveAnswerController.php` l.38-64: `od_invite_id` present => `ondemandsaveAnswerNew` (l.7767); else `saveAnswerNew` (l.3131, insurance enhancement) or `saveAnswer` (l.90) in `SaveAnswerTable.php`. Mandatory params: `practice_id`, `invite_id`.
- Storage rules (`SaveAnswerTable::saveAnswer`): `page_data` JSON per page/section/field (`table_name`, `field_id`, `encrypt_flag`, `component_flag`, `table_auto_id`, `answer{answer,option_id}`).
  - Default components (`patient_first_name`, `patient_last_name`, `patient_gender`, `patient_email`, DOB, phones, address) -> `yosi_app.patient_detail` (encrypted, uppercased; DOB Y-m-d; `registering_for` S/D; pediatric practice forces D). Verification-page values are re-applied from `patient_verify_details`.
  - Custom questions -> `yosi_app.patient_custom_page_answer` (`patient_id`, `question_id`, `page_id`, answer, `delete_flag`).
  - Multi-value questions (guardian, insurance) -> existing rows soft-deleted (`delete_flag='Y'`) then re-inserted.
  - Insurance -> `yosi_app.patient_insurance` (merged image path updated when merge flag); `patient_insurance_used_flag='N'` soft-deletes insurance rows.
  - Page done -> `updateProcessedPageIds` (l.2139) upserts `yosi_app.patient_invite_processed_pages (page_id, invite_id, date_created/date_modified)`.
  - Webhooks: `consent.signed`, then `consent.all_complete` when every consent-category page mapped to the invite is processed (`EventPublisher`, l.1979-1984; categories `_WEBHOOK_OUTBOUND_CONFIG['CONSENT_PAGE_CATEGORIES']`, `isAllConsentPagesComplete` l.2178).
  - Live EMR pushes **during save** (async curl, `SaveAnswerTable.php` l.2059-2099 and l.5721-5839, l.10203-10294): Athena `pushemr/yosiathena/v1/athenaInsuranceDataPush` and `/dynamicAthenaPushFromInsurance`, Athena self-schedule `emrupdateDataPush selfschedule=Y`, Elation `pushemr/yosielation/v1/elationInsurancePush`, Cerner `pushemr/yositocerner/v1/cernerInsurancePush`, UrgentIQ `pushemr/yositourgentiq/v1/urgentiqInsurancePush`, MicroMD `pushemr/yosimicromd/v1/sendMessaging`; Capsule pharmacy (`capsule_id`) push to `yosiathena/v1/capsuleUserPharmacyUpdate`.

### 2.7 Uploads (ID / insurance / selfie / signature)
- Front `APP:registration/reskin/ajax/upload.php` (on-demand: `APP:ondemand/ajax/upload.php`, `license_image_upload.php`, `insurance_image_upload.php`, `document_upload.php`).
  - S3 creds/buckets from `$_SESSION['awsBucketDetails']` (secret, from getVerifyComponents — not copied). Region us-west-2. Missing key => `{"response":"fail","message":"AWS key is missing"}`.
  - `cardType` -> bucket/type token: `id_card` -> id-proof bucket, `idproof`; `insurance_card` -> insurance bucket, `insurance`; `your_photo` -> selfie bucket, `userimages`; `signature` -> signature bucket, `signature`; `pay_signature` -> signature bucket, `PaymentSignature`.
  - Object key: `web_<invite_id>_<type>_<front_|back_|merge_><epoch_ms>.jpg` (random 11-char id when no invite).
  - **Merge flag** `mergeflag[i]='Y'`: one combined image, prefix `merge_`, response key `id_card_mergeimage` / `card_mergeimage[_n]`; else front/back -> `id_card_frontimage|id_card_backimage`, `card_frontimage|card_backimage[_n]` (n = insurance index-1, from digits in `image_id`). Selfie -> `selfie_frontimage`; signature -> `card_frontimage` (second signature `card_frontimage1`).
  - Server-side validation `validate_patient_upload()` (`upload.php` bottom): must be a genuine uploaded file, ≤2 MB (≤30 MB for `document_type`), JPEG/PNG/GIF by content (PDF magic for documents). Any failure => response `fail` with `s3UploadRes`.
  - Returned names are then saved via saveAnswer into the question's yosi table (`patient_insurance` front/back/merged columns, `patient_detail` licence/selfie).
- API: `pagesDetails` uses `field_merge_image_flag` + `card_side_flag` (`both` vs single side; merge forced to N when not both, `PracticeTable.php` l.~1213/1650) to pick `insurance_image`/`licence_image` merged column vs front/back columns for prefill.
- OCR: `ajax/ocrupload.php`, `getocrmessage.php`, `iqfilenamesend.php` (UrgentIQ OCR `cronapi.../urgentiqtoyosi/v1/insuranceOcr`, eligibility `.../insuranceEligibility`), `/eligibility/v1/checkOcrConfiguration|checkInsuranceEligibility|getRteConfig|presign|barcodeScanner` (`API:.../Eligibility/src/v1/Model/EligibilityTable.php`); flags `enable_ocr_for_license`, `enable_ocr_for_insurance`, `auto_run_eligibility_from_intake`, `make_eligibility_mandatory_for_intake_completion`.

### 2.8 E-Sign
- E-sign is a CMS page (category `esign`) appended at the end of `pagesList`; signature canvas `templates/assets/signature/ss.v1.js`, uploaded as `cardType=signature`, then submitted through `ajax/completecheckin.php` (canvas fields `ctlSignature_data*` stripped before the API call).
- Skip: `skip_esign_page_flag` (`PracticeTable::getEsignSkipFlag` l.12535); when `Y`, `PatientTable::completeCheckIn` substitutes an empty `patient_checkin.signature_path` answer.
- Provider signature / consent helpers: `PracticeTable::providerSignature` (l.12366), `allConsentOnOnePage` (l.13890, setting `all_consent_on_one_page`).

### 2.9 Payment / card-on-file
- Front router `APP:registration/reskin/ajax/paymentaction.php` (`action=` `paymentSettings`, `ajaxmpaysummary`, `ajaxmpayform`, `ajaxmcheckout`, `ajaxcardonfile`, `ajaxccauthorize`, `ajaxmcontracttype`, `ajaxmcontract`, `ajaxmremovecontract`, `ajaxmccardinfo`, `ajaxmcreceipt`, `storePaymentSignature`, `storePaymentToken`, `ajaxskipcardonfile`) + `payment-checkout.php` (PCI iframe `INI_PAYMENT_AJAX_BASE`), `contract-card.php` (card-on-file iframe `INI_CCONFILE_AJAX_BASE`), `creditcard_authorize.php` (`INI_AUTHORIZE_AJAX_BASE`), `cardconnect-sign.php`, `contract-type|agreement|receipt|success.php`, `pastduePayCheck.php`, `contact_billing_payment_option.php` (`/payment/v1/paymentUpdate`), `payment-summary.php`.
- Card data is typed into the PCI iframe (hosts `pci.yosicare.com`, `pci1secure`, `qasecure`, `preprodsecure`, `uatsecure` — CSP in `APP:registration/.htaccess`); the app stores only the token/agreement via `storePaymentToken` (`PaymentTable::storePaymentToken` l.4693 -> `yosi_emr.practice_payment_cc_agreement`) and `storePaymentSignature` (l.4671).
- API `API:registration/module/Payment/src/v1/Model/PaymentTable.php`:
  - `paymentSettings` (l.910) reads `yosi_cms.practice_setting` x `master_practice_setting` (gateway, `credit_cards_accepted`, `collect_payment`, `collect_copay`, `collect_past_due`, `enable_cc_on_file`, `enable_adhoc_payment`, `collect_self_pay_flag`, `self_pay_appointment_types`, `visit_specific_copay_mapping`, `enable_collect_predefined_amount`, `pastdue_payment_appointment_types`, `disable_skip_payment`, `disable_skip_cc_on_file`, `disable_cc_on_file_when_self_pay`, `disable_cc_on_insurance_package`...). On-demand reads `yosi_ondemand_forms.invite.payment_data/card_on_file_data`. **Risk:** gateway `merchant_id`/`user_name`/`password` are returned to the front end in reversibly-encoded form (~l.1000).
  - `paymentSummary` (l.127) copay/past-due/adhoc; multi-provider-group batching helpers l.7024-7369.
  - `storePayment` (l.2334) writes `yosi_emr.practice_payment`, `practice_payment_pastdue` (adhoc rows + soft-delete), `practice_payment_mapping`, `practice_payment_billingaddress`, `emr_payment_tracking`, OD `invite.payment_data`; then pushes payment to EMR `pushemr/<emr>/v1/postPayment` (13 yosielation, 17 yositoadvancedmd, 7 yositocerner; MicroMD `yosimicromd/v1/postPayment`; l.3116-3139). Athena: `storeAthenaPayment`, `athenaRecordPayment`, `athenaEReceipt`, `athenaPushPdf`, `athenaCCResponse`. UrgentIQ card -> `yositourgentiq/v1/updateCardToEmr` (l.4749).
- Session flags: `webyosiPayment` (direct pay link), `webyosiCConFile` (CC-on-file link), `webyosiPaymentDirect`, `webyosiCConFileDirect`, `paymentDoneFlag`, `skipcardonfile_flag`, `COLLECT_PAYMENT_FLAG` (`reskin/index.php`, `ajax/verification.php`).

### 2.10 Complete check-in -> PDF -> Thank You
- Front `APP:registration/reskin/ajax/completecheckin.php` -> `completeCheckIn_API_URL_BASE` (`/patient/v1/completeCheckIn`) with final `page_data`, `skip_esign_page_flag`, `is_scan_page` (scan cards configured to show last), `insurance_image_change`, book-after-registration params. Session expired => `{"status":"session_expired"}`.
- API `PatientTable::completeCheckIn` (`API:registration/module/Patient/src/v1/Model/PatientTable.php` l.117):
  - Inserts `yosi_app.patient_checkin` (+ answers on that page), sets `yosi_emr.emr_invite.yosi_checkin_id`, `yosi_checkin_flag='Y'`, `yosi_checkin_date`; publishes webhook `patient.registered`; preview runs reset `yosi_customer_config.practice_setting.preview_flag`.
  - Fires async PDF generation `<pdf_domain_url>generatePdf` (`/pdf/v1/generatePdf`) unless a scan page is pending (then returns `push_pdf_url` for the front to call later).
  - Intera (`yosi_cms.practice_features.enable_intera=Y`) -> `pushemr/yosiintera/v1/...`; Athena chart alert (`alert_text_emr_flag=Y`, CTS-1884) after response via `register_shutdown_function`; Athena same-day encounter (`allow_all_appointments`).
  - Survey thank-you settings, async `paperworkLogUpdate`, click tracking (`enable_invite_open_click_tracking`), self-schedule `yosi_selfschedule.patient_schedule` update + `selfschedule/v1|v2/schedulePDF`.
- `PdfTable::generatePdf` (`API:registration/module/Pdf/src/v1/Model/PdfTable.php` l.145): renders form -> PDF -> S3 (`s3_pdf_bucket_name`), updates `patient_checkin.pdf_path/source_pdf_path`, split PDFs -> `yosi_emr.pdf_download_tracking`, email after check-in (`sendEmailAfterCheckin`), practice registration-complete notification (`<cron_url>patientinvite/v1/practiceReminder`), Medpod questionnaire, then the **EMR push trigger** `pushemr/yosiemrupdate/v1/emrupdateDataPush` (l.770-773; when `emr_update_flag` (default Y) and not preview, or `dashboard_emr_update_flag=Y`).
- Thank You: final CMS page; texts from `PracticeTable::getWalkinThankYouMessage` (l.13550) / `PatientTable::getThankYouMessage` (l.2261); survey CTA when `enable_survey`. Session ends via `logout.php` / `completed.php`.

---------------------------------------------------------------------------------------------------

## 3. On-demand and walk-in flows (differences vs scheduled intake)

### 3.1 On-demand (OD) forms — staff-initiated link
- **Origin**: staff use the On-Demand portal (OD users) -> `/ondemand/v1/onDemandLogin` (`API:registration/module/Ondemand/src/v1/Model/OndemandTable.php` l.99; tables `yosi_ondemand_forms.od_users`, `od_user_multi_practice`, `yosi_practice.practice`), `onDemandDetails` (l.428; pick patient/forms; `createNewEmrPatient` l.929), `onDemandSave` (l.1352).
- `onDemandSave`:
  - `skip_flag=Y` (no appointment) => creates a bare `yosi_emr.emr_appointment` + `emr_invite` for the patient.
  - Optional "other amount" => adhoc row in `yosi_emr.practice_payment_pastdue`.
  - Writes `yosi_ondemand_forms.invite` (OD invite; `payment_data`, `card_on_file_data`, `invite_status`), `invite_pages` (selected forms/pages), `invite_custom_question`, `emr_policy_custom_question` (policy prefill), `invite_log` (encoded email/SMS text).
  - Builds link `<web_url>ondemand/?pid=<practice_id>&pname=&invite_id=<enc emr_invite id>&od_invite_id=<enc OD invite id>&lang=&payment=<Y|N>&source=od&od_type=<first letter of recipient>` (l.1674) and shortens it twice (email type 1, SMS type 2) into `yosi_emr.ondemand_short_url` -> `<site_url>od/<code>` (`Plugin/v2/UrlShortnerPlugin.php`). Recipient = `patient` | `parent_guardian` | `someone_else` (l.1618-1644) => `od_type` = `p` / `p` / `s`. Placeholders `##ONDEMAND_URL_EMAIL##`, `##ONDEMAND_URL_SMS##`, `##PCT_ALTERNATE_TIMEZONE##` (CPT-2326).
- **Patient side**: `/od/<code>` -> `API:od/index.php` (plain redirect to `long_url`, no lock/expiry logic) -> `APP:ondemand/index.php` (same session bootstrap as registration; stores `od_invite_id`, `od_type`).
  - `od_type` `s`/`S` (sent to someone else) uses the token path (`pagesToken_API_URL_BASE`) in `APP:ondemand/ajax/dynamic.php` l.17 — i.e. pages load without patient verification like self-schedule.
  - API URLs come from awsApiList keys `ondemandgetVerifyComponents`, `ondemandPostVerifyPatient`, `ondemandPageDetails`, `ondemandPageDetailsForId`, `ondemandCompleteCheckIn`, `onDemandInsuranceSave`, `onDemandPatientLicenceSave`, `onDemandDocumentSave`, `onDemandPainDiagram`, `ondemandzipCodeSearch` (`APP:ondemand/config/config.php`).
  - Pages from `OndemandPracticeTable::ondemandpagesDetailsNew` (`API:registration/module/Practice/src/v1/Model/OndemandPracticeTable.php` l.141) using **the `yosi_ondemand_forms` copy of the CMS schema** (same table names as `yosi_cms`: `practice_page`, `page_question`, `master_question`...) restricted to the OD `invite_pages`. Athena DL fields stay Athena-driven on reopen here too (l.1084, l.8772).
  - Verification `/practice/v1/ondemandPostVerifyPatient` (same DOB lock wrapper, `VerificationController.php` l.143).
  - Answers: same `/patient/v1/saveAnswer` but `od_invite_id` routes to `SaveAnswerTable::ondemandsaveAnswerNew` (l.7767); health history `saveondemandMetaAnswer` (l.2655).
  - Uploads: OD-only `APP:ondemand/ajax/license_image_upload.php` + `license_upload_function.php`, `insurance_image_upload.php` + `insurance_upload_function.php`, `document_upload.php` + `document_upload_function.php` (posts `od_invite_id`), besides `ajax/upload.php`.
  - Payment: `PaymentTable::ondemandpaymentSettings` (l.5762) / `ondemandpaymentSummary` (l.1796); `storePayment` updates OD `invite` payment columns (l.~2760-2925).
  - Completion: `PatientTable::ondemandcompleteCheckIn` (`PatientTable.php` l.530) saves answers, triggers `<pdf_domain_url>ondemandgeneratePdf` (`PdfTable::ondemandgeneratePdf` l.783), sets `yosi_ondemand_forms.invite.invite_status='Completed'` (other statuses seen: 'Agreement Added', 'Paid'). iPad variant `ondemandIpadCompleteCheckIn` (l.2410).
  - EMR push: `pushemr/yosiemrupdate/v1/ondemandemrupdateDataPush` -> `YosiemrupdateTable::ondemandemrupdateDataPush` (l.368) -> Athena `yosiathena/v1/ondemand/athenaOndemandDataPush` (`YosiondemandathenaTable.php`) + `yosiathena/v1/ondemandencounter/athenaEncounterPush`, others `yositoemd/emdDataPush`, `yosirevehr/revehrDataPush`, `yosismartlink/pushData`, `yositocerner/pushCerner`, `yosielation/elationDataPush`, `yositoepic/epicDataPush`, `yosimicromd/ondemandsendMessaging`, `yositoadvancedmd/ondemandadvancedMDPush`, `yosipatagonia/pushPatagonia`, `yositourgentiq/ondemandEmrDataPush`, `yositoemr/ondemandEmrDataPush`.
  - Returning-patient logic treats a completed OD form as completing the page for later intakes (`patient_invite_page_mapping.od_invite_id` + OD `invite_status`, `PracticeTable.php` l.~1287).
  - Post-visit-like survey for OD: `/ondemand/v1/surveyDataUpdate|surveyDataGet` (`OndemandTable.php` l.2065/2186).

### 3.2 Walk-in (no invite) — web/QR/pod/iPad
- Entry: practice web link `?pid=<practice_id>` without `invite_id` (QR/kiosk/website widget), optional `&w=<blob>` staff link, `&appointmenttype=`, `&walkin_registration=Y&dob=` (`reskin/index.php` l.20-30). Session flag `walkincheck`; `localStorage YOSI_practiceSource='walkin'`.
- Staff/pod link: `/practice/v1/walkinStaffLink` (`VerificationTable::buildWalkinStaffLink` l.208): requires practice active + `enable_walkin`; `w` = encrypted payload (practice, appointment type, `skip_2fa`) via `WalkinLinkPayload`; returns `staff_walkin_link` (`<web_url>?pid=&w=`) and a widget snippet (`walkin_widget_script_url` per env). `w` is decoded in `decodeWalkinLinkParams` (l.401) and preselects the walk-in option (`preselectWalkinOption` l.332).
- Hours gate: `ajax/main.php` (`walkin_calendar_flag`, `business_days`, per-day hours, stop message) — see §2.2.
- Walk-in pages: `pagetype` `verification_walkin`, `walkin_visit_type`, `walkin_create_appt`, `workflow_select` (`main_v2.0.js` l.8355). Visit type/provider/notes go into `$_SESSION['Walkinvisit']` (`ajax/walkin_visit.php`) and are merged into postVerifyPatient (`appointment_type`, `provider`, `additional_notes`, `workflow_group`, `walkin_appointment_datetime`). postVerifyPatient then creates the Yosi invite+appointment (`VerificationTable::CreateYosiInviteAppointment` l.8356), may freeze/consume EMR slots (`freezeWalkinSlots`, `useFreeSlots`, `getFreeSlots`, `mmdSlotCreation` l.8500-8780; Athena `athena_appointment_slots`, MicroMD `micromd_appointment_slots`).
- Slots: `ajax/walkin_slots.php` -> `/tablet/v2/walkingAvailableSlots`; `ajax/walkin_timeslots.php` -> `/tablet/v2/walkingTimeSlots`; `ajax/completewalkinslot.php` -> `/patient/v1/completeWalkinSchedule` (`PatientTable::completeWalkinSchedule` l.2634 -> `WalkinTable::createEMRAppointmentFromWalkin` l.102 with Athena/Elation/MMD variants l.251/615/760). "Book appointment after registration" (`enable_book_appointment_after_registration`, `freeze_slot_time_book_appot_after_registration`) books the EMR appointment inside `completeCheckIn`; failure returns `slot_error_message`/`show_slot_page`.
- 2FA / OTP (walk-in scheduling): `ajax/walkin_send2FAVerificationCode.php` -> `/tablet/v2/createIpadOtp`; `ajax/verifywlakinOtp.php` -> `/tablet/v2/verifyIpadOtp` (`TabletTable::verifyIpadOtp` l.388, table `yosi_emr.ipad_patient_otp` with `expires_at`); flags `scheduling_2fa_phone_flag`, `scheduling_2fa_email_flag`, "I don't have email/phone" options (`ajax/main.php`). Self-schedule-API OTP: `ajax/sendVerificationCode.php` -> `<SELF_SCHEDULE_API_URL_BASE_V2>createotp`, `ajax/verifyOtp.php` -> `verifyotp`, `ajax/patientEMRDataValidate.php` -> `patientEMRDataValidate` (api_schedule).
- **Walk-in consent link (invite_type 17)**: after a staff-assisted walk-in, `VerificationTable::mintConsentLink` (l.469) mints once per invite a `short_url` (`invite_type=17`, long URL from `buildConsentIntakeUrl` l.433 with `&invite_type=<consent>`). Patient opens `/r/<code>` (lock/expiry checked in `API:r/index.php`), enters OTP; a wrong code increments `short_url.counter` (`TabletTable::countConsentLinkAttempt`, `TabletTable.php` l.~430-470) — 3 wrong => `consent_link_locked=Y` and the link shows `link_unavailable.php`. Count lives in DB, not session. Link also expires after the appointment date.
- Self check-in (arrived patient): landing link with `patient_self_checkin=Y`; `ajax/selfcheckin.php` -> `selfcheckin_API_URL_BASE` (`pushemr/yosiathena/v1/athenaselfcheckin`, `YosiathenaTable::athenaselfcheckin` l.6381 -> Athena `POST /appointments/{id}/checkin`, `self_checkin_status` table, health history pushed at self check-in, CTS-1938) then destroys the session. `walkin_self_checkin.php` (status lookup via landingPage), `checkin_walkin.php` (find appointment by DOB+name/phone using `/tablet/v2/ipadsettings`, `getPatientAppointmentDetails`, `validatePatientDetails`; multiple-appointment chooser; 2FA). Flags: `walkin_self_checkin_flag`, `instructionspage.intake_flag/payment_flag/card_on_file_flag`, `intake_checkin_skip`.
- Differences summary (QA): walk-in has no invite until verification creates one; validation source may be Yosi (two-step, 409 on duplicates) instead of EMR; hours gate and slot freeze apply; `allow_only_existing_patients_flag` blocks new patients; `allow_inactive_patient_book_appointment`; OTP/2FA; consent link lock (3) differs from DOB lock (5/15/30).

---------------------------------------------------------------------------------------------------

## 4. Arrival app, post-visit, survey, chat, pmp-api, other APIs

### 4.1 Arrival app
- `APP:arrival-app/` on `origin/qa` holds only a CRA `.gitignore` (commit 92d6ed8 "First Commit - Master"); **no source in this repo** — treat it as a separately built React bundle.
- Its runtime config is `CFG:front-end-config/arrival-app/config.php` (constants `API_URL_BASE`, `API_URL_CHECKIN`, `INI_WEB_BASE`, `INI_WEB_SERVERNAME`, `zipCodeSearch_API_URL_BASE`; QA host `qaarrival.yosicare.com`; check-in calls go to api_cron (`qacronapi.../micromdtoyosi/...`) — values not copied).
- Related intake-side arrival features in this scope: landing-page "arrival time" placeholders `##ARRIVAL_TIME_{n}{minutes|hours}##` and setting `display_arrival_time` (`API:registration/module/Practice/src/v1/Model/LandingPageTable.php` l.1231-1248, l.1779); arrived-patient states `checked-in` + `allow_cancel_reschedule_after_arrival` (l.~2181); self check-in (§3.2).

### 4.2 Post-visit (PV) web app + API
- Patient link: PV short link via `API:r/index.php` (rewrites `dashboard.yosicare.com/pv-webapp/` to `survey.yosicare.com`) or `APP:pv-webapp/r/index.php` (own copy of the resolver on `short_url`, appends `cancel_flag` only).
- Front `APP:pv-webapp/index.php` -> `POSTVISIT_API.'getLandingText'`, `updateVisitCount`; `ajax/getquestions.php` -> `questionsLists`; `ajax/apifunctions.php`/`updateVisit.php` -> `saveAnswer`; `ajax/patientemail.php` -> `saveScoreData`; `ajax/textusfeedback.php` -> `textUsFeedback`. `POSTVISIT_API` is defined in the shared front-end config (the `define` in `APP:pv-webapp/config.php` l.62 is commented out); `updateVisitCount` exists only in **api_cron** `module/PostVisit` (not in api_application) => PV front calls api_cron for at least that action.
- API `API:postvisit/` (`/postvisit/v1/...`, `module/Postvisit/config/module.config.php`):
  - `ApiController`: `questionsLists`, `saveAnswer`, `verifyPatient`, `androidSaveAnswer`, `saveScoreData` (`Model/ApiTable.php`).
  - `AdminApiController`: `frequencyMsgConfig`, `reminderMsgConfig`, `communicationMsgConfig`, `brandingColorConfig`, `socialMediaConfig`, `allConfigList`, `saveQuestion`, `questionOrderUpdate`, `questionsList` (`Model/AdminApiTable.php`).
  - `IndexController`: `sendInvite`, `getLandingText`, `completedSurvey(Download)`, `viewSurvey(PDFDownload)`, `dashboardReports(Download)`, `textUsFeedback`, `sendSurveyThankyouMessage` (`Model/PostvisitTable.php`, 4457 lines; CSV columns `Model/SurveyExportColumns.php`).
  - Tables (`yosi_emr`): `practice_post_visit_survey_config`, `post_visit_survey_questions`, `post_visit_survey_questions_type_options`, `post_visit_survey_answers`, `post_visit_survey_answers_type_options`, `post_visit_survey_invites`, `post_visit_survey_invites_sent`, `post_visit_survey_score`, `post_visit_survey_reviews`, `post_visit_survey_action_history`, `post_visit_survey_template` (names from `CFG:back-end-config/yosi_library/Database/yosi_emr.php`; usage `PostvisitTable.php`).
- `API:pmp-api/` = trimmed postvisit API (same `/postvisit/v1` routes for config + `ApiController::practiceMessageTemplate`, `CronController::practiceMessageTemplate`, `IndexController::sendInvite`); reads `post_visit_survey_config` (`pmp-api/module/Postvisit/src/v1/Model/AdminApiTable.php`). Practice-messaging (PMS) config editor backend.

### 4.3 Patient survey (intake / on-demand satisfaction)
- `APP:patientsurvey/index.php` + `common.php`: `?inviteid=` -> `surveyDataGet_API_URL_BASE` (`/registration/ondemand/v1/surveyDataGet`); submit via `assets/ajax/model.php` -> `surveyDataUpdate` (`APP:patientsurvey/config/config.php`; fallback host is pre-prod). API `OndemandTable::surveyDataUpdate` (l.2065) / `surveyDataGet` (l.2186).
- Intake Thank-You survey CTA settings come back from `completeCheckIn`/`postVerifyPatient` as `survey_details` (`enable_survey`, `survey_thankyou_button_text`, `survey_thankyou_description`; `PatientTable.php` l.~170, `APP:registration/reskin/ajax/verification.php` l.~122).

### 4.4 Chat (YosiChat)
- SMS link `/<chat host>/<code>` -> `API:yosichat/index.php` (`yosichat_short_url`, appends `&url_id=<row id>`) -> `APP:yosichat/index.php` storing `practice_id, sms_application_id, sms_to_number, sms_from_number, emr_id, chat_ref_id, url_id, link_type, status_ref_id, patient_ref_id, prefered_lang, patient_mobile_phone` in session.
- `link_type` map (`APP:yosichat/index.php` l.~40): 1 = `secure_message` (`yosichatGetPracticeDetails`), 2 = `location_list` (`getMultiLocation`), 3 = `patient_authentication` (`yosichatGetPracticeDetails`). Calls go to `API_URL_BASE + COMMUNICATION_API_V2` (= `dashboardcommunication/v2/`, defined in `CFG:front-end-config/dashboard/config.php` — dashboard/communication API outside this scope).
- DOB verification: `ajax/verifyDOB.php`, `ajax/yosichatpostVerifyPatient.php` -> `yosichatpostVerifyPatient`; location pick `ajax/chat_type.php` -> `getMultiLocation`.
- Media download `APP:yosichat/download.php`: requires `webyosichat-practice_id` in session (403 otherwise), streams from the chat S3 bucket / 1-minute presigned URL (bucket creds are constants — not copied; cf. branch `bugfix/YSC-243-HIPAA--P0]-SECURITY]-Chat-media-S3-objects-public-read`).

### 4.5 Other APIs in api_application
- `API:yosiapi/` `Emd` module: `/v1/emd/newsiu`, `/v1/emd/newadt` receive eMD (emr_id 5) SIU/ADT messages for practices with `practice.emr_id='5'` (`yosiapi/module/Emd/src/v1/Model/EmdTable.php` l.43/127). Plus legacy `AthenaAPIConnection`, `RevolutionEHRConnection` plugins.
- `API:bulkinvite/` ETL admin: per-practice invite **transmitter** (`practice_invite_transmitter`), **exclude** rules (`practice_invite_exclude`), **loader**, target files (`practice_invite`) (`bulkinvite/module/Etl/src/Etl/Model/EtlTable.php`, controller `IndexController.php` with login).
- `API:registration` extra modules used by the patient apps: `Search` (`/search/v1/zipCodeSearch|pcpSearch|pharmacySearch|metaDataSearch|insuranceSearch|getallergy|getmedications|getEmployerCompany|...`, `SearchTable.php`), `Eligibility` (`/eligibility/v1/presign|barcodeScanner|getRteConfig|checkOcrConfiguration|checkInsuranceEligibility`), `Tablet` v1/v2 (iPad + web walk-in: `createIpadOtp`, `verifyIpadOtp`, `getPatientAppointmentDetails`, `validatePatientDetails`, `startCheckinAthena`, `practicesLocGroupList`, `awsuploadpresignedurl`, `walkingAvailableSlots`, `walkingTimeSlots`, `admincodeLogin`, `ipadsettings`), `Pdf` (`generatePdf`, `generateInProgressPdf`, `loadForm`, `viewForm(Pdf)`, `orderPdf`, preview variants).

---------------------------------------------------------------------------------------------------

## 5. pushemr — when/how intake data reaches each EMR

### 5.1 Triggers (all async `curl`/`shell_exec`, fire-and-forget)
| When | Caller | Endpoint |
|---|---|---|
| After intake PDF generated (main path) | `PdfTable::generatePdf` (`API:registration/module/Pdf/src/v1/Model/PdfTable.php` l.770-773) — when `emr_update_flag` (default `Y`, not preview) or `dashboard_emr_update_flag=Y` | `pushemr/yosiemrupdate/v1/emrupdateDataPush` (`practice_id`, `invite_id`, `yosi_checkin_id`, `insurance_image_change`) |
| After OD form PDF | `PdfTable::ondemandgeneratePdf` (l.783) | `pushemr/yosiemrupdate/v1/ondemandemrupdateDataPush` |
| During page save (insurance) | `SaveAnswerTable` l.2059-2099, 5721-5839, 10203-10294 | Athena `yosiathena/v1/athenaInsuranceDataPush`, `yosiathena/v1/dynamicAthenaPushFromInsurance`; Elation `yosielation/v1/elationInsurancePush`; Cerner `yositocerner/v1/cernerInsurancePush`; UrgentIQ `yositourgentiq/v1/urgentiqInsurancePush`; MicroMD `yosimicromd/v1/sendMessaging`; self-schedule `yosiemrupdate/v1/emrupdateDataPush selfschedule=Y` |
| At check-in completion | `PatientTable::completeCheckIn` (l.~430-450) | Intera `yosiintera/v1/interaDataPush` (`practice_features.enable_intera`); Athena chart alert (`alert_text_emr_flag`); Athena same-day encounter |
| Medpod practices | `PdfTable::generatePdf` (l.725) | `yosimedpod/v1/updateMedpodQuestionnaire` (`practice_features` medpod=Y) |
| Payment stored | `PaymentTable::storePayment` (l.3116-3139) | `<emr>/v1/postPayment` (elation, advancedmd, cerner, micromd, patagonia, urgentiq, yositoemr) |
| Self check-in | `APP:registration/reskin/ajax/selfcheckin.php` | `yosiathena/v1/athenaselfcheckin` |
| Walk-in start | `APP:registration/reskin/ajax/verification.php` | `/tablet/v2/startCheckinAthena` (Athena `startcheckin`) |

### 5.2 Dispatcher `Yosiemrupdate`
- `API:pushemr/module/Yosiemrupdate/src/v1/Controller/IndexController.php` (`emrupdateDataPush`, `ondemandemrupdateDataPush`, `getPatientDetails`) -> `YosiemrupdateTable::emrupdatepush` (l.54).
- Loads `yosi_app.patient_checkin` (id = `yosi_checkin_id`) + `yosi_emr.emr_invite` + `emr_appointment` (`appointment_id`, `patient_id`, `provider_id`, `log_id` = Cerner encounter) + `emr_patient` (`patient_id_external`) + `practice` (`emr_id`, `emr_practice_id`, `emr_department_id`, `emr_form_id`) + `emr_invite.is_walkin`. Self-schedule variant keys by invite.
- Routing by `practice.emr_id` (`YosiemrupdateTable.php` l.~100-340):

| emr_id | EMR | Condition | Endpoint |
|---|---|---|---|
| 1 | athenahealth | patient_id+appointment_id | `yosiathena/v1/athenaDataPush` |
| 1 | athenahealth | patient_id only (no appt) | `yosiathena/v1/patient/athenaPatientDataPush` |
| 1 | athenahealth | neither | nothing sent; `error_log('CTS-834 no Athena push dispatched ...')` |
| 3 | Allscripts | patient+appt | `yosiallscript/v1/pushAllscript` |
| 5 | eMD (Emdyosi) | always | `yositoemd/v1/emdDataPush` |
| 7 | Cerner | always | `yositocerner/v1/pushCerner` (with `emr_patient_id`+`emr_enconter_id` when `log_id`) **and** `yositocernerhl7/v1/cernerDataPush` |
| 9 | RevolutionEHR | patient+appt | `yosirevehr/v1/revehrDataPush` |
| 11 | SmartLink | patient+appt | `yosismartlink/v1/pushData` |
| 13 | Elation (code comment says "Epic") | patient_id | `yosielation/v1/elationDataPush` |
| 14 | Epic (code comment says "Elation") | patient+appt | `yositoepic/v1/epicDataPush` |
| 15 | MicroMD | `yosi_emr.practice_setting.webservice_enable_flag='Y'` | `yosimicromd/v1/sendMessaging` (POST) |
| 17 | AdvancedMD | patient+appt, not self-schedule | `yositoadvancedmd/v1/advancedMDPush` (+`insurance_image_change`); self-schedule -> `yositoadvancedmd/v1/patientInsurance` |
| 18 | Patagonia | always | `yosipatagonia/v1/pushPatagonia` |
| 19 | UrgentIQ | always | `yositourgentiq/v1/emrDataPush` |
| 21 | generic EMR service | always | `yositoemr/v1/emrpush` |

(EMR names inferred from module names; `master_emr` lookup table in `yosi_cms` is authoritative.) OD routes are the `ondemand*` twins listed in §3.1.

### 5.3 Field mapping model (shared by all EMR modules)
- Only questions with `page_question.emr_question_flag='Y'` on pages mapped to this invite (`patient_invite_page_mapping`) are pushed.
- Mapping query (`YosiathenaTable::athenapush` l.~255; generic `EmrPushBaseTable::getEmrFieldData` `API:pushemr/module/Yositoemr/src/v1/Model/EmrPushBaseTable.php` l.248): `yosi_cms.practice_page` -> `page_question` -> `master_question` (`yosi_table_name`, `yosi_field_name`, `encrypt_flag`) joined to `emr_field_mapping` (`emr_table_name`, `emr_field_name`, `emr_key` (API param), `emr_value`, `match_type`, `ref_db_name/ref_table_name/ref_match_value/ref_get_value` (lookup translation, e.g. race/language codes), `format_type`, `format_function`, `con_type`) via `master_endpoint` (`endpoint_name` per EMR: patient / emergency / guarantor / insurance ...). `emr_key` must be non-empty.
- Values read from the Yosi answer tables (`patient_detail`, `patient_insurance`, `patient_custom_page_answer`, `patient_metadata`...) and decrypted when `encrypt_flag=Y` (`getDynamicDetails`).
- **QA consequence**: a question will not reach the EMR unless (a) `emr_question_flag=Y` on that page_question, (b) a matching `emr_field_mapping` row exists for that EMR with `emr_key`, (c) the page was shown for this invite.

### 5.4 Athena (`Yosiathena`) — `YosiathenaTable::athenapush` (`API:pushemr/module/Yosiathena/src/v1/Model/YosiathenaTable.php` l.103)
- Tracking: `openPushTrack` inserts `yosi_tracking.emr_push_results` (`emr_id=1`, `invite_id`, `yosi_checkin_id`, `status='started'`, `attempt_count` (= max+1 for non-encounter rows), `type`) before any call; `closePushTrack` sets `status`, `results` JSON, `failure_reason` (CTS-834). Shutdown handler covers fatal/timeouts. `hasConfirmedDocumentUpload` avoids duplicate documents on retry.
- Token: latest `athena_tokens` row reused if < 45 min old, else new token.
- Order of sub-pushes (result keys in `results` JSON): patient demographics `PUT /patients/{id}` -> usual provider (`usual_provider` setting) -> driver's licence fields (cleared values sent empty) -> **licence image** `POST /patients/{id}/driverslicense` (S3 `s3_licence_bucket_name`) -> **selfie** (`userSelfieUpdate`, S3 selfie bucket) -> **insurance** `insuranceUpdate` (`GET/POST/PUT/DELETE /patients/{id}/insurances`, `PUT /appointments/{id}/insurances`; case-policy practices when `practice.siu_path` (`cp_insurnce_flag`) — CTS AAR-26 limits the GET) and **insurance card image** `updateInsuranceImage` -> `/patients/{id}/insurances/{insuranceid}/image` (S3 `s3_insurance_bucket_name`) -> self-pay (`practice_additional_flags.insurance_self_pay`) -> pharmacy `PUT /chart/{id}/pharmacies/default|preferred` (skipped when Capsule pharmacy) -> PCP `PUT /chart/{id}/careteam` -> referring provider -> custom fields `PUT /patients/{id}/customfields` and appointment custom fields `PUT /appointments/{id}/customfields` -> health history (`PUT /chart/{id}/allergies|medications|medicalhistory|surgicalhistory|familyhistory`, health history forms `PUT /appointments/{id}/healthhistoryforms/{form}`; skipped when already sent at self check-in, CTS-1938) -> **PDF** `pdfupdate` (S3 `s3_pdf_bucket_name` source + appointment PDF -> `POST /patients/{id}/documents` subclass `CLINICALDOCUMENT`, admin / encounter document variants l.4402-4775; split by `page_pdf_page`/`practice_pdf_setting`; pain diagram separate document `painDiagramDocument`) -> `medicationhistoryconsentverified` -> `privacyinformationverified` (only if consent page conditions; CTS-1612 Athena Consent page) -> appointment notes `POST /appointments/{id}/notes` (`practice_additional_flags.appointment_notes` `flag`/`reason_flag`) -> authorization note `POST /patients/{id}/authorizations`.
- Other Athena actions: `athenaInsuranceDataPush` (mid-intake insurance), `dynamicAthenaPushFromInsurance` (l.5796), `capsuleUserPharmacyUpdate`, `athenaSchedulePush` (self-schedule consents), `athenaselfcheckin` (l.6381; `emr_self_checkin_flag`, table `self_checkin_status`), `contactPrefAppSmsPush`, `updateAppointmentSmsPreference`; encounter/ROS `yosiathena/v1/encounter/athenaEncounterPush` (`YosiAthenaEncounterTable.php`, `type='encounter'` rows); patient-only `YosiPatientUpdateTable.php`; OD `YosiondemandathenaTable.php`, `YosiAthenaOndemandEncounterTable.php`.

### 5.5 Other EMRs — model highlights
- **Elation** (`Yosielation/.../YosielationTable.php`): `elationpush` -> demographics, health history (allergy, past medical, surgical, social, vitals, family, immunization), care team, `UploadIntakePDF` / `UploadOdIntakePDF`, `UploadInsuranceCard`, `UploadLicence`, `updateInsuranceImage`, ROS, `ElationSingOff`, `consentsPush`, `postPayment`. Encounter route `/yosielation/v1/encounter`.
- **Cerner** (`Yositocerner/.../YositocernerTable.php`, FHIR-style): `pushCerner` -> `DemographicUpdate` with per-field checks (name, DOB, gender, telecom, address, marital, race/ethnicity, communication), `InsuranceUpdate`, `XhtmlDocumentUpdate` (intake as XHTML document; `viewXhtml`), health history create/update, `cernerScheduleInsurancePush`; tables `cerner_patient_mapping`, `pms_practice_cerner_encounter_patient_types`. HL7 companion `Yositocernerhl7::cernerpush`.
- **AdvancedMD** (`Yositoadvancedmd/.../YositoAdvancedMDTable.php`): `advancedMDPush` -> `patientUpdate`, `addOrUpdateEmergencyContact`, `addOrUpdateGuarantor` (`searchRespParty`), `insuranceUpdate` (card images re-sent only when `insurance_image_change='Y'`, l.708-713), `licenseUpdate`, `pdfUpdate`, allergy/past medical, pharmacy, PCP, `consentsPush`, `postPayment`; `ondemand*` twins. QA plan/test cases for this integration live in repo folder `AdvamcedMD/`.
- **MicroMD** (`Yosimicromd/.../YosimicromdTable.php`, 10k lines): CCD-like sections (social, surgical, vaccination, family, past medical, medication, allergy, insurance, guardian, custodian) and `sendMessaging`/`ondemandsendMessaging` webservice path when `practice_setting.webservice_enable_flag='Y'`; `pushEmrFailed`, `sendConsentFormMessaging`; MMD slot/appointment webservices also used during verification (`VerificationTable` l.8929-10330).
- **UrgentIQ** (`Yositourgentiq/.../YositourgentiqTable.php`): `emrDataPush` -> patient, guarantor, insurance, license, photo, PDF, health history (ROS, social, vaccination, family, surgical, past medical, medication, allergy), `visitDataPush`, `updateVisitReason`; own push tracking with retry helpers (`openPushTrack`, `closePushTrack`, `failStartedTrack`, `nextPushAttempt`, `priorPushOk`, `priorPdfOk`, `priorInsuranceCardDoc`); card push `updateCardToEmr`; OCR/eligibility via api_cron `urgentiqtoyosi`.
- **Epic** (`Yositoepic/.../YositoepicTable.php`): `epicpush` -> `patientUpdate`, `patientMetadataUpdate`, `pastMedicalUpdate`, `allergyUpdate`, `pdfUpdate` (token `epicEmrTokenDetails`). Encounter route `/yositoepic/v1/encounter`.
- **Patagonia** (`Yosipatagonia/...`): CCD sections + FTP/web (`checkFTPConnectionAgain`, `getScanImages`), `sendMessaging`, `postPayment`.
- **Allscripts**, **RevolutionEHR**, **SmartLink**, **eMD**, **Intera**, **Medpod**: single push action each (`pushAllscript`, `revehrDataPush`, `pushData`, `emdDataPush`, `interaDataPush`, `updateMedpodQuestionnaire|updateMedpodConsent`).
- **Generic** `Yositoemr` (emr_id 21): `EmrUpdateTable::emrPush` (`API:pushemr/module/Yositoemr/src/v1/Model/EmrUpdateTable.php` l.20) builds `{Patient, PCP, Emergency, Guarantor, Insurance, PDF}` from mapping and calls `emr_service_plugin->initEMR(practice)->pushIntakeData()` (yosi_library `Emr/EmrPlugin.php`); PDF via `PdfUpdateService::getPdf` (page split/upload). Result row in `yosi_tracking.emr_push_results`.

### 5.6 Where to verify a push (read-only)
- `yosi_tracking.emr_push_results` by `yosi_checkin_id` / `invite_id` (`status` started/success/failed, `attempt_count`, `results` JSON keyed per sub-push e.g. `license`, `selfiphoto`, `insurance`, `pharmacy`, `pcp`, `custom_field_details`, `health_history`, `pdf`, `privacyinformationverified`, `appointment_notes`, `failure_reason`).
- `yosi_app.patient_checkin.pdf_path/source_pdf_path` (PDF existed before push), `yosi_emr.emr_invite.yosi_checkin_flag/yosi_checkin_id`, `yosi_emr.pdf_download_tracking` (split PDFs).
- Then the EMR itself (Athena sandbox via the `athena-testdata` skill: demographics, insurances + card image, documents, custom fields, privacy notice).


---

## 6. Key AJAX endpoints → API action → tables

### 6.1 How a frontend AJAX file reaches the API
- Every `APP:registration/ajax/*.php` (and the parallel `APP:registration/reskin/ajax/*.php`, used when `reskin_flag=Y`) builds `$api_request` from a `<name>_API_URL_BASE` constant and calls `getData($api_request, $post)` in `APP:registration/config/settings.php`.
- `getData` encrypts the POST into `params=` with `enc()`. It sends the header `Yosi-Access-Token: Bearer <$_SESSION access_token>`.
- URL resolution happens in `APP:registration/config/config.php`. It uses `$_SESSION['AwsApiList']->aws_api_urls-><name>` when that is set. Otherwise it falls back to a hard-coded production host `apinew.yosicare.com/registration/<module>/v1/<action>` (cron-side calls fall back to `cronapi.yosicare.com`).
  - **QA risk:** if awsApiList fails or the practice row is missing, a QA session can silently call PROD URLs. Check the Network tab host on every new environment.
- API routing is Zend: `API:registration/module/<Module>/src/v1/Controller/<X>Controller.php::<action>Action` calls `Model/<X>Table.php`. Table names are resolved from the maps `$this->emr_tb[...]`, `$this->app_tb[...]` and `$this->cms_tb[...]` (definitions are in `configuration_app/back-end-config/yosi_library/Database/*.php`).

### 6.2 Intake (web) AJAX map

| Frontend file (APP:registration/…) | API endpoint (module/v1/action) | Controller | Main tables touched (R=read, W=write) |
|---|---|---|---|
| `landing.php`, `landingajax.php` | `practice/v1/landingPage` (+ `LANGUAGE_API`) | `Practice/LandingPageController::landingPageAction` | R emr_invite, emr_appointment, practice, practice_setting; W confirm/cancel/reschedule state on emr_invite/appointment (when the `enable_confirmation/…` settings are on) |
| (bootstrap, `config/settings.php`) | `practice/v1/awsApiList` | `LandingPageController::awsApiListAction` → `LandingPageTable::awsApiList` (l.82–392) | R `yosi_emr.aws_resgistration_app_urls` (devapi1 uses `_8.2`), practice, practice_setting/master_practice_setting, practice_features; side effect: async `pushemr/yosiemrupdate/v1/getPatientDetails` |
| `landinglang.php` | `practice/v1/languageUpdate` | `LandingPageController::languageUpdateAction` | W `emr_invite.selected_lang` |
| `ajax/main.php` | `practice/v1/getVerifyComponents` | `VerificationController::getVerifyComponentsAction` → `VerificationTable` | R emr_invite, emr_patient, emr_appointment, practice, practice_setting, practice_page, page_question, master_question, question_option, page_section_mapping, master_page_category, practice_location, invite_page, patient_invite_page_mapping, practice_payment_pastdue, micromd_* ; also forwards `w` (walk-in staff blob), `full_registration`, `payment_id` |
| `ajax/verification.php` | `practice/v1/postVerifyPatient` | `VerificationController::postVerifyPatientAction` | R emr_patient/patient_detail (DOB etc.), W `emr_invite_dob_attempt` via `DobVerificationAttemptTable`; on success creates session token |
| (token refresh) | `practice/v1/refreshToken` | `VerificationController::refreshTokenAction` | token only |
| `ajax/dynamic.php`, `ajax/pre-summary.php` | `practice/v1/pagesDetails` | `Practice/IndexController::pagesDetailsAction` → `PracticeTable` | R practice_page, page_question, master_question, workflow_group, work_flow_group_provider/appointment, master_relationship, medication_frequency, master_allergy_*; R patient_detail, patient_metadata, patient_guardian (prefill); W patient_invite_page_mapping |
| `ajax/page.php`, `edithhf-page.php`, `editinsurance-page.php` | `practice/v1/pageDetailsForId` | `Practice/IndexController::pageDetailsForIdAction` | same as above, but for one page |
| `ajax/apifunction.php` | `patient/v1/saveAnswer` | `SaveAnswerController::saveAnswerAction` → `SaveAnswerTable` | W patient_detail, emr_patient (some demographics), patient_metadata, patient_insurance, patient_allergy_severity_reaction, patient_invite_processed_pages; R page_question/master_question/practice_page/master_page_category/practice_features/practice_setting/emr_insurance_details; W `yosi_emr.temp_capsule_report` (capsule practices) |
| `ajax/savemetadata.php` | `patient/v1/saveMetaAnswer` | `SaveAnswerController::saveMetaAnswerAction` | W patient_metadata (allergies, meds, PCP, pharmacy, history) |
| (payment page add) | `patient/v1/addPaymentAction` | `SaveAnswerController::addPaymentAction` | payment page answers |
| `ajax/summary.php` | `patient/v1/summaryPage` | `SummaryPageController::summaryPageAction` → `SummaryPageTable` | R all answers; applies `disable_web_flag`, `insurance_enhancement_flag`, `max_insurance_in_yosi` |
| `ajax/upload.php` | `patient/v1/sendS3EmailNotification` | `Patient/IndexController` | the upload goes browser/PHP → S3 directly (creds in session); the API only notifies. Image paths are saved through saveAnswer (`front_image_path`, `back_image_path`, `merge_image_path`) |
| `ajax/completecheckin.php`, `ajax/bookslot.php` | `patient/v1/completeCheckIn` | `Patient/IndexController::completeCheckInAction` → `PatientTable` | W patient_checkin, emr_invite (yosi_checkin_flag/id/date), registration_tracking, paperwork_tracking, patient_schedule/selfscheduling_log (walk-in); triggers PDF (`pdf/v1/generatePdf`), then `pushemr/yosiemrupdate/v1/emrupdateDataPush` |
| `ajax/insurancesearch.php` | `search/v1/insuranceSearch` | `Search/IndexController` | R insurance_master |
| `ajax/metadatasearch.php` | `search/v1/metaDataSearch` (`getallergy`, `getmedications`, …) | `Search/IndexController` | R master_allergy, master_medication, master_surgical_history, master_family_history, master_past_medical_history, master_vaccinations |
| `ajax/pcpsearch.php` / `pharmacysearch.php` | `search/v1/getpcp` / `getpharmacy` | `Search/IndexController` | R master_pcp / master_pharmacy |
| `ajax/ajax_getstatecity.php` | `search/v1/zipCodeSearch` | `Search/IndexController` | R zipcode_city_state |
| `ajax/viewpdfform.php`, `edit-page.php` | `viewformpdf` (`pdf/v1/viewFormPdf`) | `Pdf/IndexController` | R patient_checkin.pdf_path |
| `ajax/verifypreview.php` | `previewsend` | — | preview links (`yosi_customer_config.practice_setting.preview_flag`) |
| `ajax/selfcheckin.php`, `landing.php`, `page.php`, `contract-success.php` | `pushemr/yosiathena/v1/athenaselfcheckin` | pushemr Yosiathena | Athena check-in of the appointment; W `yosi_emr.self_checkin_status` |
| `ajax/selfcheckinlocation.php` | `practice/v1/patientRadius` | `LandingPageController::patientRadiusAction` | geo-fence check before self check-in |

### 6.3 Payment AJAX (`APP:registration/ajax/paymentaction.php`, `payment-summary.php`, `contract-*.php`, `cardconnect-sign.php`, `creditcard_authorize.php`, `pastduePayCheck.php`)
- Actions called: `payment/v1/paymentSettings`, `paymentSummary`, `storePayment`, `storeAthenaPayment`, `athenaPushPdf`, `athenaEReceipt`, `getPaymentUrl`, `storePaymentSignature`, `storePaymentToken`, `getCityState`, `paymentUpdate`. All are in `API:registration/module/Payment/src/v1/Controller/IndexController.php` → `PaymentTable.php`.
- Tables: practice_payment_user, practice_payment_pastdue, practice_payment_cc_agreement, master_credit_card_type, emr_payment_tracking, patient_checkin, emr_appointment, emr_invite, patient_insurance, emr_insurance_details, insurance_master, practice_setting/master_practice_setting.
- `paymentSettings` returns gateway merchant details to the browser in a reversibly encoded form (`PaymentTable.php` ~l.1000; values not copied). This is a security finding worth flagging, not a test step.

### 6.4 Walk-in / reskin-only AJAX (`APP:registration/reskin/ajax/`)
- `walkin_slots.php`, `walkin_timeslots.php`, `walkin_slot_content.php` → `tablet/v2/walkingAvailableSlots` and `tablet/v2/ipadsettings` (`config/config.php` vars `$walkingAvailableSlots`, `$walkingipadsettings`).
- `getPatientAppointmentDetails.php` → `tablet/v2/getPatientAppointmentDetails`.
- `walkin_send2FAVerificationCode.php`, `sendVerificationCode.php` → `tablet/v2/createIpadOtp`. Writes `yosi_emr.ipad_patient_otp`.
- `verifywlakinOtp.php` (sic), `verifyOtp.php` → `tablet/v2/verifyIpadOtp`.
- `completewalkinslot.php` → `patient/v1/completeWalkinSchedule` (`Patient/IndexController::completeWalkinScheduleAction` → `WalkinTable`). Writes emr_appointment, patient_schedule, emr_invite (`is_walkin`); reads master_provider, master_appointment_type.
- `walkin_self_checkin.php` → self check-in for walk-ins (gated by `walkin_self_checkin_flag`).
- `ocrupload.php`, `getocrmessage.php`, `iqfilenamesend.php` → `eligibility/v1/checkOcrConfiguration` and `presign`, plus UrgentIQ `cronapi …/urgentiqtoyosi/v1/insuranceOcr` / `insuranceEligibility` (`config.php` `$insuranceOcriq`, `$urgentiqEligibilityCheck`).
- `orbit_api.php` → Orbit eligibility (settings `orbit_location_id`, `orbit_provider_npi_id`).
- `patientEMRDataValidate.php` → EMR data validation (`practice_page.data_validation`).
- `pain-diagram*.php` → `patient/PainDiagram*`. Writes `yosi_app.patient_pain_area` and `yosi_app.pain_diagram_page_event` (`Patient/src/v1/Model/PainDiagramTable.php`).
- `health-history-*.php` → health-history pages (saveMetaAnswer).
- `employeeinsurancesearch.php`, `contact_billing_payment_option.php` → insurance search / `payment/v1/paymentUpdate`.

### 6.5 Other sub-apps
- On-demand (`APP:ondemand/ajax/*` mirrors registration) → `API:registration/module/Ondemand` (`onDemandLogin`, `onDemandDetails`, `onDemandSave`, `surveyDataUpdate/Get`) + `Practice/OndemandPracticeController` (`ondemandPageDetails`, `ondemandPageDetailsForId`) + `Patient::ondemandCompleteCheckIn` + `Pdf::ondemandgeneratePdf`. Tables are in `yosi_ondemand_forms` (invite, invite_pages, invite_custom_question, od_users) and `yosi_emr.practice_payment_pastdue` (`OndemandTable.php`).
- Tablet/iPad → `API:registration/module/Tablet` (`practiceRegister`, `iPadsettings`, `listProvider`, `listAppointments`, `checkAppVersion`); reads `yosi_emr.practice`, `all_consent_on_one_page`, `self_checkin_flag`.
- Eligibility → `API:registration/module/Eligibility` (`getRteConfig`, `checkOcrConfiguration`, `checkInsuranceEligibility`, `presign`, `barcodeScanner`). Writes registration_tracking.
- pv-webapp / postvisit, patientsurvey, yosichat, pmp-api: see §4. They use raw SQL in `index.php` (§9 risks).

---

## 7. DB tables (schema.table → purpose → key columns)
Read-only. Use SELECT only (QA/preprod MySQL). Table → schema mapping comes from `configuration_app/back-end-config/yosi_library/Database/*.php`.

### 7.1 yosi_emr (EMR-synced appointments and invites)
| Table | Purpose | Key columns / notes |
|---|---|---|
| `short_url` | SMS/email short links → long intake URL | short_code, long_url, invite_id, invite_type (17 = walk-in consent link), counter (consent link: max 3 opens) |
| `ondemand_short_url` | on-demand short links | short_code, long_url |
| `emr_invite` | one intake invite per appointment | id (encrypted in URLs), practice_id, patient_ref_id, appointment_ref_id, selected_lang, yosi_checkin_flag (Y after complete), yosi_checkin_id, yosi_checkin_date, is_walkin |
| `emr_appointment` | appointment synced from the EMR or created by walk-in | appointment id/ref, provider, appointment type, date/time, status |
| `emr_patient` | EMR patient record (prefill source) | patient_ref_id, emr patient id, DOB, demographics |
| `emr_invite_dob_attempt` | DOB verification attempts / lockout (CPT-2544) | invite_id, attempt count, lock time; `DobVerificationAttemptTable.php` |
| `ipad_patient_otp` | walk-in / iPad OTP | phone/email, otp, expiry |
| `practice` | practice master | emr_id, emr_practice_id, emr_department_id, emr_form_id, reskin_flag, insurance_enhancement_flag, siu_path, enable_capsule, capsule_flag, im_register_for_edit_flag, default_provider_id, default_appointment_type_id |
| `practice_setting` | EMR-side practice setting | webservice_enable_flag (MicroMD) |
| `practice_additional_flags` | name/flag pairs | name in (privia_customer_flag, insurance_self_pay, appointment_notes), flag, reason_flag |
| `practice_payment_user` / `practice_payment_pastdue` / `practice_payment_cc_agreement` | gateway config, past-due balance, card-on-file agreement | secrets not copied |
| `emr_payment_tracking` | payment attempts and results | invite/checkin id, amount, status |
| `pdf_download_tracking` | split/pushed PDF tracking | checkin id, pdf type |
| `athena_tokens` | Athena OAuth token cache | (token values; do not read out) |
| `aws_resgistration_app_urls` (+ `_8.2` on devapi1) | per-environment API URL list → `AwsApiList` | url name → URL |
| `return_patient_page_block_list` | pages hidden for returning patients | practice_id, page_id |
| `self_checkin_status` | Athena self check-in result | appointment, status |
| `temp_capsule_report` | Capsule pharmacy report (SaveAnswerTable) | — |
| `micromd_appointment_slots`, `micromd_file_process`, `micromd_api_process` | MicroMD slot/file/API processing | — |
| `emr_insurance_details` | EMR insurance prefill | — |

### 7.2 yosi_app (patient answers)
| Table | Purpose | Key columns |
|---|---|---|
| `patient_detail` | demographic answers per invite | invite id, name, DOB, address, phone, email, … (some columns encrypted, `encrypt_flag`) |
| `patient_custom_page_answer` | answers to custom CMS questions | question_id, answer, option_id |
| `patient_insurance` | insurances (primary/secondary/…) | plan/payer_id/plan_type/friendly_name, front_image_path, back_image_path, merge_image_path |
| `patient_metadata` | allergies, meds, PCP, pharmacy, history | type, value |
| `patient_guardian` | guarantor / guardian | relationship |
| `patient_checkin` | completion record | signature_path, pdf_path, source_pdf_path, checkin date |
| `invite_page`, `patient_invite_page_mapping`, `patient_invite_processed_pages` | pages assigned to an invite, and which are done | invite_id, page_id, processed flag |
| `rescheduled_appointment_invites` | intake carried to a rescheduled appointment (`transfer_intake_to_rescheduled_appointment`) | old/new invite |
| `patient_pain_area`, `pain_diagram_page_event` | pain diagram | area, events |
| `patient_schedule`, `selfscheduling_log` | walk-in / self-schedule | slot, status |
| `master_pcp`, `relationship` | lookups | — |
| `registration_tracking`, `paperwork_tracking`, `unsubscribe_patient_list` | funnel tracking, unsubscribe | — |

### 7.3 yosi_cms (form builder and settings) — `yosi_ondemand_forms` is a copy of this schema for on-demand
| Table | Purpose | Key columns |
|---|---|---|
| `practice_page` | pages enabled per practice | page_id, order, data_validation |
| `page_question` | questions on a page | emr_question_flag (=Y pushes to EMR), disable_web_flag, disable_ipad_flag, required_flag |
| `master_question`, `question_option` | question definitions / options | — |
| `page_section_mapping`, `master_page_category` | layout / category (insurance, consent, payment, …) | — |
| `practice_setting` + `master_practice_setting` | **main flag store** | practice_id, setting_id, setting_value ↔ setting_access_name, default_value |
| `practice_features` | feature toggles | field_name, field_value (enable_intera, medpod, enable_google_tag_manager(_prefix)) |
| `emr_field_mapping` + `master_endpoint` | Yosi field → EMR field mapping for push | §5 |
| `language_dynamic_fields` | Spanish/English label overrides | — |
| `workflow_group`, `work_flow_group_provider`, `work_flow_group_appointment` | page workflow per provider / appointment type | — |
| `page_pdf_page` | PDF page set | — |

### 7.4 Other schemas
- `yosi_ondemand_forms`: invite, invite_pages, invite_custom_question, od_users (on-demand).
- `yosi_tracking.emr_push_results`: push audit (§5.6).
- `yosi_customer_config.practice_setting`: preview_flag (`APP:registration/index.php`, `APP:ondemand/index.php`).
- `yosi_practice.practice`: referenced by `LandingPageTable`, `PracticeTable`, `VerificationTable`.

---

## 8. Per-practice flags that change behaviour

### 8.1 Storage → read path
| Store | How it reaches code |
|---|---|
| `yosi_cms.practice_setting` ⨝ `master_practice_setting` (falls back to default_value) | (a) `LandingPageTable::awsApiList` IN-list (~l.121) → `$_SESSION['AwsApiList']` → frontend; (b) per-model queries in `VerificationTable`, `PracticeTable`, `SaveAnswerTable`, `PatientTable`, `PaymentTable`, `WalkinTable` |
| `yosi_cms.practice_features` | `SaveAnswerTable`, `PatientTable` (`$this->cms_tb['practice_features']`) |
| `yosi_emr.practice` columns | awsApiList (reskin_flag), VerificationTable (enable_capsule, im_register_for_edit_flag), SaveAnswer/SummaryPage (insurance_enhancement_flag) |
| `yosi_emr.practice_additional_flags` | VerificationTable (privia_customer_flag, appointment_notes); pushemr `YosiathenaTable` / `YosiondemandathenaTable` (insurance_self_pay, appointment_notes) |
| `yosi_cms.page_question` / `practice_page` flags | PracticeTable / SummaryPageTable / VerificationTable / OndemandPracticeTable |

### 8.2 Flag catalogue (setting → effect → where read)
**UI / skin / language**
- `reskin_flag` (practice): when Y, `APP:registration/index.php` redirects into `/reskin/`. Read also in `config/settings.php`, `patientsurvey/config/settings.php`, `reskin/ajax/walkin_self_checkin.php`. It changes the whole AJAX set (§6.4).
- `intake_branding_newdesign`: new landing/branding. Read in `APP:registration/index.php`, `landing.php`, `reskin/index.php`, `reskin/landing.php`.
- `branding_color`, `english_content`, `spanish_content`, `placeholder_caption`, `enable_spanish_placeholder_text`: awsApiList.
- `enable_spanish`, `disable_language_prefix`: the language selector, Spanish content. Also used in postvisit `PostvisitTable`, pushemr `YosiathenaTable`, `OndemandTable`, `SummaryPageTable`.
- `registration_workflow_mismatch(_spanish)`: the message shown when the workflow does not match.
- `preview_flag` (`yosi_customer_config`): preview mode (`APP:registration/index.php`, `APP:ondemand/index.php`).

**Pages / questions**
- `page_question.disable_web_flag` / `disable_ipad_flag` / `required_flag` / `emr_question_flag`: visibility, required, EMR push. Read in `PracticeTable`, `SummaryPageTable`, `VerificationTable`, `OndemandPracticeTable`.
- `practice_page.data_validation`: EMR data validation (`PatientTable`, `LandingPageTable`, `VerificationTable`; reskin `patientEMRDataValidate.php`).
- `all_consent_on_one_page`: consents merged onto one page (`PracticeTable`, `OndemandPracticeTable`, `SaveAnswerTable`, `TabletTable`).
- `max_insurance_in_yosi`: number of insurance slots (`PracticeTable`, `SaveAnswerTable`, `SummaryPageTable`, `OndemandPracticeTable`).
- `pediatrics_practice`: guardian/guarantor logic (`PracticeTable`, `SaveAnswerTable`, `VerificationTable`, `OndemandPracticeTable`).
- `insurance_title_type`, `race_source`, `ethnicity_source`, `language_source`, `usual_provider`: option sources / labels.
- `insurance_enhancement_flag` (practice col): new insurance UX (`SaveAnswerController`, `SummaryPageController`, `SaveAnswerTable`, `SummaryPageTable`).
- `return_patient_page_block_list`: hides pages for returning patients.

**Insurance / eligibility / OCR**
- `enable_ocr_for_license_for_intake`, `enable_ocr_for_insurance_for_intake`: OCR upload (`EligibilityTable`, `LandingPageTable`).
- `run_eligibility`, `auto_run_eligibility_from_intake`, `make_eligibility_mandatory_for_intake_completion` (also `APP:registration/reskin/index.php`), `show_verification_status_before_patient_proceeds`, `other_insurance_*` equivalents, `run_new_insurance`, `run_new_change_insurance`: RTE behaviour (awsApiList).
- `orbit_location_id`, `orbit_provider_npi_id`: Orbit eligibility (`reskin/ajax/orbit_api.php`).
- `insurance_self_pay` (additional_flags): Athena push of self-pay (`YosiathenaTable`).

**Payment**
- `collect_payment`, `collect_copay`, `collect_past_due`, `collect_self_pay_flag`, `visit_specific_copay_mapping`.
- `enable_cc_on_file`, `disable_cc_on_file_when_self_pay`, `disable_cc_on_insurance_package`, `disable_skip_cc_on_file`.
- `enable_adhoc_payment`, `disable_skip_payment` (`ajax/payment-summary.php` in registration/reskin/ondemand, `PaymentTable`), `credit_cards_accepted`, `payment_gateway` (`ondemand/ajax/payment*.php`, `paymentaction.php`), `hide_payment_landing` (`landing.php` / `landingajax.php`).

**Landing / appointment actions**
- `enable_confirmation`, `enable_reschedule`, `enable_cancel`, `emr_push_cancel` (`landing.php`, `landingajax.php`, `reskin/ajax/page.php`, `reskin/landing.php`), `allow_cancel_reschedule_after_arrival`, `display_arrival_time`.
- `transfer_intake_to_rescheduled_appointment` (`PracticeTable`) → `rescheduled_appointment_invites`.
- `allow_all_appointments` (`PatientTable` l.~373 for emr_id 1; pushemr `CommonQuery.php`, `YosiathenaTable`, `YosiAthenaEncounterTable`).
- `alert_text_emr_flag`, `enable_invite_open_click_tracking`.

**Check-in / walk-in**
- `self_checkin_flag` (`LandingPageTable`, `PaymentTable`, `TabletTable`), `emr_self_checkin_flag`, `walkin_self_checkin_flag` (`APP:registration/index.php`, `reskin/ajax/{contract-success,page,walkin_self_checkin}.php`), `enable_service_location`.
- `walkin_calendar_flag`, `business_days`, `<day>_hour_start/_end`, `scheduling_2fa_phone_flag` / `scheduling_2fa_email_flag`, `allow_only_existing_patients_flag`, `allow_inactive_patient_book_appointment`, `enable_book_appointment_after_registration` (`VerificationTable`, `reskin/ajax/main.php`, `reskin/ajax/page.php`, `reskin/templates/assets/js/main_v2.0.js`).

**EMR / integration**
- `emr_id` (practice): selects the push adapter (§5) and the prefill refresh. For emr_id 1/13/7/17/19 with reskin_flag≠Y, awsApiList fires `pushemr/yosiemrupdate/v1/getPatientDetails`. `YosiemrupdateTable.php` ~l.658–736 then calls:
  - Athena (1): `athenatoyosi/v1/patientmetadata/{patientInsuranceUpdate, pcpPharmacyUpdate, healthHistoryUpdate, customfieldsPhotoUpdate}`
  - Elation (13): `elationtoyosi/v1/patientmetadata/{updateDetails, healthHistory}`
  - AdvancedMD (17): `advancemdtoyosi/v1/{updatePatientDemographic, updatePharmacy, updateHealthHistory}`
  - UrgentIQ (19): `urgentiqtoyosi/v1/{getPatientMeta, getInsuranceAndPatientPayment}`
  - Cerner (7): branch present, with its own base_url.
- `webservice_enable_flag` (`yosi_emr.practice_setting`): MicroMD / Patagonia web-service vs file mode (`YosiemrupdateTable`, `YosimicromdTable`, `YosipatagoniaTable`, `PatientTable`).
- `enable_capsule` / `capsule_flag`: Capsule pharmacy (`VerificationTable`, `SaveAnswerTable` → `temp_capsule_report`).
- `im_register_for_edit_flag`, `privia_customer_flag`, `appointment_notes` (`VerificationTable`; `appointment_notes` is also pushed by `YosiathenaTable`).
- `practice_features`: enable_intera, medpod, enable_google_tag_manager(_prefix).

---

## 9. QA hooks — what to verify where, and risky areas

### 9.1 Verification checklist per stage
| Stage | UI check | DB check (SELECT only) | Code anchor |
|---|---|---|---|
| Link open | short link resolves; an expired/unknown code shows "Not Found" (HTTP 200, not 404) | `yosi_emr.short_url` (counter for invite_type 17) | `API:r/index.php` |
| Bootstrap | Network tab: all API hosts match the env (no fallback to `apinew.yosicare.com`) | `aws_resgistration_app_urls` row for the env | `APP:registration/config/config.php` |
| Verify | DOB lock after N failures; a correct DOB after the lock is still blocked | `emr_invite_dob_attempt` | `DobVerificationAttemptTable.php`, `ajax/verification.php` |
| Pages | page order/visibility matches the CMS (workflow group by provider/appt type), required flags, web vs iPad | `practice_page`, `page_question`, `workflow_group*` | `PracticeTable.php` |
| Prefill | returning patient sees EMR data; refresh call fired for emr 1/13/7/17/19 | `emr_patient`, `patient_detail`, `patient_metadata` | `LandingPageTable::awsApiList` ~l.117 |
| Save | each Next writes answers; reload resumes on the right page | `patient_detail`, `patient_insurance`, `patient_metadata`, `patient_invite_processed_pages` | `SaveAnswerTable.php` |
| Uploads | front/back/merged images saved; file type/size validation | `patient_insurance.*_image_path` | `ajax/upload.php` |
| Payment | copay/past-due amounts, skip button visibility per flags, receipt | `emr_payment_tracking`, `practice_payment_cc_agreement` | `PaymentTable.php` |
| Complete | thank-you page; PDF generated; invite flagged | `patient_checkin.pdf_path`, `emr_invite.yosi_checkin_flag='Y'` | `PatientTable::completeCheckIn` |
| EMR push | per-sub-push success | `yosi_tracking.emr_push_results.results` | §5.6 |
| Walk-in | slots respect business hours; OTP 2FA; existing-only rule | `emr_appointment`, `patient_schedule`, `ipad_patient_otp` | `WalkinTable.php`, `reskin/ajax/walkin_*` |
| Self check-in | geo radius; Athena check-in status | `self_checkin_status` | `ajax/selfcheckin.php` |

### 9.2 Risky areas (regression magnets)
1. **Two parallel frontends.** `ajax/` and `reskin/ajax/` are copies, so a fix in one is often missing in the other. Test both `reskin_flag=Y` and `N` practices.
2. **Silent prod fallback URLs** in `config/config.php` when AwsApiList is empty.
3. **Fire-and-forget async curl** (getPatientDetails prefill, emrupdateDataPush, sub-pushes). The UI shows success even if the push failed, so always check `emr_push_results`.
4. **Athena push may not dispatch** when the patient/appointment is missing (CTS-834 log path). The row may be absent rather than failed.
5. **DOB lock fails open** on error. Test with the DB/API under error conditions if possible.
6. **`?pid=` resets the session.** With `webyosiSession=Y` the page force-reloads, which can drop in-progress answers. Test with multiple tabs.
7. **Reopen / Athena licence refresh throttled by a temp file.** A second reopen within the window will not refresh.
8. **`insurance_image_change` gates the AdvancedMD image re-push.** Changing only the image may not push.
9. **Hard-coded `summary_percentage=65`** in `ajax/verification.php`, so the progress bar is not real.
10. **EMR id comment swap (13/14)** in the pushemr routing. Trust the numeric id, not the comment (Elation=13, Epic=14).
11. **`updateVisitCount` exists only in api_cron.** Visit counters do not move on the intake path itself.
12. **Raw SQL string concatenation** in `API:r/index.php`, `od/index.php`, `yosichat/index.php`, `pv-webapp/r/index.php` (injection surface; report it, don't exploit it).
13. **Secrets exposure:** payment gateway credentials are returned reversibly encoded to the browser (`PaymentTable.php` ~l.1000), and S3 credentials are held in the PHP session (secret values not copied). This is a security finding.
14. **`allow_all_appointments`** changes which appointments get checked in or pushed for Athena (`PatientTable.php` ~l.373). Test with multiple same-day appointments.
15. **`transfer_intake_to_rescheduled_appointment`**: after an EMR reschedule, verify the answers moved to the new invite (`rescheduled_appointment_invites`).
16. **Walk-in consent link** (invite_type 17) allows 3 opens via `short_url.counter`. Verify the 4th open is blocked.
17. **Spanish:** `selected_lang` persists per invite, and the PDF/EMR push should use the language-specific labels (`language_dynamic_fields`).
18. **Typos in endpoint/file names** (`verifywlakinOtp.php`, `aws_resgistration_app_urls`) are real names. Don't "correct" them in queries or automation.

### 9.3 Fast triage recipe for a ticket
1. Identify the practice → `yosi_emr.practice` (emr_id, reskin_flag) → pick the `ajax/` vs `reskin/ajax/` file set.
2. Dump the relevant settings: `yosi_cms.practice_setting` ⨝ `master_practice_setting` for that practice_id (plus `practice_features` and `practice_additional_flags`).
3. Reproduce in the UI with DevTools open. Confirm the host and the decrypted action names (`params=` is encrypted, so rely on the URL path).
4. Verify the DB rows per §9.1, then the EMR push per §5.6, then the EMR itself.
