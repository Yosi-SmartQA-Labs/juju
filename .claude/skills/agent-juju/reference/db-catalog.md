# DB catalog — YosiCare QA MySQL (READ-ONLY)

Built 2026-12-09 from `information_schema` + aggregate SELECTs on the **QA** server (`mcp__mysql-qa__*`, user `claude_reader`, MySQL 8.0.42, default schema `yosi_emr`).
Row counts are `information_schema.TABLES.TABLE_ROWS` (InnoDB estimates; can be off by 2-3x, and 0 for small tables). Preprod has the same shape but different data.
Companion files: `db-cookbook.md` (recipes), `app-map-*.md` (which code reads/writes what). This file = the map; the cookbook = how to query it.

**Rules:** SELECT/SHOW/DESCRIBE/information_schema only. Never `get_table_sample` on patient/appointment/invite/checkin/tracking tables. Return booleans/counts, never PHI values (see §6 for columns that hold PHI in plaintext).

Contents: 1 Schemas · 2 Join paths · 3 Flag reference · 4 Lookup tables · 5 Per-schema table lists · 6 Gotchas. UI effects of flags: `flags-dashboard-ondemand.md`, `onboard.md`, `page-cms.md`.

---

## 1. Schemas

`SHOW GRANTS` = `GRANT SELECT ON yosi\_%.*` — so **only `yosi_*` schemas are readable**. `ycc_dashboard` (YCC users/roles, `master_customer`, `customer_location`) and any `page_cms`-style schema are NOT visible/readable from this user ("SELECT command denied"). Use the code maps for those.

| Schema | Tables | ~Rows | Purpose | Code constant |
|---|---|---|---|---|
| `yosi_emr` | 340 | 3.1M | Runtime core: practice (location↔EMR dept), emr_patient/appointment/invite, short links, payments, YosiChat (dashboard_communication*), PVS survey, staff users, EMR creds/tokens, walk-in slots, TXN notifications | `EMR_DB` |
| `yosi_cms` | 201 | 1.4M | Configuration: practice settings & features, intake pages/questions/sections, registration workflow groups, PDF config, messaging workflows/templates (pms_*), appt types/providers (EMR meta), EMR field mapping, RTE eligibility config, MRA | `CMS_DB` |
| `yosi_app` | 77 | 2.1M | Patient-entered intake data: patient_detail, insurance, answers, checkin (completion), page progress; master_* clinical lookups synced from EMR | `APP_DB` |
| `yosi_tracking` | 81 | 1.2M | Logs/audit: **emr_push_results(+_ondemand)**, invite_tracking, email_tracking, bandwidth_apicall_logs, cron_tracking, EMR sync audit copies, pdf_failure_logs | `TRACKING_DB` |
| `yosi_ondemand_forms` | 31 | 236K | On-Demand forms: mirror of CMS page config (`ref_id` → yosi_cms id) + OD invites/pages/messaging settings | `ONDEMAND_DB` |
| `yosi_selfschedule` | 70 | 44.6M | Self-scheduling widget, walk-in queue settings, payment workflows, freezes per EMR, privacy consent. 44.4M of the rows are `elation_provider_availabilities_history` | `SCHEDULE_DB` |
| `yosi_customer_config` | 42 | 38K | Settings-portal / customer config (locations, users, addons, messages, page completion, preview_flag) | `CUSTOMER_CONFIG_DB` |
| `yosi_practice` | 39 | 2K | Legacy practice master (`practice`, `practice_ipad_yosicode`, dashboard PDF tabs); mostly empty | `PRACTICE_DB`/`DATA_DB` |
| `yosi_webhook` | 15 | 1.5K | Athena webhook ingestion (fetch queue, event tracking) + Yosi outbound webhooks / Open API keys | `WEBHOOK_DB` |
| `yosi_forms` | 9 | 3.6K | Form-portal pipeline (form_bucket → manager_bucket → practice_form) | forms |
| `yosi_forms_card_aggrement` (sic) | 11 | 0.8K | Same pipeline for card-agreement forms | |
| `yosi_hrms` | 11 | 4K | **Unrelated internal HR system** (attendance, assets, prisma). Ignore for QA; employee data — do not query | — |
| `information_schema`, `performance_schema` | | | system | |

EMR ids (`yosi_cms.master_emr`, live rows; TABLE_ROWS says 17 but there are 22):

| emr_id | EMR | access_name | practices on QA (all / active+not deleted) |
|---|---|---|---|
| 1 | Athena | athena | 372 / 98 |
| 2 | MD-Office | mdoffice | – |
| 3 | Allscript | allscript | – |
| 4 | Greenway | greenway | – |
| 5 | eMD | emd | – |
| 6 | Practice velocity | pv | – |
| 7 | Cerner | cerner | 2 / 2 |
| 8 | MtSinai | mtsinai | – |
| 9 | RevolutionEHR | revehr | – |
| 11 | Smartlink | smartlink | – |
| 12 | AHN | (blank) | – |
| 13 | Elation | elation | 56 / 20 |
| 14 | Epic | epic | – |
| 15 | MicroMD | micromd (config_portal_flag=Y) | 46 / 20 |
| 16 | SIS | sis | – |
| 17 | AdvancedMD | advancedmd | 42 / 17 |
| 18 | Patagonia | patagonia | – |
| 19 | UrgentIQ | urgentiq | 21 / 12 |
| 20 | ModMed | modmed | 3 / 2 |
| 21 | Tebra | tebra | 5 / 3 |
| 22 | Eclipse | eclipse | 2 / 2 |
| 100 | Yosi (non-EMR / CSV / "Yosi-only") | yosi | 18 / 8 |
| 101 | *(no master_emr row)* | — | 2 / 1 |

`settings_portal_flag=Y` (Settings Tool shown): 1, 15, 19, 20. `master_emr` also holds `client_id/user_name/password/access_token` — never select those columns.

---

## 2. Key relationships / join paths (verified by join counts on QA)

### 2.1 Practice → location → EMR
- `yosi_emr.practice` = one row per Yosi **location** (= EMR department). `practice_id` is the Yosi id used by every other table; `id` is an internal PK used only by `staff_multi_practice.practice_id` / `staff_multi_practice_ycc`.
- `practice.emr_id` → `yosi_cms.master_emr.id`; `emr_practice_id` = EMR practice/tablespace (Athena practice id, AMD office key); `emr_department_id` = EMR department; `provider_group_id`; `yosi_customer_id` groups locations into a customer.
- Live practice filter: `delete_flag='N' AND active_status='Y'` (+ `lambda_active_status` for Athena lambda polling).
- Extra per-practice flags: `yosi_emr.practice_additional_flags (practice_id, name, flag)` — names on QA: `privia_customer_flag` (365 rows, 42 Y), `insurance_self_pay`, `provider_signature` (+ code reads `appointment_notes`, `show_department_specific_pastdue`).
- EMR connection rows: `yosi_emr.emr_credintial` (sic; per practice/dept, `is_primary_dept_id`, `is_enhanced_scheduling`), `meta_endpoints`, `athena_department`, `practice_configs`, `*_credentials` (secrets).
- `yosi_practice.practice` is a legacy parallel master (853 rows, `practice_delete_flag`).
- `yosi_customer_config.master_location/practice_location/user_location` map settings-portal locations (`location_id`) to `practice_id`.

### 2.2 Appointment / invite → intake → push
```
yosi_emr.emr_patient (id = patient_ref_id; patient_id = EMR patient id; PHI encrypted)
   └─ yosi_emr.emr_appointment (id = appointment_ref_id; appointment_id = EMR appt id; patient_ref_id)
        └─ yosi_emr.emr_invite (id = invite_id; appointment_ref_id, patient_ref_id, practice_id,
              workflow_id → yosi_cms.pms_practice_workflow.pw_id (messaging workflow),
              invite_type = that workflow's workflow_name text, is_walkin, is_single_invite,
              yosi_paper_work_flag, yosi_checkin_flag, yosi_checkin_id → yosi_app.patient_checkin.id)
              ├─ yosi_emr.short_url (invite_id, invite_type code — §4.6)
              ├─ yosi_app.invite_page / patient_invite_page_mapping / patient_invite_processed_pages (invite_id, page_id → yosi_cms.practice_page.id)
              ├─ yosi_app.patient_detail (invite_id, yosi_patient_id = emr_patient.id), patient_insurance, patient_metadata, patient_guardian (patient_id)
              ├─ yosi_app.patient_custom_page_answer (invite_id | od_invite_id, page_id, question_id → yosi_cms.master_question.id)
              ├─ yosi_app.patient_checkin (invite_id, od_invite_id, pdf_path, encounter_id, emr_push_flag — NOT reliable push evidence)
              └─ yosi_tracking.emr_push_results (invite_id → emr_invite.id, yosi_checkin_id → patient_checkin.id,
                     status started/failed/completed, attempt_count, failure_reason, type: ''(intake)/encounter/chartalert/cerner/self_check)
```
Join check on QA: 13,202 of 13,344 `emr_push_results` rows join `emr_invite` by `invite_id`; 4,220 checkins link from `emr_invite.yosi_checkin_id`.
Audit copies of sync writes: `yosi_tracking.emr_appointment_tracking`, `emr_patient_tracking`, `emr_booked_appointment_tracking`, `cancel_appointment_tracking`.
Reschedule: `emr_appointment.rescheduledappointmentid`, `yosi_app.rescheduled_appointment_invites`, setting `transfer_intake_to_rescheduled_appointment`.

### 2.3 Intake page configuration (yosi_cms)
```
practice_page (id = page_id, practice_id, page_category_id → master_page_category.id, page_active_flag, delete_flag,
               display_page_for_flag, age/gender/returning_patient conditions, data_validation, policy_* …)
  ├─ page_section_mapping (page_id, section_id → master_page_section.id, section_order, section_active_flag)
  ├─ page_question (page_id, section_id, question_id → master_question.id, question_active_flag, required_flag,
  │                 emr_question_flag (Y = pushed), emr_endpoint_id → master_endpoint.id, disable_web_flag/disable_ipad_flag,
  │                 show_desktop/mobile/ipad_flag, data_source, card_side, question_order)
  │     ├─ question_option (question_id), question_option_custom, question_conditional_question (practice_id,page_id,question_id)
  │     └─ question_emr_custom_field_setting / page_emr_custom_field_setting (EMR custom-field mapping)
  ├─ page_workflow_appttype_provider (page_id, ref_type ∈ workflow[3294]/appttype[155]/provider[16], ref_id)
  │     ref_type='workflow' → workflow_group.id (practice_id, walkin_flag)
  │          ├─ work_flow_group_appointment.appointment_type_id → master_appointment_type.**id** (PK, not EMR id; 14,323/14,513 match)
  │          └─ work_flow_group_provider.provider_id → master_provider.**id** (PK; 8,998/9,044 match)
  └─ page_pdf_page (page_id → practice_page.id, pdf_page_id → practice_pdf_setting.id)
```
- `master_question` (279K rows) is **not** a small catalogue: only 135 distinct `question_access_name`; ~278K rows are per-practice *custom* questions (`question_type_id=1`, no access name). EMR mapping columns: `emr_table_name/emr_field_name`, `yosi_table_name/yosi_field_name`, `encrypt_flag`, `pdf_field_name`.
- Push mapping: `yosi_cms.emr_field_mapping (emr_id, emr_table_name, emr_field_name, endpoint_id → master_endpoint, ref_db_name/ref_table_name, format_function)`; `master_endpoint (emr_id, endpoint_name, endpoint_url)`.
- Onboarding defaults per EMR: `default_page_mapping`, `default_page_setting_mapping`, `default_page_question_mapping`, `default_practice_setting_mapping` (emr_id, setting_id); clone history `clone_page_mapping`, `clone_question_mapping`, `clone_pdf_mapping`.
- Patient-time answers to "I don't have …": `yosi_app.idont_value_flag_answer`.

### 2.4 PDF
- `yosi_cms.practice_pdf_setting` (practice_id, page_name, page_number, custom_order, page_active, always_last_page_flag, scan_card_type, `emr_pdf_location_id` → `master_pdf_location.id` (all 2,186 non-zero values match), document_id, sign_off_flag). Its own `page_id` does **not** join practice_page (0 matches) — use `page_pdf_page` instead.
- `master_pdf_location` (128 rows; emr_id, practice_id, location_name, location_access_name, location_id = EMR document class/folder).
- `master_pdf_pages` (10 rows, RevEHR emr_id 9 page splits), `pdf_custom_field*`, `pdf_field_mapping`.
- Output tracking: `yosi_app.patient_checkin.pdf_path/source_pdf_path`, `yosi_emr.pdf_download_tracking`, `yosi_tracking.pdf_failure_logs`, `updatepdfpageids_api_tracking`, `yosi_practice.practice_tabs` (dashboard PDF tabs).

