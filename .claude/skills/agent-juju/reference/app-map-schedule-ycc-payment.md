# YosiCare QA Knowledge Map — Scheduling, YCC suite (incl. Practice Dashboard), Payment

Repo root: `C:\Users\Jeevesh\Yosihealth`. Each top folder (`app_schedule`, `api_schedule`, `app_ycc`, `api_ycc`, `payment`) is its own git repo (branch `qa`).
Studied: local `qa` working tree, cross-checked with `origin/qa` (fetched 2026-12-08). Where origin/qa is newer the note says **[origin/qa]** — read those with `git -C <repo> show origin/qa:<path>`.
Excluded: `vendor/`, `node_modules/`. No secrets reproduced (config files only referenced by path).
`Privya payment/` is an **empty folder** locally (no code) — nothing to map.

Local vs origin/qa at time of study:
- app_schedule, payment: identical.
- api_schedule: local 10 behind / 6 ahead — origin/qa adds big changes in `Selfschedule/src/v2/Model/{AthenaTable,ScheduleCommonTable,ScheduleTable}.php`, `Selfschedule/src/v{1,2}/Controller/IndexController.php` (CTS-1249 one-session-one-booking / pending confirmation, CTS-1367 insurance custom_flag, OAOW open-api webhook walk-in sync).
- app_ycc: 24 behind — origin/qa adds CPT-2568 "Copy intake Link" column (`dashboard/ajax/patients.php`, `themes/default/assets/js/dashboard.js`, intake-link svg icons), CTS-1776/CTS-1509 YosiChat fixes.
- api_ycc: 26 behind — origin/qa adds CPT-2568 backend (`Practice/src/v1/Model/Practicetable.php`, migration `database/migrations/2026_12_03_cpt2568_enable_copylink_dashboard.sql`), CTS-1853 dashboard list join fix / On-Demand PDF mapping.


## 0. Logical DB name → schema (from `configuration_app/back-end-config` constant maps)

| Code constant / property | Schema (prod name; test envs may suffix, e.g. `yosi_emr_test4`) |
|---|---|
| `EMR_DB` / `$this->emr_db` | `yosi_emr` (appointments, invites, patients, practice, payments, chat) |
| `APP_DB` / `$this->app_db` | `yosi_app` (patient-entered intake data, checkin, processed pages) |
| `CMS_DB` / `$this->cms_db` | `yosi_cms` (practice settings, pages/workflows, appt types, providers, templates) |
| `DATA_DB`, `PRACTICE_DB` / `practice_db` | `yosi_practice` (practice master, doctors, tabs) |
| `TRACKING_DB` | `yosi_tracking` (invite/email/SMS tracking, API logs) |
| `ONDEMAND_DB` | `yosi_ondemand_forms` |
| `DASHBOARD_DB` / `YCC_DASHBOARD_DB` | `ycc_dashboard` (users, user_mapped_location — YCC/SSO login model) |
| `SCHEDULE_DB` | `yosi_selfschedule` |
| `WEBHOOK_DB` | `yosi_webhook` |
| `CUSTOMER_CONFIG_DB` | `yosi_customer_config` |

Table references in Zend models use `$this->emr_tb['x']`, `TableIdentifier('x', $this->emr_db)` or raw SQL `"... FROM ".$this->emr_db.".x"`.

---

## 1. Sub-project inventory

All `app_*` frontends read env-specific constants from `configuration_app/front-end-config/<app>/config.php` (selected by `$_SERVER['HTTP_HOST']` regex). Front→API calls go through a `getData($module,$api,$params,$method)` helper that encrypts the params (sodium `enc()` / MCrypt) and POSTs to `API_URL_BASE.$module.$api`; API controllers decode with `cryptography_obj->decode()`. **You can't replay API calls with plain form posts.** Drive the UI, or reuse the app's helper.

