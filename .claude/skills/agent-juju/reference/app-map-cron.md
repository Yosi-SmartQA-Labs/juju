# api_cron — QA knowledge map (cron / background / EMR integration service)

Source studied: `origin/qa` @ ff5d4ad (2026-12-07, "Merged in qa_feature/CPT-2592") extracted read-only.
Local `qa` branch is at 2bde023 (2026-11-23) and differs from origin/qa in 14 files — notably
`AdvanceMDtoyosi/src/v1/Model/MasterAppointments.php` (large refactor), `AdvanceMDtoyosi/.../MasterMeta.php` (307 lines locally → 155 on origin; still present),
`Application/src/Controller/Plugin/{CommonQuery,TxnNotification,TxnNotificationLogic,AthenaAPIConnection}.php`,
`Application/src/Service/ImmediateReminderSendTime.php` (new on origin), `Athenatoyosi/.../AthenatoyosiUpdateDetailsTable.php`,
`Patientinvite/.../PatientTable.php`, `Urgentiqtoyosi/.../UrgentiqtoyosiTable.php`, `EmrServiceToYosi/.../AppointmentTable.php`.
Always confirm with `git -C api_cron show origin/qa:<path>` before asserting behaviour.

All paths below are relative to `api_cron/` unless absolute.

## 0. Architecture primer

- Zend MVC app; entry `public/index.php` (bootstraps `configuration_app/back-end-config/yosi_library/init_autoloader.php`, then
  `config/application.config.php`). Module list: `config/modules.config.php` (43 modules incl. `Application`).
- Config glob: `configuration_app/back-end-config/yosi-config/cron/{global,local,config}.php` (contains secrets — never copy values).
- DB schema constants are defined in `configuration_app/back-end-config/yosi_library/Database/*.php`:
  | Constant | Schema | Notes |
  |---|---|---|
  | `_EMR_DB_CONFIG` | `yosi_emr` | core: practice, emr_appointment, emr_patient, emr_invite, short_url, bandwidth_*, emr_process_status, athena_*, post_visit_* |
  | `_CMS_DB_CONFIG` | `yosi_cms` | master_* metadata, practice_features, master_emr_metadata, workflow/page config |
  | `_APP_DB_CONFIG` | `yosi_app` | patient-side registration data (patient answers, rescheduled_appointment_invites, patient_custom_page_answer) |
  | `_PRACTICE_DB_CONFIG` / `_DATA_DB_CONFIG` | `yosi_practice` | practice-side data (practice_ipad_yosicode, …) |
  | `_TRACKING_DB_CONFIG` | `yosi_tracking` | open/click tracking, message logs |
  | `_SCHEDULE_DB_CONFIG` | `yosi_selfschedule` | scheduler_workflows, self-schedule slots |
  | `_ONDEMAND_DB_CONFIG` | `yosi_ondemand_forms` | on-demand forms |
  | `_CUSTOMER_CONFIG_DB_CONFIG` | `yosi_customer_config` | data_change_log |
  | `_YCC_DASHBOARD_DB_CONFIG` | `ycc_dashboard` | YCC dashboard |
- Routing: EVERY module registers a catch-all Segment route `/<module>/v1[/:action]` → `v1\Controller\IndexController::<action>Action`.
  Zend maps the URL segment to a method by camel-casing on `-`/`_`/`.` and appending `Action`; PHP method names are case-insensitive, so
  `/patientinvite/v1/processInvite`, `/patientinvite/v1/processinvite` and `/patientinvite/v1/process-invite` all hit `processInviteAction`.
- Controllers are thin: read `getQuery()` (GET) or `getPost()` (POST) into `$log_data['request']`, call `$this->table-><method>($request, $config)`,
  return JSON. Exceptions returned as HTTP 202 (`runtimeexception`) / 203 (`exception`) with stack trace in body — a "200-ish" status
  is NOT success; check the body.
- Shared plugins (business logic used by many modules): `module/Application/src/Controller/Plugin/`
  `CommonQuery.php` (3.6k lines, invite/appointment helpers), `TxnNotification.php`/`TxnNotificationLogic.php`/`TxnNotificationSender.php`
  (transactional notifications), `MultiResourceGroup.php`, `AthenaAPIConnection.php`, `AthenaDepartmentPlugin.php`, `CommonPlugin.php`,
  `RevolutionEHRConnection.php`; service `Application/src/Service/ImmediateReminderSendTime.php` (origin/qa only).
- Who calls these routes: external cron scheduler (crontab/AWS EventBridge; not in repo) hitting HTTP endpoints, plus other services
  (app_application / ycc portals) calling e.g. `singleInvite`, `athenatoyosi/v1/patientmetadata/*`, urgentiqtoyosi actions.

### 0.1 emr_id map (literals observed in code; confirm against `yosi_cms.master_emr`)
| emr_id | EMR | Modules |
|---|---|---|
| 1 | athenahealth | Athena, Athenatoyosi, Athenametatoyosi, Athenaselfschedule, Walkin, Emrpushreconcile(athenaIntake), EmrServiceToYosi |
| 2 | MDoffice (HL7 SIU) | Mdoffice, Mdofficeyosi (Emdyosi also references 2) |
| 3 | Allscripts (Unity) | Allscriptyosi, Allscriptmetatoyosi |
| 5 | eMD (HL7 files) | Emdyosi |
| 7 | Cerner (HL7 SIU/ADT + FHIR) | Cernerhl7yosi, Cerneryosi |
| 9 | RevolutionEHR | Revehryosi, Revehrschedule, Revehrmetatoyosi |
| 11 | SmartLink | Smartlinkyosi |
| 13 | Elation | Elation (webhooks), Elationtoyosi, Elationmetatoyosi, Elationselfschedule, Outlook (writes Elation) |
| 14 | Epic (FHIR) | Epic |
| 15 | MicroMD | Micromdtoyosi, Micromdmetatoyosi, Ahntoyosi (AHN feed), Marathon, Walkin (freeze) |
| 17 | AdvancedMD | AdvanceMDtoyosi, EmrServiceToYosi |
| 19 | UrgentIQ | Urgentiqtoyosi, Emrpushreconcile(urgentiqIntake) |
| 21 / 22 | Tebra / Eclipse | EmrServiceToYosi only (`CommonLibrary\EmrServiceLayer`, `ServiceLayerConstant.php` EMR_MAP) |
| 100 | CSV upload | Csv, Csvyosi |

---

## 1. Route table

Legend: **Msg** = can lead to real patient SMS/email (**D** = directly in this request, **I** = indirectly via chained curl / invite creation,
**S** = staff/internal email only, — = none). **EMR-W** = writes to the external EMR. Params = keys the model actually reads (`$data['…']`).
Unless noted, GET and POST both accepted; a POST body replaces the query string entirely. "enc" = CryptographyPlugin-encrypted value.

### 1.1 Invite / messaging core (`Patientinvite`, `Bandwidth`, `Tracking`, `PostVisit`, `Calendar`)

| Route | Params | Reads / writes | Msg |
|---|---|---|---|
| `/patientinvite/v1/processInvite` | **guard `environment=live`** (else no-op). `reminder=instant` auto-sets live (controller); any `reminder` value = instant mode in model. `invite_id`, `cron_date`, `cron_time` (override practice clock), `batch_order`, `payment`, `patientemail`/`mobilenumber` (recipient override), `email_flag`, `sms_flag`, `template_id`, `instant_language`, `wait_time_template_id`. **No practice_id filter** | R emr_invite+emr_appointment+emr_patient+practice, yosi_cms.pms_practice_workflow_messaging, templates, mra_*; W yosi_tracking.invite_tracking, email_tracking, emr_invite (sent fields, next step), emr_patient.policy_notice_date | **D** (Mandrill + Bandwidth) |
| `/patientinvite/v1/processInviteTestRun` | same guard + `practice_id` | dry run (sends + DB updates commented out) but still creates `short_url` rows, may call carrier lookup; prints debug | — |
| `/patientinvite/v1/singleInvite` | patient_id, first_name, last_name, dob, gender, email, phone, appointment_date_time, pm_nature_of_visit(_id), pm_provider_id, provider_firstname/lastname, practice_id, emr_id, source, address1/2, city, state, zip. **No guard** | W emr_patient, emr_appointment (`appointment_status=pending`, `source=singleinvite`), tracking copies → `CommonQuery::processAppointments` → emr_invite; optional calendar curl | **I** (immediate MSG_1 shells processInvite live) |
| `/patientinvite/v1/updatephonetype` | `patient_ref_id` or (`practice_id`,`phone`,`InviteId`) | Bandwidth carrier lookup (external call); W emr_invite.invite_sms_phone_type (all invites of the patient) | — |
| `/patientinvite/v1/practiceReminder` | `invite_id` optional — **without it iterates every emr_invite** | R practice_features, staff_multi_practice, bulk_invite_alert | **S** (staff email) |
| `/patientinvite/v1/recalibrateAppointments` | `appt_ref_id`/`appointment_ref_id` → recalibrateInvite; `source=lambda`+`practice_id`+`appointment_id`(csv) → shells `/athena/v1/processchanged` live; else `practice_id`,`workflow_id`,`appointment_id` | W emr_appointment.workflow, emr_invite (workflow_id, workflow_msg_key, cron date/time, template_id, invite_type/status). No-op if `allow_all_appointments='Y'` | I |
| `/patientinvite/v1/fixNullWorkflow` | none | ≤3000 appts next 30 days, emr_id in (1,13,15,19,7), workflow NULL/0 → W emr_appointment.workflow | — |
| `/patientinvite/v1/createPendingInvite` | none | appts next 30d with no invite (workflow≠0, not cancelled, practice active, `pw_status='Y'`) → shells recalibrateappointments per practice+workflow | I |
| `/patientinvite/v1/rescheduledInvite` | none (sweeps all practices) | R/W yosi_app.rescheduled_appointment_invites (`email_sms_send_status`), emr_invite swap, invite_tracking, email_tracking, bandwidth_apicall_logs, yosi_app.patient_invite_page_mapping, practice_payment_pastdue, on-demand invite | **D** |
| `/patientinvite/v1/resolveMraCancelRescheduleWindows` | none | yosi_emr.mra_cycle sweeps (`MultiResourceGroup::resolveMraCycles`), Mongo mra_communication_log | **D** |
| `/patientinvite/v1/sendTxnNotifications` | `dry_run=1` = decide only (returns `would_send`) | yosi_emr.txn_notification_*, yosi_cms.txn_notification_rule_sets/templates | **D** unless dry_run |
| `/patientinvite/v1/processQuickCheckin` | enc `params` {practice_id, invite_id(enc)} | shells processInvite live reminder with `quick_checkin_reminder_template` | I |
| `/patientinvite/v1/cancelledInvites` | none | yosi_emr.emr_invite_cancellation_rules → emr_invite.invite_status=1 (`invite_only`) or also appointment_status='Cancelled'; then fixNullWorkflow logic | — |
| `/patientinvite/v1/resolveImmediateMessageCronDate` | guard `environment=live` | backfills NULL/0000 invite_cron_date/time on stuck MSG_1 | — |
| `/patientinvite/v1/generatePdf` | practice_id, s, e | legacy 2021 one-off; curls registration generatePdf on a **hard-coded production base URL** | — (prod hit — never run) |
| `/bandwidth/v1/Bandwidthsmscallback` | Bandwidth webhook JSON array (`type`, `time`, `description`, `message.{id,from,to[0],text,applicationId,direction,segmentCount,media}`) | delivered/failed → yosi_emr.dashboard_communication + emr_invite.invite_sms_status (+`invite_sms_sent='N'` on fail) + invite_tracking; inbound → dashboard_communication; STOP/UNSTOP → blocklist_patients + dashboard_communication_settings.chat_block_flag | — |
| `/bandwidth/v2/Bandwidthsmscallback` | same | `dashboard_communication_en`, `_status`, `_conversations`, `_translated_messages`; STOP/UNSTOP keyed (phone, from_number, practice); pushes SMS preference to Athena via pushemr | **D** auto-replies (10DLC STOP/HELP, OOO, inbound controls) + EMR-W |
| `/tracking/v1/open` | `invite_id` (enc), practice_id, key, source, r | yosi_tracking.invite_open_click_tracking (open_count+1), invite_open_tracking_log; 1x1 GIF | — |
| `/tracking/v1/click` (GET) | `invite_id` (plain int), `source` (mand.), key | click_count+1, email_click/sms_click='Y' (30 s throttle); invite_click_tracking | — |
| `/postvisit/v1/sendInvite` | appointment_date, practice_id, `environment` (**default sandbox**), force_process=on | legacy PostVisitTable | D only if live |
| `/postvisit/v1/sendInviteNew` | appointment_date, practice_id, environment (default sandbox), platform, patient_invite_id (enc; manual, bypasses windows), force_process=on | post_visit_survey_invites, post_visit_survey_invites_sent, short_url | D only if live |
| `/postvisit/v1/updateVisitCount` | survey_invite_id, social_media_type, url_reviewed | post_visit_survey_invites social click | — |
| `/calendar/v1/eventCreate` | patient_name, patient_email, appointment_date_time, … (passed whole to vendor `calendar_obj->createevent`, `Calendar/src/v1/Model/CalendarTable.php:49`) | none locally; always returns "Event created" | **D** (calendar email to patient) |

### 1.2 athenahealth (emr 1)