### 2.5 On-Demand
```
yosi_ondemand_forms.invite (id = od_invite_id; emr_invite_id → yosi_emr.emr_invite.id; practice_id, patient_ref_id,
                            invite_status Incomplete/Started/Completed; yosi_checkin_id → patient_checkin.id; payment_*; is_ipad_in_office_form)
   ├─ invite_pages (od_invite_id, page_id → yosi_ondemand_forms.practice_page.id), invite_log, invite_custom_question
   ├─ yosi_emr.ondemand_short_url (invite_id = emr invite, od_invite_id; invite_type 1 email / 2 SMS)
   ├─ yosi_app.ondemand_invite_page (invite_id = emr invite, od_invite_id, page_id, pdf_page_id, od_page_id[target unverified])
   ├─ yosi_app.* answers/detail/insurance rows carry od_invite_id
   └─ yosi_tracking.emr_push_results_ondemand (invite_id = **emr_invite.id** (1,814/1,819), yosi_checkin_id; NO status column;
          `results` JSON — pages under results.pdf.pdf.admin / `.cliinical` (sic))
yosi_ondemand_forms.practice_page/page_question/question_option/… : copies of CMS config, `ref_id` → yosi_cms row id
yosi_ondemand_forms.practice_ondemand_messaging_settings ← master_ondemand_messaging_settings (68 fields)
```
Feature gates: `practice_features.ondemand_form`, `ipad_ondemand_form`, `is_enable_ondemand_tab`; setting `display_ondemand_button_in_ipad`.

### 2.6 Messaging (pms_*)
- `yosi_cms.pms_practice_workflow (pw_id, practice_id, workflow_name, is_default, include_all_appointment, apttype_flag, pw_status, enable_registration/bookmark/calendar/view_map/appt_detail, noshow_reminder, …)`
  - `pms_practice_workflow_messaging (pw_id, pwm_key MSG_1..MSG_n, pwm_condition JSON, pwm_delete_flag)`
  - `pms_practice_workflow_appointment_type (pw_id, practice_id, pwat_appointment_type_id, config_enable, pwat_delete_flag)`, `pms_practice_workflow_providers_list (pw_id, pwp_provider_id, pwp_delete_flag)`
  - `pms_practice_workflow_landing_page_setting (pw_id, setting_id → pms_master_landing_page_setting.id, setting_value)`
- Templates: `pms_practice_messaging_template (template_id, practice_id, template_type, intake_type, language_id, email/sms content)`, defaults `pms_default_messaging_template`, `mmd_default_messaging_template`; placeholders `pms_template_key`, `placeholder_tags`; conditions `pms_action_condition`; timing `pms_messaging_option` (§4).
- Runtime: `emr_invite.workflow_id` = pw_id (23,370/23,817 2026 invites match), `emr_invite.invite_type` = workflow_name (19,034 exact). Send evidence: `yosi_tracking.invite_tracking`, `email_tracking`, `bandwidth_apicall_logs`, `invite_email_sms_tracking`; opt-out `yosi_emr.blocklist_patients`.
- Legacy/unused (0 rows): `practice_workflows`, `practice_workflow_*`, `message_workflow*`, `message_template`, `pms_practice_workflow_old`.
- Two-way SMS (YosiChat): `yosi_emr.dashboard_communication*` (settings per practice in `dashboard_communication_message_settings.is_*_enable`).
- Transactional notifications: `yosi_emr.txn_notification_*` + `yosi_cms.txn_notification_rule_sets/templates`.
- MRA: `yosi_cms.mra_groups (workflow_id)`, `mra_group_appointment_types`, `mra_group_templates`; runtime `yosi_emr.mra_cycle`, `emr_mra_hold_window`.

### 2.7 Payment
- `yosi_emr.practice_payment_pastdue` (items to pay; `yosi_patient_id`, `practice_payment_pastdue_delete_flag`) → `practice_payment_mapping` → `practice_payment` (transaction header, `practice_payment_delete_flag`) → `practice_payment_user`, `practice_payment_billingaddress`, `practice_payment_refund`, `practice_payment_cc_agreement` (invite_id; card-on-file contracts), `practice_payment_reminder_log`, `adhoc_payment_history`, `practice_payment_athena_push`.
- Gateway config = practice settings (§3, "Merchant Setup": `payment_gateway` → `master_payment_gateway.value`), CC-on-file gateway `cc_on_file_gateway` → `master_payment_gateway_cc_onfile`.
- Logs: `yosi_tracking.emr_payment_tracking`, `pci_server_log`, `ipad_payment_log`, `emr_payment_reminder_tracking`; athena CC: `yosi_app.patient_athena_cc_payment`.
- Scheduling payments: `yosi_selfschedule.payment_workflow (+_types, _locations, _provider, _appointment_types, payment_qualify_question)`, `schedule_payment (schedule_id)`, `card_on_file_authorization`.

### 2.8 Scheduling / walk-in / queue
- `yosi_selfschedule.widget_link (scheduler_app_key, scheduler_workflow_id → scheduler_workflows.id, practice_id, active_flag)`; `scheduler_workflows (yosi_customer_id, practice_ids, appointment_type_ids, provider_ids — CSV lists)`.
- `patient_schedule (id = schedule_id, practice_id, appointment_id = EMR appt id, invite_id → emr_invite.id, checkin_id, slot_id, scheduler_workflow_id, location_id)` + `patient_schedule_qualification_answer`, `_custom_answer`, `appointment_referral_sources`, `restriction_evaluation_logs`, `yosi_tracking.selfscheduling_log`.
- Settings: `yosi_selfschedule.master_practice_setting` (182) / `practice_setting (practice_id, setting_id)` — separate catalogue from yosi_cms! Questions: `practice_question`, `question_option*`, `question_conditional_question`. Restrictions: `configured_restrictions` + `master_condition_items/operators`.
- Slot freezes per EMR: `athena_appointment_freeze`, `athena_freeze_unfreeze_log`, `advancedmd_/cerner_/elation_/mmd_/urgentiq_appointment_freeze`; slot caches `yosi_emr.athena_appointment_slots`, `micromd_appointment_slots`, `frozen_slots_by_api`.
- Walk-in: `emr_invite.is_walkin`, `yosi_emr.walkin_appointment_slots (practice_id, appointment_ref_id, freeze_ref_id, selected_flag, booked_flag)`, `ipad_patient_otp`; workflow groups with `workflow_group.walkin_flag`; appt types/providers `walkin_flag`.
- Queue / wait time: `yosi_selfschedule.master_queue_settings` → `practice_queue_settings (practice_id, setting_id)`; runtime `yosi_emr.queue_snapshots`, `queue_snapshots_appts`, `patient_queue*`.
- Settings-portal scheduling (`yosi_customer_config.practice_schedule*`) is empty on QA.

### 2.9 Surveys
- Post-visit survey (PVS): `yosi_emr.practice_post_visit_survey_config (practice_id)`, `post_visit_survey_template`, `_questions(+_type_options)`, `_appoinment_types` (sic), `_appointment_status`, `post_visit_survey_invites (pvs_invite_id, survey_invite_delete_flag)`, `_invites_sent`, `_answers`, `_action_history`, `_reviews`, `_score`, `_social_media`; short links `short_url.invite_type` 0/6/7 (qasurvey host).
- In-app patient survey: `yosi_emr.survey_questions`, `patient_survey_answers/history/location` (invite_id).
- Reputation: `yosi_emr.social_media_reviews`, `social_media_location_access`, `social_media_report_log`.

### 2.10 Tracking / cron / webhooks
- `yosi_tracking.cron_tracking (practice_id, controller, action, url, request/response params, start/end_datetime)`, `cron_invite`, `cron_update_function_tracking`, `cron_api_log`; `yosi_emr.cron_timing`, `yosi_customer_config.practice_cron_stop_log`.
- Athena webhooks: `yosi_emr.athena_webhook_subscriptions/locations`, `athena_topic_subscriptions`, `athena_subscription_requests`; `yosi_webhook.athena_fetch_queue (status)`, `athena_webhook_event_tracking (STATUS)`, `athena_api_fetch_tracking`.
- Elation: `yosi_tracking.elation_webhook_tracking`, `yosi_emr.elation_appointment_events`. UrgentIQ: `yosi_emr.urgentiq_webhook_requests`, `visits`, `visit_events`.
- Outbound: `yosi_webhook.yosi_webhook_customer_config/customer_event/emitted_events/delivery_attempt`, `yosi_open_api_key/request_log`; gate `practice_features.yosi_webhook_outbound_enable`.
- Staff/portal audit: `yosi_emr.onboard_portal_logs`, `staff_session_audit_log`, `yosi_cms.portal_log`, `yosi_tracking.dashboard_tracking`, `lambda_audit_logs`.

---

## 3. Flag reference

This section covers where each flag is stored, its name and its default. For what a flag changes in the UI and which code reads it, see `flags-dashboard-ondemand.md` (dashboard and On-Demand), `onboard.md` (Onboard features, tabs and practice setup) and `page-cms.md` (Page CMS settings, pages and questions).

### 3.0 Where flags live (storage → how to read)

| Store | Shape | Read pattern |
|---|---|---|
| `yosi_cms.master_practice_setting` (615 rows, 581 live) + `master_practice_setting_category` (37) + `master_practice_setting_option` (330 dropdown options, `setting_id`) → `yosi_cms.practice_setting (practice_id, setting_id, setting_value, required_flag, default_show_flag, delete_flag)` | key/value per practice; **main flag store** | `LEFT JOIN practice_setting s ON s.setting_id=m.id AND s.practice_id='P' AND s.delete_flag='N'`; NULL → `default_value`. See duplicate warning §6 |
| `yosi_cms.master_feature` (68) → `practice_features (practice_id, field_name, field_value, delete_flag)` | feature toggles keyed by **name** (Onboard → Features page) | `WHERE practice_id='P' AND field_name='X' AND delete_flag='N'` |
| `yosi_emr.practice` columns | hard columns on the location row | `reskin_flag`, `enable_capsule`/`capsule_flag`, `insurance_enhancement_flag`, `im_register_for_edit_flag`, `page_condition_flag`, `hpi_new_functionality_flag`, `enable_copylink_dashboard`, `web_socket_flag`, `two_way_mms_enable_flag`, `messaging_10dlc_enabled`, `is_consent_to_text`, `is_athena_consent_to_text`, `enable_privacy_information`, `settings_tool_access`, `active_status`, `lambda_active_status`, `batch_order`, `Webhook_flag`, cron flags (`insurance_update_cron`, `patient_changed_cron`, `meta_insurance_update`, `meta_healthhistory_update`, `athena_response_flag`, `athena_background_call`, `athena_booked_background`, `revehr_cron_flag`, `emr_push_caps_flag`), `pdf_split`, `practice_split_pdf_flag`, `inprogress_pdf_view`, `invite_eligible_check`, `practice_dashboard_queue_tab_flag`, `welcome_msg_flag`, `default_page_setting_flag`, `generate_csv_report`, `csv_*_notification` |
| `yosi_emr.practice_additional_flags (practice_id, name, flag)` | named flags | names on QA: `privia_customer_flag`, `insurance_self_pay`, `provider_signature` (+ `appointment_notes`, `show_department_specific_pastdue` per code; also `ycc_enabled` column) |
| `yosi_emr.practice_setting` (22 rows) | EMR-side setting | `webservice_enable_flag` (MicroMD) |
| `yosi_cms.master_page_setting` (47 names) → columns on `practice_page` | per-page flags | §3.3 |
| `yosi_cms.page_question` columns | per-question flags | `question_active_flag`, `required_flag`, `emr_question_flag`, `disable_web_flag`, `disable_ipad_flag`, `show_desktop_flag`/`show_mobile_flag`/`show_ipad_flag`, `data_prefill_flag`, `patient_can_edit_flag`, `idont_value_flag`, `enable_four_digit_ssn`, `enable_medpod_flag`, `conditional_question_flag`, `policy_question_flag`, `insurance_multiple_dropdown_flag` |
| `yosi_cms.pms_practice_workflow` columns | per messaging workflow | `pw_status`, `is_default`, `include_all_appointment`, `apttype_flag`, `enable_registration`, `enable_bookmark`, `enable_calendar`, `enable_view_map`, `enable_appt_detail`, `alternative_confirmation`, `track_appointment_confirmation`, `noshow_reminder`, `spanish_language` |
| `yosi_selfschedule.master_practice_setting` (182) → `yosi_selfschedule.practice_setting` | scheduling-widget settings (separate catalogue, §3.4) | same join pattern, other schema |
| `yosi_selfschedule.master_queue_settings` (31) → `practice_queue_settings` | walk-in queue / wait time (§4.8) | |
| `yosi_ondemand_forms.practice_setting (ref_id, practice_id, setting_id)` + `master_page_setting` (72) | OD copies of CMS settings | |
| `yosi_customer_config.practice_setting` (419) | settings-portal flags incl. `preview_flag` | |
| `yosi_emr.dashboard_communication_message_settings` | YosiChat per practice: `is_secure_enable`, `is_multi_location_enable`, `is_broadcast_messaging_enable`, `is_bussiness_hours_enable`, `is_holiday_enable`, `is_patientcase_push_enable`, `is_live_translate_enable`, `is_webchat_enabled`, `is_multi_patient_enable`, `is_disable_inbound`, `is_press_to_text_configured` | |
| `yosi_emr.txn_notification_activation (practice_id, scope, is_on)` | TXN notifications on/off | |
| `yosi_emr.yosi_customers_subscription` | per-product enabled provider lists (`intake_/schedule_/payment_/yosi_chat_/telehealth_/on_demand_forms_enabled_providers`) | |
| `yosi_emr.ycc_feature_enable (is_enabled)` | YCC features (0 rows on QA; the live one is in unreadable `ycc_dashboard`) | |
| `yosi_cms.rte_config (practice_id, is_active, is_schedule_workflow)` + `rte_config_settings (workflow_id, setting_id)` | RTE eligibility workflows (settings of type `rte_*` in §3.2) | |