| Folder | Purpose | Stack | Entry | QA host(s) (prod) |
|---|---|---|---|---|
| `app_ycc/dashboard` | **Practice dashboard** ("Today Patients", Payment, Invite, Surveys, Users, Reports, On-Demand, YosiChat, Queue, Referrals) | Plain PHP + jQuery, bootstrap-table. `.htaccess` rewrites `/<page>` → `index.php?q=<page>` → `pages/<landpage>.php`, and `/ajax/<x>` → `ajax/<x>.php` (needs `X-Requested-With`, else 403) | `index.php`, `login.php`, `login_okta.php`, `login_azure.php`, `sso/athenaSso.php`, `callback*.php` | **qaportal.yosicare.com** (env `qa`), qadashboard.yosicare.com (env `qa_ycc`), preprodportal / pre-proddashboard, dashboard.yosicare.com |
| `api_ycc/dashboard` | Dashboard backend API | Zend MVC. Modules: Practice, Patient, Payment, Ondemand, Message, Reports, Eligible, Notification, Pdf, Queue (+QueueManagement), Referral, Schedule, Dashboardcommunication (v1/v2), Oauth, FOauth. SCIM at `/scim/v2/...` (incl. Okta SCIM) | `public/index.php`; routes `/<module>/v1[/:action]` | qadashboardapi.yosicare.com (qa), qadashboardapi1 (qa_ycc), pre-proddashboardapi, dashboardapi |
| `app_ycc/config-portal` | "Settings" portal for practice configuration (pages/forms, workflows, branding, PDFs) | Plain PHP; `login.php`, `landing.php`, `pages/`, `ajax/` | `index.php` | qasettings.yosicare.com (the dashboard's `SETTING_PORTAL_BASE`), pre-prodsettings, settings |
| `api_ycc/config-portal` | Config-portal backend (Registration module, etc.) | Zend MVC | `public/index.php` | settingsapi / pre-prodsettingsapi / devsettingsapi1 |
| `app_ycc/pvs-portal` | Post-Visit Survey admin (branding, communication, frequency, questions, reminder, social) | Plain PHP (`models/`, `views/`) | `index.php`, `branding.php`, `question.php`, `reminder.php`, … | `qaportal.yosicare.com/pvs-portal/` (API: qasurveyapi …/postvisit/ plus qadashboardapi) |
| `app_ycc/schedule-admin` | Self-scheduling admin (locations, doctors, appointment types, timeslots, settings, activity log) | Plain PHP | `index.php`, `location.php`, `doctor.php`, `appointmentType.php`, `timeslot.php`, `saveslot.php`, `settings.php`, `activitylog.php` | `qaportal.yosicare.com/schedule-admin/` → API qascheduleapi.yosicare.com |
| `app_ycc/schedule-configuration` | Scheduling configuration (visit reasons, providers, appt types, questions, messages, clone) | Plain PHP | `index.php` | `qaportal.yosicare.com/schedule-configuration/` → API qadashboardapi (`schedule/v1`) |
| `app_schedule/schedule-widget` | Patient-facing **self-scheduling widget** (iframe/link) | Plain PHP + jQuery (`yosi-script/`, `templates/`, `ajax/`) | `index.php`, `prefill-link.php`, `link-expired.php` | qaschedule.yosicare.com, schedulewidget.yosicare.com |
| `app_schedule/covid-schedule` | COVID vaccine scheduling (legacy) | Plain PHP | `index.php` | qacovidvaccine.yosicare.com |
| `api_schedule/scheduling` | Scheduling API (Schedule v1, **Selfschedule v1/v2** with per-EMR model classes) | Zend MVC | `public/index.php` | qascheduleapi.yosicare.com |
| `payment/api` | **PCI payment API** (tokenization, gateways, terminals) | Zend MVC | `public/index.php` | qasecure.yosicare.com/api/ (prod pci.yosicare.com/api/) |
| `payment/app` | Hosted payment page (mobile theme) loaded with encrypted `params` | Plain PHP | `index.php` | qasecure host |
| `Privya payment/` | Empty folder locally | — | — | — |
| `*/healthcheck` | Static health endpoints | PHP | `index.php` | — |

Out-of-scope services the dashboard calls (env `qa`):
- `REMINDER_API_URL_BASE` = qacronapi.yosicare.com → `api_cron` (`patientinvite/v1` processInvite, `postvisit/v1` sendInvite, `urgentiqtoyosi/v1` wait time).
- `PVS_API_URL_BASE` = qasurveyapi.yosicare.com/postvisit/ → `api_application/postvisit`.
- `REGISTRATION_API_BASE` = qaapi.yosicare.com/registration/ → `api_application/registration` (`generatePdf`, `ondemandgeneratepdf`, `storePayment`, `paymentMail`, `languageData`).
- `USER_MANAGEMENT_API` = qainternalapi.yosicare.com/onboard/user/v1/ → `api_internal/onboard/module/User` (Users tab CRUD).
- `YOSICHAT_WEB_BASE` = qachat.yosicare.com/yosichat/. The AWS API-Gateway websocket (`AWS_SOCKET_URL`) pushes live row updates.
- `WEBAPP_URL` = qaapp.yosicare.com (Queue Management → "Add Walk-in", `?pid=<practice_id>`).
- Payment JS: `INI_PAYMENT_JS_URL` = qasecure…/api/js/paymentform.js; `INI_PAYMENT_AJAX_BASE` = …/api/ajax/checkoutpaymentprocess.

Env-switch caveat: the dashboard config maps `qaportal`→`qa`, `qadashboard`→`qa_ycc`, and any other host containing `qa`→`qa`. config-portal (`app_ycc/config-portal/config/settings.php`) has **no `qa` branch locally**, so a QA host falls through to `production` unless the server overrides it. Check which API host qasettings actually calls (Network tab) before trusting its results.

---

## 2. Practice dashboard (qaportal.yosicare.com) — `app_ycc/dashboard` + `api_ycc/dashboard`

Env check: `configuration_app/front-end-config/dashboard/config.php` maps host `qaportal` to `$environment='qa'`, so `API_URL_BASE` is `https://qadashboardapi.yosicare.com/` and `PORTAL_WEB_BASE` is `https://qaportal.yosicare.com/`. In the `qa` `$api_url_base` block every key points to a module constant, except `paymentProcess` (qasecure PCI API) and `storePayment`/`paymentMail`/`languageData` (qaapi registration). The `test1/test2/preprod/production` blocks instead map many keys straight to AWS API-Gateway (Lambda) URLs. **The same UI action can hit different backends in different environments.**

### 2.1 Login, session and feature gating
- Login UI: `login.php` + `themes/default/assets/js/login.js` → `ajax/login.php` → `practice/v1/loginNew`, then `otpRequest`/`otpVerify`/`otpReSend` (`ajax/request_otp.php`), then `getPractices` (location list). Okta: `login_okta.php`/`callback_okta.php` (`oktaresolve`, `oktalogin`). Azure AD: `login_azure.php`/`callback.php` (`azuressolog`). athena SSO: `sso/athenaSso.php`. Cerner SMART launch: `index.php?launch=&iss=`.
- Location switch: `ajax/login.php` with `locationkey` sets `$_SESSION['_DASHBOARD_PRACTICE_ID']`, `_PRACTICE_EMR_ID` and the feature flags.
- Session keys QA should know: `_DASHBOARD_STAFF_ID`, `_DASHBOARD_PRACTICE_ID`, `_PRACTICE_EMR_ID` (7 = Cerner, which switches to the `_cerner` icon set and enables Cerner upload), `landpage`, `QP_appointment_date`. `getData()` adds `staff_id`/`request_id`, `practice_id` and `emr_id` from the session; if the session has expired it returns `meta 401 "Session expired"`.
- Tabs in the menu (`includes/menu.php`) are **turned on by flags**. A missing tab usually means a practice setting is off, not a bug:

  | Tab | Gate (session flag) |
  |---|---|
  | Today Patients | always (`pages/appointments.php`) |
  | Payment (Payment Summary / Bank Deposits / Card Agreement) | `_PAYMENT_FLAG=='Y'`. Bank Deposits also needs `show_bank_deposit=='Y'` and EMR≠15. Card Agreement also needs `practice_show_enable_cc_on_file=='Y'` and a CC-on-file gateway |
  | Referrals (Incoming/Outgoing) | `practice_refer_show=='Y'` |
  | Invite Patients (Single/Batch; Cerner "Upload" for EMR 7) | `practice_invite_flag=='Y'` |
  | Queue | `practice_queue_tab_flag=='Y'` |
  | Surveys (Completed Survey / Reports) | `postvisit_config_flag=='Y'` && `practice_post_visit_texting_survey=='Y'` && (`postvisit_question_flag` or `social_media_enabled`) |
  | Users | `super_admin==1` (hidden for Azure SSO users) |
  | Reports (`metrics_reports`) | admin area, next to Users |
  | On-Demand | `ondemand_form=='Y'` |
  | Queue Management (Queue Configuration, Add Walk-in) | `urgentcare_queue_management_flag` or `wait_time_management_flag`; the configuration page is super-admin only |
  | YosiChat | `dashboard_two_way_communication_v2=='Y'` |

- Global search box: only visible on Today Patients; placeholder "Enter patient name or patient ID".

### 2.2 Today Patients (appointment list)
- Page `pages/appointments.php` → JS `dashboard.js` / `dashboard_v2.js` → **`ajax/patients.php`** → `practice/v1/appointmentList` (`Practice/src/v1/Controller/IndexController.php::appointmentListAction` → `Model/Practicetable.php::appointments()` → `getMasterAppointments()`, `getCopayDetails()`).
- Request params (built in `ajax/patients.php`): `appointment_date` (defaults to today and is kept in `$_SESSION['QP_appointment_date']`) **or** `patient_name` **or** `patient_id`. Search mode ignores the date. Flags sent with it: `eligibility`, `payment`, `survey`, `provider`, `practice_schedule_list`, `visit_specific_copay(+_mapping)`.
- **Patient search** uses the same endpoint with `patient_name`/`patient_id`. Empty result shows "No patients found." Related row controls: DOB info icon, copy patient id (`.pid_copy`).
- Tables read by `appointments()`:
  - `yosi_emr`: `emr_appointment`, `emr_invite`, `emr_patient`, `practice`, `practice_payment_pastdue`, `self_checkin_status`, `ycc_eligibility_status`, `eligible_results`, `insurance_master`, `dashboard_appointment_notes`, `dashboard_communication(_en)`, `post_visit_survey_invites`
  - `yosi_app`: `patient_checkin`, `patient_detail`, `patient_insurance`, `patient_athena_cc_payment`, `patient_covid_pdf`, `patient_vaccine_questionnaire`, `patient_custom_page_answer`
  - `yosi_cms`: `master_practice_setting`/`practice_setting`, `practice_features`, `pms_practice_workflow_landing_page_setting`, `master_endpoint`, `page_question`, `master_appointment_type`
  - `yosi_ondemand_forms.invite`: the latest `invite_status` per `emr_invite_id` fills the On-Demand column.
- Row status actions (Confirm / Reschedule / Cancel) → `ajax/patients.php` with `inviteid` + `action` → `patient/v1/inviteStatusUpdate` (`Patient/src/v1/Model/PatientTable.php::inviteStatusUpdate`).
  - `action` is one of `confirmed`, `rescheduled`, `cancelled`. It sets the invite's appointment status to Confirmed/Rescheduled/Cancelled.
  - It reads `yosi_cms.practice_appointment_type_cancel_settings` and `yosi_emr.practice_self_scheduling_setting`, and sends notifications (`practice_email_notifications`, `practice_notifications`).
  - On cancel it gives the self-schedule slot back (`slotRestoreStatusUpdate` → `yosi_emr.practice_scheduling_booked_appointments`) and handles COVID dose cancellation.
  - It runs a `shell_exec` `curl` that posts InviteId/Status/PracticeId to a downstream service.
  - For Cerner (EMR 7) the success text is replaced with "Appointment status has successfully updated". For other EMRs, img/a tags are stripped from the message.
- **Intake status icon** (flag `dashboard_intake_status_popover=='Y'`, story MDU-12). `ajax/patients.php` (~L614) sets one of three states:
  - `complete` ← `user_registered=='Y'`. Counts toward the check-in counter and carries `data-key=appointment_id` for the PDF view.
  - `in_progress` ← `patient_paperwork_status=='Y'`
  - `not_started` ← the row has a `patient_invite_id` but neither of the above
  - no invite → no icon. With the flag off, the legacy green `viewform_icon` (`.act1`) shows when complete.
  - Click → popover `#intake_status_popover` (`dashboard_v2.js` ~L4013-4380) → `POST ajax/intake_status` → `practice/v1/getIntakeStatus` (`Practicetable::getIntakeStatus`). Tables: `yosi_emr.emr_invite`, `emr_appointment`, `yosi_app.patient_invite_page_mapping`, `patient_invite_processed_pages`, `yosi_cms.practice_page`, `yosi_tracking.invite_tracking`, `yosi_practice.practice`. Returns `status, last_sent, is_first_send_only, scheduled_send, form_count, forms[{id,name}], no_intake`.
  - Buttons by state: complete → "View completed" only. not_started → Resend only. in_progress → Resend + View; View stays disabled unless the practice allows viewing in-progress PDFs (tooltip "Viewing in-progress forms is turned off for this practice"). **Walk-ins** (`data-walkin=='Y'`, not complete) hide Resend and the history link.
- **Intake icon → Resend → Send email / Send text**, end to end:
  1. Popover Resend (`.intake_status_popover_resend_btn`) or the history link triggers the row's `.reminder-btn` ("Send intake reminder", `intake-icon-v2.svg`; `icon-noreminder.svg` appears when reminders aren't allowed). That opens `#message_history_modal` and loads `ajax/message_history` → `message/v1/getMessageDetails` (`yosi_tracking.invite_tracking`, `email_tracking`, `bandwidth_apicall_logs`; the no-show variant `getMessageSentDetailsNoshow` reads `yosi_emr.emr_reminder`).
  2. The "Send email" / "Send text" buttons (`includes/appointment_popup.php`, `.send_reminder_btn` with `msgtype=email|mobile`) → `ajax/getEmailSmsTemplates` → `practice/v1/getPracticeEmailSmsTemplates`. Tables: `yosi_cms.pms_practice_workflow`, `pms_practice_workflow_messaging`, `pms_practice_messaging_template`, practice settings, and `yosi_emr.emr_invite/emr_appointment/emr_patient`. The modal shows a template dropdown, a language radio (multi-language practices only), an email/SMS preview, and an editable recipient that defaults to the patient's email/phone.
  3. Client validation (`dashboard.js` ~L3540-3600): the phone must be 10 digits in NANP format (`[2-9]xx[2-9]xxxxxx`); errors are "Mobile number must be exactly 10 digits" and "Please enter a valid mobile number". The email must be valid. A language is required if the language field is shown, and a template is required.
  4. Send (`.send_template_btn`) → `ajax/sendEmailSmsTemplate` → **`patientinvite/v1/processInvite` on `REMINDER_API_URL_BASE`** (qacronapi; code in `api_cron/module/Patientinvite/src/v1/Model/PatientTable.php::processInvite`). Params: `invite_id, reminder=instant, email_flag/sms_flag, template_id, instant_language`. `patientemail`/`mobilenumber` are only sent when the user changed the default recipient (`is_default=false`). Messages: default success "Reminder has been sent successfully"; failure "Reminder process has failed"; missing config "The appointment type is not configured to receive a reminder".
  5. Delivery: SMS goes through `BandwidthPlugin` (api_cron), email through the practice email settings. Logs land in `yosi_tracking.invite_tracking`, `bandwidth_apicall_logs` and `email_tracking`, and show up the next time message history is opened. processInvite reads `yosi_emr.emr_appointment`, `practice`, `practice_calendar_details`, `visits`, `emr_patient_additional_fields`, and `yosi_cms.master_provider`.
- Other row icons and actions:
  - Notes: `ajax/dashboard_notes` → `patient/v1/dashboardNotes` (`yosi_emr.dashboard_appointment_notes`); also `ajax/update_notes`.
  - Phone and chat icons; the chat icon shows as blocked when chat isn't allowed.
  - On-Demand status icon: Not started / Not Completed / Started / Completed, from `yosi_ondemand_forms.invite.invite_status`.
  - Eligibility: `ajax/eligible_check` → `eligible/v1/eligibleCheck`; `view_coverage` → `eligible/v2/eligibleView`; `update_external_eligibility_flag` → `practice/v1/SaveEligibilityRun` (`yosi_emr.ycc_eligibility_status`).
  - iPad Yosi code: `ajax/ipad_yosicode` (`yosi_practice.practice_ipad_yosicode`).
  - Wait-time refresh: `dashboard_wait_time_refresh` → api_cron `urgentiqtoyosi/v1/getWaitTimeForLocation`.
  - Saved staff filters: `SaveStaffDynamicFilter`.
- Intake PDF view/edit (`pdf.js`):
  - `regenerate_pdf` → `generatePdf` on the REGISTRATION API
  - `regenerate_pdfcheck` → `patient/v1/getPdf` (`yosi_app.patient_checkin`, `patient_invite_processed_pages`, `yosi_emr.pdf_download_tracking`)
  - `download_form` → `patientpdfdownload`
  - Edits: `update_user_info` → `eligible/v1/editDetails`; `update_insurance_info` → `editInsurance`; `update_sex_info` → `editSexDetails`; `update_addtab_info` → `editTabs`; `user_insurance_info` → `getDetails`/`getTabs`; `user_questions_list` → `questionsList`. Eligible module tables: `yosi_practice.practice_tabs`, `practice_tab_mapping`, `practice_tab_question_answers`, `yosi_app.dashboard_answers`, `patient_checkin_notes`.