| Route | Params | What it does / tables | Msg / EMR-W |
|---|---|---|---|
| `/athena/v1/bookedAppointments` | practice_id?, allowed_timing | lists eligible practices, async curl `processbooked` each (`Athena/src/v1/Model/AthenaTable.php:88-131`) | I |
| `/athena/v1/changedAppointments` | same | async curl `processchanged` each (:133-175) | I |
| `/athena/v1/processBooked` | practice_id, order (→ yosi_emr.athena_cron_practices.order_id), allowed_timing | window calc → `AthenatoyosiTable::getBookedAppointments` in-process (:265) → `CommonQuery::processAppointments` (:337) | **D/I** |
| `/athena/v1/processChanged` | practice_id, order, allowed_timing (default 7AM), `source` (set ⇒ skip athena call, only invite processing) | `getChangedAppointments` (:473) → processAppointments; also picks future `f` appts with workflow but no invite (:496-510) | **D/I** |
| `/athena/v1/walkinProcessBooked` | allowed_timing | practices emr 1, active, `revehr_cron_flag='Y'` (:575); today only; no processAppointments | I |
| `/athena/v1/getPatientAppointments` | HTTPS + Basic auth (yosi_emr.emr_credintial); patient_id, appointment_id | external status API; returns registration status/link | — |
| `/athenatoyosi/v1/changedAppointments` (POST) | practice_id, practice_emr_practice_id, practice_department_id, practice_form_id, practice_date_time (mand.); workflow, match_filter, future_appt, practice_timezone, transferIntakeToReScheduledAppt | GET /appointments/changed (+portalaccess, customfields, providers, telehealth room, collectpayment) → emr_patient, emr_patient_additional_fields, emr_appointment, emr_invite, yosi_app.patient_checkin.encounter_id, athena_appointment_slots, rescheduled_appointment_invites | I (recalibrate, calendar, encounter push to pushemr) |
| `/athenatoyosi/v1/bookedAppointments` (POST) | above + practice_start_date, practice_end_date | GET /appointments/booked (**first page only**), privacyinformationverified, insurances; + yosi_tracking.emr_booked_appointment_tracking | I |
| `/athenatoyosi/v1/athenaappointmentconfirmation` | practice_id, appointment_id, status (`x` cancel, `z` unfreeze+delete, else confirmation id), patient_id (x/z), patient_cancel_flag, invite_id(enc), appointmentcancelreasonid, cancellationreason | **EMR-W** PUT cancel / freeze / confirmationstatus; yosi_tracking.cancel_appointment_tracking; `z` → emr_appointment.delete_flag='Y', appointment_id='0', emr_invite.delete_flag='Y' | **D** cancel SMS+email if patient_cancel_flag=Y (skipped when TXN `canceled` rule on) |
| `/athenatoyosi/v1/getPatientAppointment` | practice ids, appointment_id, patient_id | GET /appointments/{id} → emr_patient/emr_appointment (`source=getpatappts`) + metadata curls | I |
| `/athenatoyosi/v1/updateCopayDetails` (POST enc) | practice_id, emr_practice_id, appointment_id, patient_id | emr_appointment copay fields, yosi_tracking.emr_payment_tracking | — |
| `/athenatoyosi/v1/getPatientInsurance` | enc params {practice_id, InviteId, patient_id, selfpay, insurance, insurance_list} | GET insurances; then **fires processInvite payment=Y/N**; always returns 203 | **I** |
| `/athenatoyosi/v1/updateSocket` | practice_id, yosi_appointment_id, practice_date, status | dashboard websocket Lambda; always 203 | — |
| `/athenatoyosi/v1/paymentUpdate` | practice_id, patient_id, yosi_patient_id, service_type (copay/pastdue), claim/copay fields | yosi_emr.practice_payment_pastdue upsert/soft-delete, practice_payment_user, athena_department (no-op: $config not passed) | — |
| `/athenatoyosi/v1/checkPredefinedAmount` | practice_id, practice_emr_practice_id, patient_id, appointment_id, yosi_patient_id | inserts practice_payment_pastdue category 3 when `enable_collect_predefined_amount` + `predefined_appointment_types` match | — |
| `/athenatoyosi/v1/patientmetadata/updateDetails` | practice_id, practice_emr_practice_id, patient_id, practice_department_id, yosi_patient_id, practice_form_id, appointment_id, patient_* | pulls patient, DL/photo, careteam, pharmacy, health-history form, customfields → emr_* history tables, S3 images | — |
| `…/patientmetadata/updatePatientDetails` | same, appointment_id default 0 | + insurances | — |
| `…/patientmetadata/patientInsuranceUpdate` | + rescheduled_appointment_id, appointment_datetime, appointment_type, schedule_id, yosi_appt_id, allow_claim_api | emr_insurance_details (**soft-delete all then re-insert**), pastdue, sync curl updateCopayDetails, checkPredefinedAmount | — |
| `…/patientmetadata/paymentUpdateDetails` | yosi_appointment_id (or schedule_id), allow_claim_api | claims/balances → practice_payment_pastdue, emr_appointment.active_contract | — |
| `…/patientmetadata/patientLambdaInsuranceUpdate` | appointment_id, practice_date_time | insurance for up to 10 future appts with invites | — |
| `…/patientmetadata/patientLambdaClaimsUpdate` | same | claims ±10 days → pastdue (debug SQL echo in response) | — |
| `…/patientmetadata/pcpPharmacyUpdate` | appointment_id | emr_pcp, emr_referring_provider, emr_pharmacy | — |
| `…/patientmetadata/healthHistoryUpdate` | — | health-history tables | — |
| `…/patientmetadata/customfieldsPhotoUpdate` | appointment_id | images + emr_patient_custom_field | — |
| `…/patientmetadata/patientCustomFieldsUpdate` (POST enc) | custom_field, action_type (`patient_custom_field`/`appointment_custom_field`), emr_practice_id | **EMR-W** PUT customfields (response not checked → always 200) | — |
| `/athenatoyosi/v1/patientchanged/changedPatientDetails` | none | practices `patient_changed_cron='Y'`; GET /patients/changed (+insurances if `insurance_update_cron='Y'`); updates existing emr_patient only | S (token-failure alert) |
| `/athenametatoyosi/v1/getLanguages` | practice_id | yosi_app.master_language | — |
| `…/getAppointmentType`, `…/getProvider` | practice_id | yosi_cms.master_appointment_type / master_provider (soft-delete `data_source='api'` across sibling locations, then upsert), privia mapping | — |
| `…/searchClinicalProviders` | search_type, search_name, search_zipcode | read-only | — |
| `…/getInsurance`, `getReviewOfSystem`(encounter_id), `getScreeningQuestion`(encounter_id), `getHealthHistoryQuestion`(form_id), `getPdfDocumentType`, `getLocations`, `getPracticeForms`, `getPracticeQuestionnairescreeners`, `getProviderGroupIdFromAthena` | practice_id (+ shown) | read-only athena metadata | — |
| `…/updatePracticeMeta` | practice_id | meta_endpoints, insurance_group/master, yosi_practice.practice.insurance_group_id, yosi_app master_* history, practice.athena_*_contract_max_amount, yosi_cms.practice_setting, master_athena_custom_question | — |
| `…/updatePracticeMetaDetails` | — | async curl to updatePracticeMeta | — |
| `…/getPracticeSubscribeStatus` / `…/updatePracticeSubscribeStatus` | emr_practice_id, status Y/N | GET / **POST or DELETE** change subscriptions for whole tablespace | EMR-W |
| `…/getPracticeContract`, `…/getCustomQuestion` | practice_id | yosi_cms.practice_setting / master_athena_custom_question | — |
| `…/syncAthenaDepartments` | emr_practice_id | yosi_emr.athena_department upsert, missing → active_flag='N' | — |
| `/athenaselfschedule/v1/fetchAthenaSlots` (+`fetchAthenaSlotsOld`) | practice_id, startdate, enddate, provider_id, reason_id (**no params = all practices**, `|| 1==1`) | GET /appointments/open (default +90 days) → yosi_emr.athena_appointment_slots | — |
| `/athenaselfschedule/v1/athenaReasonforVisitUpdate` | practice_id | athena_appointment_visit_reason | — |
| `/athenaselfschedule/v1/getProvider` | practice_id | yosi_cms.master_provider | — |
| `/emrpushreconcile/v1/athenaIntake` | lookback_hours(24,≤168), max_attempts(3), limit(50), grace_minutes(15), dry_run=Y, practice_id, alert=N | yosi_app.patient_checkin ⨝ invite/appt; latest yosi_tracking.emr_push_results → re-curl pushemr `yosiathena/v1/athenaDataPush`; yosi_tracking.cron_tracking | S (ops alert) + EMR-W (re-push) |

### 1.3 AdvancedMD (emr 17), EmrService, generic

| Route | Params | What / tables | Msg / EMR-W |
|---|---|---|---|
| `/advancemdtoyosi/v1/bookedAppointments` | — | **BROKEN**: calls non-existent `MasterAppointments::bookedAppointments()` (`AdvanceMDtoyosi/src/v1/Controller/IndexController.php:36`; fatal → HTTP 500; true on local qa and origin/qa) | — |
| `/advancemdtoyosi/v1/providers` | enc `params` {practice_id, user_id} | yosi_cms.master_provider (delete_flag=Y all, then upsert) | — |
| `/advancemdtoyosi/v1/appointmentTypes` | practice_id, user_id | yosi_cms.master_appointment_type (same pattern) | — |
| `/advancemdtoyosi/v1/blockandholds` | column_id, practice_id, provider_id | yosi_emr.advancedmd_column_blocksandholds | — |
| `/advancemdtoyosi/v1/getReminderAppointments` | startdate, enddate (default today..+30), practice_id, office_key | day-by-day AMD pull → emr_patient/emr_appointment/emr_invite, rescheduled_appointment_invites, MRA; raw JSON + `exit` | **I** (directProcess) |
| `/advancemdtoyosi/v1/getChangedAppointments` | none (all offices) | change feed since yosi_emr.advancedmd_changed_cron.cron_time | **I** |
| `/advancemdtoyosi/v1/patientInsuranceUpdate` | practice_id, patient_id, yosi_patient_id, emr_practice_id (+ unvalidated insurance_group_id, practice_timezone) | emr_insurance_details churn, emr_patient flag, curl athenatoyosi checkPredefinedAmount | — |
| `/advancemdtoyosi/v1/getPcpList` | practice_id | yosi_app.master_pcp | — |
| `/advancemdtoyosi/v1/pharmacySearch`, `/pcpSearch` | practice_id, search_name, search_zipcode | live search | — |
| `/advancemdtoyosi/v1/getInsuranceList` | practice_id | yosi_emr.insurance_master per group (prints + exits) | — |
| `/advancemdtoyosi/v1/updatePatientDemographic` | practice_id, emr_patient_id, emr_patient_tbl_ref_id, emr_appointment_id (+insurance_group_id, practice_timezone_id) | emr_patient demographics/guarantor/emergency, insurance, emr_pcp (pull into Yosi) | — |
| `/advancemdtoyosi/v1/updatePharmacy` | practice_id, patient_id, appointment_id, yosi_patient_id | emr_pharmacy | — |
| `/advancemdtoyosi/v1/updateHealthHistory` | same | emr_allergy, emr_medication, emr_medical_history, emr_vaccinations (+_additional_data) | — |
| `/emrservicetoyosi/v1/bookedAppointments` | emr_id (mand.), practice_id or customer_code, mode (`date_range` default today..+7), start_date, end_date | service-layer fetch → patient/appt upsert → directProcess; sync lock (409 if running); yosi_tracking.emr_appointment_tracking | **I** |
| `/emrservicetoyosi/v1/syncActiveAppointments` | emr_id, practice_id/customer_code, mode, start_date (≤90d) | soft-deletes emr_appointment + emr_invite missing from EMR list (skips only if list fully empty) | — |
| `/emrservicetoyosi/v1/changedPatients` | emr_id, customer_code | emr_patient update/insert | — |
| `/emrservicetoyosi/v1/providers`, `/appointmentTypes` | enc practice_id, emr_id, user_id | yosi_cms master_provider / master_appointment_type (`data_source='api'`) | — |
| `/emrservicetoyosi/v1/departments` | — | **BROKEN** (TypeError: string passed to array param) | — |
| `/emrtoyosi/v1/bookedAppointments` | emr_id, practice_id, allowed_timing | no EMR fetch; today's `appointment_status=0` appts → processAppointments | **I** |
| `/emrtoyosi/v1/changedAppointments` | — | **BROKEN** (model method missing) | — |
| `/emrtoyosi/v1/getWorkflow` | practice_id | read-only workflow matrix (yosi_cms pms_practice_workflow*) | — |
| `/emrtoyosi/v1/getwepapplink` (POST) | patient_* fields, invite_id, yosi ids, **`pid`** (practice_id alone is ignored) | builds self-schedule registration URL; may upsert yosi_app.patient_detail | — |
| `/emrtoyosi/v1/getPracticesByEmr` | emr_id, practice_id, allowed_timing | read-only | — |

### 1.4 UrgentIQ (emr 19)

| Route | Params | What / tables | Msg / EMR-W |
|---|---|---|---|
| `/urgentiqtoyosi/v1/check` | none, **no auth** | PATCH updateAppointmentStatus on a hard-coded appointment of a hard-coded practice | **EMR-W (debug endpoint — never call)** |
| `/urgentiqtoyosi/v1/visitDetail` | UIQ webhook JSON (`eventTypeCode`, `data.{clinicId,appointmentId,visitId,patientId,isPublicAppointment,visitStatusFrom/To}`); bearer stored but not validated before writes | yosi_emr.urgentiq_webhook_requests, emr_patient, emr_appointment, emr_invite, visits, visit_events, tracking | **D/I** (visit.created → invite send; calendar email) |
| `/urgentiqtoyosi/v1/getInsuranceAndPatientPayment` | practice_id, emr_practice_id, emr_patient_id, emr_appointment_id, emr_patient_tbl_ref_id | practice_payment_pastdue, emr_insurance_details, curl checkPredefinedAmount | — |
| `/urgentiqtoyosi/v1/getPatientMeta` → `getPatientMetaSection` (section = demographic/documents/allergy/medication/pastmedical/surgical/family/vaccination/social) | practice_id, practice_emr_practice_id, patient_id, appointment_id, yosi_patient_id | emr_patient(+additional_fields), emr_pcp, emr_pharmacy, history tables | — |
| `/urgentiqtoyosi/v1/insuranceOcr` (enc POST) | practice_id, image_name | S3 download → UIQ OCR; temp file not deleted | — |
| `/urgentiqtoyosi/v1/insuranceEligibility` (enc POST) | practice_id, invite_id(enc), data.patientInfo, data.patientInsurance | copay → curl athenatoyosi updateCopayDetails; deductible → practice_payment_pastdue | — |
| `/urgentiqtoyosi/v1/addPatient`, `addAppointment`, `addVisit` | — | **stubs** (API calls commented out) | — |
| `/urgentiqtoyosi/v1/getProviders`, `getAppointmentTypes` | enc practice_id, emr_practice_id | yosi_cms master tables (soft-delete all then upsert) | — |
| `/urgentiqtoyosi/v1/getPracticeMeta` | practice_id | may create insurance_group + set yosi_practice.practice.insurance_group_id; insurance_master; yosi_app master_* | — |
| `/urgentiqtoyosi/v1/getEmrMeta` | practice_id, count, allergy, medication | yosi_app master_medication / master_allergy | — |
| `/urgentiqtoyosi/v1/getReasonForVisitMeta` (enc) | practice_id | yosi_app master_reason_for_visit | — |
| `/urgentiqtoyosi/v1/searchPcp`, `searchPharmacy`, `searchEmployerCompany` | practice_id, search_name, search_zipcode | live search | — |
| `/urgentiqtoyosi/v1/callDirectProcess` | practice_id, appointment_tbl_ref_id, practice_timezone_id, practice_date_time (+appt type/provider) | emr_appointment.workflow → directProcess (double-encrypts on success) | **I** |
| `/urgentiqtoyosi/v1/updateQueueDetails` | practice_id, changed_queue_details (JSON [{invite_id, wait_time_action: increased/decreased/no_show/closed, new_eta}]) | pushemr `yositourgentiq/v1/updateAppointmentStatus`; yosi_tracking.queue_management_reminder_tracking | **D** (processInvite live with Wait_Time_* template) + EMR-W |
| `/urgentiqtoyosi/v1/fetchLocationWaitTime` | HTTPS + Basic auth (emr_credintial); enc yosi_customer_id, work_flow_id | read-only | — |
| `/urgentiqtoyosi/v1/getWaitTimeForLocation` | practice_id | read-only | — |
| `/urgentiqtoyosi/v1/fetchProviderAvailableTime` | practice_ids, service_time (15) | yosi_selfschedule.practice_queue_settings | — |
| `/urgentiqtoyosi/v1/updateAppointmentTeleHealthLink` | appointment_tbl_ref_id | PATCH UIQ appointment (sleep 5 s) | EMR-W |
| `/urgentiqtoyosi/v1/updateVisitTeleHealthLink` | practice_id, visit_id, telehealthlink(enc) | PUT UIQ visit | EMR-W |
| `/urgentiqtoyosi/v1/updateVisitEntries` | appointment_tbl_ref_id, practice_id, visit_status | yosi_emr.visits insert-if-missing | — |
| `/urgentiqtoyosi/v1/resendTeleHealthLink` (POST, Basic auth vs yosi_emr.urgentiq_yosi_authentication_detail) | visitId, allowGenerate | up to 4 calendar eventCreate, emr_appointment.telehealth_link | **D** (email + SMS) |
| `/emrpushreconcile/v1/urgentiqIntake` | same as athenaIntake | re-curl pushemr `yositourgentiq/v1/emrDataPush` | S + EMR-W |