### 3.1 Feature flags — `yosi_cms.master_feature` (defaults) / `practice_features`
Onboard "Features" page. All master rows `delete_flag='N'`.

| id | field_name | default | note |
|---|---|---|---|
| 1 | invite_patient_flag | Y | |
| 2 | reputation_management_flag | Y | |
| 3 | queue_management_flag | N | |
| 4 | appointment_type_flag | Y | |
| 5 | provider_in_single_invite_flag | N | |
| 6 | self_scheduling_flag | Y | |
| 7 | file_upload_notification_flag | N | |
| 8 | file_process_notification_flag | N | |
| 9 | dashboard_pdf_split_flag | N | |
| 10 | enable_contacting_patients | N | master kill-switch for patient messaging |
| 11 | show_appointment_type_in_patient_list | Y | |
| 12 | show_provider_in_patient_list | N | |
| 13 | dob_field_in_single_invite | Y | |
| 14 | gender_field_in_single_invite | Y | |
| 15 | multiple_pdf_download_button | N | |
| 16 | view_in_progress_intake_pdf | Y | |
| 17 | dashboard_notification | N | |
| 18 | eligibility_in_dashboard | N | |
| 19 | eligibility_after_appointment_created | N | |
| 20 | enable_intesa | N | |
| 21 | enable_intera | N | |
| 22 | telehealth_calendar | N | |
| 23 | dashboard_refer_column_flag | N | |
| 24 | scheduled_or_contacted_patients | `contacted` | text value |
| 25 | registration_completed_notification | N | |
| 26 | covid_schedule | N | |
| 27 | two_way_communication_for_scheduled_patients | N | YosiChat v1 |
| 28 | two_way_communication_callback | `10000` | ms |
| 29 | instant_insurance_emr_push_flag | N | |
| 30 | dashboard_multi_view | N | |
| 31 | dashboard_notes | Y | |
| 32 | adhoc_editable_flag | N | |
| 33 | provider_grouping_flag | Y | |
| 34 | web_socket_flag | Y | |
| 35 | dashboard_default_tab_view | Y | |
| 36 | show_selfcheckin_tab_flag | Y | |
| 37 | patient_id_field_in_single_invite | N | |
| 38 | outlook_calendar | N | |
| 39 | show_two_way_chats_only_for_selected_practice | Y | location-specific chat view |
| 40 | appointment_referral_source_pdf | N | |
| 41 | dashboard_out_of_office | N | |
| 42 | dashboard_two_way_communication_v2 | Y | YosiChat v2 |
| 43 | emr_search_for_two_way_communication_v2 | Y | Athena patient search in chat |
| 44, 48 | enable_show_medication | Y | **duplicate master row** |
| 45 | enable_show_pharmacy | Y | |
| 46 | is_live_translate_enable | Y | Google translate in chat |
| 47 | yosichat_bulk_messaging | Y | |
| 49 | yosichat_all_communication_sync | Y | |
| 50 | enable_chat_from_website | N | |
| 51 | enable_fo_feature | N | "AI Phone Agent Logs" button (First Outcomes) |
| 52 | is_fo_location_phone_enabled | Y | |
| 53 | is_enable_registration_tab | Y | **Onboard tab gates (53-62)** |
| 54 | is_enable_messaging_tab | Y | |
| 55 | is_enable_customdatatransfer_tab | Y | |
| 56 | is_enable_eligibility_tab | Y | |
| 57 | is_enable_payment_tab | Y | |
| 58 | is_enable_ondemand_tab | Y | |
| 59 | is_enable_autocheckin_tab | Y | |
| 60 | is_enable_scheduling_tab | Y | |
| 61 | is_enable_pdf_tab | Y | |
| 62 | is_enable_survey_tab | Y | |
| 63 | appointment_list_view_v2 | Y | |
| 64 | hpi_new_functionality_flag | Y | (also a `practice` column) |
| 65 | ipad_ondemand_form | Y | |
| 66 | enhanced_scheduling | Y | |
| 67 | ondemand_form | Y | |
| 68 | dashboard_intake_status_popover | N | Today Patients intake popover |

`field_name`s used in `practice_features` but **missing from master_feature** (26; no default, absent row = off): `check_contact_preference_appointment_sms`, `dashboard_manage_views`, `emr_telehealth_flag`, `enable_copylink_dashboard`, `enable_google_tag_manager`, `enable_medpod_flag`, `enable_multi_patient_same_number_feature`, `enable_show_pharmacy_medication`, `google_tag_body`, `google_tag_head`, `intake_subscription_flag`, `is_bh_autoreply_enable`, `new_patient_email_notification`, `od_emr_search_flag`, `payment_contracttext_update_flag`, `press_to_text_enabled`, `scancard_support_text_flag`, `scheduling_subscription_flag`, `self_scheduling_dashboard_notification`, `staff_notification_emails`, `survey_manual_sending`, `urgentcare_assign_provider`, `urgentcare_queue_management_flag`, `wait_time_management_flag`, `walkin_calendar_flag`, `yosi_webhook_outbound_enable`.

### 3.2 Practice settings — `yosi_cms.master_practice_setting` (live rows), by category
Columns: id · `setting_access_name` · setting_type · field type (`master_field_type.field_type`) · default_value (first ~30 chars). Field type `on_off` = Y/N flag. 34 soft-deleted rows omitted.
setting_type counts (all/live): practice 220/206, payment 120/112, selfcheckin 174/171, eligibility 42/34, rte_workflow_setting 60/58, checkin 15/15, rte_practices_message_settings 12/12, rte_practices_general_settings 8/8, '' 1/0.
Empty categories: 4 Walkin Patient, 6 Fastmed, 9 Transaction Fee, 26 PDF Settings, 28 Time Zone, 29 ID Card; 25 / 27 / 36 hold only deleted rows.

#### General (cat 1)
|id|setting|type|field|default|
|---|---|---|---|---|
|6158|`appointment_note_sameday`|practice|html_editor|patient has completed intake|
|163|`dashboard_notification_sound`|practice|on_off|N|
|165|`dashboard_show_patient_id`|practice|on_off|N|
|177|`existing_patients_flag`|practice|on_off|N|
|296|`existing_patients_online_scehduling_flag` (sic)|practice|on_off|N|
|178-181|`existing_patients_display_title` / `_display_description` / `_button_caption` / `_button_url`|practice|html/text|N|
|295|`existing_patients_walkin_scehduling_flag` (sic)|practice|on_off|N|
|297-300|`existing_walkin_patients_display_title` / `_display_description` / `_button_caption` / `_button_url`|practice|html/text|N|
|394|`disable_patient_notifications_for_arrived_status`|practice|on_off|N|
|6134|`enable_invite_open_click_tracking`|practice|on_off|N|
|288|`paperwork_icon_appointments`|practice|on_off||
|6103|`enable_2fa_phone`|practice|on_off|N|
|521|`2fa_otp_code_expiry_phone`|practice|textbox|N|
|526/527|`2fa_sms_content` / `_spanish`|practice|html_editor|N|
|6105|`enable_2fa_email`|practice|on_off|N|
|6106|`2fa_otp_code_expiry_email`|practice|textbox|N|
|522/524|`2fa_mail_subject` / `_spanish`|practice|textbox|N|
|523/525|`2fa_mail_content` / `_spanish`|practice|html_editor|N|
|528|`allow_inactive_patient_book_appointment`|practice|on_off|N|
|529/530|`allow_inactive_patient_message` / `_spanish`|practice|textbox|N|
|539/540|`i_dont_have_email_phone_option_error_message` / `_spanish`|practice|textbox|N|
|531/532|`multiple_similar_patient_records_found_error_message` / `_spanish`|practice|textbox|N|
|1|`emr_type`|practice|dropdown||
|3|`collect_payment`|practice|on_off|N|
|49|`usual_provider`|practice|on_off|N|
|50|`usual_provider_option`|practice|dropdown||
|51|`usual_provider_id`|practice|textbox||
|6107|`usual_provider_overwrite`|practice|on_off|N|
|58|`appointment_note_caption`|practice|html_editor|Pre-Reg Via Yosi|
|63|`insurance_title_type`|practice|dropdown||
|64|`emd_page_enable`|practice|on_off||
|65|`send_email_after_checkin`|practice|on_off||
|66/67|`checkin_complete_email_subject` / `_content`|practice|text/html||
|126|`checkin_complete_email_attachment`|practice|on_off|N|
|68|`emr_booked_timing`|practice|textbox||
|111|`self_scheduling_2`|practice|textbox|N|
|124|`self_scheduling`|practice|on_off|N|
|132|`hide_payment_landing`|payment|on_off|N|
|135|`enable_spanish_placeholder_text`|practice|on_off|N|
|136|`placeholder_caption`|practice|textbox||
|159|`update_cancel_to_emr`|practice|on_off|N|
|160|`update_confirm_to_emr`|practice|on_off|N|
|171|`use_api`|practice|on_off|N|
|173|`walkin_morethenone_appointment_stop`|practice|on_off|N|
|174|`walkin_stop_message`|practice|textbox|You have booked appointment al…|
|196|`should_yosi_update_emr`|practice|on_off|N|
|197|`should_yosi_overwrite_emr`|practice|on_off|N|
|269|`intake_branding_newdesign`|practice|on_off|N|
|508|`zipcode_option`|practice|on_off|N|
|541|`transfer_intake_to_rescheduled_appointment`|practice|on_off|N|
|586|`send_practice_notification_after_registration_completed`|practice|on_off|N|
|587|`send_registration_completed_notification_basedon_appttype`|practice|on_off|N|
|588|`notification_after_reg_appointment_type_ids`|practice|search_select|N|
|590|`pdf_split_to_emr`|practice|on_off|N|
|593|`custom_hpi_push_section`|practice|on_off|N|
|6148|`alert_text_emr_flag`|practice|on_off|N|
|6199|`cardon_file_reminder`|practice|on_off|N|
|6200|`txn_notification_sms_limit`|practice|textbox|160|
|606|`enable_spanish_page_cms`|practice|on_off|N|
|2|`enable_spanish`|practice|on_off|N|
|47/48|`english_content` / `spanish_content`|practice|textbox||
|270|`enable_spanish_messaging`|practice|on_off|N|

#### Branding (cat 2)
|id|setting|type|field|default|
|---|---|---|---|---|
|15|`branding_color`|practice|textbox|#00555D|

#### Registration (cat 3)
|id|setting|type|field|default|
|---|---|---|---|---|
|510|`9_digit_zipcode`|practice|dropdown||
|189|`datadog_script_flag`|practice|on_off|N|
|190|`datadog_replay_session_flag`|practice|on_off|N|
|158|`all_consent_on_one_page`|practice|on_off||
|156|`pediatrics_practice`|practice|on_off|N|
|157|`max_insurance_in_yosi`|practice|dropdown|5|
|84|`race_source`|practice|dropdown|emr|
|85|`ethnicity_source`|practice|dropdown|emr|
|106|`language_source`|practice|dropdown||
|4|`enable_yosi_logo_in_pdf`|practice|on_off|Y|
|5|`appointment_type`|practice|dropdown|name (workflow match by name vs id)|
|6|`provider_type`|practice|dropdown||
|7|`display_summary`|practice|on_off|Y|
|8|`session_timeout`|practice|dropdown|1|
|9|`enable_provider_selection`|practice|on_off|N|
|26/46|`registration_workflow_mismatch` / `_spanish`|practice|html_editor|No pages matched message|
|107|`disable_language_prefix`|practice|on_off|N|
|108|`enable_single_digit_date`|practice|on_off|N|
|169|`elation_sign_off_flag`|practice|on_off|Y|
|170|`mixpanel_flag`|practice|on_off|N|
|6164|`pain_diagram_tracking`|practice|on_off|N|