- **[origin/qa] CPT-2568 "Link" column** (copy intake link):
  - Practice switch `yosi_emr.practice.enable_copylink_dashboard` (ENUM Y/N, default N), added by migration `api_ycc/database/migrations/2026_12_03_cpt2568_enable_copylink_dashboard.sql`. If the column is missing, the feature stays off.
  - appointmentList returns `enable_copylink_dashboard`, plus per row `registration_link`, `registration_link_expired`, `registration_link_expired_on`.
  - Cell states: copy button; "Link expired on …" (the appointment date has passed and the API withholds the link); blank (the invite has no link yet; the API now generates one); "—" (no invite).
  - Rows that arrive over the websocket are built by `YosiIntakeLink.cellHtml()` in `dashboard.js`. Test both the first page load and rows pushed live.
- Live updates: the AWS websocket pushes new and changed rows, and `dashboard_v2.js` rebuilds them in the browser (the intake-icon markup is duplicated in JS around L1186). **Rows rendered by the server and rows rendered by JS must match.** This is a common source of regressions.

### 2.3 Invite Patients
- **Single Invitation** (`.singleinvite` modal) → `ajax/single_invite.php` → `practice/v1/singleInvite` (`Practicetable::singleInvite`).
  - Params: `first_name, last_name, patient_id, dob (Y/m/d), gender, email, phone (digits only), location_id, appointment_date_time (defaults to now), pm_nature_of_visit_id/_name (appt type), pm_provider_id/_name, staff_type=practice, emr_id`.
  - Writes `yosi_emr.emr_patient`, `emr_appointment`, `emr_invite`. Reads `yosi_emr.practice`, `staff_multi_practice`, `yosi_practice.practice`.
  - Invite messages are then sent by api_cron processInvite (on its cron schedule or right away, depending on the workflow).
  - The location dropdown, appt types and providers come from `includes/location.php` (`getAppointmentTypes`, `getPractices`) and `ajax/lazy-load-data`.
- **Batch Invitation** (`batch_invite.php`, `batchupload.min.js`): CSV upload to the S3 batch bucket, then `ajax/batch_invite.php` → `practice/v1/bulkInvite` and `updatelocation_batchInvite`. Tables: `yosi_emr.practice_invite`, `bulk_invite_alert`, `emr_alert_emails`.
- Refer / Referrals:
  - Refer: `refer_patient` → `patient/v1/refer` (`yosi_emr.patient_referrals`, `practice_referral_template`).
  - Incoming: `referred_patient` → `referral/v1/patientsList`.
  - Outgoing: `recommended_patient` → `referralList` (`yosi_practice.doctors`, `doctors_practice`, `specialty`).

### 2.4 Payment (dashboard side)
- The "due" icon on Today Patients → `ajax/get_paymentlist` → `payment/v1/paymentList`. It covers copay, past-due and ad-hoc amounts. Tables: `yosi_emr.practice_payment_pastdue`, `adhoc_payment_history`, `emr_insurance_details`, `athena_department`, `yosi_app.athena_copay_type`, `patient_insurance`, plus the cms page/question tables for the payment page.
- Staff-side collection calls the **PCI API** (`paymentProcess` = `https://qasecure.yosicare.com/api/payment/v1/`, i.e. `payment/api`). Results are then stored through REGISTRATION `payment/v1/storePayment` and dashboard `payment/v1/paymentUpdate`:

  | UI action | Ajax | API actions |
  |---|---|---|
  | Ad-hoc / copay / past-due card payment | `adhoc_payment.php` | `paymentProcess` → `storePayment` → `paymentUpdate`; has athenacollector and worldpay branches |
  | Card terminal (card present) | `terminal_payment.php`, `authorize_payment.php`, `terminal_cancel.php` | `connectTerminal`, `paymentProcess`, `cancelTerminal`, `storePaymentSignature` |
  | Card on file (save card) | `card_onfile.php`, `payment_cconfile.php` | `readSignatureTerminal`, `storePaymentToken`, `paymentProcess`, `storePayment` |
  | Claim (athena patient balance) | `claim_search.php`, `claim_payment_submit.php` | `showPatientClaimDetails`, `paymentProcess`, `paymentUpdate` |
  | Payment reminder / resend receipt | `payment_remider.php`, `payment_mail.php` | `paymentUpdate`, `paymentMail` (registration) |

- Payment Summary: `pages/payment_summary.php` → `ajax/payment_summary(_more)` → `payment/v1/paymentActivity`. Tables: `yosi_emr.practice_payment`, `practice_payment_mapping`, `practice_payment_user`, `practice_payment_billingaddress`, `practice_payment_refund`, `practice_payment_pastdue`. Download: `payment_download`.
- Bank Deposits: `bankDeposits`, with batch ids from `athenaBatchIds`/`yosiBatchIds`/`ePaymentIds`. Account Receivable (`accountReceivable`) still exists but its menu item is commented out.
- Card Agreement: `pages/card_agreement.php` → `showAggrementSignedPatient`, `getCCAgreementPdfUrl`, `getAgreementCardconnectPaymentData`. Cancelling an agreement (`cancel_agreement`) calls `UpdatecancelAgreementCardconnect` and then `cancelAgreement` on the PCI API. Table: `yosi_emr.practice_payment_cc_agreement`.
- Payment reminder log: `yosi_tracking.emr_payment_reminder_tracking`.

### 2.5 Surveys (Post-Visit)
- Completed Survey: `pages/survey.php` → `ajax/postvisit` → `completedSurvey`, `viewSurvey`, `viewSurveyPDFDownload` (POSTVISIT_API → **qasurveyapi**, `api_application/postvisit`). Download: `complete_download_postvisit`.
- Reports: `pages/survey_report.php` → `includes/surveyreport.php` → `dashboardReports` / `dashboardReportsDownload`.
- Sending a survey: `ajax/survey.php` → `REMINDER_API_URL_BASE` + `postvisit/v1/sendInvite(New)` (api_cron PostVisit).
- The survey column on Today Patients comes from `yosi_emr.post_visit_survey_invites`. Survey admin lives in `app_ycc/pvs-portal`.

### 2.6 Users
- `pages/users.php` + `user-settings.js` → **`USER_MANAGEMENT_API`** (qainternalapi `onboard/user/v1/`, i.e. `api_internal/onboard/module/User`):
  - `getUserList`, `getStaffMultiPractice`
  - `addNewStaff` (`ajax/adduser`)
  - `editPatient` (`ajax/edituser`; despite the name it edits staff)
  - `deleteStaff`
  - `verifyEmail` / `verifyMobile` (duplicate checks)
  - Zoho support contact create/delete (`create_zoho_contact`, `delete_zoho_contact`)
- `ajax/list_user.php` uses `USER_API` (`user/v1/listuser`); `getData` sends it to `SETTING_PORTAL_BASE`.
- Staff tables: `yosi_emr.practice_staff`, `staff_multi_practice`, `practice_staff_old_pwd` (password history), `azure_sso_credentials`, `practice_zoho_contacts`, `practice_configs`; `ycc_dashboard.users`, `ycc_dashboard.user_mapped_location` (YCC/SSO users).
- Staff names are validated on the server (`includes/validate.php`, CPT-2529). Profile: `pages/profile.php` → `getPracticeStaffDetails`, `practiceStaffProfileUpdate`, `staff_profile_upload`.
- SCIM provisioning: `/scim/v2/users|groups`, `/scim/v2/okta/...` (`Practice/src/v1/Model/ScimTable.php`, `OktaScimTable.php`).

### 2.7 Reports
- `pages/metrics_reports.php` (+ `metrics.js`, `metrics_reports.js`) → `reports/v1/getReportsList` (`yosi_emr.practice_dashboard_reports_list`), `getDashboardReporting(Count)`, `dashboardMetricsDownload(Table)`, `exportCSVMetrics(Count|Call)`, `getRawData` (`yosi_emr.reporting_raw_data`).
- Patient Engagement report: `includes/patient_engagement_report.php` → `metrics_report`. Contact-status counts: `includes/contact_status.php` → `getDashboardReportingCount`.
- Data sources:
  - `yosi_emr`: `emr_appointment`, `emr_invite`, `emr_patient`
  - `yosi_app`: `patient_detail`, `patient_checkin`, `patient_metadata`, `patient_invite_page_mapping`, plus the clinical master tables (allergy, medication, history…)
  - `yosi_tracking`: `invite_tracking`, `email_tracking`, `bandwidth_apicall_logs`, `bandwidth_sms_tracking`
- Report requests are logged to `yosi_tracking.reporting_tracking`.

### 2.8 On-Demand
- `pages/ondemand_dashboard_list.php` + `ondemand_dashboard.js` call `ondemand/v1`:
  - List: `onDemandInviteList` (`ajax/ondemand_list`)
  - Filters: `onDemandInviteFilters`
  - Search: `ondemand_search_list`, plus `patient/v1/emrPatientSearch` (live EMR search; uses `yosi_emr.advancedmd_client_secrets` for AdvancedMD)
  - Details: `onDemandDetails`
  - Send: `onDemandSave` (`ajax/ondemand_form_save`)
  - Resend: `resendInvite` (`ajax/ondemand_form_resend`, button `.btn_resend`)
  - Sender name: `formSenderNameUpdate`
  - Log: `onDemandInviteLogList` (`ajax/messaging_log`)
  - PDF: `ondemandgeneratepdf` on the registration API
- Tables:
  - `yosi_ondemand_forms`: `invite`, `practice_ondemand_messaging_settings`, `practice_page`
  - `yosi_emr`: `blocklist_patients` (blocked patients get no message), `ondemand_remainder_mail_subject`, `practice_payment_pastdue` (on-demand past-due), `emr_patient_additional_fields` (placeholders)
  - `yosi_cms`: `pms_practice_workflow`, `practice_email_settings`, `master_provider`
- [origin/qa] CTS-1853: the On-Demand PDF mapping is rebuilt when settings are reset, and the dashboard PDF flag now uses intake check-in.

### 2.9 YosiChat (two-way texting)
- Pages: `pages/patient_chat.php`, `broadcast_message.php`, `chat_settings.php`, `manage_groups.php`. JS: `custom_en.js` (v2), `custom_en_bulk.js` (bulk), legacy `custom.js` (v1).
- Endpoints:
  - `dashboardcommunication/v2/*`: patientChatList, getPatientList, startConversation, createEmrPatient, SMSviaChat, sendBulkMessaging/startBulkMessaging, templates, OOO/vacation/business hours, press-to-text, agent groups, audit logs, markAsUnread, migrateChatsBySelection, saveGeneralSettings
  - v1: directChats, getChatMsgHistory, searchPatientList, UpdateMessageStatus, createnonpatient