### 1.5 Other EMRs

| Route | Params | What / tables | Msg / EMR-W |
|---|---|---|---|
| `/elation/v1/bookedAppointments` | practice_id, custom_range=1, start_date, end_date (allowed_timing forced 7AM) | per practice (emr 13) → `ElationTable::appointmentProcess` → processAppointments (`Elation/src/v1/Model/ElationTable.php:696-990`) | **I** |
| `/elation/v1/patients`, `/elation/v1/appointments` | Elation webhook raw JSON | patient/appt upsert; cancel → emr_appointment/emr_invite Cancelled; yosi_selfschedule.elation_booked_slots; elation_appointment_slots; curls calendar eventCreate, recalibrateappointments, elationtoyosi patientmetadata; logs yosi_tracking.elation_webhook_tracking | **I** |
| `/elation/v1/insuranceCompanies`, `/insurancePlans` | webhook JSON | echo/log only | — |
| `/elationtoyosi/v1/bookedAppointments` | practice_id, practice_emr_practice_id, practice_department_id, practice_form_id, practice_start_date, practice_end_date, practice_date_time, workflow, match_filter, future_appt | GET Elation `appointments/` → emr_patient/emr_appointment; reschedule invites (`addRescheduleInvites`) | I |
| `/elationtoyosi/v1/bookedAppointmentscheck` | same | read-only diagnostics | — |
| `/elationtoyosi/v1/schedulingOnly` | practice_id, emr ids, start/end | scheduling-only sync (yosi_emr.emr_scheduling_appointment) | — |
| `/elationtoyosi/v1/elationProviderSync` | practice_id, emr_practice_id, provider_id | elation_provider_availabilities (+_history) | — |
| `/elationtoyosi/v1/patientmetadata/updateDetails`, `/healthHistory` | practice_id, emr_practice_id, patient_id, appointment_id, practice_form_id, yosi_patient_id, patient_* | emr_* history tables (`ElationtoyosiUpdateDetailsTable.php`) | — |
| `/elationmetatoyosi/v1/updatePracticeMeta`, `getPhysician`, `getPharmacy`, `getInsurance`, `getElationHealthcheck`, `getAppointmentType`, `getPhysicianAvailabilities`, `elationPhysicianAvailabilities` | practice_id, emr_practice_id (+emr_department_id, enc params) | yosi_cms master_provider/master_appointment_type, insurance_group/master, meta_endpoints, master_pharmacy; elation_error_email | S (error email) |
| `/elationselfschedule/v1/elationOpenSlots` | practice_id, user_id | elation_appointment_slots, selfscheduling_tracking | — |
| `/outlook/v1/subscriptions` | environment, validationToken | MS Graph subscription create/renew for providers in yosi_emr.azure_provider_credentials ⨝ azure_credentials (`Outlook/src/v1/Model/OutlookTable.php:216`) | — |
| `/outlook/v1/reconcile` | environment | delta sync of provider calendars (72 h lookback) | EMR-W (Elation) |
| `/outlook/v1/outlookwebhook`, `/outlooklifecycle` | Graph notifications (`value[]`) | event change → create/update Elation appointment + emr_appointment + slots | EMR-W |
| `/outlook/v1/event` | action, timezone_id, id, emr_practice_id, patient_id, practice_id | Outlook event ops | — |
| `/cernerhl7yosi/v1/cernerSIUimport`, `cernerADTimport` (+`…old`) | file_name, folder_name | HL7 SIU/ADT from S3/SFTP (practice_ftp_details, practice_location) → emr_appointment/emr_patient/emr_invite; cerner_siu_import_logs | **I** |
| `/cernerhl7yosi/v1/CernerSiuSftpImport` | starttime | SFTP poll | I |
| `/cernerhl7yosi/v1/cernerADTLogs`, `cernerSiuAdtLogs` | file_name, ack_*, patient_id, siu/adt file names | log inserts | — |
| `/cernerhl7yosi/v1/callDirectProcess` | practice_id, appointment_tbl_ref_id, practice_timezone_id, practice_date_time | directProcess | I |
| `/cerneryosi/v1/bookedAppointmentsR4` | practice_id | Cerner FHIR R4 pull | I |
| `/cerneryosi/v1/getPatientHealthHistoryMeta`, `getDemographicsMeta` | patient_id, appointment_id, yosi_patient_id, practice_id | history/demographics tables | — |
| `/epic/v1/epicEmrTokenDetails` | — | Epic JWT token handling | — |
| `/epic/v1/changedAppointments` | raw JSON (Epic) | emr_patient, emr_appointment, emr_invite, history tables | I |
| `/micromdtoyosi/v1/siuImport`, `adtImport`, `newSiuImport`, `newAdtImport`, `xmlImport` | file_name, starttime | MicroMD HL7/XML → emr_* | I |
| `/micromdtoyosi/v1/siuSftpImport`, `adtSftpImport`, `siuSftpwhiteImport` | starttime | SFTP pollers | I |
| `/micromdtoyosi/v1/xmlImportTest` | file_name, requested_file_name, date_created, log_tbl_id | "test" import that still writes | I |
| `/micromdtoyosi/v1/apiImport` | patient_id | API import | — |
| `/micromdtoyosi/v1/bookedAppointments` | api_version (v2 → bookedAppointments_v2) | API pull; curls recalibrate, calendar, athenatoyosi payment helpers | I |
| `/micromdtoyosi/v1/preFetchAppointments` | practice_account, start_date, end_date, offset, location | prefetch | — |
| `/micromdtoyosi/v1/getPatData`, `getPatIdentifier` | patient/demographic identifiers, invite_id, checkin_id, practiceAccount, verification_flag | patient lookup/verification (yosi_app.patient_detail) | — |
| `/micromdtoyosi/v1/updateAppointmentDetails`, `updateAppointmentStatus`, `updateApptCheckIn`(invite_id), `cancelAppt`(emr_patient_ref_id, emr_appointment_ref_id) | as named | appointment status / check-in / cancel | EMR-W likely |
| `/micromdtoyosi/v1/sendMessaging` | patient_id, practice_id, address1/2, city, state, zip | **EMR-W**: builds XML and POSTs patient address to MicroMD (`MicromdtoyosiTable.php:8505`) — not patient messaging despite the name | EMR-W |
| `/micromdtoyosi/v1/arrivalInvite` | none | practices with `enable_arrival_time='Y'` → curls `patientinvite/v1/arrivalinvite` (`:7141`) — **no such action in api_cron Patientinvite** (404 unless base_url targets another service) | I? |
| `/micromdtoyosi/v1/maritalstatusListUpdate`, `practiceSettingUpdate`, `removeDuplicateInsurance`(practice_id, from_date, remove_flag), `getPreferredLanguage`, `phpToXml` | | maintenance | — |
| `/micromdmetatoyosi/v1/getMetadata`, `getAppointmentType`, `getProvider`, `getLocation` | practice_id, user_id, *_insert flags | yosi_cms master tables, practice_location | — |
| `/ahntoyosi/v1/appointmentdata` | `requested_data` JSON {appointments[]} (inbound push, emr 15) | emr_patient/emr_appointment; log | I |
| `/marathon/v1/getPatientAppointments` | Authorization header, emr_practice_id, emr_department_id, practice_id, patient_id | external status API (reuses Athena logic) | — |
| `/emdyosi/v1/eMDSIUimport`, `eMDADTimport` | none | eMD HL7 from SFTP/S3 → emr_*; yosi_tracking.emd_file_process | I |
| `/emdyosi/v1/emdappointmentconfirmation` | practice_id, appointment_id | status write-back (file drop) | EMR-W |
| `/emdyosi/v1/eMDPendingFilesAlert` | none | alert for stuck files | S |
| `/emdyosi/v1/patientmetadata/updateDetails` | patient_id, appointment_id, practice_id, file_details, yosi_patient_id | emr_* | — |
| `/mdoffice/v1/bookedAppointments` | — | per practice curls `mdofficeyosi/v1/importSiu` | I |
| `/mdoffice/v1/patientWorkflow` | — | **BROKEN** (`MdofficeTable::patientWorkflow` missing) | — |
| `/mdofficeyosi/v1/importSiu` | practice_id, siu_path, emr_id, s3_bucket_name, siu_process_path, practice_date_time, match_filter, workflow, future_appt | SIU files → emr_appointment/emr_patient → invites | I |
| `/mdofficeyosi/v1/patientmetadata/updateDetails` | patient_id, appointment_id, practice_id, file_details, yosi_patient_id | emr_* | — |
| `/revehryosi/v1/bookedAppointments` | — | dispatcher → bookedAppointmentsPMS | I |
| `/revehryosi/v1/bookedAppointmentsPMS` | practice_id, emr_practice_id, EMR creds/wsdl **passed as request params**, practice_start_date, practice_end_date, practice_date_time, workflow, match_filter, future_appt | SOAP pull → emr_* | I |
| `/revehryosi/v1/changedAppointments`, `changedAppointmentscheck`, `bookedAppointmentscheck` | practice_id, allowed_timing, start/end | change pull / diagnostics | I |
| `/revehryosi/v1/insuranceDataUpdate` | EMR creds, emr_practice_id, patient_id, patient_ref_id, appointment_id | emr_insurance_details | — |
| `/revehrschedule/v1/revehrAppointmentSlotsUpdate` | practice_id | yosi_emr.revehr_appointment_slots | — |
| `/revehrmetatoyosi/v1/metaData` | submit, parent_practice_id, clone_practice_id, typ | clones yosi_app master history lists between practices | — |
| `/revehrmetatoyosi/v1/getAppointmentType`, `getProvider`, `getInsuranceList`, `updatePracticeMeta` | practice_id, user_id | yosi_cms masters, insurance | — |
| `/revehrmetatoyosi/v1/sendEmailNotifications` | none | yosi_customer_config.data_change_log rows `email_status='S'` → staff email | S |
| `/allscriptyosi/v1/bookedAppointments` | (date) | Unity pull → emr_* | I |
| `/allscriptmetatoyosi/v1/getAppointmentType`, `getProvider`, `getInsurance`, `getHealthHistoryQuestion`, `extraAllergyUpdate`, `searchAllergyBySrting`, `getHealthHistoryByString`, `updatePracticeMeta`, `searchClinicalProviders` | practice_id, search_* | yosi_cms/yosi_app masters (master_allergy etc.) | — |
| `/smartlinkyosi/v1/bookedAppointments` | `Key`, `Practiceid`, `Data` (inbound push, auth via practice_smartlink_authentication) | emr_patient, emr_appointment, smartlink_appointment_tracking, cron_tracking | I |
| `/csv/v1/bookedAppointments` | — | per CSV practice (emr 100) → curl csvyosi | I |
| `/csvyosi/v1/csvImport` | practice_id, csv_path, s3_bucket_name, emr_id, file_name, practice_date_time, match_filter, workflow, future_appt | CSV → emr_patient/emr_appointment; practice_invite_exclude/transmitter | I |

### 1.6 Walk-in, payment, tablet, scheduling, cloning

| Route | Params | What / tables | Msg / EMR-W |
|---|---|---|---|
| `/walkin/v1/appointmentunfreeze` | none | see §4.1 | EMR-W |
| `/payment/v1/updateDeposits` | practice_id, user_id, date | see §4.3 | — |
| `/tablet/v1/subscriptions` | environment | see §4.4 (rotates iPad codes) | — |
| `/selfscheduling/v1/bookedSlot` | practice_id, appointment_id, emr_patient_id, emr_practice_id, emr_id, appointment_ref_id, patient_ref_id, appointmenttypeid, appointmenttype, providerid, provider_firstname/lastname, date, schedule_payment_flag, source | updates emr_appointment type/provider; workflow via landing-page settings (yosi_cms.pms_practice_workflow_landing_page_setting) → invites | I |
| `/clonemodule/v1/message`, `registrationWorkflow`, `updateProvider`, `messageTemplate` | template, clone_practice, practice, appt, workflow, provider, start, end, delete_flag | **writes yosi_cms** workflow/messaging config (pms_practice_workflow*, pms_practice_messaging_template(_2), workflow_group*, work_flow_group_*, master_provider) copied from one practice to another | — (config change!) |
| `/application[/:action]`, `/` | — | index/health | — |

---

## 2. Per-EMR integration

Paths in this section are relative to `api_cron/module/`. Line numbers are from origin/qa @ ff5d4ad.

### 2.0 Shared pull skeleton (all EMRs)