#### IPad (cat 5)
|id|setting|type|field|default|
|---|---|---|---|---|
|195|`datadog_ipadtrack_enable_flag`|practice|on_off|N|
|194|`ipad_datadog_session_replay`|practice|on_off|N|
|133/134|`business_hours` / `business_days`|practice|time/checkbox||
|512|`buisness_hours_walkin` (sic)|practice|on_off||
|513-519|`sunday` … `saturday`|practice|time||
|467|`walk_in_scheduler_link_flag`|practice|on_off||
|468|`walk_in_scheduler_stop_message`|practice|html_editor||
|469|`walk_in_reset_link`|practice|on_off||
|553|`walkInSkipProviderSelection` (camelCase)|practice|on_off||
|388|`ipad_session_timeout_seconds`|practice|textbox|30|
|11|`enable_walkin`|practice|on_off|N|
|12|`enable_create_appointment`|practice|on_off|N|
|13|`display_patient_list`|practice|on_off|N|
|14|`enable_walkin_button`|practice|on_off|Y|
|16|`remove_patient`|practice|textbox|30|
|78|`use_free_slots_to_book_appointments`|practice|on_off||
|125|`enable_arrival_time`|practice|on_off|N|
|172, 191|`first_time_user` (**two live rows, same name**)|practice|on_off|N|
|175|`first_time_user_message`|practice|html_editor|N|
|611|`enable_book_appointment_after_registration`|practice|on_off|N|
|612|`freeze_slot_time_book_appot_after_registration`|practice|textbox|N|
|613/614|`book_appoinment_afer_registration_error_message` / `_spanish` (sic)|practice|html_editor|N|
|627/628|`book_appoinment_afer_registration_waittime_threshold_error` / `_spanish`|practice|html_editor|N|
|630/629|`book_appoinment_afer_registration_api_error_message` / `_spanish`|practice|html_editor|N|
|6128|`continue_incomplete_walk_in_visit`|practice|on_off|N|

#### Payment General (cat 7)
|id|setting|type|field|default|
|---|---|---|---|---|
|52|`enable_payment_specific`|payment|on_off|N|
|53|`payment_appointment_types`|payment|search_select||
|583|`pastdue_payment_appointment_types`|payment|search_select||
|584|`adhoc_payment_appointment_types`|payment|search_select||
|27|`collect_copay`|payment|on_off|N|
|112|`collect_secondary_copay`|payment|on_off|N|
|29|`collect_full_amount`|payment|on_off|N|
|28|`collect_past_due`|payment|on_off|N|
|302|`hide_amount`|payment|on_off|N|
|6151|`enable_cross_provider_group_balance`|payment|on_off|N|
|6152|`cross_provider_group_collection_mode`|payment|dropdown|emr|
|6153|`cross_provider_group_config`|payment|cross_provider_group_config|N|
|60|`skip_payment_appointment_types`|payment|search_select||
|59|`disable_skip_payment_specific`|payment|on_off||
|585|`pastdue_cutoff_settings`|payment|on_off|N|
|551|`pastdue_date_range`|payment|date|N|
|6147|`show_department_specific_pastdue`|payment|on_off|N|
|6146|`department_level_payment_restriction`|payment|on_off|N|
|31|`credit_cards_accepted`|payment|checkbox|1,2,3 (→ master_credit_card_type)|
|80|`enable_adhoc_payment`|payment|on_off|N|
|81/82/83|`adhoc_email_subject` / `adhoc_email_content` / `adhoc_sms_content`|payment|text/html||
|509|`send_adhoc_to_emr`|payment|on_off|Y|
|104|`visit_specific_copay`|payment|on_off|N|
|105|`visit_specific_copay_mapping`|payment|visit_specific_copay_mapping|[]|
|109/110|`pay_later_btn_txt` / `_spanish`|payment|textbox|Pay later|
|457|`contact_billing_payment_option`|payment|textbox|N|
|161|`disable_payment_by_insurance`|payment|on_off|N|
|162|`payment_insurance_list`|payment|search_select|N|
|301|`disable_max_amount`|payment|on_off|N|
|30|`minimum_balance`|payment|textbox|100|
|166|`enable_collect_predefined_amount`|payment|on_off||
|167|`predefined_appointment_types`|payment|group_select||
|168|`send_predefined_amount_to_emr`|payment|on_off||
|6143|`deductible_based_payment_collection`|payment|on_off||
|6144/6145|`deductible_threshold` / `deductible_amount_to_collect`|payment|textbox|0|
|634|`collect_self_pay_flag`|payment|on_off||
|631|`self_pay_appointment_types`|payment|group_select_with_search||
|632|`is_self_scheduling_payment_mandatory`|payment|on_off|Y|
|6135-6142|`payment_only_complete_message`, `ccof_only_complete_message`, `payment_ccof_complete_message`, `pay_at_checkin_message` (+ `_spanish` each)|payment|html_editor|"Thank you! …"|

#### Merchant Setup (cat 8) — holds gateway secrets: never select `setting_value` for these
|id|setting|type|field|default|
|---|---|---|---|---|
|32|`payment_gateway`|payment|dropdown|1 (→ master_payment_gateway)|
|33|`merchant_id`|payment|textbox||
|184/185/186|`wp_account_id` / `wp_account_token` / `wp_acceptor_id` (WorldPay)|payment|textbox||
|34/35|`user_name` / `password`|payment|textbox/password||
|511|`collect_manually`|payment|on_off||
|56|`ecommerce_mode`|payment|on_off||
|57|`today_service`|payment|on_off||
|86|`collect_using_terminal`|payment|on_off||
|309|`collect_using_terminal_non_emr`|payment|on_off||
|308|`show_authorize_button`|payment|on_off||
|99|`hardware_serial_number`|payment|HSN_addmore||
|87|`collect_using_key_in_transaction`|payment|on_off||
|88|`signature_for_payment`|payment|on_off||
|89|`include_amount_display`|payment|on_off||
|90|`confirm_amount_by_patient`|payment|on_off||
|91|`include_avs`|payment|on_off||
|92|`send_patientid_to_cardconnect`|payment|on_off||

#### Credit Card on File (cat 10)
|id|setting|type|field|default|
|---|---|---|---|---|
|38|`enable_cc_on_file`|payment|on_off|N|
|93|`cc_on_file_gateway`|payment|dropdown|(→ master_payment_gateway_cc_onfile)|
|127|`remove_the_receipt_option`|payment|on_off|N|
|128|`button_caption_for_text`|payment|textbox|N|
|188|`schedule_enable_payment_specific`|payment|on_off|N|
|94|`signature_for_cc_on_file`|payment|on_off||
|552|`pastdue_settings`|payment|on_off|N|
|95|`terminal_text_for_cc_on_file_signature`|payment|textarea|I agree to store my credit car…|
|130|`cc_onfile_header_text`|payment|html_editor|N|
|96|`patient_apptext_for_cc_on_file`|payment|html_editor||
|39|`single_contract`|payment|on_off|N|
|72|`predetermined_amount_single`|payment|textbox||
|41/430|`single_contract_agreement_text` / `_spanish`|payment|html_editor|N|
|129|`remove_max_amount_single`|payment|on_off|N|
|71|`disable_max_amount_single`|payment|on_off||
|40|`year_long_contract`|payment|on_off|N|
|42/429|`year_long_contract_agreement_text` / `_spanish`|payment|html_editor|N|
|74|`disable_max_amount_year`|payment|on_off||
|131|`remove_max_amount_one_year`|payment|on_off|N|
|75|`predetermined_amount_year`|payment|textbox||
|97|`card_agreement_pdf`|payment|file||
|98|`athena_location`|payment|dropdown||
|61|`disable_skip_cc_on_file_specific`|payment|on_off|N|
|62|`skip_cc_on_file_appointment_types`|payment|search_select||
|182|`enable_cconfile_specific`|payment|on_off|N|
|183|`cconfile_appointment_types`|payment|search_select|N|
|77|`disable_cc_on_file_when_self_pay`|payment|on_off||
|69|`disable_cc_on_insurance_package`|payment|on_off||
|70|`insurance_list`|payment|search_select||
|100-103|`payment_success_question` / `_spanish` / `_option` / `_option_spanish`|payment|textbox||
|271|`show_maximum_amount_label`|payment|on_off|N|
|396|`show_cconfile_max_amount`|payment|on_off|N|

#### Message Setting (cat 11)
|id|setting|type|field|default|
|---|---|---|---|---|
|153|`dashboard_reporting_days_limit`|practice|textbox|31|
|154|`dashboard_reporting_records_limit`|practice|textbox|1000|
|155|`dashboard_reporting_combine_locations`|practice|on_off|N|
|448|`read_cancel_flag_from_emr`|practice|on_off|N|
|449|`allow_appointment_cancellation_yosi`|practice|on_off|Y|
|450/451|`patient_custom_email_flag` / `patient_custom_email_field`|practice|on_off/text|N|
|452|`reminder_email_flag`|practice|on_off|N|
|453-456|`first_priority` … `fourth_priority`|practice|dropdown|N|
|201|`set_priority`|practice|dropdown||
|589|`send_reminders_at_appointment_time_only`|practice|on_off|Y|
|592|`check_outstanding_paperwork`|practice|on_off|Y|
|6201|`send_reminders_outside_message_hours`|practice|on_off|N|
|17|`auto_select_flag`|practice|on_off|Y|
|18|`message_days`|practice|checkbox|24,25,26,27,28|
|19|`allow_all_appointments`|practice|on_off|N (Y makes recalibrate a no-op)|
|23|`appointment_fetch_timing`|practice|time|07:00 AM,09:00 PM|
|24|`reminder_send_timing`|practice|time|07:00 AM,09:00 PM|
|25/45|`workflow_mismatch` / `_spanish`|practice|html_editor|Not matching workflow message|
|43/44|`link_expired` / `_spanish`|practice|html_editor|Link expired|
|79|`allow_appointment_frozen_state`|practice|on_off||
|137|`walkin_reminder`|practice|dropdown||
|198|`time_zone`|practice|dropdown||
|199|`attempt_from_emr`|practice|on_off|N|
|200|`custom_field_id`|practice|textbox||
|6154-6156|`patient_custom_time_zone_message` / `_english` / `_spanish`|practice|on_off/html|N|

#### Email And SMS (cat 12)
|id|setting|type|field|
|---|---|---|---|
|54/431|`payment_email_content` / `_spanish`|payment|html_editor|
|55/428|`payment_sms_content` / `_spanish`|payment|sms_textarea|

#### Thank You Message (cat 13) and Checkin General (cat 14) — setting_type `checkin`
|id|setting|field|
|---|---|---|
|146/147/150|`chkin_thankyou_page_title` / `_description` / `_button_caption`|text/html|
|148|`chkin_paperwork_continue_flag`|on_off|
|149/151|`chkin_paperwork_auto_redirect_flag` / `_content`|on_off/textarea|
|152|`chkin_distance_exceed_message`|html|
|138|`chkin_remainder_time_value`|textbox|
|139|`chkin_text_message_content`|html|
|140/141|`chkin_email_subject` / `chkin_email_content`|text/html|
|142/143/144|`chkin_page_title` / `_description` / `chkin_button_caption`|text/html|
|145|`chkin_distance_limit`|textbox|