- Tables (yosi_emr): `dashboard_communication_en` (messages), `dashboard_communication_patient`, `_status`, `_settings`, `_message_settings`, `_template`, `_ooo_template`, `_ooo_endnow`, `_bussiness_hours`, `_master_holidays`, `_practice_vacation`, `_groups`, `_audit_log`, `_bulk_message(_details)`, `_press_to_text_*`, `_translated_messages`, `bandwidth_line_type_cache`, `master_google_translate_language`, `yosichat_master_actions`, `master_secure_message_content`.
- Inbound SMS webhook: `app_ycc/dashboard/bandwidth_inbound.php`.
- Recent fixes on [origin/qa]: CTS-1776 (`&`/`+` truncated on save in the Chat Settings editor) and CTS-1509 (phone search matched the wrong number).

### 2.10 Queue / Queue Management / Notifications / Cancellation rules
- Queue tab: `pages/queue.php` → `queue/v1/patientlist|UpdateStatus|UpdateSorting|NotificationAlert` (`yosi_emr.patient_queue`, `patient_queue_actions_logs`, `patient_queue_appointment_types`).
- Queue Management (`queue-configure`, `queue-display`) → `queue_management/v1/getConfig|updateConfig|getPatientQueue` (`yosi_emr.staff_multi_practice_ycc`, `ycc_dashboard.users`).
- Bell notifications: `notification/v1/getNotification|updateNotification` (`yosi_emr.practice_notifications`).
- Cancellation rules page: `ajax/cancellation_rules` → `practice/v1/practicecancellation/*` (`PracticeCancellationTable.php`).

---

## 3. Scheduling widget & scheduling API

### 3.1 Components
- Front end: `app_schedule/schedule-widget` (qaschedule.yosicare.com). Config: `configuration_app/front-end-config/self-scheduling/config.php`, which defines:
  - `API_URL_BASE` = qascheduleapi
  - `SELF_SCHEDULE_API_URL_BASE` = `…/selfschedule/v1/`, `SELF_SCHEDULE_API_URL_BASE_V2` = `…/selfschedule/v2/`
  - `REG_API_URL_BASE` = qaapi …/registration/
  - `API_URL_BASE_ADMD` = qaapipy …/api/advancedmdtoyosi/ (Python AdvancedMD bridge)
  - PCI endpoints `INI_PAYMENT_JS_URL`, `INI_PAYMENT_AJAX_BASE` (checkoutpaymentprocess), `INI_CCONFILE_AJAX_BASE` (cconfile), `INI_AUTHORIZE_AJAX_BASE` (cardAuthorizeProcess)
  - `ORBIT_API_URL` (Orbit eligibility/estimates), Google reCAPTCHA verify
- Back end: `api_schedule/scheduling` (qascheduleapi). Modules:
  - `Selfschedule` v1 (`/selfschedule/v1/*`) and v2 (`/selfschedule/v2/*`, `/selfschedule/v2/session/*`, `/selfschedule/v2/restriction/*`)
  - `Schedule` v1 (`/schedule/v1/*`: legacy widget, COVID, insurancelist)
  - `Portal` v1 (`/portal/v1/*`: schedule-admin backend)
- EMR dispatch: `Selfschedule/src/v2/Model/EmrConnectionLayer.php` picks the model class by `emr_id`:
  - **1 → AthenaTable**, 13 → ElationTable, 17 → AdvancedMDTable, 15 → MicromdTable, 7 → CernerTable, 19 → UrgentIQTable
  - anything else falls back to the generic `ScheduleTable` / `YosiTable` (Yosi-native calendar; `QueueWaitTimeCalculationTable` handles wait-time practices).
  - Shared logic lives in `ScheduleCommonTable.php`; patient restriction rules in `RestrictionTable.php`.

### 3.2 Widget entry and routing (`app_schedule/schedule-widget/index.php`)
- URL params:
  - `c` = scheduler app key (lowercase alphanumeric, more than 20 characters)
  - `d` = encrypted prefill blob minted by the Open API (`POST /scheduling/v1/links`); `prefill-link.php` validates it (libsodium secretbox, per-env key, `exp`). An invalid or expired blob shows `link-expired.php` and reports S5 `scheduling.expired`.
  - `display_type` = iframe vs non-iframe.
  - Extra query params trigger a clean reload; utm params are kept for webhooks.
- Flow:
  1. `selfschedule/v1/getpractices?schedule_key=c`. The key resolves via `yosi_selfschedule.widget_link.scheduler_app_key` → `scheduler_workflows` → practices (`yosi_emr.practice`, `practice_location`, `yosi_practice.practice`, `yosi_selfschedule.practice_setting`).
  2. If `scheduling_enhancement_flag=='Y'`, render `templates/self-schedule/schedule_en.php` (new UI, `ajax_en/`, `includes_en/`, `assets_en/`). Otherwise render `schedule.php` (legacy `ajax/`).
  3. If getpractices returns no data, fall back to `schedule/v1/getPracticeDetails` and an EMR-specific legacy template dir (`templates/athena|advancedmd|revehr|yosi`, chosen by `emr_name`).
- The session is refreshed with `selfschedule/v2/session/refresh` when `$_SESSION['SELF_SCHEDULE_ID']` already exists.
- Observability: New Relic (`newrelictracker.php`, events like "PageLaunched", "GetPracticeDetails"), Mixpanel (`mixpaneltracker.php`), `yosi-script/client-events.js`. The parent page gets a "Booking Complete" postMessage (CTS-1697).

### 3.3 Booking flow: widget ajax → API

| Step | Widget ajax (`templates/self-schedule/ajax_en/`) | API endpoint |
|---|---|---|
| Location list / zip search | `locations.php`, `zipcode_result.php`, `filter_zipcode_location.php`, `getPatientlatLong.php` | v2 `practiceLists`; v1 `zipcodeSearch`, `locationZipcodeSearch`; v2 `getPatientlatLong` (`yosi_app.zipcode_city_state`) |
| Appt type / location / provider matrix | `get_apptype_loc_providers.php`, `process_apptype_loc_providers.php`, `appointment_types.php`, `providers.php` | v2 `apptypeLocProvider`; v1 `getschedulingdetails`, `patientSchedule` |
| Qualifier questions | `qualifier_questions.php`, `saveanswer.php`, `delete_answer.php`, `checkbox_ques_union.php` | v2 `saveAnswer`, `session/deleteqqanswer` (`yosi_selfschedule.practice_question`, `question_option`) |
| Restrictions | `scheduling_restriction.php` | v2 `restriction/checkPatientRestriction` (`RestrictionTable`; practice-closure blocks per CPT-2441) |
| Slots | `appointment_slots*.php`, `app_next_available_providers.php`, `save_my_spot_ui.php`, `location_waitTime.php`, `locations-wait-time.php` | v2 `openSlots`, `earliestAvailableTime`, `getProviderAvailableTime` |
| Slot hold | (inside booking) | v2 `freeze` / `unfreeze` / `openslotUnfreeze`; Athena `PUT /appointments/{id}/freeze` |
| Patient form | `book_appointment.php`, `book_appointment_ui2.php`, `patient_schedule.php`, `bookslot.php` | v2 `patientBookingForm`, `patientSchedule`; v1 `pagesDetails` |
| 2FA (OTP) | `sendVerificationCode.php`, `verifyOtp.php` | v2 `createOtp`, `verifyOtp` (`yosi_emr.patient_twofa_otp`); UIQ can use the secondary phone (CPT-2473) |
| Validations | `patientDuplicateBooking.php`, `patientConsentValidate.php`, `patientEMRDataValidate.php` | v2 `patientDuplicateBooking`, `patientConsentValidate`, `patientEMRDataValidate` |
| Payment (copay / past due / card on file) | `patientPaymentValidate.php`, `addpayment.php`, `removepayment.php`, `paymentsummary.php`, `paymentaction.php`, `contract-receipt.php` | v2 `patientSchedulePayment`, `addPayment`, `removePayment`, `cardOnFileAuthorization` (`yosi_selfschedule.card_on_file_authorization`); REG `payment/v1/paymentsummary`, `practice/v1/getpatientoutstandingbalance`; PCI JS/ajax at qasecure |
| Book | `savebooking.php` | v1 `patientSchedule`, then **v2 `bookappointment`** → `ScheduleTable::bookAppointment` → EMR model (e.g. `AthenaTable::bookAthenaAppointment`) |
| Finalize after payment | `finalize_booking.php`, `paymentaction.php`, `thankyou.php` | v2 `paymentStatus` (`yosi_selfschedule.schedule_payment`, `athena_freeze_unfreeze_log`; `bookAppointmentAfterPayment`) |
| Booking state (CTS-1249) | `booking_status.php`, `new_booking_session.php` | v2 `bookingStatus` → `ScheduleCommonTable::getSessionBookingStatus` |
| Cancel / abandon | `unfreeze_appointment.php`, `thankyou.php` (cancel) | v2 `cancelAppointment` |
| Reschedule / confirm | `reschedule_appointment.php`, `confirm_appointment.php` | v1 `appointmentReSchedule`, `confirmAppointment` |
| Insurance search / OCR | `getinsurance_details.php`, `ocrupload.php`, `upload.php`, `orbit_api.php` | `schedule/v1/insurancelist` ([origin/qa] CTS-1367 adds `insurance_master.custom_flag`); Orbit API |

### 3.4 Appointment creation and push to EMR (Athena, `AthenaTable.php` on origin/qa)
- Slot source: `athenaOpenSlots` calls Athena `GET /appointments/open`. Frozen or held slots are filtered out (`getAthenaUnfrozenSlots` → `yosi_emr.athena_appointment_slots`; `freezeTimes` → `yosi_selfschedule.athena_appointment_freeze`). Silently dropped providers are detected and reported (CTS-1232).
- `bookAthenaAppointment`:
  - Creates or matches the patient (`/patients`). CTS-1319 registers existing Privia enterprise patients in the booking department.
  - Books: new booking `PUT /appointments/{id}`; reschedule `PUT /appointments/{cancel_id}/reschedule/`.
  - Payment workflow: first `PUT /appointments/{id}/freeze` (logged in `yosi_selfschedule.athena_freeze_unfreeze_log`, `freeze_unfreeze_success_flag`), then completes in `bookAppointmentAfterPayment`.
  - Reads back with `GET /appointments/{id}` and maps `appointmentstatus` (`f` = future, …). Adds notes with `POST /appointments/{id}/notes`.
  - Writes custom fields from practice custom-data-transfer rules (`yosi_cms.practice_custom_data_transfer`, `master_custom_target_field_type`; `customRule*` methods; CPT-2535).
  - Writes the Yosi rows `yosi_emr.emr_appointment` (with `appointment_status`) and `emr_patient(_additional_fields)`. On reschedule it also writes `yosi_app.rescheduled_appointment_invites`.