1. **Practice selection.** `CommonQuery::executequery()` (`Application/src/Controller/Plugin/CommonQuery.php:71-218`).
   - Reads `yosi_emr.practice`: `practice_id`, `emr_id`, `emr_practice_id`, `emr_department_id`, `emr_form_id`, `active_status`, `enable_disable_date`, `batch_order`.
   - Joins `yosi_practice.practice` (`practice_timezone_id`, `insurance_group_id`).
   - Joins `yosi_cms.pms_practice_workflow` (`pw_status='Y'`, `delete_flag='N'`) and `pms_practice_workflow_messaging`. **A practice with no active workflow is never pulled.** (CTS-1913: inactive twin workflows are excluded.)
   - Allowed when `active_status='Y'` and today ≥ `enable_disable_date`, or `active_status='N'` and today ≤ that date. An empty `enable_disable_date` means **never** allowed.
   - Run-time gate: when `allowed_timing` is empty, practice setting `appointment_fetch_timing` (or `emr_booked_timing` for cron_type 1) must cover practice-local now (+5 min grace) (:219-259). Passing `allowed_timing` bypasses it.
2. **Patient upsert.** `emr_obj->checkPatient` / `checkPatientExist` (vendor `CommonLibrary\EmrPlugin`, not in repo).
   - Dedupe key ≈ (emr_id, practice_id, emr_practice_id, EMR patient id), `delete_flag='N'`.
   - PII stored **encrypted and upper-cased** — query by `id`, not by name.
   - Every write also appends to `yosi_tracking.emr_patient_tracking`.
3. **Appointment upsert.** `emr_obj->checkappointmentAndTypeExist` keyed (practice_id, emr_id, emr_practice_id, appointment_id).
   - Writes `appointment_status` (raw EMR value), date/time, type, provider, `workflow`, `source`.
   - Tracked in `yosi_tracking.emr_appointment_tracking`.
4. **Workflow match.** `CommonQuery::workflow_match_filter` (CQ:40-47).
   - Filters: `APTNAME`, `APTID`, `PID`, `APTNAMEPID`, `APTIDPID`, `PNAME`, `APTIDPNAME`, `APTNAMEPNAME` (practice setting).
   - Fallback: the `include_all_appointment='Y'` ("future_appt") workflow.
   - No match → `emr_invite.block_appointment='Y'` / workflow 0.
5. **Invite creation.** `CommonQuery::processAppointments` / `directProcess` → `invitePatient` (§3).

### 2.1 athenahealth (emr_id 1) — deepest

**Modules.**
- `Athena` (dispatcher + external status API)
- `Athenatoyosi` (pull + metadata + payments)
- `Athenametatoyosi` (practice metadata)
- `Athenaselfschedule` (open slots)
- `Walkin` (slot unfreeze)
- `Emrpushreconcile/athenaIntake`
- Plugins: `AthenaAPIConnection.php`, `AthenaDepartmentPlugin.php`

**Connection and token** (`Application/src/Controller/Plugin/AthenaAPIConnection.php`).
- Base URL comes from env var `ATHENA_CLIENT_URL`; **the default is the production platform host** (:32). Version comes from config: v1 / preview1 / openpreview1 (:35-40).
- Token: one shared row in `yosi_emr.athena_tokens`, reused while under 45 min old, then refreshed and written back with a `type` tag.
- `athena_client_tokens` (per emr_practice_id; `practice_setting.client_credential`) is used only by Walkin.
- Token-failure paths `sleep(65)` and email hard-coded developer addresses (`AthenatoyosiTable.php:190-193`, `AthenatoyosiPatientChangesTable.php:139`).

**Pull — booked** (`/athena/v1/processBooked` → `AthenatoyosiTable::getBookedAppointments`).
- Window: start = practice-local date. End = start + max `message_type_value` across workflows (+1 for `immediate_scheduled`), extended over days not in provider days (`Athena/src/v1/Model/AthenaTable.php:237-246`). Sent as m/d/Y.
- API: `GET /appointments/booked` with `departmentid=practice.emr_department_id`, showpatientdetail, showtelehealth, showcancelled, offset (:1191).
  - **Only the first page is stored** — `next` recursion is commented out (:2057-2067).
- Optional extra calls:
  - privacy: `GET /patients/{id}/privacyinformationverified` when `emr_practice_privacy.privacy_information_flag='Y'` or an athena_consent page exists
  - `portalaccess`, `customfields` (only when prefill needs it, AAR-10), `providers/{id}` (cached via master_provider), `nativeathenatelehealthroom` (skipped if link stored), `collectpayment/oneyear|singleappointment`, `insurances` for new `f` appts
- Raw response is logged to `yosi_tracking.emr_booked_appointment_tracking`; full JSON only when `practice.athena_response_flag='Y'`.
- New appointments:
  - `athena_booked_background='N'` and `athena_background_call='Y'` → curl `patientmetadata/updateDetails`
  - collect_payment=Y → curl `patientInsuranceUpdate`

**Pull — changed** (`/athena/v1/processChanged` → `getChangedAppointments`).
- `GET /appointments/changed` for one department. This is a **subscription feed that is consumed** — events are removed once read.
- Requires the change subscription (`updatePracticeSubscribeStatus`).
- `source` param ⇒ skip the API call and only run invite processing.

**Practice/department mapping.**
- One `yosi_emr.practice` row = one athena department (`emr_department_id`).
- Sibling locations (Privia) share `emr_practice_id`. Sibling detection uses the first 3–4 digits of `practice_id` (`AthenatoyosiTable.php:5019-5047`).
- Departments: `yosi_emr.athena_department` (migration `database/migrations/2026_10_05_athena_department.sql`, `syncAthenaDepartments`). Missing departments get `active_flag='N'`.
- Privia: `yosi_emr.practice_additional_flags.privia_customer_flag`, `yosi_cms.practice_cross_provider_group_config`, `yosi_cms.privia_athena_provider_appointment_type`.
- `yosi_emr.athena_cron_practices` (`order_id`) batches practices for `processBooked?order=N`.

**Patient fields.**
- Language via `yosi_cms.master_language_setting.emr_ref_id`.
- race_id / ethnicity_id: from EMR masters, or `yosi_app.master_race`/`master_ethnicity` when the `race_source`/`ethnicity_source` setting ≠ emr.
- `portal_user_email` when `reminder_email_flag='Y'`.
- `custom_email` and appointment `patient_time_zone` from athena custom fields, via `yosi_emr.emr_timezone_mapping` (:593-638).
- `policy_notice_date` from privacyinformationverified.

**Appointment fields and statuses.**
- athena raw `appointment_status`: `f` future/booked, `x` cancelled, `o` open, `2` checked-in, `3` checked-out, `4` charge entered.
- Also stored: `rescheduledappointmentid`, `frozen`, `checkin/checkoutdatetime`, `appointment_type_changed` (Y/N), `arrived_status`, `telehealth_link`, `active_contract` (Y/N; AAR-9 single-visit contract), `source` (`realtime` = changed, `getbooked`, `getpatappts`).
- `date_created`/`date_modified` are a **mix of practice-local and server time** (:837 vs :846).

**Status-driven side effects.**

| Trigger | Effect |
|---|---|
| `x` | `emr_invite.appointment_status='Cancelled'`, slot freed, self-schedule unfreeze curl (:789-803) |
| Type/provider changed | curl `patientinvite/v1/recalibrateappointments` (:830-833) |
| Reschedule, with practice setting `transfer_intake_to_rescheduled_appointment='Y'` | insert `yosi_app.rescheduled_appointment_invites` (`email_sms_send_status=0`), idempotent on (practice_id, appointment_id, rescheduled_appointment_id) (:1057-1084) → `rescheduledInvite` sends |
| `2`/`3`/`4` | `yosi_app.patient_checkin.encounter_id` set and encounter push curl to pushemr (`app_url`) (:721-786); re-fired every pass while encounter_id is NULL |
| Telehealth (`emr_telehealth_flag` + `telehealth_calendar` features) | curl `calendar/v1/eventCreate` (patient email); webhook `scheduling.telehealth_link_available` (OAOW-2) |

**Insurance / DL / images / history** (`AthenatoyosiUpdateDetailsTable.php`, ~4k lines).

| Call | Feeds |
|---|---|
| `GET /patients/{id}` | demographics, SSN, `patient_insurance_used_flag` |
| `/patients/{id}/driverslicense/`, `/photo/` | S3 images; pointers in emr_patient (CPT-2480: DL bidirectional) |
| `/chart/{id}/careteam` | emr_pcp, emr_referring_provider |
| `/chart/{id}/pharmacies/preferred|default` | emr_pharmacy |
| `/appointments/{appt}/healthhistoryforms/{form}` | emr_medical_history, emr_social_history, emr_medication, emr_surgical_history (CPT-2077: every surgery date), emr_vaccinations, emr_allergy (+reaction severity), emr_obgyn_history, emr_family_history |
| `/patients/{id}/customfields` | emr_patient_custom_field |
| `/patients/{id}/insurances` | emr_insurance_details (soft-delete all, then re-insert, :2165-2266); copays from primary plan only (`sequencenumber` 1) → `updateCopayDetails` |

- Payer mapping: `yosi_practice.practice.insurance_group_id` → `yosi_emr.insurance_master` (`group_id`, `payer_id` = athena insurancepackageid). Unknown payers are added by `updateMasterInsurance` (:2181-2200).
- CTS-1727 secondary insurance was committed, reverted, then re-committed on origin/qa in early Dec 2026 — re-verify behaviour.

**Payments.**
- Claims and balances → `yosi_emr.practice_payment_pastdue` via `paymentUpdate('pastdue')`.
- Rows missing from the current claim list are soft-deleted (`AthenatoyosiTable.php:3635-3677`).
- Predefined amount → category 3.
- Same-day websocket payload to the dashboard.

**Push-back (Yosi → athena).**
- Writes inside this repo: `PUT /patients/{id}/customfields`, `PUT /appointments/{id}/customfields`, appointment cancel / freeze / confirmationstatus, subscription POST/DELETE, Walkin freeze=FALSE.
- Intake push (demographics, insurance, forms, consents, encounter/ROS) lives in the separate **pushemr** app: `pushemr/yosiathena/v1/athenaDataPush`, `…/encounter/athenaEncounterPush`.
  - Triggered from here by `shell_exec curl` to `config['app_url']`.
  - Status rows: `yosi_tracking.emr_push_results` (`status` started/failed/completed, `attempt_count`, `failure_reason`, `type`).
  - Retries: `/emrpushreconcile/v1/athenaIntake`.
- Bandwidth v2 STOP/UNSTOP pushes the SMS preference to athena (`updateAthenaApptSmsPreference` → pushemr).
- Processing an invite with PIV writes `emr_patient.policy_notice_date` back for athena (PT:644-697).

**Unit tests to anchor regressions:** `Athenatoyosi/test/` — CustomFieldPrefillGateTest, PharmacyUpdateTest, PortalEmailPriorityTest, ProviderLookupTest, SingleAppointmentContractTest. Run with phpunit from `api_cron`.

### 2.2 AdvancedMD (emr_id 17) — deep

**Files.**
- `AdvanceMDtoyosi/src/v1/Controller/IndexController.php`
- `Model/MasterAppointments.php` (MA)
- `Model/MasterMeta.php` (MM)
- `Validators/RequestParamsRules.php`
- API client: vendor `CommonLibrary\AdvancedMDApiPlugin` (not in repo)

**Credentials and practice mapping.**
- `yosi_emr.advancedmd_client_secrets`, keyed by `office_key` = `practice.emr_practice_id`.
- Joined with `yosi_emr.practice` (`practice_id`, `emr_department_id`), `advancedmd_api_dynamic_fields_value`, and `yosi_practice.practice` (`practice_timezone_id`, `insurance_group_id`) in `AdvanceMDClientDetails` (MA:73-122).
- **That SQL aliases two tables as `c`** (MA:101/103 on origin; :105/107 local) → MySQL error 1066 if executed as-is. Verify on QA; if crons run cleanly, deployed code differs.
- `formatePractices` maps each `emr_department_id` → {practice_id, tz, insurance_group_id} (MA:2254).
- One AMD office has many Yosi practices. Department = AMD **facility**, resolved via `department->getDepartments(facilityName)`.

**Pull.**
- **getChangedAppointments.** Change feed since `yosi_emr.advancedmd_changed_cron.cron_time` per office_key.
  - With no row it uses server `now()` and **never inserts the row** — unseeded offices re-pull from "now" every run.
  - After a non-empty response, stores AMD `@servertime`.
  - At ≥1000 visits it chunks with **60 s sleeps** (MA:1027-1064).
- **getReminderAppointments.** One day at a time, startdate..enddate (default today..+30).
  - Throttle: 12 calls then sleep 60 s; 120 calls between 18:00–06:00 **America/Denver** (hard-coded, MA:430). A 30-day run takes many minutes.
- `parseChangedAppointments` (MA:1087):
  - only visits with a `@facilityname` mapped to a practice
  - workflow via `getPracticeWorkflow(practice_id,'7AM')`
  - telehealth types: `yosi_cms.master_appointment_type.tele_health_setting_flag='Y'`, plus feature `practice_features.telehealth_calendar='Y'`
- **emr_patient upsert** (`checkAndaddOrUpdateEmrPatient`, MA:2046). Key (`delete_flag='N'`, emr 17, practice_id, emr_practice_id, patient_id). Phone fallback: cell → other → home.
- **emr_appointment upsert** (`checkAndaddOrUpdateEmrAppointment`, MA:1496). `appointment_status` = raw AMD `@apptstatus`.
  - **Department move:** inserting the same appointment_id under a different practice in the office sets the other practices' rows to `appointment_status='10'` and their invites to Cancelled (MA:1525-1542).
  - **Date/time change:** with `transfer_intake_to_rescheduled_appointment=Y`, inserts `rescheduled_appointment_invites`. Always calls `MultiResourceGroup::openCancelRescheduleHoldWindow(…,'reschedule')`.
  - **Cancel:** AMD status 10/11/12 → `emr_invite.appointment_status='Cancelled'` (MA:1283-1291).
- After each practice batch: `CommonQuery::directProcess` → `processAppointments` (CQ:2055-2116) → **invites and messages**.

**Metadata.**
- providers / appointmentTypes / blockandholds: **soft-delete everything, then upsert** (MM:48-146). A mid-run API failure leaves the practice's providers or types deleted.
- PCP list → `yosi_app.master_pcp` (non-UNVERIFIED with NPI).
- Insurance → `insurance_master` per group. `insurance_group_id ≤ 1` exits with "Default group id".