#### Self check-in — setting_type `selfcheckin`: Self check-in General (15), Intake (16), Payment (17), Card on File (18), Telehealth (19), Check-in (20)
|id|setting|field|default|
|---|---|---|---|
|202|`self_checkin_flag`|on_off|Y|
|203|`emr_self_checkin_flag`|on_off|N|
|204/205/405|`ins_important_notes_flag` / `ins_important_notes` / `_spanish`|on_off/html|N|
|206/207/401|`cancel_or_reschedule_flag` / `_message` / `_message_spanish`|on_off/text||
|208/422|`skip_checkin_message` / `_spanish`|text|Skip and proceed to self-check…|
|220/406|`ins_selfcheckin_message` / `_spanish`|html||
|221/420|`selfcheckin_cta_btn` / `_spanish`|text|Self-check-in|
|222/223/421|`show_why_selfcheckin_message_flag` / `show_why_selfcheckin_msg` / `_spanish`|on_off/html|Y|
|209|`intake_flag` (Intake)|button_group|N|
|210/410|`intake_message` / `_spanish`|html||
|211/411|`intake_process_cta_btn` / `_spanish`|text|Complete Intake process|
|6180|`ins_unsup_custom_message_enabled` (Intake; type practice)|on_off|N|
|6181-6198|`ins_unsup_msg_page`, `_supported`, `_elig_off`, `_elig_on` (+`_es`), `ins_unsup_allow_continue` (on_off N), `ins_unsup_popup_title/_support/_yes/_no` (`_en`/`_es`) — unsupported-insurance messaging|text||
|212|`payment_flag` (Payment)|button_group|N|
|213|`adhoc_flag`|on_off|N|
|214/418|`payment_message` / `_spanish`|html||
|215/419|`payment_process_cta_btn` / `_spanish`|text|Make Payment|
|216|`show_payment_amount_flag`|on_off|Y|
|217|`card_on_file_flag` (Card on File)|button_group|N|
|218/403|`cconfile_message` / `_spanish`|html||
|219/404|`cconfile_process_cta_btn` / `_spanish`|text|Add Card on File|
|225|`show_telehealth_link_flag` (Telehealth)|on_off|N|
|226|`telehealth_appt_types`|search_select||
|224/417|`join_telehealth_cta_btn` / `_spanish`|text|Join Telehealth Meeting|
|227/408, 228/407|`ins_telehealth_message`, `ins_telehealth_important_notes` (+`_spanish`)|html||
|229/409|`ins_telehealth_success_message` / `_spanish` (Check-in)|html||
|230|`send_email_after_checkin_flag`|on_off|Y|
|234/445, 231/447|`email_message_subject`, `email_message_template` (+`_spanish`)|text/html||
|232|`send_text_after_checkin_flag`|on_off|Y|
|233/446|`text_message_template` / `_spanish`|html||
|258|`emr_arrived_status`|on_off||
|293|`selfcheckin_distance_flag`|on_off|N|

#### Survey new page (cat 30)
`enable_survey` (272, on_off), `survey_thankyou_description` (273), `survey_thankyou_button_text` (274) — type practice. Also filed here (type selfcheckin, iPad find-appointment labels): `ipad_appt_check_early_grace_time` (595, N), `ipad_appt_check_early_grace_messge` / `_sp`, `ipad_find_appointment_title`, `ipad_find_result_front_desk_heading`, `ipad_search_appointment_btn`, `ipad_find_my_appointment_btn` (+ `_sp` each).

#### OCR Settings (cat 31) — type `rte_practices_general_settings`, on_off default N
`enable_ocr_for_license_for_practice` (357), `_for_intake` (390), `_for_scheduling` (392); `enable_ocr_for_insurance_for_practice` (345), `_for_intake` (391), `_for_scheduling` (393); `eligibility_source` (6162, dropdown).

#### Message notifications (cat 34) — type `rte_practices_message_settings` (RTE staff emails)
For outcome ∈ {inactive_ineligible, failed, unverified}: `send_staff_email_for_eligibility_is_<outcome>` (on_off N; ids 350/351/353), `staff_email_for_<outcome>`, `subject_for_<outcome>`, `template_for_<outcome>`. `staff_email_for_failed` default is `Y` (data oddity).

#### WorkFlow Settings (cat 35) and Eligibility Settings (cat 32)
RTE workflow settings (type `rte_workflow_setting`, stored per RTE workflow in `rte_config_settings`) plus legacy type `eligibility`.
- WorkFlow: `orbit_location_id` (320), `service_location_npi` (361, default `service_location`), `service_location_id` (343), `npi_enabled` (346 N), `selected_preferred_npi` (365), `default_specific_npi_id` (316), `practice_specific_npi_id` (317), `run_eligibility_for_every_time` (347 N), `run_eligibility_for_insurance_change` (348 N), `run_eligibility_for_new_patient` (356 N), `is_telehealth_workflow` (372 N).
- Eligibility, RTE type: `update_copay_in_emr` (359 Y), `athena_custom_field_type` (325), `orbit_athena_appointment_custom_field_id` (315), `orbit_athena_patient_custom_field_id` (314), `service_copay_type` (371), `service_copay_type_friendly_name` (312), `copay_priority_1` (364), `copay_priority_2` (367), `patient_to_proceed_with_out_of_network_insurance` (355 N), `message_for_out_of_network_patient_to_proceed` / `_sp` (326/438), `message_for_out_of_network_patient_to_stop` / `_sp` (327/439), `friend_name` (313).
- Eligibility, legacy `eligibility` type (**same access names as above exist under both types**): `enable_ocr_npi_mapping` (275 Y), `orbit_provider_npi_id` (276), `update_copay_orbit` (277 Y), `athena_custom_field_type` (278), `orbit_athena_patient_custom_field_id` (268), `orbit_athena_appointment_custom_field_id` (279), `copay_priority_1` (280), `copay_priority_2` (281), `push_eligibility_report_pdf` (282 Y), `enable_service_location` (307 Y), `run_new_change_insurance` (310 Y), `run_new_insurance` (311 Y).

#### Primary Insurance Eligibility (cat 23) and Other Insurance Eligibility (cat 24)
- Legacy `eligibility` type (on_off N unless noted): `run_eligibility` (238 **Y**), `auto_run_eligibility_from_scheduling` (239), `scheduling_make_eligibility_mandatory_for_intake_completion` (255), `scheduling_show_verification_status_before_patient_proceeds` (256), `auto_run_eligibility_from_intake` (240), `make_eligibility_mandatory_for_intake_completion` (241), `show_verification_status_before_patient_proceeds` (242); other-insurance twins: `other_insurance_run_eligibility` (243), `other_insurance_run_eligibility_from_intake` (285), `other_insurance_make_eligibility_mandatory_for_intake_completion` (244), `other_insurance_show_verification_status_before_patient_proceeds` (286), `other_insurance_run_eligibility_from_scheduling` (283), `other_insurance_make_eligibility_mandatory_for_scheduling_completion` (284), `other_insurance_scheduling_show_verification_status_before_patient_proceeds` (287).
- RTE type: `primary_run_eligibility` (362 N), `primary_run_eligibility_for_intake` (363 N), `primary_run_eligibility_for_intake_verification_status` (366 button_group), `primary_run_eligibility_for_intake_verification_message_{inactive_ineligible,failed,unverified}` (+`_sp`), `primary_run_eligibility_for_scheduling` (358 N), `primary_run_eligibility_for_scheduling_verification_status` (369), `primary_run_eligibility_for_scheduling_verification_message_{inactive_ineligible,failed,unverified}`, headers `primary_ins_setting_header_1..3`; other: `other_run_eligibility` (354), `other_run_eligibility_for_intake` (344), `other_run_eligibility_for_intake_verification_status` (370), messages (+`_sp`), `other_run_eligibility_for_scheduling` (352), `other_run_eligibility_for_scheduling_verification_status` (368), messages, headers `other_ins_setting_header_4..6`. **Setting 328 `other_run_eligibility_for_scheduling_verification_message_unverified ` has a trailing space.**

#### Eligibility Message notifications (cat 33) — legacy `eligibility`
`send_staff_notification_if_insurance_inactive_or_ineligible` (250 N), `staff_email_insurance_inactive_or_ineligible` (251), `inactive_ineligible_message_email_subject` (289), `inactive_ineligible_message_email_content` (252), `send_notification_if_insurance_verification_failed` (253 N), `staff_email_verification_failed` (254), `failed_message_email_subject` (290), `failed_message_email_content` (291).

#### Ipad Settings (cat 37, 43 live) — type selfcheckin
Flags: `enable_quick_checkin` (6129 N), `quick_checkin_reminder_template` (6133 dropdown), `self_checkin_ipad_flag` (381 N), `walkin_self_checkin_flag` (594 N), `emr_start_registration_start_checkin_2fa` (375 Y), `emr_complete_all_registration_complete_checkin` (376 Y), `insurance_required_to_proceed_flag` (400 Y).
Text: `quick_checkin_ipad_landing_pending_work` / `_no_pending_work`, `ipad_appt_check_grace_time`, `ipad_appt_check_grace_messge`, `ipad_front_desk_footer_msg`, `ipad_appt_search_success_title` / `_desc`, `ipad_appt_search_error_title` / `_desc`, `ipad_thank_you_screen_text`, `ipad_2fa_sms_content`, `ipad_2fa_mail_subject` / `_content`, `ipad_2fa_otp_code_expiry` (text ones + `_spanish`), `self_checkin_cancel_button_{caption,title,description}` and `self_checkin_reschedule_button_{caption,title,description}` (+`_spanish`; ids 6165-6176).

#### Ipad Text (cat 38, 63 live) — type selfcheckin, labels
Flag: `display_ondemand_button_in_ipad` (470 N). Labels (each with `_sp`): `welcome_page_title_ipad`, `welcome_page_footer_text`, `i_have_appointment_button_title_ipad` / `_description_ipad`, `i_dont_have_appointment_button_title_ipad` / `_description_ipad`, `i_dont_have_appointment_page_first_name` / `_last_name`, `ondemand_button_title_ipad` / `_description_ipad`, `ondemand_page_title_ipad`, `ondemand_no_match_title_ipad` / `_description_ipad`, `ondemand_already_completed_title_ipad` / `_description_ipad`, `appointment_already_completed_title_ipad` …, `payment_footer_text`, `block_walkin_title`, **`Block Walkin Description`** (559 — access name with spaces and capitals), `block_walkin_description_sp`, `slot_selection_page_title` / `_notes`, `thank_you_page_walkin_after_threshold_title` / `_description`.

#### Wait Time Landing Page Labels (cat 39) — type practice, default N
`wait_accept_page_heading`, `wait_accept_description_heading`, `wait_accept_description`, `wait_accept_start_paperwork_btn`, `wait_accept_footer`, `wait_reject_page_heading`, `wait_reject_description_heading`, `wait_reject_description`, `wait_reject_rejoin_btn`, `wait_reject_additional_notes`, `wait_reject_footer`, `wait_text_landing_page_heading`, `wait_text_landing_accept_queue_btn`, `wait_text_landing_exit_queue_btn`, `wait_text_landing_footer_for_decreased`, `wait_text_landing_footer_for_increased`, `wait_link_expired` (ids 6111-6127).

#### Orphan
`send_adhoc_to_mmd` (235) points at category_id 22, which does not exist.

### 3.3 Page-level settings — `yosi_cms.master_page_setting` (stored as columns on `practice_page`)
`display_menu_title`, `page_description`, `page_active_flag`, `page_prefill_flag`, `summary_page_flag`, `page_skip_flag`, `display_page_for_flag`, `apply_to_other_page_flag`, `pdf_pages_flag`, `additional_filter_flag`, `age_condition_flag`, `gender_condition_flag`, `returning_patient_flag`, `walkin_appointment_type_flag`, `walkin_provider_flag`, `walkin_workflow_flag`, `data_validation`, `selfie_card_side`, `selfie_custom_text`, `policy_decline_option_flag`, `policy_athena_location`, `policy_text`, `thank_you_display_button_flag/_text/_link`, `thank_you_custom_text(_ipad)`, `auto_add_question_flag`, `encounter_id_search_flag`, `form_id_search_flag`, `policy_information_verified`, `policy_expired_months`, `disable_ipad_flag`, `disable_web_flag`, `intera_fetch_question_flag`, `intera_send_emr_flag`, `skip_esign_page`, `change_policy_button_text_flag`, `policy_agree_button_text(_sp)`, `policy_decline_button_text(_sp)`, `medpod_consent_flag`, `medpod_consent_expired_months`, `ros_mandatory_option_flag`, `walkin_slot_additional_provider_flag`, `auto_table_question_flag`. `practice_page` also has `enable_privacy_information`, `is_schedule_insurance_flag`; the OD copy adds `ondemand_enabled`, `is_enable_flag`, `is_additional_sign`, `enable_collect_predefined_amount`.