- The Yosi invite/intake link is created afterwards (`getInviteDetails` joins `emr_invite`). The intake invite goes out through api_cron processInvite and the practice workflow.
- Other EMRs follow the same contract in their own `*Table.php` (AdvancedMD may also go through the Python bridge `API_URL_BASE_ADMD`).
- Stuck holds: `stuckBookings` → `findStuckFrozenAppointments` (`emr_appointment` + `athena_freeze_unfreeze_log`); a paid-hold sweep runs in CTS-1249.
- **CTS-1249 (origin/qa): one self-scheduling session books one appointment.**
  - `evaluateSessionDuplicate`, `findSessionSelfScheduledAppointment`, `sessionPaidForAHold`, `appointmentMatchesSessionSlot`, `findSlotAppointmentOwner`, `verifyAppointmentIdentity`.
  - `bookingStatus` returns `state` (none/…), `appointment_id`, `appointment_date_time`, `appointment_status`, `provider_id/name`, `paid` (Y/N). The widget uses `paid` to choose paid (2A/3A) or unpaid (2B/3B) screens.
  - A failed DB lookup must **not** come back as `none`, because that would allow double booking.
  - Booking events are logged to `yosi_tracking.selfscheduling_log` (`logBookingEvent`).

### 3.5 Confirmations, notifications and webhooks
- Patient confirmation screen / thank-you: `ScheduleMessage` (`yosi_selfschedule.practice_setting`, `widget_link`, `yosi_cms.master_provider`, `master_appointment_type`). `##PROVIDER_ADDRESS##` placeholder support was added in CTS-1743.
- Staff notification email: `selfSchedulingStaffNotification` (v1/v2, and `schedule/v1`).
- Schedule PDF: `schedulePDFpreview`, `scheduleGeneratePDF`.
- **Open-API outbound webhooks (OAOW, origin/qa):** events S3 `scheduling.started` (link minted or opened), S4 `scheduling.completed` (including the payment path in `ScheduleTable` ~L7575), S5 `scheduling.expired` (widget expired-link page). They are gated by the practice field `yosi_webhook_outbound_enable` (`SelfscheduleTable.php` ~L191); storage is the `yosi_webhook` schema. Prefill patient fetch by EMR patient id: v1 `getPatientDetailsByEmrPatientId`.

### 3.6 Scheduling tables (main ones)
- `yosi_selfschedule`: `widget_link` (scheduler_app_key → workflow), `scheduler_workflows`, `patient_schedule` (one row per widget session/schedule_id; ties to `emr_appointment`), `schedule_payment` (session payment, paid flag), `card_on_file_authorization`, `privacy_consent(_details)`, `practice_question`/`question_option`/`master_field_type` (qualifier and booking-form questions), `master_practice_setting`/`practice_setting` (widget settings), `athena_appointment_freeze`, `athena_freeze_unfreeze_log`.
- `yosi_emr`: `emr_appointment`, `emr_patient`, `emr_patient_additional_fields`, `emr_invite`, `practice`, `practice_location`, `practice_self_scheduling_setting`, `practice_scheduling_booked_appointments` (slot capacity for Yosi-native calendars; restored on dashboard cancel), `athena_appointment_slots`, `athena_appointment_visit_reason`, `freeze_unfreeze_activities`, `frozen_slots_by_api`, `patient_twofa_otp`, `practice_payment_pastdue`, `practice_orbit_copay_service_type`, `practice_scheduler_apps`, `practice_availability(_specific)`, `practice_appt_provider`, `practice_scheduler_logs`.
- `yosi_cms`: `master_appointment_type`, `master_provider`, `selfschedule_question`, `practice_features`, `practice_covid_*`.
- `yosi_tracking`: `selfscheduling_log`, `selfscheduling_tracking`.

### 3.7 COVID schedule (`app_schedule/covid-schedule`)
- Host qacovidvaccine.yosicare.com → `schedule/v1/getCovidPracticeDetails`, `getCovidSlots`, `bookCovidAppointment`, `generateCovidpdf`. Configured in schedule-admin Portal `covid*` actions (`yosi_cms.practice_covid_settings`, `practice_covid_question`, `practice_covid_priority_option`, `practice_covid_scheduling_preference`; `yosi_emr.practice_covid_scheduler_apps`). Legacy: regression-only.

---

## 4. YCC suite (admin / configuration apps)

### 4.1 config-portal ("Settings" portal) — `app_ycc/config-portal` + `api_ycc/config-portal`
- Opened from the dashboard (`SETTING_PORTAL_BASE`, qasettings.yosicare.com); has its own login too (`login.php`, `ajax/login.php`). Landing page: `landing.php`; settings pages live in `pages/`:
  - `registration-settings.php`: intake pages/forms, workflows per appointment type and provider
  - `communication-settings.php`: messaging workflows, templates, conditions
  - `scheduling-settings.php`: self-scheduling widget config
  - `payment-settings.php`, `document-settings.php` (PDF), `location-settings.php`, `user-settings.php`
  - `arrival-settings.php`, `addon-settings.php`, `reputation-settings.php`, `review-settings.php`, `summary-settings.php`
- API constants (`app_ycc/config-portal/config/settings.php`): `survey/v1`, `user/v1`, `schedule/v1`, `pdf/v1`, `registration/v2`, `message/v1`, `message/v2`, `payment/v1`, `summary/v1`, `product/v1` (reviews), `practice/v1`, `document/v1`, `checkin/v1`.
- Representative ajax → API:
  - Messaging workflow (MESSAGING_API_V2): `getConditions`, `checkSameConfigFlag`, `getPracticeTemplateDetail`, `updateWorkflowStatus`, `updateWorkflowMessageTemplates`, `updateWorkflowMessageConditions`, `updateWorkflowAppointmentTypeAndProvider`, `saveAndContinue`, `getLandingPageDetails`, `clonePracticeWorkflow`
  - Scheduling: SCHEDULE_API `cloneSettings`, `checkConfig`, `questionDetails`, `customQuestionsList`
  - Survey: `SURVEY_API cloneSurvey`
  - Pages/questions: `page-actions.php`, `save-question.php`, `clone_page.php`, `clone-workflow.php`, `custom-fields.php`, `fetch-emr-data.php`, `emr-endpoint-list.php`, `refresh-scheduling-appointmenttype.php`, `refresh-scheduling-provider.php`, `saveSchedule*.php`, `payment-settings.php`, `registration_preview.php`, `preview_link_check.php`
- Backend modules (`api_ycc/config-portal/module`): Application, Document, Email, Message, Payment, Product, Registration, Schedule (v1 + **v2**), Summary, Survey, User.
- Schedule v2 routes, i.e. the self-scheduling configuration that the widget runs on:
  - widget links: `generateWidgetLink`, `getScheduleUrl`, `saveScheduleUrl`
  - workflows: `schedulerWorkflow(s)`
  - payment workflow: `paymentWorkFlowSave`, `paymentWorkFlowDelete`
  - consents: `consent`, `save-consent`, `consent-detail`, `consents-map`, `consent-pdf-settings`
  - restrictions: `saveRestrictions` (`RestrictionTable` / `RestrictionConflictChecker` → `yosi_selfschedule.configured_restrictions`)
  - non-provider (telehealth) groups: `generateSchedulingGroup`, `getNonProviderGroup`, `deleteNonProviderGroup`
  - questions: `addQuestion`, `cloneQuestions`, `deleteQuestion`, `questionDetails`, `customQuestions*`, `updateQuestionOrder`, `updateOptionOrder`, `screeningQuestionClone`
  - settings: `getSettings`, `saveSettings`, `defaultSettings`, `defaultConfigUpdate`, `updateConfiguration`, `overrideList`, `inactiveItems`, `getMasterData`, `getItemData`, `getMasterworkflowtypes`, `settingList`, `schedulingList`
- Tables written (main ones):
  - Intake / registration: `yosi_cms.practice_page`, `master_page_category`, `page_workflow_appttype_provider`, `pms_practice_workflow(_appointment_type|_providers_list|_messaging|_landing_page_setting)`, `pms_practice_messaging_template`, `pms_default_messaging_template`, `work_flow_group_appointment`, `practice_pdf_setting`, `page_pdf_page`, `pdf_custom_field(_option|_setting)`, `clone_page_mapping`; `yosi_customer_config.practice_registation`, `practice_registration_page(_appointment_type)`, `practice_message(_appointment_type)`, `master_message_*`, `master_email_template`.
  - Self-scheduling config: `yosi_selfschedule.widget_link`, `scheduler_workflows`, `practice_setting`/`master_practice_setting(_category|_option)`, `default_practice_setting_mapping`, `default_question_mapping`, `practice_question`, `question_option(_appointment_type|_provider|_location)`, `question_conditional_question`, `payment_workflow(_types)`, `payment_qualify_question`, `master_workflow_types`, `appointment_type_override_settings`, `emr_hold_reasons`, `non_provider_telehealth(_groups)`, `configured_restrictions`; `yosi_customer_config.practice_schedule(_appointment_type|_provider)`; `yosi_emr.practice_scheduler_apps`.
  - Post-visit survey: `yosi_emr.practice_post_visit_survey_config`, `post_visit_survey_questions(_type_options)`, `post_visit_survey_appoinment_types`, `post_visit_survey_appointment_status`, `post_visit_survey_social_media`, `post_visit_options_prefill_choices`; `yosi_tracking.postvisit_tracking`.
  - Users: `ycc_dashboard.users`, `user_mapped_location`, `modules`, `role_permissions`; `yosi_customer_config.practice_user`, `user_location`, `practice_location`, `practice_addon`, `mapping_addon_emr`; `yosi_emr.practice_staff`, `staff_multi_practice`, `practice_staff_old_pwd`.
- [origin/qa] `Registration/src/v1/Model/RegistrationTable.php` has +28 lines; diff it before testing registration-settings.

### 4.2 pvs-portal (Post-Visit Survey admin) — `app_ycc/pvs-portal`
- Pages: `branding.php`, `communication.php`, `frequency.php`, `question.php` (list/form/reorder), `reminder.php`, `social.php`, each with a model in `models/*.php` and a view in `views/*.php`.
- Calls `POSTVISIT_API` (`postvisit/v1/`) on qasurveyapi (`api_application/postvisit`) through `$api_url_base[...]` (for example `saveQuestion`, `questionOrderUpdate`). The dashboard API is used for practice context.
- Data: the `yosi_emr.post_visit_*` / `practice_post_visit_survey_config` tables above. The dashboard Surveys tab and api_cron PostVisit (sending) read the same config.
- Dashboard gating: the Surveys tab needs `postvisit_config_flag`, `practice_post_visit_texting_survey`, and either questions or social media enabled. A survey configured here won't show on the dashboard until those flags are set.