**"Update" actions are pulls, not push-backs.**
- `updatePatientDemographic` (MA:545-841): updates emr_patient by `id=emr_patient_tbl_ref_id`.
  - Fields: names, dob, gender, address (AMD address2 → Yosi address1), ssn, marital, employer, race/ethnicity, language, guarantor_*, emergency_* (template IDs from `advancedmd_custom_templates`, type `emergency`).
  - Then insurance and the emr_pcp upsert.
  - **No success flag**; always `data: []`. An empty practice timezone throws.
- `insuranceUpdate` (MA:1869-2044):
  - soft-deletes all of the patient's `emr_insurance_details`, then inserts up to 5 rows (coverage 1 primary, 2 secondary; relationship 18 = self)
  - sets `emr_patient.patient_insurance_used_flag='Y'`
  - **always** fire-and-forget curls `athenatoyosi/v1/checkPredefinedAmount` (MA:2041)
- `updatePharmacy` (MA:843-929): default pharmacy → emr_pharmacy upsert.
- `updateHealthHistory` (MA:931-975): allergy/medication/past-medical/vaccination are replaced only if AMD returns data.
- Real AMD write-back (intake push) lives in pushemr, outside api_cron.

**Local vs origin.** `MasterAppointments.php` was heavily refactored on origin/qa and MasterMeta was trimmed (307 → 155 lines). Re-check any line reference against the branch actually deployed to QA.

### 2.3 EmrServiceToYosi (Tebra 21, Eclipse 22; optionally Athena/AMD)

- Thin driver over `CommonLibrary\EmrServiceLayer\EMRInitializer`. Local copy: `configuration_app/back-end-config/yosi_library/EmrServiceLayer/`.
- EMR_MAP: 1 athena, 17 advancedmd, 21 tebra, 22 eclipse.
- Practices are resolved through `ycc_dashboard.customer_location`/`master_customer` (`customer_code`) ⨝ yosi_emr.practice ⨝ yosi_practice.practice.
- Tebra overrides: `patientLookup='yosi'`, `patientProcessing='practice_series'`, `shouldReconcileDuplicateAppointmentIds='Y'` (`Tebra/YosiTebraOperation.php:27-31`).
- **Appointment dedupe** (`EmrServiceToYosi/src/v1/Model/AppointmentTable.php:52-68`): emr_id + practice_id + patient_id + appointment_id.
  - **Eclipse (22) uses `appointment_date_time`** instead of appointment_id → a reschedule creates a new row.
  - With reconcile=Y, duplicates in sibling practices are cancelled or soft-deleted (:246-309).
- **Status → emr_invite.appointment_status** (:201-235):
  - Cancelled/Canceled → Cancelled
  - Rescheduled → Rescheduled
  - Confirmed → Confirmed
  - Check-in → checked-in; Check-out → checked-out
  - Scheduled/ReminderSent → Invited, **never downgrading** Confirmed/checked-in/checked-out (CTS-1073)
- **syncActiveAppointments** soft-deletes anything missing from the EMR's active list within ≤90 days. It is guarded only against a fully empty list.
- Sync lock: `postAppointmentSyncProcess` returns 409 when a sync is already running.

### 2.4 UrgentIQ (emr_id 19) — webhook-driven walk-in / urgent care

**Inbound.** `/urgentiqtoyosi/v1/visitDetail` (UIQ webhook). Every event except `clinic.queue.updated` is stored in `yosi_emr.urgentiq_webhook_requests` (`UrgentiqtoyosiTable.php`, UT:271-1290).

| Event | Effects |
|---|---|
| `appointment.created` / `.updated` | sleep 3 s on created. Patient upsert (emr 19). Appointment insert → curl `updateVisitEntries`. UIQ status 3/4 → invite Cancelled + websocket. Telehealth → calendar eventCreate + `updateAppointmentTeleHealthLink`. Not cancelled and not walk-in → `getInsuranceAndPatientPayment` + `directProcess` |
| `appointment.deleted` / `visit.deleted` | soft-delete/cancel emr_appointment + emr_invite (CTS-1959 restores an appointment deleted before its visit.created) |
| `visit.created` | appointment + **emr_invite (`Confirmed`)** + `yosi_emr.visits` row; curl app_url with invite_id = **invite sent**; then sync GET `pushemr/yositourgentiq/v1/visitDataPush` |
| `visit.status.updated` | `emr_status` map (UT:78-92) → visits.status, visit_events, appointment/invite status |
| `clinic.queue.updated` | `getCurrentQueue` → visits.queue_position; Lambda patient-monitor websocket |
| Any event with `patientId` | `demographicUpdate` for every Yosi practice holding that patient |

- **Outbound to UIQ:** telehealth link PATCH/PUT; `updateQueueDetails` via pushemr (no_show cancels in UIQ); intake push via pushemr `yositourgentiq/v1/emrDataPush` (retries: `/emrpushreconcile/v1/urgentiqIntake`, CTS-1723/1802).
- **Meta:** `getPatientMeta` fans out per section, in parallel (CTS-2105; image-only documents). `getPracticeMeta` may create an insurance group.
- **Payments:** `getInsuranceAndPatientPayment` clears or writes `practice_payment_pastdue` (CTS-1422 clears stale past due on a zero balance). `insuranceEligibility` → copay/deductible.

### 2.5 Elation (emr_id 13)

- **Webhooks:** `/elation/v1/patients`, `/appointments`. **Cron:** `/elation/v1/bookedAppointments` (forced allowed_timing 7AM) and `/elationtoyosi/v1/bookedAppointments` (`GET appointments/` with from/to dates).
- **Statuses** (Elation `status.status`): Scheduled, Confirmed, Cancelled, Not Seen, etc. Only Scheduled/Confirmed/Cancelled (and similar) appointment-type slots are processed.
  - Cancelled → direct `UPDATE emr_appointment/emr_invite SET appointment_status='Cancelled'` (`ElationTable.php:836-842`).
  - Frees `yosi_selfschedule.elation_booked_slots` (:849-858).
- **Slots:** `yosi_emr.elation_appointment_slots`; availability `elation_provider_availabilities(_history)`.
- **Scheduling-only practices:** `yosi_emr.emr_scheduling_appointment`.
- **Outlook calendar sync** (CTS-1544):
  - provider mailbox ↔ Elation appointment via MS Graph subscriptions
  - tables `yosi_emr.azure_provider_credentials` (`subscription_id`, `expire_date`, `lifecycle_enabled`, `delta_link`) ⨝ `azure_credentials`
  - logs `outlook_webhook` / `outlook_subscriptions`
- **Errors** are emailed via `elation_error_email`.

### 2.6 MicroMD (emr_id 15) and AHN / Marathon

- **Sources:** HL7 SIU/ADT (S3 or SFTP: `siuSftpImport`, `adtSftpImport`, `siuSftpwhiteImport`), XML (`xmlImport`), API (`bookedAppointments`, v2), inbound AHN push (`/ahntoyosi/v1/appointmentdata`).
- **Settings:** `yosi_emr.practice_location`, `practice_setting` (`enable_arrival_time` drives `arrivalInvite`), `micromd_appointment_slots`, `yosi_selfschedule.mmd_appointment_freeze` (walk-in freeze).
- **Patient verification APIs** for registration: `getPatData`, `getPatIdentifier`.
- **Write-backs:** `sendMessaging` (address XML), `cancelAppt`, `updateApptCheckIn`, `updateAppointmentStatus`.
- **Payments:** reuses Athena helpers (`athenatoyosi/v1/updateCopayDetails`, `paymentUpdate`, `checkPredefinedAmount`) — emr 15 branches exist inside `AthenatoyosiTable::paymentUpdate`.

### 2.7 File/HL7-based EMRs (Cerner 7, eMD 5, MDoffice 2, CSV 100)

- **File sources:** `yosi_emr.practice_ftp_details` (SFTP) or S3 bucket paths from config.
- **Cerner:** SIU = scheduling, ADT = demographics. Logs in `cerner_siu_import_logs` plus the ADT/ACK log endpoints. `cerner_patient_mapping` (EMR table list).
- **eMD:** `yosi_tracking.emd_file_process`; `eMDPendingFilesAlert` for stuck files; `emdappointmentconfirmation` writes status back.
- **CSV:** `practice_invite_exclude`, `practice_invite_transmitter`.
- **Re-processing:** re-importing the same file re-runs upserts and invite processing. Idempotency relies on the appointment dedupe key.

### 2.8 API-based others

| EMR | Module | Notes |
|---|---|---|
| RevolutionEHR (9) | Revehryosi | SOAP; credentials passed as request params from the dispatcher |
| | Revehrschedule | `revehr_appointment_slots` |
| | Revehrmetatoyosi | masters + data_change_log emails |
| Allscripts (3) | Allscriptyosi / Allscriptmetatoyosi | Unity API; `practice_allscript_details` |
| SmartLink (11) | Smartlinkyosi | inbound push; `practice_smartlink_authentication`, `smartlink_appointment_tracking` |
| Epic (14) | Epic | FHIR; JWT key file in config dir (do not copy); changedAppointments from raw JSON |
| Cerner FHIR | Cerneryosi | `bookedAppointmentsR4`, metadata |

---

## 3. Invite lifecycle

Abbreviations: **PT** = `Patientinvite/src/v1/Model/PatientTable.php`, **CQ** = `Application/src/Controller/Plugin/CommonQuery.php`,
**MRG** = `Application/src/Controller/Plugin/MultiResourceGroup.php`, **TXN** = `Application/src/Controller/Plugin/TxnNotification*.php`.

### 3.1 Big picture

```
EMR pull / webhook / file / singleInvite
   └─> yosi_emr.emr_patient  +  yosi_emr.emr_appointment (workflow set by match filter)
         └─> CQ::processAppointments / directProcess
               ├─ MRG::electAnchors (multi-resource groups → yosi_emr.mra_cycle)
               └─> CQ::invitePatient → INSERT yosi_emr.emr_invite (workflow_msg_key=MSG_1, invite_cron_date/time)
                     ├─ immediate + inside window → shell curl processInvite?invite_id=..&environment=live  (sends now)
                     └─ otherwise the cron /patientinvite/v1/processInvite?environment=live picks it up when due
                           ├─ INSERT yosi_tracking.invite_tracking   (dup guard, written BEFORE send)
                           ├─ short URL (yosi_emr.short_url)  →  <site>/r/<code>  →  registration app
                           ├─ email: Mandrill (template from yosi_cms.practice_email_settings) → yosi_tracking.email_tracking
                           ├─ SMS:   BandwidthPlugin::sendsms → dashboard_communication(_en)
                           └─ UPDATE emr_invite: sent ids/status + getNextDate() → next MSG_n or invite_status=1
Bandwidth delivery callback → emr_invite.invite_sms_status ; patient opens/clicks → /tracking/v1/open|click
Reschedule → yosi_app.rescheduled_appointment_invites → /patientinvite/v1/rescheduledInvite
Cancel     → emr_invite.appointment_status='Cancelled' (EMR sync) / cancelledInvites rules / TXN canceled notice
```

### 3.2 Appointment → invite eligibility (CQ::processAppointments, CQ:261-974)

- **Selected appointments.** `emr_appointment.appointment_date_time >= practice_now-1h`, `delete_flag='N'`, `workflow > 0`, `practice_id=X`, optional `invite_status_map` filter, inner join emr_patient. Exception: Athena self-schedule (`source=selfschedule`, emr 1) does not need a workflow.
- **Workflow config.**
  - `yosi_cms.pms_practice_workflow` (`pw_status='Y'`, `delete_flag='N'`; `include_all_appointment='Y'` = fallback).
  - `pms_practice_workflow_messaging` steps: `pw_id`, `pwm_key` MSG_1..MSG_20, `pwm_condition` JSON with `message_type`, `message_type_value`, `template_id`, `message_condition[]`.
  - `message_type` values: `immediate_scheduled`, `day_before_appointment`, `day_after_schedule`, `scheduled_appointment` (also misspelled `scheduled_apppointment`), `hour_before_appointment`, `minute_before_appointment`.
- **Send hours.** Practice setting `reminder_send_timing` = "from,to" (`getReminderTiming` CQ:2227; `getEtlTiming` PT:1497 adds +5 min grace).
- **`invite_status=1` (dormant) at creation when:**
  - every step's window has already passed (CTS-1468, CQ:608-642)
  - a same-day appointment is past send hours (CQ:838-840)
  - the appointment is already past (841)
  - `schedule_payment_flag='Y'` (843)
  - it is an MRA non-anchor sibling (849)

### 3.3 `yosi_emr.emr_invite` (insert CQ:792-810; `invitePatient` CQ:1375-1458)

| Column | Meaning |
|---|---|
| `appointment_ref_id`, `patient_ref_id`, `practice_id` | FKs to emr_appointment.id / emr_patient.id |
| `workflow_id`, `workflow_msg_key` | workflow and **next** step to send (MSG_n) |
| `template_id` | yosi_cms.pms_practice_messaging_template |
| `invite_practice_time`, `invite_cron_date`, `invite_cron_time` | practice-local due date/time for the next step |
| `invite_type` | matched workflow's `workflow_name` (free text); `'On-Demand-Invite-Only'` = on-demand invite with no workflow (taken over when a workflow later matches, CQ:902-925; excluded from reschedule sends PT:5342); `''` = Athena self-schedule |
| `invite_status` | `0` = active/pending next step; `1` = finished or suppressed (no further steps, arrived, location closed, cancellation rules, reschedule swap, MRA sibling, dormant) |
| `appointment_status` | `Invited`, `Cancelled`, `Rescheduled`, `Confirmed`, `checked-in`, `checked-out` (Confirmed/checked-in/out are protected from downgrade, CQ:1369, CTS-1073) |
| `block_appointment` | `'Y'` = no workflow matched / workflow omitted (CQ:586-588); never messaged |
| `main_appointment`, `appointment_match_id`, `multi_appointments`, `matched_workflow_group_ids` | MRA / multi-appointment grouping (`main_appointment='Y'` = anchor) |
| `invite_unique_id` | appointment id concatenated with patient_ref_id |
| `invite_email_link`, `invite_sms_link` | short URLs |
| `invite_email_sent`/`_sent_id`/`_status`, `invite_sms_sent`/`_sent_id`/`_status` | send results; SMS status updated by the Bandwidth callback (`invite_sms_sent='N'` on failure) |
| `invite_sms_phone_type` | carrier lookup result (updatephonetype) |
| `yosi_checkin_flag`/`_id`/`_date`, `yosi_paper_work_flag`/`_date` | patient completed registration/paperwork (yosi_app.patient_checkin) |
| `is_walkin` | walk-in invite (skipped by immediate-cron backfill) |
| `delete_flag` | `'N'` live |

### 3.4 Short URLs