### 3.4 Self-scheduling settings — `yosi_selfschedule.master_practice_setting` (on/off ones, field_type 23)
Categories: 1 scheduling_url, 2 qualify_questions, 3/17 branding_color, 4/16 display_message, 5 schedule_question, 6 schedule_appointmenttype, 7 schedule_provider, 8 location_mismatch_msg, 9-11 (blank), 12 address_and_mapview, 13 state_scheduling_url, 14 scheduling_flow_setup, 15 scheduling_links_setup, 18 post_scheduling_flow, 19 general_settings, 20 wait_time_queue_settings, 21 booking_restrictions.
- Scheduling Provider: `schedule_screening_question_pdf_flag` N, `schedule_notification_template_flag` N, `sync_showfrozenslots` N, `time_zone` Y, `sync_provider` Y.
- Scheduling Flow Setup (all N): `appointment_type_setup_flag`, `appointment_type_qualify_question_flag`, `appointment_type_payment_flag`, `locations_setup_flag`, `location_qualify_question_flag`, `location_payment_flag`, `earliest_available_timeslot_flag`, `three_earliest_available_timeslot_flag`, `provider_setup_flag`, `provider_qualify_question_flag`, `provider_payment_flag`, `promote_provider_earlier`, `provider_earlier`.
- Scheduling Links Setup (N): `global_schedule_flag`, `global_qualify_question_flag`, `group_schedule_flag`.
- Display Messages: `inactive_patient_disallow_schedule` N, `email_notification_flag` N, `appt_type_email_notification_flag` N.
- Post-scheduling flow: `insurance_flag`, `patient_secondary_insurance_information_flag`.
- General Settings: `cancel_reschedule_flag`, `location_info_bar_flag` Y, `enable_appointment_review_flag` N, `google_tag_manager_flag` N, `timezone_flag`, `provider_sync_flag`, `show_start_checkin_flag` Y, `enable_floating_providers` N, `enable_browser_access_flag`, `patient_duplicate_appt_flag` N, `patient_multi_appt_flag` N, `google_business_flag` N, `provider_sync_group` N, `bot_protection` N, `enable_non_provider_telehealth_appointment`, … (list truncated; query the table for the rest). **Several on_off rows have a long timezone sentence as default_value** (data bug; treat as N).


---

## 4. Lookup tables (master_* and status maps)

### 4.1 `yosi_cms.master_page_category` (page types; `practice_page.page_category_id`)
| id | category_name | page_access_name | source | notes |
|---|---|---|---|---|
| 1 | Custom | custom | registration | |
| 2 | Walkin Create Appointment | walkin_create_appt | registration | |
| 3 | Walkin Visit Type | walkin_visit_type | registration | |
| 4 | Patient Verification | verification | registration | |
| 5 | Patient Verification Walkin | verification_walkin | registration | |
| 6 | Demographics | demographics | registration | |
| 7 | Insurance | insurance | registration | |
| 8 | Guarantor | gaurantor (sic) | registration | |
| 9 | Care Team | careteam | registration | |
| 10 | Health History | healthhistory | registration | |
| 11 | Policy | policy | registration | "Consent and policy" |
| 12 | E-Sign | esign | registration | |
| 13 | ROS | ros | registration | |
| 14 | HPI | hpi | registration | |
| 15 | Screening | screening | registration | |
| 16 | Social History | socialhistory | registration | |
| 17 | GYN | gyn | registration | |
| 18 | Thank You | thankyou | registration | |
| 19 | Select Workflow | workflow_select | registration | |
| 20 / 29 | GAD-7 (intra) / GAD-7 | gad7 | registration | **same access name twice** |
| 21 | OARS (intra) | oars | registration | |
| 22 / 43 | PCL-5 (intra) / PCL-5 | pcl5 | registration | **same access name twice** |
| 23 / 27 | PHQ-9 (intra) / PHQ9 | phq9 | registration | **same access name twice** |
| 24 | BARC10 | barc10 | registration | |
| 25 | AAQ | aaq | registration | |
| 26 | DTS | dts | registration | |
| 28 | PHQA | phqA | registration | |
| 32 | PHQAA | phqAA | registration | |
| 30 | Payment | payment | ondemand | |
| 31 | Card On File | card_on_file | ondemand | |
| 33 | List Of All Screeners | list_of_all_screeners | ondemand | deleted |
| 34 | Consent Forms | consent_forms | ondemand | |
| 35 | Custom Form | custom_form | ondemand | deleted |
| 36 | Review Of Systems | review_of_systems | ondemand | deleted |
| 37 | Insurance Image Upload | insurance_image_upload | ondemand | |
| 38 | License Image Upload | license_image_upload | ondemand | |
| 39 | Document Upload | document_upload | ondemand | |
| 40 | RAS8 | ras8 | registration | |
| 41 | Additional Health History Information | additional_health_history | registration | |
| 42 | MBC-Form | mbc-form | registration | |
| 44 | SDoH | sdoh | registration | |
| 45 | Child PTSD | childpdsd (sic) | registration | |
| 46 | Athena Consent | athena_consent | registration | CTS-1612; patient API treats as `policy` |
| 47 | Pain Diagram | pain_diagram | registration | |

### 4.2 `yosi_cms.master_question_type` (`master_question.question_type_id`)
1 custom · 2 create_appointment · 3 visit_details · 4 verification · 5 demographics · 6 insurance · 7 guarantor · 8 careteam · 9 healthhistory · 10 policy · 11 esign · 12 thankyou · 13 workflow_select (eMD). (0 / NULL also occur: 226 rows.)

### 4.3 `yosi_cms.master_field_type` (question and setting field types)
1 textbox · 2 searchtextbox · 3 textarea · 4 textarea2 (Information Text) · 5 radio · 6 checkbox · 7 dropdown · 8 searchdropdown · 9 search_select · 10 html_editor · 11 numeric · 12 button · 13 password · 14 date · 15 time · 16 date_time · 17 email · 18 file · 19 image · 20 range · 21 reset · 22 phone · **23 on_off** · 24 ssn · 25 zipcode · 26 selfie · 27 id_card · 28 insurance_card · 29 signature · 30 city_state · 31 opt_in · 32 opt_in_insurance · 33 opt_in_guarantor · 34 opt_in_ros · 35 html · 36 heightdropdown · 37 weightbox · 38 irelandphone · 39 future_date · 40 textbox_with_skip_option · 41 HSN_addmore · 42 visit_specific_copay_mapping · 43 color_select_box · 44 opt_in_html · 45 opt_in_link · 46 group_select · 47 driver_license · 48 button_group · 49 from_time · 50 sms_textarea · 51 multi_select_dropdown · 52 group_select_with_search · 54/55 cross_provider_group_config (duplicate). (`yosi_selfschedule.master_field_type` is a separate 48-row list.)

### 4.4 Small yosi_cms lookups
| Table | Values |
|---|---|
| `master_language_setting` | 1 english/en (emr_ref_id eng) · 2 spanish/sp (spa) |
| `master_gender` | male · female · both |
| `master_insurance_type` | 1st · primary |
| `master_condition` (age/page conditions) | `>` · `==` · `<` · `>=` · `<=` |
| `master_time_measure_types` | days · months · years |
| `master_credit_card_type` (`credit_cards_accepted`) | 1 Amex · 2 Visa · 3 Mastercard · 4 Discover |
| `pms_messaging_option` (message timing) | day_before_appointment · immediate_scheduled · scheduled_appointment (day-of) · time_before_appointment |
| `master_payment_gateway` / `master_payment_gateway_cc_onfile` | per emr_id: `cardconnect` (all EMRs), `athenacollector` (emr 1), `worldpay` (emr 1, 13, 15, 17, 19, 20). Setting `payment_gateway` default 1 |
| `master_pdf_pages` (emr 9 RevEHR splits) | demographics · insurance · reason_for_visit · HistoryofPresentIllness · ReviewofSystems · Medications · PastFamilyandSocialHistory · scaninsurance · scanlicense · selfie |
| `master_practice_setting_category` | see §3.2 headings (37 rows) |
| `master_feature` | §3.1 |
| Larger (query as needed) | `master_page_section` 1,172 · `master_endpoint` 135 (per EMR push endpoints) · `master_pdf_location` 128 · `master_emr_metadata` 4,345 · `pms_template_key` 69 (message placeholders) · `placeholder_tags` 67 · `pms_action_condition` 75 · `pms_master_landing_page_setting` 63 · `master_selfschedule_question` 37 · `master_screener_condition` 15 · `master_products` 32 (Capsule) · `payment_gateway_keyword` 169 · `payment_error_code` 17 |
| Per-practice "masters" (EMR meta, big) | `master_appointment_type` 56K, `master_provider` 38K, `master_question` 279K (§2.3) |

### 4.5 `yosi_emr` status maps (per emr_id)
`emr_appointment_status` (`appointment_status_value` = display; `[conf]` = confirmed_status Y, `[chk]` = validate_checkin_flag Y):

| emr_id | values |
|---|---|
| 1 Athena | f Future[conf], o Open[conf], 2 Check-in[conf], 3 Check-out, 4 Charge Entered[conf], x Cancelled, pending SingleInvite-Active[conf], (blank) Rescheduled / Confirmed |
| 7 Cerner | booked[conf], pending, arrived, checked-in, fulfilled, noshow, cancelled |
| 13 Elation | Scheduled, Confirmed, Checked In[conf], In Room[conf], In Room - Vitals Taken[conf], With Doctor[conf], Checked Out[conf], Billed, Not Seen, Cancelled, pending |
| 15 MicroMD | BOOKED[conf], CONFIRMED[conf], ARRIVED[conf], CHECKIN, CHECKOUT, NOSHOW, MOVED, DELETED, CANCELLED, pending[conf] |
| 17 AdvancedMD | 0 Made, 1 Arrived[conf], 3 Seen[conf], 10 Cancelled, 11 Deleted, 12 No Show, pending[conf] |
| 19 UrgentIQ | 0 Pending, 1 Confirmed[conf], 2 Booked, 3 Cancelled, 4 NoShow, 6 Visit Completed[conf], 8 Visit CheckOut[conf], 9 Visit Discharged[conf], 10 Visit Cancelled[conf], 11 Ready For Discharge[conf] |
| 20 ModMed | booked[conf], pending, checked-in, cancelled |
| 100 Yosi | pending Invited[conf], Confirmed (twice: "With Paper work"[conf][chk] and "Only"), Cancelled |

`emr_invite_status` (which EMR statuses create an invite): 1 `f` (and != cancelled) · 2 Not Confirmed · 3 Scheduled · 5 Booked/Pending · 7 booked/BOOKED/CHECKEDIN · 9 `0` · 11 Booked · 13 Scheduled/Confirmed · 15 BOOKED/CONFIRMED · 17 `0`/Pending · 21, 22 Scheduled/Confirmed(/ReminderSent) · 100 new/pending (!= canceled).
`emr_active_appointment_status`: 1 f,3,2,pending · 13 Scheduled,Confirmed · 15 BOOKED,Invited,Confirmed,pending,scheduled · 17 0,pending · 19 0,1,2,3 · 20 arrived,booked,checked-in,cancelled,pending,Scheduled · 21 Scheduled…Rescheduled · 100 f,pending,Invited (others in table).
`emr_process_status` (processInvite exclusions): global (emr NULL) != Cancelled/Rescheduled; 2, 5, 7 have own exclusion lists (Cerner excludes cancelled, arrived, RESCHED, DELETED, BLOCKED, COMPLETED, NOSHOW…).
`emr_invite_cancellation_rules`: emr 7 `Cancelled` → invite_and_appointment; emr 19 statuses 2-13 → invite_only.
`yosi_cms.emr_invite_status` (6 rows) is a separate, smaller copy.

### 4.6 Code values seen in data
| Column | Values (QA counts) |
|---|---|
| `yosi_emr.short_url.invite_type` | 1 invite email (39.7K) · 2 invite SMS (37.4K) · 3 dashboard/copy patient link with pid/psource/paper params (6.3K, inferred) · 4 payment link (`payment`, `enable_cc_on_file` params; 6.3K, inferred) · 5 self check-in (`landing.php`, `patient_self_checkin=Y`; 20.7K; also reused for `invoice/invoice_N.pdf` links) · 6 / 7 PVS survey email / SMS (qasurvey host) · 0 survey link (qasurvey; 3.6K) · 15 payment / card-on-file link (4.4K, inferred) · 16 stay-in-queue accept/reject (`stay_in_queue`) · 17 walk-in consent link (`counter` max 3) · 8-13 review links (code, none on QA) |
| `yosi_emr.ondemand_short_url.invite_type` | 1 email · 2 SMS |
| `yosi_tracking.emr_push_results.status` | completed 13,216 · failed 127 · started 1 |
| `yosi_tracking.emr_push_results.type` | '' intake (12,463) · encounter 574 · cerner 156 · chartalert 145 · self_check 6 |
| `emr_push_results.emr_id` | 1 (9,983) · 19 (1,482) · 13 (1,038) · 17 (469) · 7 (297) · 20 (41) · 21 (31) |
| `yosi_tracking.emr_push_results_ondemand.type` | '' 1,636 · encounter 183 (no status column) |
| `yosi_ondemand_forms.invite.invite_status` | Incomplete 1,250 · Started 774 · Completed 914 (the code map said "Not Completed": the data says **Incomplete**) |
| `yosi_emr.emr_invite.invite_type` | messaging workflow name text (Default Workflow, '' = Athena self-schedule / none, …) |
| `yosi_cms.page_workflow_appttype_provider.ref_type` | workflow 3,294 · appttype 155 · provider 16 |
| `yosi_tracking.email_tracking.status` | always blank on QA (not usable as delivery evidence) |