### 4.3 schedule-admin — `app_ycc/schedule-admin` (legacy Yosi-native scheduler + COVID)
- Pages: `location.php`, `doctor.php`, `appointmentType.php`, `timeslot.php` / `saveslot.php` (weekly availability), `settings.php`, `activitylog.php`; ajax `messages.php`, `preference.php`, `priority-groups.php`, `questions.php`.
- API: `SCHEDULE_API` = `portal/v1/` on qascheduleapi (`api_schedule/scheduling/module/Portal`). Actions: `getdoctors`, `locations`, `getActivityLogs`, `getTimeslots`, `timeSlot`, `appointmentTypes`, `appointmentTypeDetail`, `updateAppointmentType`, `covid*`.
- Tables: `yosi_emr.practice_scheduler_apps`, `practice_availability`, `practice_availability_specific`, `practice_appt_provider`, `practice_scheduler_logs` (activity log), `practice_covid_scheduler_apps`; `yosi_cms.master_appointment_type`, `master_provider`, `practice_covid_*`; `yosi_tracking.selfscheduling_tracking`.

### 4.4 schedule-configuration — `app_ycc/schedule-configuration`
- Single-page UI (`templates/main.tpl.php`). Ajax: `appointment-reasons.php`, `providers.php`, `questions.php`, `messages.php`, `clone-settings.php`, `edit-description.php`, `save-changes.php`, `switch-location*.php`, `saveSchedule*.php`, `saveappointmentorder.php`, `saveproviderorder.php`, `schedule_url_logo_upload.php`, `upload-file.php`, `pullCustomQuestion.php`, `updateCustomQuestion.php`.
- APIs:
  - `SCHEDULECONFIG_API` = `schedule/v1/` on **qadashboardapi** (`api_ycc/dashboard/module/Schedule`): `schedulingConfiguration`, `appoinmentReasonUpdate`, `providerUpdate`, `appointmentTypeUpdate`, `schedulingQuestionUpdate`, `MessageUpdate`, `cloneSchedule`, `getAppoinmentVisitReasonList`, `getMasterProviderList`
  - `SCHEDULE_API` = `config-portal/schedule/v1/` on **qainternalapi**
- Tables: `yosi_emr.athena_appointment_visit_reason` (visit reasons shown in the widget for Athena), `yosi_cms.master_provider`, `master_appointment_type`, `selfschedule_question`, `practice_features`; `yosi_emr.practice`, `staff_multi_practice`.

### 4.5 How the configuration chain feeds the widget (for root-causing)
`config-portal → Scheduling settings` (yosi_selfschedule.* and widget_link) + `schedule-configuration` (visit reasons, providers, appt types in yosi_cms/yosi_emr) + `schedule-admin` (Yosi-native availability) → `schedule-widget` reads them through `selfschedule/v1/getpractices` and `v2/apptypeLocProvider`/`openSlots`.
If something is missing in the widget, check in order: `widget_link` active for the key, then the practice's `scheduling_enhancement_flag`, then appointment type active and mapped to the provider and location, then provider active with an EMR id, then restrictions/closures, and finally EMR open slots.

---

## 5. Payment services