- Created by vendor `UrlShortnerPlugin::urlToShortCode(long_url, site_url, invite_id, invite_type)`.
- Table `yosi_emr.short_url`: `short_code`, `long_url`, `invite_id`, `invite_type`, `delete_flag`. Shape: `<site_url>/r/<short_code>`.
- Long URL: `<registration_url>?action=confirmed|&invite_id=<enc>&lang=<lang>&source=Email|sms` (PT:840-856).
  - `action` is blank when the workflow has `enable_confirmation=Y`, or for emr 19.
  - With tracking on, `?s=Email|SMS&key=<msg_key>` is appended and the email embeds the open pixel (PT:551-567, 1181-1188).
- `short_url.invite_type` codes:

| Code | Link |
|---|---|
| 1 / 2 | invite email / SMS link |
| 5 | self check-in (`&patient_self_checkin=Y`) |
| 16 | stay-in-queue accept/reject |
| 6 / 7 | post-visit survey email / SMS |
| 8–13 | facebook, twitter, linkedin, google, yelp, instagram review links |

### 3.5 processInvite send algorithm (PT:114-1417)

1. **Selection.**
   - `invite_status=0`, `delete_flag='N'`, `practice.batch_order='0'` (or the param), `invite_cron_date = server today`. Between 00:00–03:59 server time, yesterday is included too.
   - Plus the `emr_process_status` WHERE fragment. Ordered by `invite_cron_time`.
   - `invite_id` overrides the date and status filters. Instant mode drops the date filter.
2. **Gates.**
   - arrived skip (arrived-toggle setting), location closure, MRA cycle gate (skip while `resolving`/`pending_resolution`, or `open` unless all group types are active)
   - payment `stop`
   - practice send hours (`getEtlTiming`), with optional patient-timezone priority (`patient_time_zone`/`self_scheduling_timezone`, PT:351-366)
   - practice date must equal `invite_cron_date`
   - timed reminders bypass send hours; `invite_id`/`cron_date` force `allow_patient=1` (PT:402)
3. **Consent.**
   - Instant path hard-returns when `contactpreference_appointment_sms` is false (if feature `check_contact_preference_appointment_sms=Y`) or `concent_to_text` is false (PT:613-625).
   - Cron path builds a link only when the matching consent is true or empty (PT:845-857).
4. **Duplicate guard** (`sentMessage` PT:2218-2233). If `invite_tracking` already has (appointment_ref_id, patient_ref_id, workflow_msg_key, practice_id), skip the send and only advance. **Instant sends bypass this** (`invite_track_id="Instant-<id>-<time>"`, never advance the invite).
5. **Timing window.**
   - `invite_cron_time` must be within −10 / +5 min of the practice clock (PT:723-760).
   - Missed slots advance without sending (`MissedReminder::isMissed`, 5 min grace, `Patientinvite/src/v1/Model/MissedReminder.php`; CTS-1803 skips missed hour-based reminders).
6. **Template** (`getMatchTemplate` PT:1875). Uses `message_condition` (confirmed/registered/paperwork/payment), PIV and consent. The immediate-reschedule template is suppressed when `transfer_intake_to_rescheduled_appointment=Y` (CPT-2501 patient-response conditions).
7. **Write and send order.**
   1. Insert invite_tracking (`invite_track_id=<invite_id><MSG_n>`).
   2. Build links.
   3. Email via Mandrill (merge vars PRACTICE_LOGO/NAME/URL, FOOTER_URL, TEMPLATE_BODY, PATIENT_FIRSTNAME). Needs `practice_features.enable_contacting_patients='Y'`, not frozen, `email_flag`.
   4. SMS via Bandwidth (`chat_message_type='appointment_message'`, `all_communication_sync='Y'`, optional provider image as MMS).
   5. Update emr_invite with send results + `getNextDate()`.
8. **Next step** (`getNextDate` PT:1768-1873). Scans the steps after the current key. If the next cron date equals the current one and the step is not hour-based or scheduled, the invite closes (`invite_status=1`).

### 3.6 Reminders and timing

- Reminders are simply MSG_2..MSG_20 steps of the same workflow. Each fires once per invite, protected by invite_tracking.
- **`ImmediateReminderSendTime::resolve`** (`Application/src/Service/ImmediateReminderSendTime.php:30-85`, origin/qa only). Decides whether MSG_1 goes now or at the next opening of send hours. The decision is computed in the **patient** timezone; output is in practice time.
  - Same patient-local day as the appointment → now.
  - No send hours → now.
  - Before opening → at opening. After closing → next day's opening.
  - If the wait would reach the appointment → now.
  - Window wrapping midnight → now.
  - Used at creation (CQ:701-727). `send_now` decides the immediate curl.
- CPT-2582 "same time reminder" (2026-12-04) changed this area — retest immediate and same-time reminders.
- `/patientinvite/v1/resolveImmediateMessageCronDate?environment=live` repairs MSG_1 invites with NULL/zero cron dates.
- `practiceReminder` emails **staff** (`staff_multi_practice.send_email_after_checkin='Y'`), not patients.
- Quick check-in (emr 19 walk-ins): `enable_quick_checkin` template (PT:589-603); `processQuickCheckin` sends a reminder with `quick_checkin_reminder_template`.
- Wait-time messages (UrgentIQ queue): `updateQueueDetails` → processInvite `reminder=Y&wait_time_template_id=` with templates Wait_Time_Increase / Decrease / Clinic_Closed / No_Show (`yosi_cms.pms_practice_messaging_template`).

### 3.7 Where workflow ids come from

- `emr_appointment.workflow` is set during EMR sync by the match filter. It is fixed later by `recalibrateAppointments` (type/provider change), `fixNullWorkflow` and `createPendingInvite`.
- `emr_invite.workflow_id` is copied at invite creation, and changed by recalibrate.
- `yosi_selfschedule.scheduler_workflows` is used by the self-schedule booking modules (Elation/UrgentIQ meta), not by invite sending.
- Self-scheduling: `/selfscheduling/v1/bookedSlot` resolves the workflow through `yosi_cms.pms_practice_workflow_landing_page_setting`.

### 3.8 MRA — multi-resource appointment groups

- **Config.** `yosi_cms.mra_groups` (`hold_window_minutes`, `workflow_id`, per-template enabled flags), `mra_group_appointment_types`, `mra_group_templates` (`template_type` appointment_updated / cancel / reschedule, per language).
- **State.** `yosi_emr.mra_cycle` (`database/migrations/2026_09_17_mra_cycle_schema.sql`).
  - `status` open → resolving → pending_resolution → resolved
  - `anchor_status` active / cancelled / reschedule_pending / rescheduled
  - `cycle_appointment_ids`, `terminated_appointment_ids` (JSON, grow only), `peak_member_count`, `anchor_appointment_ref_id`, `last_notified_anchor_id`, `hold_expires_at`, `resolved_reason` (sent / single_appointment_only / template_disabled / reference_missing / group_config_mismatch)
  - Unique (group_id, practice_id, patient_ref_id, appointment_date, cycle_no).
- **Booking.** `MRG::electAnchors` → one anchor per group/patient/date. Siblings get `invite_status=1` (`blockNonAnchorInvites` MRG:375-384).
- **Cancel/reschedule.** `openCancelRescheduleHoldWindow` (called by EMR syncs) → cycle `resolving`; reminders are held until `hold_expires_at`.
- **Sweep** `/patientinvite/v1/resolveMraCancelRescheduleWindows`:
  1. `pending_resolution` → cancel or reschedule template (SMS MRG:1269, email MRG:1301) → resolved.
  2. Deferred `appointment_updated` notice after the hold expires.
  3. Stalled `reschedule_pending` re-check.

### 3.9 Reschedule and cancel

- **Reschedule rows.** `yosi_app.rescheduled_appointment_invites`, inserted by EMR syncs when `transfer_intake_to_rescheduled_appointment=Y`.
- **`email_sms_send_status`:**

| Value | Meaning |
|---|---|
| 0 | pending |
| 1 | processing — set **before** work (PT:5304) |
| 2 | sent |
| 3 | failed (`markRescheduleRowFailed` PT:6018) |
| 4 | no message (on-demand) |

- `paperwork_status` is 1 or 2.
- **Swap logic** (PT:5588-5634). The new invite inherits the old invite's id and history; the other row becomes Cancelled with `invite_status=1`. Tracking rows (`invite_tracking`, `bandwidth_apicall_logs`, `patient_invite_page_mapping`) are re-pointed.
  - `RescheduleEligibilityService` (`Patientinvite/src/v1/Service/RescheduleEligibilityService.php:66`) decides whether completed intake pages carry forward (PIV/consent months, Days Valid After Reschedule, returning-patient staleness). CPT-2312 / CPT-2501 / CPT-2332 (Pain Diagram answers move).
- **Legacy reschedule message** is suppressed when the TXN `rescheduled` rule replaces it (PT:5687, 5202-5209).
- **Cancel paths.**
  - EMR status → `emr_invite.appointment_status='Cancelled'`.
  - `/patientinvite/v1/cancelledInvites` uses `yosi_emr.emr_invite_cancellation_rules` (per emr_id status list; `cancellation_mode` `invite_only` → invite_status=1, else also Cancelled).
  - Athena patient-initiated cancel → `athenaappointmentconfirmation`, which sends the cancel SMS/email.

### 3.10 Transactional notifications (booked / rescheduled / canceled; CPT-2513, CPT-2592)

- **Route:** `/patientinvite/v1/sendTxnNotifications` (`dry_run=1` safe).
- **Change detection** against `yosi_emr.txn_notification_state`:
  - Athena `rescheduledappointmentid` link
  - EMR cancel codes (`TxnNotificationLogic.php:48-58`)
  - 30-min move window
- **Tables:**
  - CMS: `txn_notification_rule_sets` (per type, appt type and provider ids, `send_flag`/`email_flag`/`sms_flag`), `txn_notification_templates`
  - EMR: `txn_notification_activation`, `txn_notification_state`, `txn_notification_runs`, `txn_notification_log` (unique daily slot; `email_status`/`sms_status` = pending/sent/failed/not_applicable; `attempts`; `send_after`), `txn_notification_events`, `emr_timezone_mapping`
- **Safety rules:**
  - The first run, or a gap of more than 2 h, only takes a baseline (no sends).
  - More than 10,000 new rows: never messaged. More than 50 new rows: only future appointments.
  - `booked` at most once per day per patient.
  - 3 retries; dropped after 48 h; send window `reminder_send_timing`; needs `enable_contacting_patients`.
  - Consent: SMS needs a phone and `concent_to_text≠'false'`; email needs `contactpreference_appointment_email≠'false'`.
- CPT-2592 (Dec 2026) added booking-notification placeholders and timezone handling. Verify placeholder rendering and timezone in the messages.

### 3.11 Opt-out / STOP / consent

- STOP/UNSTOP is handled only in the Bandwidth callbacks: `yosi_emr.blocklist_patients` + `dashboard_communication_settings.chat_block_flag`. v2 also pushes the SMS preference to Athena and auto-replies for 10DLC.
- `blocklist_patients` is **not read** in PatientTable/CommonQuery/TXN/PostVisit. Enforcement (if any) is in vendor `BandwidthPlugin::sendsms` — verify by sending to a blocklisted test number.
- Patient-level consent: `emr_patient.concent_to_text` (encrypted 'true'/'false'), `contactpreference_appointment_sms` / `_email`.
- Practice-level kill switches:
  - `practice_features.enable_contacting_patients`
  - `enable_sending_messages_for_practice`
  - workflow `pw_status`
  - `practice.active_status` / `enable_disable_date`

### 3.12 Tracking and post-visit

- **Open/click** (`Tracking/src/v1/Model/TrackingTable.php`). Gate: practice setting `enable_invite_open_click_tracking='Y'`.
  - Table: `yosi_tracking.invite_open_click_tracking` (practice_id, invite_id, workflow_msg_key; open_count, click_count, email_click, sms_click).
  - Scanner user agents (`Edge/12`, `Chrome/42`) are ignored. CPT-2425 open/click count fix.
- **Post-visit survey** (`PostVisit/src/v1/Model/PostVisitsTable.php`).
  - Config: `yosi_emr.practice_post_visit_survey_config` (`survey_type='Y'`, `pvs_status=1`, `trigger_type='cron'`, `trigger_time`, `reminder_everytime`, `reminders_per_appointment`), plus feature `reputation_management_flag='Y'`.
  - Selects yesterday's or the given date's appointments.
  - Dedupe by counting `post_visit_survey_invites`. Send window via `SendWindow::isOpen`.
  - Sends **only with `environment=live`**. `##PROVIDER_ADDRESS##` placeholder (CTS-1743).
  - Survey PII is encrypted at rest (CTS-1540; `scripts/cts-1540-encrypt-survey-invites.php`).

---

## 4. Walk-in, UrgentIQ, tracking, payment and other modules

### 4.1 Walk-in slot unfreeze (`/walkin/v1/appointmentunfreeze`, `Walkin/src/v1/Model/WalkinTable.php:53-121`)

- **Selects** `yosi_emr.walkin_appointment_slots` rows where `booked_flag='N' AND selected_flag='Y' AND delete_flag='N'`, joined to `yosi_practice.practice` for the timezone.
- **Releases** a row when `selected_flag_datetime <= practice-local now`. That means a patient picked a walk-in slot but never booked it.
  - Set `selected_flag='N'` and clear `selected_flag_datetime`.
  - emr 1 (athena): `PUT /appointments/{appointment_slot_id}/freeze` with `freeze=FALSE`. The token is chosen by `getAthenaAccessToken`: practice_setting `client_credential` → `athena_client_tokens` (per emr_practice_id), otherwise the shared `athena_tokens`.
  - emr 15 (MicroMD): update `yosi_selfschedule.mmd_appointment_freeze` (`freeze_ref_id`).
- **Logs** to yosi_tracking `walkin_appointmentunfreeze`. There are no params, so every practice is swept.
- **Related:**
  - `/athena/v1/walkinProcessBooked`: same-day athena pull for practices with `revehr_cron_flag='Y'` (the flag name is historical).
  - UrgentIQ walk-ins (`is_walkin` on emr_invite) and quick check-in.
  - The front-end walk-in flow lives in app_application / self-scheduling. The cron side only frees slots and syncs appointments.

### 4.2 UrgentIQ (summary)

See §1.4 and §2.4.

- **Callers outside cron:**
  - registration/tablet: `getPatientMeta`, `getInsuranceAndPatientPayment`
  - onboarding: `getPracticeMeta`
  - portal: `getProviders`, `getAppointmentTypes`
  - self-scheduling front end: `insuranceOcr`
  - UIQ itself: `visitDetail` webhook, `resendTeleHealthLink`