### 4.7 Self-scheduling lookups (`yosi_selfschedule`)
- `master_workflow_types` (payment workflows): 1 adhoc · 2 cconfile · 3 collect_insurance · 4 collect_copay · 5 pastdue.
- `master_condition_items` (booking restrictions): primary: patient_id, patient_age, outstanding_balance, emr_custom_field; secondary: appointment_type_id, provider_id, practice_id, triage_question.
- `master_condition_operators`: between, equals, not_equals, greater_than_or_equal_to, less_than_or_equal_to, is, matches, is_empty_in_emr, is_not_empty_in_emr, is_not_match_with_emr.
- `emr_hold_reasons` (10), `emr_consent_forms` (10), `timezone_list` (111).

### 4.8 Walk-in queue settings — `yosi_selfschedule.master_queue_settings` (defaults)
early_grace_time 10 · late_gracetime 10 · buffer_in_minutes 5 · baseline_walkins_per_hour 2 · observed_walkins_in_hours_no_need 1 · surge_freeze_in_minutes 15 · surge_damping_alpha 0.5 · surge_max_min 30 · timeframe_threshold_in_minutes 60 · emr_slot_size_count 10 · save_my_spot_interval 15 · wait_time_display_threshold 15 · eta_display_roundoff 15 · eta_freeze 10 · eta_change_threshold 10 · increased_wait_time 10 · decreased_wait_time 10 · location_status Y · exam_started_threshold 600 · monitor_refresh_interval 5 · monitor_swap_interval 20 · dashboard_wait_time_refresh_interval 30 · selected_waittime_type `virtual_qu…` · JSON lists: active_providers_details, priority_visits_details, extra_capacity_schedule, practice_closures · messages: closed_message, no_wait_time_message, provider_unavailable_message.

### 4.9 `yosi_customer_config` lookups
- `master_addon`: 1 Patient Registration and Messaging · 2 Scheduling · 3 Reputation Management · 4 Messaging · 5 Arrival/CheckIn (`practice_addon.addon_id`).
- `master_message_type`: 1 reminders only · 2 appointment confirmation · 3 registration/intake messages.
- `master_communication_type`: 1 immediately after scheduling · 2 two days before · 5 one day before · 8 three days before · 3/6/9 "this many days before" · 4/7 do not send a second/third message.
- `master_page` (10, per emr_id), `master_email_template` (31), `master_survey_*` (small).

### 4.10 `yosi_app` clinical masters (synced from EMR, per emr_id/practice_id)
`master_allergy` 216K, `master_medication` 555K, `master_pharmacy` 287K, `master_past_medical_history` 125K, `master_surgical_history` 89K, `master_vaccinations` 71K, `master_pcp` 59K, `master_family_history` 28K, `master_athena_custom_question` 7K, `master_race` 4.7K, `master_language` 2K, `master_reason_for_visit` 664, `master_allergy_reaction` 739, `master_maritalstatus` 448, `master_ethnicity` 316, `master_relationship` 82, `master_allergy_severity` 81, `master_state` 65, `master_referal_source` (sic) 18; relationship lists `emergency_/guarantor_/insurance_/history_relationship`, `relationship` (1,029); `athena_copay_type` 32; `zipcode_city_state` 41K.

---

## 5. Table lists per schema (non-obvious tables; ~rows)
Noise to ignore everywhere: `auth_*`, `django_*`, `SequelizeMeta`, `*_copy*`, `*_backup`, `*_test`, `*_old`, `*_coppyy`/`*_copyy`, `practice_new`, `practice_backup`.

### 5.1 yosi_emr (340)
| Group | Tables (~rows) |
|---|---|
| Core | `practice` 569 · `emr_patient` 49K · `emr_appointment` 82K · `emr_invite` 64K · `emr_invite_additional_data` 0 · `emr_appointment_rematch` 136 · `emr_scheduling_appointment` 22 · `emr_patient_additional_fields` 13K · `emr_patient_custom_field` 1K · `emr_patient_provider` 735 · `emr_insurance_details` 32K · `emr_patient_chart_alert` 77 · `emr_invite_dob_attempt` 1.1K · `emr_chat_dob_attempt` 11 · `self_checkin_status` 1.1K · `patient_same_day_appointment` 73 |
| Clinical cache | `emr_social_history` 1.4M · `emr_obgyn_history` 514K · `emr_pcp` 6K · `emr_family_history` 2.9K · `emr_medical_history` 2K · `emr_allergy` 2K (+`_reaction_severity`, `_additional_data`) · `emr_medication` 1.9K · `emr_pharmacy` 1.5K · `emr_surgical_history` 1.4K · `emr_vaccinations` 854 · `emr_referring_provider` 545 · `emr_ocular_histroy` (sic) 0 |
| Links | `short_url` 120K · `ondemand_short_url` 4K · `yosichat_short_url` 470 |
| Status maps | `emr_appointment_status` 46 · `emr_active_appointment_status` 44 · `emr_invite_status` 26 · `emr_process_status` 21 · `emr_invite_cancellation_rules` 2 · `appointment_cencel_reason` (sic) 20 |
| Staff / access | `practice_staff` 684 · `staff_multi_practice` 699 · `staff_multi_practice_ycc` 480 · `practice_staff_module_configs` 465 · `practice_staff_old_pwd` 169 · `staff_session_audit_log` 1.4K · `onboard_access` 139 · `onboard_portal_logs` 4.2K · `customer_support_team` 6 · `support_portal_users` 2 · `okta_sso_*`, `azure_sso_credentials` · `ycc_tablist` 14 / `ycc_tablist_staff` 32 · `patient_twofa_otp` 88 · `ipad_patient_otp` 1.6K |
| Payment | `practice_payment_pastdue` 16K · `practice_payment_user` 16K · `practice_payment` 1.7K · `_mapping` 1.7K · `_billingaddress` 1.7K · `_reminder_log` 1.8K · `_cc_agreement` 731 · `_athena_push` 33 · `adhoc_payment_history` 3.3K · `_refund`, `_plan_option`, `_commission_log` 0 · `service_codes` 204 |
| YosiChat | `dashboard_communication_en` 10K · `_conversations` 2.5K · `_status` 2.6K (+`_history`) · `_settings` 2.3K · `dashboard_communication` 771 · `_bulk_message*` · `_template` 117 · `_ooo_template` 228 · `_translated_messages` 336 · `_message_settings` 88 · `_bussiness_hours` (sic) 126 · `_practice_vacation` 121 · `_press_to_text_*` · `patient_initial_messages` 1.1K · `master_secure_message_content` 167 · `master_google_translate_language` 194 · `yosichat_master_actions` 11 · `yosichat_web_sessions` 105 · `chat_view` (view) |
| Survey / reputation | `post_visit_survey_*` (invites 1.9K, answers 1.9K, questions 955, appoinment_types 3.8K) · `practice_post_visit_survey_config` 125 · `social_media_reviews` 18K · `survey_questions` 13 · `patient_survey_*` |
| Notifications / TXN / MRA | `practice_notifications` 7.5K · `txn_notification_events` 666 / `_state` 777 / `_log` 257 / `_activation` 33 / `_runs` 9 · `mra_cycle` 604 · `emr_mra_hold_window` 1K · `bulk_invite_alert` 1.2K |
| Queue / walk-in | `queue_snapshots` 302K · `queue_snapshots_appts` 244K · `patient_queue*` · `walkin_appointment_slots` 39 · `future_appointment_sync` 36 |
| Athena | `athena_department` 216 · `athena_appointment_slots` 709 · `athena_subscription_requests` 271 · `athena_webhook_subscriptions` 40 · `athena_topic_subscriptions` 11 · `athena_webhook_locations` 4 · `athena_tokens`, `athena_client_tokens` (secrets) · `emr_practice_privacy` 1 · `athena_lambda_*`, `athena_cron_practices`, `athena_practice_subscriptions` 0 |
| Other EMRs | AdvancedMD `advancedmd_*` (blocksandholds 314, column_blocksandholds 526, image_categorylist 30) · Cerner `cerner_*` · Elation `elation_*` (appointment_events 48, webhook_models 36) · Epic `epic_*` · MicroMD `micromd_*` (appointment_slots 847, xml_tag_attribute_value 171), `mmd_*` · ModMed `modmed_*` · UrgentIQ `urgentiq_webhook_requests` 74K, `visits` 19K, `visit_events` 13K · Tebra/Eclipse credentials · `frozen_slots_by_api` 152 |
| Config / infra | `meta_endpoints` 1K · `emr_credintial` 17 · `aws_resgistration_app_urls` 44 (per-env API URLs) · `aws_outh_tokens_logs` 31K · `practice_location` 699 · `practice_calendar_details` 8.6K · `practice_self_scheduling_setting` 1.9K · `practice_scheduling_notification_email_list` 184 · `practice_invite*` · `practices_location_group` 15 · `master_location_groups` 5 · `master_states` 51 · `insurance_group` 345 / `insurance_master` 5.8K · `capsule_eligible_patient_details` 134 · `eligible_results` 463 · `dashboard_appointment_notes` 142 · `pdf_download_tracking` 156 · `practice_zoho_*` |

### 5.2 yosi_cms (201)
| Group | Tables (~rows) |
|---|---|
| Settings / features | `practice_setting` 199K · `master_practice_setting` 615 · `_category` 37 · `_option` 330 · `practice_features` 41K · `master_feature` 68 · `default_practice_setting_mapping` 2.5K (+`_for_rte` 18) · `setting_portal_practice_setting` 15 · `practice_internal_notes` 10 |
| Pages / questions | `practice_page` 9.3K · `page_section_mapping` 21K · `page_question` 109K · `master_question` 279K · `question_option` 108K · `question_conditional_question` 17K · `question_emr_custom_field_setting` 103K · `page_emr_custom_field_setting` 4K · `page_question_policy` 664 · `page_question_score_mapping` 1.3K · `patient_response_conditions` 449 · `emr_alert_text_config` 49 · `language_dynamic_fields` 1.2K (column `Practice_id` capitalised) · `master_page_section` 1.2K · `master_page_setting` 47 · `default_page_*_mapping` · `clone_*_mapping` |
| Workflow groups | `workflow_group` 494 · `work_flow_group_appointment` 16K · `work_flow_group_provider` 19K · `page_workflow_appttype_provider` 11K |
| EMR meta | `master_appointment_type` 56K · `master_provider` 38K · `master_emr` 22 · `master_emr_metadata` 4.3K · `master_endpoint` 135 · `emr_field_mapping` 792 · `privia_athena_provider_appointment_type` 47 · `practice_cross_provider_group_config` 26 · `practice_appointment_type_cancel_settings` 118 |
| PDF | `practice_pdf_setting` 16K · `page_pdf_page` 22K · `master_pdf_location` 128 · `pdf_custom_field_setting` 12K · `pdf_custom_field*`, `pdf_field_mapping` |
| Messaging | `pms_practice_workflow` 1.2K · `_messaging` 11K · `_appointment_type` 24K · `_providers_list` 3.2K · `_landing_page_setting` 77K · `_setup_activity` 5.4K · `pms_practice_messaging_template` 6.8K · `practice_messaging_templates` 1.1K · `practice_email_settings` 557 · `practice_tele_health_setting` 32 · `txn_notification_rule_sets` 38 / `_templates` 48 |
| RTE / MRA / scheduling | `rte_config` 27 · `rte_config_settings` 1.2K · `rte_config_appointment_type` 644 · `rte_config_provider` 429 · `mra_groups` 99 · `mra_group_appointment_types` 599 · `mra_group_templates` 464 · `selfschedule_question` 18K |
| Portal / misc | `cms_portal_user` 212 · `portal_log` 66K · `outh_tokens` 13K · `practice_custom_data_transfer` 11 · `product_*` (Capsule) · `athena_screening_template_and_question` 15 · `pain_diagram_*` |

### 5.3 yosi_app (77)
`patient_custom_page_answer` 221K · `invite_page` 159K · `idont_value_flag_answer` 122K · `patient_invite_processed_pages` 44K · `patient_invite_page_mapping` 39K · `patient_metadata` 15K · `patient_detail` 12K · `self_schedule_pdf` 10K · `patient_insurance` 7.6K · `ondemand_patient_invite_page_mapping` 7.6K · `ondemand_invite_page` 5.5K · `patient_checkin` 5.1K · `rte_patient_data` 2K · `patient_allergy_severity_reaction` 1.8K · `patient_athena_cc_payment` 569 · `pain_diagram_page_event` 425 · `patient_pain_area` 380 · `ipad_version_history` 257 · `appointment_reason_for_visit` 120 · `patient_guardian` 67 · `rescheduled_appointment_invites` 12 · `unsubscribe_patient_list` 2 · masters §4.10. Empty: `patient_covid_pdf`, `patient_vaccine_questionnaire`, `patient_worker_comp`, `patient_speciallist` (sic), `patient_checkin_encounter_repush`.