### 5.1 Topology
- **PCI tier** (`payment/`, host qasecure.yosicare.com; prod pci.yosicare.com). Config is loaded from `../configuration/payment-config/api-config/config.php` (outside this repo; holds gateway credentials, so don't read or copy it).
  - `payment/api`: Zend, module `Payment`, route `/payment/v1[/:action]`. Controller `module/Payment/src/v1/Controller/IndexController.php`, model `Model/PaymentTable.php`, error mapping `Model/PaymentErrorResolver.php`.
    - Actions: `paymentProcess`, `cancelAgreement`, `connectTerminal`, `readSignatureTerminal`, `cancelTerminal`, `disconnectTerminal`, `athenaCCPayment`, `depositDetails`, `AuthorizedCCDetails`, `processCConfile`.
    - Public JS/ajax used by other apps' hosted forms: `public/js/paymentform.js`, `public/ajax/checkoutpaymentprocess.php`, `cconfile.php`, `cardAuthorizeProcess.php`, `getstatelist.php`.
    - It is mostly **stateless**: it calls the gateway and returns the result. It only writes logs (`yosi_tracking.registration_tracking`, `yosi_tracking.pci_server_log` through `queuePciServerLog`).
  - `payment/app`: hosted patient payment page (mobile theme `themes/default/mobile`). It is opened with an encrypted `params` query (MCrypt) that carries `page` (`paymentForm` default | `cconfile` | …), `PaymentGateway`/`ccGateway`, `payable_amount`, `payids`, `InviteId`, `patient_id`, `practice_id`, `emr_department_id`, `payment_plan*`, `isCardonFile`, `isActiveContract`, `ecommerce_mode`, `today_service`, `signature_for_payment`, `reskin_flag`, `lang`, `credit_cards_accepted`. The session id can be pinned with `PaymentInfo`.
- **Non-PCI tier** (`$NONPCI_PAYMENT_URL` = registration `payment/v1/` on qaapi; `api_application/registration/module/Payment/src/v1/Model/PaymentTable.php`). It owns the DB writes: `paymentSummary`, `checkAppointmentStatus`, `storePayment`, `storeAthenaPayment`, `storePaymentToken`, `practicePaymentUser`, `paymentUpdate`, `paymentMail`, `getStateList`.
- Dashboard side: `api_ycc/dashboard/module/Payment` (reporting and status) — see §2.4.

### 5.2 Gateways (as dispatched in `payment/api/.../PaymentTable.php`, based on `payment_gateway`)
- `cardconnect`: CardConnect/CardPointe card-not-present, plus **Bolt** terminals (card-present: `connectTerminal`, `readSignatureTerminal`, `cancelTerminal`, `disconnectTerminal`). It is also the card-on-file / agreement gateway (`cancelAgreement`, `processCConFile`; dashboard `updatecancelAgreementCardconnect`).
- `worldpay`: a separate method branch (`worldpay()`), with its own handling in `cardReturn`.
- `athenacollector`: payment posted to athenaOne (`athenaCCPayment`, `buildAthenaBasePayload`, `parseAthenaCollectResponse`). With multiple past-due items it loops per item (`shouldUseAthenaMultiPgLoop`, `pushAthenaCollectPaymentLoop`). The hosted page supports retrying **only the failed past-due ids** (`multi_pg_retry_mode=failed_only|full` in `payment/app/ajax/default/checkoutpayment.php`).
- Gateway errors go through `PaymentErrorResolver::resolve($gateway, …)`. An auth failure returns "Authentication with payment gateway failed. Please check credentials."
- Practice gateway selection and the CC-on-file gateway come from practice settings (dashboard session `practice_show_cc_on_file_gateway`; widget `ccGateway`).

### 5.3 Flows

| Flow | Entry | Sequence | Tables touched |
|---|---|---|---|
| **Copay at intake / widget** | registration intake payment page or widget `addpayment` → hosted form (`paymentform.js`) | `checkAppointmentStatus` (blocks payment if the appointment is cancelled) → `paymentSummary` → PCI `paymentProcess` → non-PCI `storePayment` | `yosi_emr.practice_payment`, `practice_payment_mapping`, `practice_payment_user`, `practice_payment_billingaddress`, `practice_payment_pastdue`; `yosi_ondemand_forms.invite` |
| **Past due (balance)** | SMS/email pay link → `payment/app` `paymentForm`; dashboard `adhoc_payment`/`claim_payment_submit`; On-Demand past due | same as above, with `payids` = past-due ids; athenacollector loops per id | `practice_payment_pastdue` (`ppp_payment_status`, `ppp_payment_completed`, `ppp_balance_amount`, `ppp_total_amount`, `practice_payment_pastdue_delete_flag`, `payment_category`, `yosi_appointment_id`) |
| **athena patient card payment** | `payment/app/ajax/default/athenacardpayment.php` | `checkAppointmentStatus` → PCI `athenaCCPayment` → `storeAthenaPayment` | `yosi_app.patient_athena_cc_payment` |
| **Card on file / payment plan (contract)** | `cconfile` page, `authorizedPayment.php`, widget `cardOnFileAuthorization`/`contract-receipt`, dashboard `card_onfile`/`payment_cconfile` | PCI `AuthorizedCCDetails` or `processCConfile` → `practicePaymentUser`; `storePaymentToken` | `yosi_emr.practice_payment_cc_agreement` (agreement, plan, PDF), `yosi_selfschedule.card_on_file_authorization` |
| **Card authorize (hold) in scheduling** | widget `INI_AUTHORIZE_AJAX_BASE` (`cardAuthorizeProcess`) | authorize, then capture on booking (`paymentStatus` → `bookAppointmentAfterPayment`) | `yosi_selfschedule.schedule_payment` |
| **Pay later / contact billing** | "Patient will contact billing" option → `payment/app/ajax/default/contact_billing_payment_option.php` | non-PCI `paymentUpdate` sets `contact_billing_payment='Y'` on the selected ids | `practice_payment_pastdue.contact_billing_payment` → dashboard shows the `contact_billing_payment.svg` icon |
| **Terminal (card present)** | dashboard `terminal_payment`, `authorize_payment` | `connectTerminal` → `paymentProcess` → `storePaymentSignature`/`storePayment` → `paymentUpdate` | as copay |
| **Refund / deposits / reporting** | dashboard Payment Summary / Bank Deposits | read only (`paymentActivity`, `bankDeposits`, `depositDetails`) | `practice_payment_refund`, `practice_payment_mapping` (batch ids) |
| **Receipts / reminders** | `paymentMail`, dashboard `payment_remider`, cron reminders | email/SMS | `practice_payment_reminder_log`, `yosi_tracking.emr_payment_reminder_tracking` |

- `payment_category` on `practice_payment_pastdue` / payment views (inferred from code; e.g. `api_ycc/dashboard/module/Payment/src/v1/Model/PaymentTable.php` ~L1370-1447 has the comment "2 is past"): **1 = copay** (appointment-bound, filtered by copay type), **2 = past due** (patient-level, not tied to an appointment), **3 = ad-hoc** (appointment-bound), **4 = Orbit** estimate (only when Orbit is enabled). Confirm the labels against `yosi_emr` data before using them in asserts.
- Webhooks: no inbound payment-gateway webhook handler was found in `payment/`. Payments are synchronous request/response. The only inbound webhook in scope is Bandwidth SMS (`app_ycc/dashboard/bandwidth_inbound.php`). Outbound scheduling webhooks are covered in §3.5.
- Reference: `PHP85_Payment_Impact_Regression_Report.xlsx` in the repo root (PHP 8.5 upgrade impact on payments).

---

## 6. DB tables (schema.table → purpose → key columns/flags)

Conventions: soft delete is `delete_flag='N'` (or `<table>_delete_flag`) almost everywhere, and Y/N flags are ENUM strings. Test environments may use suffixed schema names. Query **read-only** (SELECT).

### 6.1 Core appointment / invite / patient (yosi_emr)

| Table | Purpose | Key columns / flags (as used in code) |
|---|---|---|
| `yosi_emr.emr_appointment` | One row per EMR/Yosi appointment (from EMR sync, single invite, or self-schedule) | `id` (= yosi appointment id), `practice_id`, `patient_ref_id` → emr_patient.id, `emr_appointment_id`, `appointment_status` (Athena codes like `f`; Yosi Confirmed/Cancelled…), appointment date/time, provider/appt-type ids, `delete_flag` |
| `yosi_emr.emr_invite` | Intake invite per appointment, and the source of the dashboard intake icon | `id` (invite_id), `appointment_ref_id`, `workflow_id`, `invite_type`, **`yosi_checkin_id`/`yosi_checkin_flag`** (set → "Complete"), **`yosi_paper_work_flag`** ('Y' → "In progress"), **`is_walkin`**, `invite_email_sent`, `invite_sms_sent`, `invite_sms_phone_type`, `eligible_check_flag`, `dashboard_status`, `appointment_status`, `invite_email_link` (intake link), `invite_practice_time`, `invite_cron_time`, `delete_flag` |
| `yosi_emr.emr_patient` | Patient demographics per practice | `id`, `practice_id`, `first_name`, `last_name`, `full_name`, `email`, `phone`, `dob`, `gender`, `custom_email`, `portal_user_email`, `guarantor_email`, `patient_id_external` (EMR patient id) |
| `yosi_emr.emr_patient_additional_fields` | Extra patient fields and placeholders (custom fields pushed to the EMR) | patient ref, field/value |
| `yosi_emr.practice` | Department/location-level practice row (the dashboard "location") | `practice_id`, `emr_department_id`, `emr_department_name`, `invite_eligible_check`, `messaging_from_number`, `cerner_server_type`, **`enable_copylink_dashboard`** (CPT-2568, origin/qa), `delete_flag` |
| `yosi_emr.practice_staff` / `staff_multi_practice` / `practice_staff_old_pwd` | Dashboard staff, staff↔location mapping, password history | `staff_is_admin`, `super_admin`, `delete_flag` |
| `yosi_emr.emr_reminder` | No-show / reminder records | used by `getMessageSentDetailsNoshow` |
| `yosi_emr.self_checkin_status`, `ycc_eligibility_status`, `eligible_results(_invite|_invite_logs)` | Self check-in state and eligibility results shown on the dashboard | |
| `yosi_emr.dashboard_appointment_notes` | Staff notes per appointment | |
| `yosi_emr.blocklist_patients` | Patients who must not be messaged | checked by On-Demand send/resend |
| `yosi_emr.post_visit_survey_invites` + `practice_post_visit_survey_config`, `post_visit_survey_*` | PVS sending and config | |
| `yosi_emr.patient_queue(_actions_logs|_appointment_types)` | Queue tab | |
| `yosi_emr.practice_notifications`, `practice_email_notifications` | Bell notifications and staff email notifications | |
| `yosi_emr.athena_tokens`, `advancedmd_client_secrets`, `azure_sso_credentials` | Integration credentials/tokens. **Never SELECT the secret columns into reports** | |

### 6.2 Payments (yosi_emr unless noted)

| Table | Purpose | Key columns / flags |
|---|---|---|
| `practice_payment_pastdue` | Every payable item: copay, past due, ad hoc, Orbit | `practice_payment_pastdue_id`, `practice_id`, `yosi_appointment_id`, `payment_category` (1 copay / 2 past due / 3 ad hoc / 4 Orbit, inferred), `service_type`, `ppp_total_amount`, `ppp_balance_amount`, `adhoc_amount`, `ppp_payment_status` ('0' = unpaid), `ppp_payment_completed` ('0'/'1'), `contact_billing_payment` (Y = pay later / contact billing), `practice_payment_pastdue_delete_flag` |
| `practice_payment` | Payment transaction header | amount, gateway, status, timestamps |
| `practice_payment_mapping` | Payment ↔ pastdue items ↔ batch (athena/yosi/epayment batch ids) | |
| `practice_payment_user` | Payer / patient link for the payment | |
| `practice_payment_billingaddress` | Billing address captured | |
| `practice_payment_refund` | Refunds | |
| `practice_payment_cc_agreement` | Card-on-file agreements / payment plans (contract PDF, cancel state) | |
| `practice_payment_reminder_log` | Payment reminder sends | |
| `adhoc_payment_history` | Ad-hoc payment history | |
| `practice_orbit_copay_service_type` | Orbit copay service mapping | |
| `yosi_app.patient_athena_cc_payment` | athena CC payments recorded by Yosi | |
| `yosi_app.athena_copay_type` | Copay type lookup | |
| `yosi_selfschedule.schedule_payment` | Payment per self-scheduling session (paid flag for CTS-1249) | |
| `yosi_selfschedule.card_on_file_authorization` | Widget card-on-file authorization | |
| `yosi_tracking.emr_payment_reminder_tracking`, `pci_server_log`, `registration_tracking` | Payment logs | |

### 6.3 Intake data (yosi_app)

| Table | Purpose |
|---|---|
| `patient_checkin` | Completed check-in (its id = `emr_invite.yosi_checkin_id`) |
| `patient_detail`, `patient_insurance`, `patient_metadata` | Patient-entered demographics, insurance, metadata |
| `patient_invite_page_mapping`, `patient_invite_processed_pages` | Required pages per invite vs pages completed. Drives the popover form list and "in progress" |
| `patient_custom_page_answer`, `patient_vaccine_questionnaire`, `patient_covid_pdf` | Custom answers, COVID data |
| `rescheduled_appointment_invites` | Reschedule invite tracking (api_cron + scheduling) |
| `zipcode_city_state` | Zip lookup |

### 6.4 Configuration (yosi_cms, yosi_customer_config, yosi_practice)

| Table | Purpose |
|---|---|
| `yosi_cms.master_practice_setting` + `practice_setting` | Key/value practice settings (most dashboard flags come from here via getPractices) |
| `yosi_cms.practice_features` | Feature toggles per practice |
| `yosi_cms.practice_page`, `master_page_category`, `page_question`, `page_workflow_appttype_provider` | Intake pages, and which pages apply to which appt type/provider |
| `yosi_cms.pms_practice_workflow(_messaging|_appointment_type|_providers_list|_landing_page_setting)`, `pms_practice_messaging_template`, `pms_default_messaging_template` | Messaging workflows and templates (Send email/text template list) |
| `yosi_cms.master_appointment_type`, `master_provider` | Appointment types and providers (EMR-synced) |
| `yosi_cms.practice_appointment_type_cancel_settings` | Cancel rules per appt type |
| `yosi_cms.practice_email_settings` | Sender/email settings |
| `yosi_cms.selfschedule_question` | Legacy scheduling questions/messages |
| `yosi_customer_config.*` | Settings-portal config: registration, messages, schedule, users, addons, email templates |
| `yosi_practice.practice` | Master practice (`practice_id`, timezone, …) |
| `yosi_practice.practice_tabs`, `practice_tab_mapping`, `practice_tab_question_answers`, `ptactice_tab_questions` (sic) | Dashboard PDF custom tabs |
| `yosi_practice.practice_ipad_yosicode` | iPad kiosk code |

### 6.5 Scheduling (yosi_selfschedule) — see §3.6
`widget_link` (`scheduler_app_key`, `scheduler_workflow_id`), `scheduler_workflows`, `patient_schedule` (`schedule_id`, `practice_id`, links to `emr_appointment`), `schedule_payment`, `practice_setting`/`master_practice_setting`, `practice_question`, `question_option*`, `configured_restrictions`, `payment_workflow*`, `athena_appointment_freeze`, `athena_freeze_unfreeze_log` (`freeze_unfreeze_success_flag`), `privacy_consent(_details)`, `appointment_type_override_settings`, `non_provider_telehealth(_groups)`, `emr_hold_reasons`.

### 6.6 On-Demand (yosi_ondemand_forms)
`invite` (`emr_invite_id`, `invite_status` ∈ Not Completed/Started/Completed; the latest row per emr_invite_id wins), `practice_ondemand_messaging_settings`, `practice_page`.

### 6.7 Tracking / logs (yosi_tracking)

| Table | What it proves |
|---|---|
| `invite_tracking` | Invite/reminder events per invite (popover "last sent"; message history) |
| `email_tracking` | Email sends |
| `bandwidth_apicall_logs`, `bandwidth_sms_tracking` | SMS API calls and delivery |
| `dashboard_tracking`, `reporting_tracking` | Dashboard API audit |
| `selfscheduling_log`, `selfscheduling_tracking` | Widget booking events (CTS-1249 `logBookingEvent`) |
| `postvisit_tracking` | PVS config/sends |
| `pci_server_log`, `registration_tracking` | Payment tier |

### 6.8 ycc_dashboard
`users` (`user_code` ↔ staff id, `email`, `delete_flag`; Okta/SSO users), `user_mapped_location` (`user_code`, `yosi_location_code`, `staff_is_admin`), `modules`, `role_permissions`.

---

## 7. QA recipes and risky areas

### 7.1 General technique
- **Confirm the environment first.** A `qaportal` host resolves to dashboard API `qadashboardapi`, reminders to `qacronapi`, PCI to `qasecure`, registration to `qaapi`. A `qadashboard` host resolves to `qadashboardapi1` instead. In the browser Network tab every dashboard call shows up as `/ajax/<name>` (POST, `X-Requested-With`); the backend call happens server-side, so use the maps in §2 to find the API action and tables.
- **Payloads are encrypted** (sodium/MCrypt) between the front ends and the APIs, so plain curl replays don't work. Drive the UI (Playwright), then verify in the DB (read-only).
- **Feature flags:** before filing "missing button/tab", read the practice's settings (`yosi_cms.practice_setting` joined to `master_practice_setting`, and `practice_features`) or check the dashboard session flags listed in §2.1.
- **Branch drift:** compare local against `origin/qa` (`git -C <repo> diff HEAD origin/qa --stat -- . ':!*/vendor/*'`). api_schedule, app_ycc and api_ycc were 10-26 commits behind on 2026-12-08.

### 7.2 Recipes

**R1 — Intake icon → Resend → Send email/text (dashboard)**
1. Precondition: the practice has `dashboard_intake_status_popover=Y`, and the appointment has an `emr_invite` with no `yosi_checkin_id` (Not started) or `yosi_paper_work_flag='Y'` (In progress).
2. Today Patients → click the intake icon. Expect the popover to show the status pill, last sent, form count/list (`ajax/intake_status`). For a walk-in (`is_walkin='Y'`), Resend must be hidden.
3. Resend → the Message history modal opens (`ajax/message_history`) → Send email (or Send text) → template modal (`ajax/getEmailSmsTemplates`). Check that the template list matches the practice workflow templates (`yosi_cms.pms_practice_workflow_messaging` / `pms_practice_messaging_template`). Check the language radio for multi-language practices.
4. Negative cases: 9-digit phone → "Mobile number must be exactly 10 digits"; phone starting 0/1 → "Please enter a valid mobile number"; bad email; no template selected; no language selected.
5. Send with the default recipient, then send again with an edited recipient (edited → `patientemail`/`mobilenumber` are sent; the default value is not).
6. Verify: success modal "Reminder has been sent successfully". A new row appears in `yosi_tracking.invite_tracking` for the invite id, plus `email_tracking` (email) or `bandwidth_apicall_logs` (SMS). Reopen message history and the new entry is listed. The popover "last sent" updates.
7. Edge cases: appointment type with no reminder config → "The appointment type is not configured to receive a reminder". Completed intake → no Resend. Patient on `blocklist_patients` (On-Demand path).

**R2 — Copy intake link (CPT-2568, origin/qa)**
- Practice switch off (`yosi_emr.practice.enable_copylink_dashboard='N'` or column missing) → no Link column.
- Switch on → states to check: copy (clipboard holds `invite_email_link`/`registration_link`), "Link expired on <date>" for a past appointment, "—" when there is no invite, blank or now auto-generated when the invite has no link yet.
- Check the same row after a websocket push (`YosiIntakeLink.cellHtml`) and after a date change and a search.

**R3 — Patient search**
- Search by name and by patient id: results ignore the selected date (`patient_name`/`patient_id` mode). Clearing the search goes back to `QP_appointment_date`.
- Special characters / XSS strings: names are escaped through `e()` (CPT-2529). The GET query string is rejected with 403 if it contains tags.

**R4 — Row status (Confirm / Reschedule / Cancel)**
- Cancel a self-scheduled Yosi-native appointment → `emr_invite.appointment_status='Cancelled'`, and the slot is freed (`practice_scheduling_booked_appointments`).
- Check that cancel rules from `practice_appointment_type_cancel_settings` are honored.
- Cerner practice (EMR 7) → generic success text.

**R5 — Single invite → intake → dashboard**
- Invite Patients → Single Invitation (use a new phone/email) → new rows in `emr_patient`/`emr_appointment`/`emr_invite` for the location.
- The invite message goes out (`invite_tracking`). The patient completes intake → `yosi_checkin_id` is set → the icon turns Complete and the PDF is available (`regenerate_pdfcheck`).
- To check the EMR push, follow the EMR push skill (api_cron / api_application pushemr) for the practice's EMR.

**R6 — Self-scheduling widget booking (Athena, emr_id 1)**
1. Open `https://qaschedule.yosicare.com/?c=<scheduler_app_key>`. Get the key from `yosi_selfschedule.widget_link.scheduler_app_key` for the practice.
2. Location → appt type → provider → slot (`openSlots`) → qualifier questions → patient form → OTP (if enabled) → consent → payment (if a payment workflow is set) → book.
3. Verify:
   - `yosi_selfschedule.patient_schedule` row for the session `schedule_id`
   - `yosi_emr.emr_appointment` with the Athena `emr_appointment_id` and `appointment_status`
   - an `emr_invite` created
   - `schedule_payment` (if paid) and `athena_freeze_unfreeze_log` (payment path)
   - `yosi_tracking.selfscheduling_log` booking events
   - in Athena: appointment booked in the right department/provider, with notes and custom fields (use the athena-testdata skill / sandbox)
4. CTS-1249 checks (origin/qa): after booking, go back or refresh and try to book a second slot in the same session → it must be blocked, and `bookingStatus` reports the existing appointment and `paid` Y/N. Payment declined → the slot is released (unfreeze) and no `emr_appointment` row is created. Abandon mid-payment → `stuckBookings` sweep. Simulated DB error must never return `state=none`.
5. Restrictions: a patient restriction rule (`configured_restrictions`) and a practice closure date (CPT-2441) should block booking.
6. Reschedule link → `appointmentReSchedule`/Athena `/reschedule/` → old appointment cancelled, new one booked, and `rescheduled_appointment_invites` written.
7. Prefill link (`?d=`) from the Open API: valid → fields prefilled; expired → `link-expired.php`, plus webhook S5 if `yosi_webhook_outbound_enable` is on.

**R7 — Payments**
- Copay at intake/widget with a gateway **test card** (the practice must be on a sandbox gateway; check the practice's gateway setting, not the credentials) → `practice_payment` + `practice_payment_mapping` + `practice_payment_pastdue.ppp_payment_completed='1'`, balance reduced. The dashboard Payment Summary shows it.
- Past due with several items on athenacollector → force one failure → the retry screen offers "failed only"; confirm that only failed ids are retried and there are no duplicate charges.
- Contact billing / pay later → `contact_billing_payment='Y'` on the selected ids, and the dashboard shows the contact-billing icon. Nothing is charged.
- Card on file agreement → `practice_payment_cc_agreement` row and PDF (`getCCAgreementPdfUrl`). Cancel from Payment → Card Agreement → cancel state set and the gateway profile is cancelled.
- Cancelled appointment → hosted payment must refuse (`checkAppointmentStatus`).
- Terminal flows need a physical/virtual Bolt terminal, so mark them blocked if none is available.

**R8 — Users tab**
- Add staff (duplicate email/phone are rejected by `verifyEmail`/`verifyMobile`) → `yosi_emr.practice_staff` + `staff_multi_practice` (or `ycc_dashboard.users` + `user_mapped_location` for YCC/SSO). Edit and delete (soft delete `delete_flag='Y'`).
- Server-side name validation (CPT-2529): `<script>`, digits, or overlong names are rejected even if the browser allows them.
- Non-super-admin and Azure SSO users must not see Users.

**R9 — On-Demand**
- Send form → `yosi_ondemand_forms.invite` row; the Today Patients On-Demand icon moves Not started → Started → Completed. Resend → new log in `messaging_log`.
- Blocklisted patient → no send.
- Past-due on On-Demand → payment items with `payment_category` 1/2/3 shown correctly.

**R10 — Reports**
- Run Patient Engagement / metrics for a date range → counts match SQL on `emr_invite` + `invite_tracking`. CSV export (`exportCSVMetrics`) column set; large ranges may time out.

### 7.3 Risky areas / known traps
1. **Duplicated rendering**: dashboard rows are built in PHP (`ajax/patients.php`) and again in JS for websocket updates (`dashboard_v2.js`, `dashboard.js` `YosiIntakeLink`). New columns or icons often break on live-updated rows only.
2. **Env-specific routing**: the same `$api_url_base` key points to a Zend module in qa but to an AWS Lambda URL in test1/test2/preprod/prod (`configuration_app/front-end-config/dashboard/config.php`). A fix verified on qa may not hit the same code in preprod.
3. **Reminder send lives in api_cron** (`patientinvite/v1/processInvite`, instant mode), not in api_ycc. Template, language and recipient-override bugs are usually there.
4. **Intake state derivation** is duplicated in three places: the `appointments()` fields, the `getIntakeStatus` popover (comment "Mirrors the row icon exactly"), and JS. A mismatch shows the icon and pill in different states.
5. **CTS-1249 double booking**: session duplicate guard, paid-hold sweep, and the `bookingStatus` "failed lookup ≠ none" rule. The change was reverted once (13 Oct) and restored, so it's high regression risk. It also extends to non-Athena EMRs.
6. **Athena freeze/unfreeze**: payment workflows freeze slots in Athena. Failures leave frozen slots (`freeze_unfreeze_success_flag='N'`) that block other patients until `stuckBookings`/`openslotUnfreeze` releases them.
7. **Multi-item athenacollector payments**: partial success across past-due items; check retry modes and that `ppp_payment_completed` is set per item.
8. **`shell_exec` curl in `inviteStatusUpdate`**: fire-and-forget, so downstream status sync failures are silent. Verify the downstream effect, not just the UI toast.
9. **config-portal env detection** has no `qa` branch, so qasettings may talk to an unexpected API. Confirm in Network.
10. **Soft deletes everywhere**: always filter `delete_flag='N'` in verification SQL. Deleted staff can still exist in `ycc_dashboard.users` (`delete_flag='Y'`), and Okta login treats that as deactivated.
11. **Walk-ins** (`is_walkin='Y'`) have no reminders: Resend is hidden, and the history link is hidden.
12. **Cerner (EMR 7)**: different icon set (`_cerner`), Upload menu, fixed status messages. Test separately.
13. **Bank Deposits** are hidden for EMR 15 (MicroMD) even when enabled.
14. **Timezones**: the dashboard date uses `_PRACTICE_TIMEZONE`; appointments with a patient-specific timezone suppress the timezone text in reminders (api_cron). The intake link "expired" is based on the appointment date.
15. **PHP version upgrades** (PHP 8.5 regression report in the repo root): watch payment, encryption (`MCrypt`/sodium) and `mb_*` changes.
16. **Secrets hygiene**: config files under `configuration_app/` and `payment-config` hold or reference credentials. Never paste them into tickets or reports. When writing verification queries, select only the columns you need from token tables (`athena_tokens`, `advancedmd_client_secrets`).

### 7.4 Quick file index (most-used)
- Dashboard list: `app_ycc/dashboard/ajax/patients.php`, `themes/default/assets/js/dashboard_v2.js`, `dashboard.js`, `api_ycc/dashboard/module/Practice/src/v1/Model/Practicetable.php` (`appointments`, `getIntakeStatus`, `getPracticeEmailSmsTemplates`, `singleInvite`).
- Reminder send: `app_ycc/dashboard/ajax/sendEmailSmsTemplate.php` → `api_cron/module/Patientinvite/src/v1/Model/PatientTable.php::processInvite`.
- Status change: `api_ycc/dashboard/module/Patient/src/v1/Model/PatientTable.php::inviteStatusUpdate`.
- Dashboard payments: `api_ycc/dashboard/module/Payment/src/v1/Model/PaymentTable.php`; PCI: `payment/api/module/Payment/src/v1/Model/PaymentTable.php`; non-PCI: `api_application/registration/module/Payment/src/v1/Model/PaymentTable.php`; hosted page: `payment/app/index.php`, `payment/app/ajax/default/*.php`.
- Widget: `app_schedule/schedule-widget/index.php`, `templates/self-schedule/ajax_en/*.php`; API: `api_schedule/scheduling/module/Selfschedule/src/v2/{Controller/IndexController.php, Model/ScheduleTable.php, ScheduleCommonTable.php, AthenaTable.php, EmrConnectionLayer.php}`.
- Config: `configuration_app/front-end-config/{dashboard,self-scheduling,pvs-portal,schedule-admin,schedule-configuration}/config.php` (hosts only; don't copy secret values).