- **Queue:**
  - `yosi_emr.visits` (`status`, `queue_position`) and `visit_events`
  - `yosi_selfschedule.practice_queue_settings` (provider availability)
  - `yosi_tracking.queue_management_reminder_tracking`

### 4.3 Payment deposits (`/payment/v1/updateDeposits`, `Payment/src/v1/Model/PaymentTable.php:58-200`)

- For each practice whose practice_setting holds payment-gateway settings (`collect_payment`, merchant settings, `payment_gateway`), it calls the internal PCI service endpoint `depositDetails` (CardConnect funding API, via `config['payment_pci_url']`).
- For each funded transaction, it updates `yosi_emr.practice_payment_mapping`:
  - sets `ppm_deposit_date`, `ppm_deposit_amount`, `ppm_deposit_update_flag='1'`, `ppm_updated_on`
  - where `ppm_batch_id` and `ppm_trans_id` match and `ppm_deposit_update_flag='0'`
  - Because of that condition, the update is idempotent: each row is updated only once.
- Logs to `yosi_tracking.cron_tracking`. Patient balances are handled elsewhere (`practice_payment_pastdue`, written by EMR modules). The separate `payment` / `Privya payment` services own the card charging itself.

### 4.4 Tablet iPad codes (`/tablet/v1/subscriptions`, `Tablet/src/v1/Model/TabletTable.php:59-90`)

- Each `yosi_practice.practice_ipad_yosicode` row with `delete_flag='N'` and `expiry_date <= today` is soft-deleted and replaced by a new random 4-digit code that expires in 3 months.
- **QA impact:** running it changes a practice's iPad login code. Tell tablet testers.

### 4.5 Tracking

See §3.12. Logs land in yosi_tracking `invite_open_tracking_log`, `invite_click_tracking`, `invite_tracking`, `email_tracking` and `cron_update_function_tracking`. A tracking timestamp uses `date('Y-m-d h:i:s')`: a 12-hour clock with no AM/PM marker, so values are ambiguous.

### 4.6 Calendar, Outlook, Selfscheduling, Clonemodule

- **Calendar** `eventCreate`: a thin wrapper around vendor `calendar_obj->createevent`. It is called by athena, Elation, MicroMD, eMD, CSV, singleInvite and UrgentIQ whenever telehealth or calendar features are on, and it **sends the calendar invite to the patient's email**.
- **Outlook:** Microsoft Graph subscription lifecycle, plus a delta sync of provider calendars into Elation (§2.5).
- **Selfscheduling** `bookedSlot`: attaches a booked self-schedule slot to emr_appointment (type, provider, workflow) and runs invite processing.
- **Clonemodule:** an admin tool that copies workflow, messaging and provider configuration between practices inside `yosi_cms`. It is not a cron job. **Never run it in a shared environment without a target practice agreed upfront.**

---

## 5. DB tables (schema.table → purpose → key columns / flag meanings)

Schemas: yosi_emr (EMR), yosi_cms (CMS), yosi_app (APP), yosi_practice (PRACTICE/DATA), yosi_tracking (TRACKING), yosi_selfschedule (SCHEDULE),
yosi_customer_config, ycc_dashboard. PII columns in emr_patient (and survey invites) are **encrypted**, and emr_patient values are upper-cased before encryption.

### 5.1 Core EMR data (yosi_emr)

| Table | Purpose | Key columns / flags |
|---|---|---|
| `practice` | one row per Yosi location ↔ EMR department | `practice_id`, `emr_id`, `emr_practice_id` (athena practice/tablespace, AMD office_key), `emr_department_id`, `emr_form_id`, `active_status` Y/N + `enable_disable_date`, `batch_order` (processInvite batch), `delete_flag`. Flags: `athena_response_flag`, `athena_background_call`, `athena_booked_background`, `revehr_cron_flag` (walk-in athena pull), `patient_changed_cron`, `insurance_update_cron`, `meta_insurance_update`, `meta_healthhistory_update`, `messaging_*`, `athena_*_contract_max_amount`, `timezone` |
| `emr_patient` | synced patient | `id` (= patient_ref_id), `emr_id`, `practice_id`, `emr_practice_id`, `patient_id` (EMR id), encrypted names/dob/email/phones, `concent_to_text`, `contactpreference_appointment_sms/_email`, `language`, `race_id`, `ethnicity_id`, `policy_notice_date`, `patient_insurance_used_flag` Y, `portal_user_email`, `custom_email`, guarantor_*, emergency_*, `delete_flag` |
| `emr_patient_additional_fields`, `emr_patient_custom_field` | extra and custom fields | per patient_ref_id |
| `emr_appointment` | synced appointment | `id` (= appointment_ref_id), `emr_id`, `practice_id`, `emr_practice_id`, `patient_ref_id`, `appointment_id` (EMR id; `'0'` after athena status z), `appointment_status` (raw EMR: athena f/x/o/2/3/4; AMD numeric, 10–12 = cancelled; Elation text; `pending` for singleInvite), `appointment_date_time`, `appointment_type(_id)`, `provider_id`, `consulting_doctor_*`, `workflow` (0/NULL = unmatched), `source` (realtime/getbooked/getpatappts/singleinvite/selfschedule), `rescheduledappointmentid`, `frozen`, `arrived_status`, `appointment_type_changed`, `telehealth_link`, `active_contract`, copay fields, `delete_flag` |
| `emr_invite` | invite and messaging state machine | see §3.3 |
| `emr_invite_status` | status-code ↔ label mapping used by processBooked | — |
| `emr_invite_cancellation_rules` | per emr_id cancel status list + `cancellation_mode` (`invite_only` / full) | — |
| `emr_process_status` | extra WHERE fragments for processInvite (`process_type=1`) | — |
| `short_url` | short link → long registration URL | `short_code`, `long_url`, `invite_id`, `invite_type` (codes in §3.4), `delete_flag` |
| `emr_insurance_details` | patient insurance (sequence 1 primary, 2 secondary) | soft-delete-and-reinsert on every sync |
| `emr_pcp`, `emr_referring_provider`, `emr_pharmacy`, `emr_allergy`(+`_reaction_severity`), `emr_medication`, `emr_medical_history`, `emr_surgical_history`, `emr_family_history`, `emr_social_history`, `emr_vaccinations`, `emr_obgyn_history` | clinical history pulled from the EMR | `patient_ref_id`, `delete_flag` |
| `insurance_group`, `insurance_master` | payer master per insurance group | `group_id`, `payer_id` (athena insurancepackageid) |
| `practice_payment_pastdue` | balances, copays, claims, predefined amounts shown in registration | `category` (3 = predefined other amount), `deductible_remaining_flag`, `delete_flag` |
| `practice_payment_mapping` | card transactions ↔ deposits | `ppm_batch_id`, `ppm_trans_id`, `ppm_deposit_update_flag` 0→1 |
| `practice_payment_user` | payment user link | — |
| `mra_cycle` | MRA cycle state | §3.8 |
| `txn_notification_*`, `emr_timezone_mapping` | transactional notifications | §3.10 |
| `blocklist_patients` | SMS opt-out (STOP) | `phone_number`, `from_number`, `practice_id` (v2), `delete_flag` (Y = UNSTOP) |
| `dashboard_communication` / `_en`, `_status`, `_settings` (`chat_block_flag`), `_patient`, `_message_settings`, `_translated_messages`, `_conversations`, `_phrase` | two-way SMS inbox (dashboard chat) | `sms_id`, `sms_status`, `conversation_id` |
| `bandwidth_sms_tracking`, `bandwidth_apicall_logs`, `bandwidth_response_code` | Bandwidth logs (callback insert commented out; apicall_logs written in the vendor plugin) | — |
| `athena_tokens`, `athena_client_tokens`, `athena_cron_practices`, `athena_department`, `athena_appointment_slots`, `athena_appointment_visit_reason`, `bulk_json_athena_appointment_slots` | athena support | `athena_department.active_flag` |
| `emr_practice_privacy` | athena privacy-notice settings | `privacy_information_flag` |
| `advancedmd_client_secrets`, `advancedmd_api_dynamic_fields_value`, `advancedmd_changed_cron` (`cron_time`), `advancedmd_custom_templates`, `advancedmd_column_blocksandholds` | AMD support | — |
| `urgentiq_webhook_requests`, `urgentiq_yosi_authentication_detail`, `visits`, `visit_events` | UrgentIQ | — |
| `elation_appointment_slots`, `elation_provider_availabilities(_history)`, `elation_error_email`, `emr_scheduling_appointment` | Elation | — |
| `azure_provider_credentials`, `azure_credentials` | Outlook/Graph | `subscription_id`, `expire_date`, `lifecycle_enabled`, `delta_link` |
| `walkin_appointment_slots` | walk-in slot hold | `selected_flag`, `selected_flag_datetime`, `booked_flag`, `appointment_slot_id`, `freeze_ref_id` |
| `revehr_appointment_slots`, `micromd_appointment_slots` | slot caches | — |
| `practice_ftp_details`, `practice_location`, `practice_smartlink_authentication`, `practice_allscript_details`, `cerner_patient_mapping` | file/feed configuration | — |
| `emr_credintial` | Basic-auth credentials for external status APIs | (secret — never read values) |
| `practice_post_visit_survey_config`, `post_visit_survey_invites`, `post_visit_survey_invites_sent`, `post_visit_survey_*` | post-visit survey | §3.12 |
| `staff_multi_practice`, `practice_staff`, `bulk_invite_alert` | staff emails (practiceReminder) | `send_email_after_checkin` |
| `practice_setting` / `master_practice_setting` (also in yosi_cms) | key/value practice settings by `setting_access_name` | e.g. `reminder_send_timing`, `appointment_fetch_timing`, `emr_booked_timing`, `transfer_intake_to_rescheduled_appointment`, `enable_invite_open_click_tracking`, `collect_payment`, `enable_collect_predefined_amount`, `predefined_appointment_types`, `enable_arrival_time`, `paperwork_icon_appointments`, `race_source`, `ethnicity_source`, `quick_checkin_*`, `client_credential` |
| `practice_features` (yosi_cms per the code) | feature toggles | `enable_contacting_patients`, `telehealth_calendar`, `emr_telehealth_flag`, `reputation_management_flag`, `check_contact_preference_appointment_sms`, `file_process_notification_flag`, `ondemand_form` |
| `practice_additional_flags` | extra flags | `privia_customer_flag`, `show_department_specific_pastdue` |

### 5.2 CMS config (yosi_cms)

| Table | Purpose |
|---|---|
| `pms_practice_workflow` | workflows per practice: `pw_status` Y/N, `include_all_appointment` (fallback), `workflow_name` (→ invite_type), `enable_confirmation` |
| `pms_practice_workflow_messaging` | steps MSG_1..MSG_20: `pwm_key`, `pwm_condition` JSON |
| `pms_practice_workflow_appointment_type`, `pms_practice_workflow_providers_list`, `workflow_group`, `work_flow_group_appointment`, `work_flow_group_provider` | workflow matching |
| `pms_practice_messaging_template` (+`_2`) | SMS/email templates, including Wait_Time_* and quick check-in |
| `pms_practice_workflow_landing_page_setting`, `pms_master_landing_page_setting` | self-schedule landing page → workflow |
| `practice_email_settings` | Mandrill template name per practice |
| `master_language_setting` | language ↔ EMR ref id |
| `master_appointment_type` (`tele_health_setting_flag`, `data_source='api'`), `master_provider` | EMR metadata masters; soft-delete-then-upsert by meta syncs |
| `privia_athena_provider_appointment_type`, `practice_cross_provider_group_config` | Privia athena mapping |
| `mra_groups`, `mra_group_appointment_types`, `mra_group_templates` | MRA |
| `txn_notification_rule_sets`, `txn_notification_templates` | TXN |
| `practice_tele_health_setting` | telehealth message templates (UrgentIQ resend) |
| `master_emr`, `master_emr_metadata` | EMR catalogue |

### 5.3 App, practice and tracking

| Table | Purpose |
|---|---|
| `yosi_app.patient_checkin` | completed registration; `encounter_id` (athena encounter push) |
| `yosi_app.rescheduled_appointment_invites` | reschedule queue; `email_sms_send_status` 0/1/2/3/4, `paperwork_status` |
| `yosi_app.patient_invite_processed_pages`, `patient_invite_page_mapping`, `patient_custom_page_answer`, `patient_detail` | registration progress |
| `yosi_app.master_*` (language, race, ethnicity, pcp, allergy, medication, past_medical_history, surgical_history, family_history, vaccinations, reason_for_visit, athena_custom_question), `zipcode_city_state`, `athena_copay_type` | masters filled by meta syncs |
| `yosi_practice.practice` | `practice_timezone_id`, `insurance_group_id` |
| `yosi_practice.practice_ipad_yosicode` | tablet codes |
| `yosi_tracking.invite_tracking` | one row per sent step (`invite_track_id`); the duplicate guard |
| `yosi_tracking.email_tracking` | Mandrill responses |
| `yosi_tracking.invite_open_click_tracking`, `invite_open_tracking_log`, `invite_click_tracking` | engagement |
| `yosi_tracking.emr_patient_tracking`, `emr_appointment_tracking`, `emr_booked_appointment_tracking`, `emr_payment_tracking`, `cancel_appointment_tracking` | audit copies of EMR sync writes |
| `yosi_tracking.emr_push_results` | pushemr intake/encounter push status: `status` started/failed/completed, `attempt_count`, `type` |
| `yosi_tracking.cron_tracking`, `cron_update_function_tracking` | cron logs and errors |
| `yosi_tracking.elation_webhook_tracking`, `emd_file_process`, `queue_management_reminder_tracking`, `smartlink_appointment_tracking` | per-integration logs |
| `yosi_selfschedule.elation_booked_slots`, `mmd_appointment_freeze`, `practice_queue_settings`, `scheduler_workflows`, `selfscheduling_tracking` | scheduling |
| `yosi_customer_config.data_change_log` | config change emails (Revehrmetatoyosi) |
| `ycc_dashboard.customer_location`, `master_customer` | customer_code → practices (EmrServiceToYosi) |

---

## 6. Side effects QA must know

### 6.1 Routes that can message real patients