### 5.4 yosi_tracking (81)
`emr_appointment_tracking` 394K · `emr_patient_tracking` 325K · `bandwidth_apicall_logs` 65K · `invite_tracking` 62K · `email_tracking` 58K · `cron_invite` 37K · `cron_tracking` 32K · `emr_patient_additional_fields` 31K · `invite_email_sms_tracking` 27K · `emr_payment_tracking` 26K · `updatepdfpageids_api_tracking` 18K · `paperwork_tracking` 18K · `cerner_api_request_tracking` 17K · `pdf_failure_logs` 14K · `emr_push_results` 13K · `cerner_validation_request_tracking` 13K · `emr_booked_appointment_tracking` 6.4K · `pci_server_log` 4.9K · `pages_details_tracking` 4K · `elation_webhook_tracking` 3.8K · `selfscheduling_log` 3K · `cancel_appointment_tracking` 1.6K · `emr_push_results_ondemand` 1.4K · `capsule_api_tracking` 933 · `dashboard_tracking` 830 · `selfcheckin_email_tracking` 655 · `emr_payment_reminder_tracking` 348 · `invite_open_click_tracking` 281 · `athena_phone_message_push` 142 · `lambda_audit_logs` 97 · `cron_update_function_tracking` 95. Empty on QA (don't rely on them): `registration_tracking`, `reporting_tracking`, `portal_tracking`, `postvisit_tracking`, `emr_tracking`, `bandwidth_sms_tracking(_en)`, `yosi_push_results_tracking`, `revehr_*`, `micromd_*_process`, `epic_*`, `sso_login_logs`, `webhook_history`, `s3_failure_tracking`.

### 5.5 yosi_ondemand_forms (31)
Config mirror: `practice_page` 6.6K, `page_section_mapping` 6.2K, `page_question` 58K, `question_option` 52K, `question_conditional_question` 5K, `question_emr_custom_field_setting` 68K, `page_emr_custom_field_setting` 2.9K, `page_pdf_page` 19K, `page_question_policy` 285, `practice_setting` 1K, `default_page_setting_mapping` 210, `master_page_setting` 72, `practice_page_order_setting` 15, `screeners_list` 2, `policy_consent_prefill` 155. Runtime: `invite` 2.8K, `invite_pages` 4.5K, `invite_log` 2.3K, `practice_ondemand_messaging_settings` 7.1K (+ `master_ondemand_messaging_settings` 68), `practice_ondemand_email_settings` 1. Empty: `od_users`, `od_user_multi_practice`, `invite_custom_question`, `emr_patient_data`, `emr_policy_custom_question`, `pdf_pagelayer`, `policy_consent_fields`.

### 5.6 yosi_selfschedule (70)
`elation_provider_availabilities_history` 44.4M (avoid full scans) · `patient_schedule_qualification_answer` 43K · `practice_setting` 21K · `question_conditional_question` 20K · `patient_schedule` 17K · `practice_question` 9.8K · `schedule_payment` 7.8K · `widget_link` 5.5K · `athena_appointment_freeze` 3.7K · `privacy_consent_validity` 3K · `question_option` 2.8K · `athena_provider_validation_log` 1.2K · `appointment_referral_sources` 1K · `default_practice_setting_mapping` 622 · `urgentiq_appointment_freeze` 670 · `restriction_evaluation_logs` 509 · `elation_booked_slots` 459 · `elation_appointment_freeze` 412 · `athena_freeze_unfreeze_log` 370 · `payment_*` (workflow 97, types 386, qualify_question 387, appointment_types 354, provider 313, locations 156) · `appointment_type_override_settings` 340 · `elation_provider_availabilities` 311 · `mmd_appointment_freeze` 277 · `practice_queue_settings` 240 · `scheduler_workflows` 230 · `scheduler_consent_map` 209 · `master_practice_setting` 182 · `default_question_mapping` 172 · `configured_restrictions` 165 · `advancedmd_appointment_freeze` 146 · `privacy_consent` 96 / `_details` 84 · `non_provider_telehealth` 78 · `condition_item_emr_map` 56 · `cerner_appointment_freeze` 39.

### 5.7 Small schemas
- `yosi_customer_config`: `practice_message_appointment_type` 17K, `practice_message_communication` 7K, `practice_page_completion` 3.3K, `practice_message_type` 2.5K, `portal_log` 2.7K, `master_location` 1.8K, `practice_addon` 827, `user_location` 617, `practice_user` 510, `practice_setting` 419, `practice_location` 277, `data_change_log` 141; `practice_registation` (sic), `practice_registration_page*`, `practice_schedule*`, `practice_survey`, `practice_detail` empty.
- `yosi_practice`: `practice` 853, `doctors_practice` 552, `practice_ipad_yosicode` 211, `specialty` 180, `sub_specialty` 57, `practice_tab_question_answers` 64, `ptactice_tab_questions` (sic) 39, `practice_tabs` 5; the rest are empty legacy.
- `yosi_webhook`: `yosi_open_api_request_log` 333, `athena_fetch_queue` 298, `athena_webhook_event_tracking` 289, `yosi_webhook_*` (delivery_attempt / emitted_events / usage_records 119 each, customer_event 23, master_event 8, customer_config 4), `athena_api_fetch_tracking` 113, `athena_webhook_tokens` 14, `yosi_open_api_key` 2 (secret).
- `yosi_forms` / `yosi_forms_card_aggrement`: `form_bucket`, `manager_bucket`, `practice_form` (701 / 596), `review_later`, `second_validation_form`, `requested_form`, `sample_form`, `user_portal` (`ActiveFlag`), `portal_log`. PKs are `Id` (capital I).

---

## 6. Gotchas

**Access**
- Grant covers `yosi\_%` only. `ycc_dashboard` gives "SELECT command denied"; `page_cms` / other non-`yosi_` schemas are not visible. Page CMS data lives in `yosi_cms`; YCC users/roles do not exist in any readable schema.
- `yosi_hrms` is readable but is an unrelated HR app with employee data. Don't query it.
- The MCP tool rejects multi-statement text. A literal `;` inside a string (e.g. `GROUP_CONCAT(... SEPARATOR '; ')`) trips that check, so use another separator. `GROUP_CONCAT` truncates at 1,024 chars.

**PHI / secrets in plain columns (never SELECT them)**
- `yosi_tracking.invite_tracking` stores `patient_first_name`, `patient_last_name`, `patient_email`, `patient_phone`, `patient_dob`, `patient_gender` in plain text. `email_tracking.email/content` and `bandwidth_apicall_logs` payloads hold contact data too.
- `yosi_emr.short_url.long_url` query strings include `name=`, `patient_id=`, `pname=`. Select only `invite_type`, `short_code`, `date_created`, or `long_url IS NOT NULL`.
- `yosi_emr.practice_staff`: staff emails, phones, password hashes. `practice_staff_old_pwd`.
- Secrets: `yosi_cms.master_emr.password/access_token/client_id`; `yosi_emr.practice.revehr_username/revehr_password`; `yosi_cms.practice_setting.setting_value` for `merchant_id`, `user_name`, `password`, `wp_account_token`, `wp_account_id`, `wp_acceptor_id`; `emr_credintial`; `*_tokens`, `*_credentials`, `*_client_secrets`, `client_api_keys`, `modmed_api_keys`, `yosi_webhook.yosi_open_api_key`, `athena_webhook_*secret*`.

**Encryption**
- `master_question.encrypt_flag='Y'` marks the encrypted Yosi columns. `patient_detail`: patient/guarantor/emergency name, DOB, SSN, address, phones, email, gender, language, marital status, pcp/pharmacy/ref-doc names. `patient_insurance`: insured_* fields, policy_number, group_id, insurance_company/plan, employer_* fields, claim_number, rx_bin, effective dates. `patient_guardian`: guardian_* fields. Also `patient_custom_page_answer.answer` (for encrypted questions) and `yosi_ondemand_forms.policy_consent_fields.field_name`.
- `emr_patient` PHI is upper-cased, then encrypted (CryptographyPlugin). Plaintext WHERE clauses never match, so look rows up by ids.

**Soft-delete and flag conventions**
- Mostly `delete_flag` 'N' = live, 'Y' = deleted. Prefixed variants exist: `practice_payment_pastdue_delete_flag`, `practice_payment_delete_flag`, `practice_payment_user_delete_flag`, `pwat_delete_flag`, `pwp_delete_flag`, `pwm_delete_flag`, `pprl_delete_flag`, `pm_template_delete_flag`, `survey_invite_delete_flag`, `patient_invite_delete_flag` (invite_tracking), `practice_delete_flag` / `doctor_delete_flag` / `form_delete_flag` / `specialty_delete_flag` (yosi_practice), `rs_delete_flag`, `po_delete_flag`, `practice_invite_*_delete_flag`. `blocklist_patients.delete_flag='Y'` means UNSTOP, i.e. the opt-out was reversed.
- Active flags vary by table: `active_status` (practice Y/N), `active_flag`, `is_active`, `pw_status`, `page_active_flag` / `page_active`, `question_active_flag`, `section_active_flag`, `ActiveFlag`, `is_enabled`, `is_on`, `status` (master_provider, insurance_master).
- Flags are mostly `'Y'/'N'` strings, stored in `char(2)` / `varchar(3)`. A few use `0/1`, for example `ppp_payment_completed`, `ppm_deposit_update_flag`, and `email_sms_send_status` 0-4.
- Many tables use other timestamp names instead of `date_created`: `created_on`, `created_datetime`, `modified_datetime`, `date_updated`, `updated_on`.

**Data-quality traps**
- `yosi_cms.practice_setting` has **15,909 duplicate live (practice_id, setting_id) pairs** and 762 rows whose setting_id is missing from master. List all rows (`ORDER BY id`) and say which one the code reads. Don't trust a single `LIMIT 1`. `practice_features` has only 2 duplicate pairs.
- Some access names are duplicated: `first_time_user` (172 and 191), `enable_show_medication` (master_feature 44 and 48), and eligibility names that appear under both `eligibility` and `rte_workflow_setting` types (`athena_custom_field_type`, `copay_priority_1/2`, `orbit_athena_*_custom_field_id`). Filter on `setting_type` as well as the name.
- Odd access names: `Block Walkin Description` (has spaces), a trailing space in setting 328, camelCase `walkInSkipProviderSelection`.
- `master_page_category` repeats access names: `gad7` (20, 29), `pcl5` (22, 43), `phq9` (23, 27).
- `master_question` is per-practice (279K rows, 135 access names). Don't treat it as a global catalogue.
- `practice_pdf_setting.page_id` does not join `practice_page`. Use `page_pdf_page`.
- `emr_push_results_ondemand.invite_id` is the **emr_invite id**, not the od_invite id. That table has no `status` column.
- `emr_push_results.type=''` is the normal intake push. `patient_checkin.emr_push_flag` and `emr_invite.emr_update_flag` are not reliable as push evidence (see cookbook).
- `email_tracking.status` is blank on every QA row.
- `TABLE_ROWS` is approximate (master_emr reports 17 but has 22 rows). Use `COUNT(*)` when the exact number matters.
- `practice.emr_id=101` has no `master_emr` row. `emr_id=100` is "Yosi" (non-EMR / CSV).
- Some yosi_selfschedule on_off settings carry a long text sentence as `default_value`.

**Naming typos (spell them exactly)**
- Schema `yosi_forms_card_aggrement`.
- Tables: `emr_credintial`, `aws_resgistration_app_urls`, `aws_outh_tokens`, `outh_tokens`, `appointment_cencel_reason`, `post_visit_survey_appoinment_types`, `dashboard_communication_bussiness_hours`, `emr_ocular_histroy`, `emr_patient_custom_field_appt_specfic`, `micrommd_client_details` (an empty twin of `micromd_client_details`), `ondemand_remainder_mail_subject`, `ptactice_tab_questions`, `ptactice_page_questions`, `practice_registation`, `patient_speciallist`, `alergies`, `master_referal_source`, `athena_reducation_call_tracking`, `page_section_mapping_coppyy`.
- Columns: `additinol_values_flag`, `concent_to_text`, `patient_appintment_flag`, `unqiue_id` (widget_link), `field_requiered`, `language_dynamic_fields.Practice_id`, `yosi_webhook.athena_webhook_event_tracking.STATUS`.
- Values: page access `gaurantor`, `childpdsd`; setting names `*_scehduling_flag`, `buisness_hours_walkin`, `book_appoinment_afer_*`, `*_messge`.
- `cliinical` (sic) appears only inside the `emr_push_results_ondemand.results` JSON (`results.pdf.pdf.cliinical`). No table or column has that name.