| Level | Routes |
|---|---|
| **Direct** | `patientinvite/processInvite` (live), `rescheduledInvite`, `resolveMraCancelRescheduleWindows`, `sendTxnNotifications` (not dry_run), `postvisit/sendInvite*` (live), `calendar/eventCreate`, `athenatoyosi/athenaappointmentconfirmation` (patient_cancel_flag=Y), `urgentiqtoyosi/resendTeleHealthLink`, `urgentiqtoyosi/updateQueueDetails`, `urgentiqtoyosi/visitDetail` (visit.created), `bandwidth/v2` callback (auto-replies) |
| **Indirect** (create invites and/or shell processInvite live) | every EMR pull: `athena/processBooked`/`processChanged` and the dispatchers, `athenatoyosi/booked|changedAppointments`, `getPatientInsurance`, `advancemdtoyosi/getReminderAppointments|getChangedAppointments`, `emrservicetoyosi/bookedAppointments`, `emrtoyosi/bookedAppointments`, Elation/Cerner/MicroMD/eMD/MDoffice/CSV/Revehr/Allscript/SmartLink/AHN/Epic imports, `singleInvite`, `recalibrateAppointments`, `createPendingInvite`, `processQuickCheckin`, `callDirectProcess` (Cerner/UIQ), `selfscheduling/bookedSlot` |
| **Staff only** | `practiceReminder`, `revehrmetatoyosi/sendEmailNotifications`, `emdyosi/eMDPendingFilesAlert`, `emrpushreconcile/*` (ops alert), athena token-failure alerts, Elation error email |

**Rule of thumb:** in QA, only run pulls or sends against practices whose patients carry tester-owned phone numbers and emails. Otherwise turn off `practice_features.enable_contacting_patients` (or the workflow's `pw_status`) for every other practice in that environment.

### 6.2 Routes that write to an external EMR or system

- `athenaappointmentconfirmation` (cancel / unfreeze / confirm)
- `patientCustomFieldsUpdate`
- `updatePracticeSubscribeStatus` (whole tablespace)
- `walkin/appointmentunfreeze`
- `emrpushreconcile/*` (re-push intake)
- Bandwidth v2 STOP → athena SMS preference
- UrgentIQ: `check` (**hard-coded live appointment**), telehealth link updates, `updateQueueDetails` (no_show cancels in UIQ)
- `micromdtoyosi/sendMessaging` (address), `cancelAppt`, `updateApptCheckIn`, `updateAppointmentStatus`
- `emdyosi/emdappointmentconfirmation`
- Outlook webhook / reconcile (Elation appointments)
- Payment `updateDeposits` (read-only against PCI; writes Yosi only)
- `generatePdf` calls a **production** URL

### 6.3 Safe to trigger for one practice

| Route | How to scope it | Notes |
|---|---|---|
| `processInvite` | `invite_id=<id>&environment=live` | Only that invite is sent. Combined with `cron_date`/`cron_time` it forces a send. `mobilenumber`/`patientemail` override the recipient but also clear consent fields. `reminder=instant` bypasses the duplicate guard and sends every time. |
| `processInviteTestRun` | `practice_id` | No sends, but creates short_url rows. |
| `sendTxnNotifications` | `dry_run=1` | Global sweep, but read-only. |
| `athena/processBooked` / `processChanged` | `practice_id=<id>`, plus `allowed_timing` to bypass the fetch-time gate | `processChanged` consumes athena's change feed for that department. |
| `athenatoyosi/*` (POST) | explicit practice params | |
| `athenametatoyosi/*` | `practice_id` | Metadata only; providers/types soft-delete sibling locations too. |
| `recalibrateAppointments` | `practice_id` + `workflow_id` (or `appointment_ref_id`) | |
| `postvisit/sendInviteNew` | `practice_id`, and `environment` left at the sandbox default for a dry run | |
| `emrpushreconcile/athenaIntake` | `practice_id` + `dry_run=Y` + `alert=N` | |
| `emrservicetoyosi/bookedAppointments` | `emr_id` + `practice_id` | |
| `elation/bookedAppointments` | `practice_id` | |
| `advancemdtoyosi/getReminderAppointments` | `practice_id` / `office_key` + a short `startdate`/`enddate` | |

**Cannot be scoped to one practice** (they sweep the whole environment):
`rescheduledInvite`, `resolveMraCancelRescheduleWindows`, `cancelledInvites`, `createPendingInvite`, `fixNullWorkflow`, `practiceReminder` (without invite_id), `athenatoyosi/patientchanged/changedPatientDetails`, `advancemdtoyosi/getChangedAppointments`, `walkin/appointmentunfreeze`, `tablet/subscriptions`, `payment/updateDeposits` (without practice_id), `athenaselfschedule/*` (with no params), `outlook/subscriptions|reconcile`, `micromdtoyosi/arrivalInvite`, the file importers.

### 6.4 Idempotency

| Area | Guard | Behaviour on re-run |
|---|---|---|
| processInvite (cron) | `invite_tracking` row inserted **before** the send; `sentMessage()` check | No re-send of the same step. A crash mid-send leaves the step marked as sent, so the patient may not get it. |
| processInvite instant / `reminder=` | none | **Every call sends.** |
| rescheduledInvite | `email_sms_send_status` set to 1 before work | A row stuck at 1 after a crash is never retried. |
| TXN | `INSERT IGNORE` daily slot + state baseline | Safe. The first run only takes a baseline. |
| MRA | `finalizeCycle`, `last_notified_anchor_id` | Safe. |
| PostVisit | count of `post_visit_survey_invites` | Safe unless `reminder_everytime`. |
| EMR appointment/patient upsert | dedupe key | Safe, but every run appends tracking rows. Eclipse keys on date/time, so a reschedule creates a new row. |
| `rescheduled_appointment_invites` insert (athena) | unique check | Safe. |
| Insurance, history, pharmacy, PCP pulls | soft-delete all, then re-insert | End state is correct, but row IDs churn. A failure part-way leaves **no active rows**. |
| Meta syncs (providers, appt types, insurance master, reason for visit) | soft-delete all, then upsert | A partial API failure leaves masters deleted, which breaks workflow matching. |
| UrgentIQ webhook replay | no invite dedupe on visit.created | Replays can create or send a duplicate invite. |
| `syncActiveAppointments` | guarded only against a fully empty list | A partial EMR list soft-deletes real appointments. |
| Payment deposits | `ppm_deposit_update_flag='0'` condition | Safe. |
| Tracking click | 30 s throttle | — |
| athena change feeds | consumed on read | Re-running does not re-fetch. A QA poll can steal production events if both share a tablespace and app key. |

### 6.5 Verifying results (read-only SQL hints)

**Did an invite get created?**
`SELECT id, appointment_ref_id, workflow_id, workflow_msg_key, invite_type, invite_status, appointment_status, block_appointment, invite_cron_date, invite_cron_time FROM yosi_emr.emr_invite WHERE appointment_ref_id=<emr_appointment.id>`

**Was a step sent?**
`yosi_tracking.invite_tracking WHERE appointment_ref_id=… AND workflow_msg_key='MSG_n'`. Also check `emr_invite.invite_sms_status` and `invite_email_status`.

**Did the EMR sync land?**
`yosi_emr.emr_appointment WHERE practice_id=… AND appointment_id='<EMR id>'`. Check `workflow` (0 means no match), `appointment_status` and `source`. Audit trail: `yosi_tracking.emr_appointment_tracking`.

**Did the intake push go to athena or UrgentIQ?**
`yosi_tracking.emr_push_results` for the checkin, then `status` and `attempt_count`.

**Reschedule state:**
`yosi_app.rescheduled_appointment_invites.email_sms_send_status`. **MRA state:** `yosi_emr.mra_cycle`.

**Reminder:** these databases are SELECT-only for QA. Do not write to them.

---

## 7. Risky areas relevant to testing

### 7.1 Broken or dead routes in origin/qa

| Route / code | Problem |
|---|---|
| `advancemdtoyosi/bookedAppointments` | Calls a missing model method, so PHP fatals with HTTP 500 (also broken on local qa). |
| `AdvanceMDClientDetails` SQL (MA:101/103) | Uses the alias `c` twice, which MySQL rejects with error 1066. That would break every AMD flow that calls it. Check QA logs to see whether the deployed code really runs this query. |
| `emrtoyosi/changedAppointments` | Model method is missing. Its `validateMethod` also uses `Response` with no import, so a 405 becomes a fatal error. |
| `emrservicetoyosi/departments` | TypeError. |
| `mdoffice/patientWorkflow` | Model method is missing. |
| `micromdtoyosi/arrivalInvite` | Curls `patientinvite/v1/arrivalinvite`, but api_cron has no such action. |
| UrgentIQ `addPatient` / `addAppointment` / `addVisit` | Stubs. `callDirectProcess` double-encrypts on success and references an undefined variable. |
| `athenatoyosi/getPatientInsurance` and `updateSocket` | Always return 203, never 200. |
| `patientCustomFieldsUpdate` | Returns 200 even when athena rejects the call. |
| `patientLambdaClaimsUpdate`, `patientchanged` | Debug `echo` output corrupts the JSON response. |
| AMD `getReminderAppointments` / `getChangedAppointments` / `getInsuranceList` | `echo` + `exit` skip the encrypted JSON envelope and logging. |

### 7.2 Messaging-correctness hotspots (recent changes on origin/qa, Nov–Dec 2026)

- **CPT-2592:** booking notification placeholders and timezone. **CPT-2513:** booking/reschedule/cancel TXN notifications, cancelled statuses, email/SMS switches.
  - Test TXN baseline behaviour, consent gating, send window, and `txnNotificationReplacesLegacy` suppression of the legacy reschedule and cancel messages.
- **CPT-2582:** same-time reminder. **CTS-1803:** missed hour-based reminders are skipped. **ImmediateReminderSendTime** (new service).
  - Test MSG_1 before, inside and after send hours, a same-day appointment, a patient timezone different from the practice, and a window that wraps midnight.
- **CTS-1073:** Confirmed / checked-in / checked-out invite status must not be downgraded by cron or EMR sync, and `date_created` is no longer rewritten.
- **CPT-2501 / CPT-2312 / CPT-2332:** returning-patient reschedule logic, patient-response conditions, Pain Diagram answers moving on reschedule (RescheduleEligibilityService).
- **CTS-1727:** secondary insurance (committed, reverted, re-committed). Verify both primary and secondary rows in `emr_insurance_details` and what is pushed to the EMR.
- **CPT-2480:** driver's licence both directions. **CPT-2077:** every athena surgery date imported. **OAOW-2:** telehealth_link_available event. **AAR-9/10/33/34:** contract, custom-field and telehealth-room call gating.
- **YSC-269:** Bandwidth OAuth 2.0 token management. **YSC-265:** press-to-text multi-location timing.
- UrgentIQ: **CTS-2105** (parallel meta pull), **CTS-1959** (deleted before visit.created), **CTS-1422** (zero balance clears past due), **CTS-1723/1802** (token refresh, push retry and alert).
- **CTS-1544:** Outlook sync. **CTS-1743:** `##PROVIDER_ADDRESS##` placeholder (migration `2026_10_16_cts1743_provider_address.sql`).

### 7.3 Time and timezone

- processInvite picks rows with the **server** date. Between 00:00 and 03:59 server time it also includes yesterday. Gating, and the stored `invite_cron_date`/`time`, use **practice** time. Immediate MSG_1 timing uses the **patient** timezone.
  - Test practices in different timezones near midnight, and around DST changes.
- The ±10/+5 minute send window plus the missed-reminder grace means a run that comes late or is skipped advances the step **without sending**.
- `date_created` and `date_modified` mix server and practice time.
  - The athena reconcile window compares practice time with `NOW()`.
  - AMD changed-cron defaults to server "now"; its throttle is hard-coded to America/Denver.
  - Tracking timestamps use a 12-hour clock with no AM/PM.
- The pull fetch-time gate (`appointment_fetch_timing`) silently does nothing outside the window. Pass `allowed_timing` when testing manually.

### 7.4 Data integrity

- Soft-delete-then-reinsert patterns (insurance, history, meta masters). If a test fails half-way, check for patients left with no active insurance or history rows.
- **Department moves:**
  - AMD moves cancel the appointment's copies in other practices (status '10').
  - EmrService with reconcile=Y does the same.
  - athena Privia sibling detection depends on the `practice_id` prefix.
- athena booked pulls store only the first page. Practices with many appointments in the window can miss some.
- athena status `z` blanks `emr_appointment.appointment_id` to '0'.
- Eclipse dedupes on date/time, so a reschedule creates a new appointment and invite.
- `syncActiveAppointments` soft-deletes anything missing from a partial EMR list.

### 7.5 Security and environment safety

- athena base URL defaults to **production** when `ATHENA_CLIENT_URL` is not set. Confirm the QA env var points at the athena preview/sandbox before running any athena route.
- `athena_tokens` is a single shared token row. Concurrent runs refresh it on top of each other.
- `generatePdf` targets production. UrgentIQ `check` has no auth and a hard-coded live appointment.
- Webhook auth is weak:
  - UrgentIQ bearer token is not validated before writes.
  - Basic-auth checks (`emr_credintial`, urgentiq auth) compare plaintext passwords in string-built SQL.
  - Many internal curls disable SSL verification.
  - `shell_exec` curls pass unescaped arguments.
- Revehr EMR credentials are passed as request params between internal routes, so they end up in access logs.
- The config folder holds private keys and secrets. Never copy values into tickets or reports.

### 7.6 Performance and timeouts

- AMD: 60 s sleeps per chunk or every 12 calls. athena token retries sleep 65 s. UrgentIQ webhooks sleep 3–5 s. `resendTeleHealthLink` makes up to 4 synchronous calendar calls. Expect gateway timeouts on manual triggers. Check the database for results, not the HTTP response.
- Exceptions come back as HTTP 202 or 203 (5003/5004 in some modules) with a stack trace in the body. Treat any status other than 200, or any body containing `exception`, as a failure.

### 7.7 Suggested QA test hooks

| What to test | How |
|---|---|
| Single appointment end to end | Create a test appointment in the athena sandbox (see the `athena-testdata` skill), then run `/athena/v1/processChanged?practice_id=<qa practice>&allowed_timing=<now>`. Check `emr_appointment`, then `emr_invite`, then `invite_tracking` and `short_url`. |
| Force one invite to send | `/patientinvite/v1/processInvite?environment=live&invite_id=<id>`, using a patient with a tester phone and email. |
| Reschedule | Reschedule in the EMR, then run processChanged. Check `rescheduled_appointment_invites` (0), then `/patientinvite/v1/rescheduledInvite`, then status 2 and the swapped invite. |
| Cancel | Cancel in the EMR, then run processChanged. Check `emr_invite.appointment_status='Cancelled'`, and with TXN on, `sendTxnNotifications?dry_run=1` returning `would_send`. |
| Intake push | Complete registration. Check `yosi_tracking.emr_push_results`, then `/emrpushreconcile/v1/athenaIntake?practice_id=…&dry_run=Y&alert=N`. |

