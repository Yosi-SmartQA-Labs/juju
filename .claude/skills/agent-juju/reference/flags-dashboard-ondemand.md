# Flags — practice dashboard (qaportal) + On-Demand
Source: code `origin/qa` (app_ycc/api_ycc 2026-12-08, app_internal/api_internal, app_application/api_application) + SELECT-only QA DB, 2026-12-09.
UNVERIFIED = read in code, not tested in app. See also `onboard.md` (Features page, every flag's UI label) and `workflows/ondemand-send-complete-push.md`.

## 0. Where flags live
| Store | Table | Defaults | Set in |
|---|---|---|---|
| **PF** feature flags | `yosi_cms.practice_features(practice_id, field_name, field_value, delete_flag)` | `yosi_cms.master_feature(field_name, default_value)` | Onboard → Features (`updatePracticeFeatures`, onboard PracticeTable.php:1039 — upserts every posted radio) |
| **PS** practice settings | `yosi_cms.practice_setting(practice_id, setting_id, setting_value)` ⨝ `yosi_cms.master_practice_setting(setting_access_name, default_value)` | master default_value (not used by dashboard) | Page CMS Practice/Payment settings, config-portal (qasettings) |
| **OD copies** | `yosi_ondemand_forms.practice_setting` (payment only: collect_payment, collect_copay, collect_past_due, enable_adhoc_payment, enable_collect_predefined_amount, visit_specific_copay(_mapping), language_source), `yosi_ondemand_forms.practice_page`, `page_pdf_page`, `practice_ondemand_messaging_settings` | bootstrap | Page CMS On-Demand tab / sync from Registration |
- Dashboard reads flags in `api_ycc/dashboard/module/Practice/src/v1/Model/Practicetable.php::getPractices` (L2995; PF loop L3148-3336, PS L3364-3412, derived L3409-3460).
- **Cached in `$_SESSION` at login** (`app_ycc/dashboard/config/config.php::doLogin` L929, `ajax/login.php`). **After changing any flag: log out + log in.** Location switch / refresh not enough.

## 1. Dashboard flags
| Session flag / UI | Stored | Default (code / master) | Set in | Effect | Code |
|---|---|---|---|---|---|
| Payment tab `_PAYMENT_FLAG` | PS `collect_payment` | N/N | Page CMS Payment | Payment tab, past-due column | menu.php:9 |
| Bank Deposits sub-tab | collect_payment=Y AND PS `payment_gateway` ∈ cardconnect/worldpay | N | Page CMS Payment | hidden EMR 15 | Practicetable 3409 |
| Card Agreement sub-tab | PS `enable_cc_on_file`, `cc_on_file_gateway`, `payment_gateway` | N | Page CMS Payment | both gateways cardconnect/worldpay | menu.php:18 |
| Ad-hoc payment | PS `enable_adhoc_payment` | N | Page CMS Payment | | appointments.php:209 |
| Visit-specific copay | PS `visit_specific_copay(_mapping)` | N | Page CMS Payment | | ajax/patients.php:86 |
| Hide past due / show patient id / notification sound | PS `dashboard_past_due_hide_flag`, `dashboard_show_patient_id`, `dashboard_notification_sound` | N | config-portal/Page CMS (UNVERIFIED) | | patients.php:394,989; footer.tpl:409 |
| Cancellation Rules menu | PS `allow_appointment_cancellation_yosi` (code N/master Y) + `read_cancel_flag_from_emr`=N + super_admin | | | | header.tpl:170 |
| Invite Patients tab | PF `invite_patient_flag` | N/Y | OB | EMR 7 also Cerner Upload | menu.php:37 |
| Surveys tab | `yosi_emr.practice_post_visit_survey_config` (+questions/social) AND PF `reputation_management_flag` (N/Y) | | Survey admin + OB | | menu.php:64; header.tpl:161 |
| Manual survey send | PF `survey_manual_sending` (no master row) | **Y** | OB | | ajax/survey.php:27 |
| **On-Demand tab** | PF `ondemand_form` | N/Y | OB "Enable On Demand Form" | | menu.php:91 |
| iPad In-Office OD forms | PF `ipad_ondemand_form` | N/Y | OB | "Add In-Office Forms to iPad" | ondemand_patients_details.php:286 |
| OD EMR patient search box | PF `od_emr_search_flag` (no master, no OB radio) | **Y** | DB only | | ondemand_dashboard_list.php:25 |
| Queue tab | hard-coded `practice_queue_tab_flag='N'` | N | — | never shows via getPractices | Practicetable ~3356 |
| Referrals column | PF `dashboard_refer_column_flag` | N | OB | | menu.php:28 |
| Queue Management / Add Walk-in | PF `urgentcare_queue_management_flag`, `wait_time_management_flag`, `urgentcare_assign_provider` | N | OB | | menu.php:96-107 |
| YosiChat tab v2 / v1 | PF `dashboard_two_way_communication_v2` (N/Y) / `two_way_communication_for_scheduled_patients` | N | OB | | menu.php:115 |
| YosiChat poll / bulk / EMR search / per-location | PF `two_way_communication_callback` (10000), `yosichat_bulk_messaging`, `emr_search_for_two_way_communication_v2`, `show_two_way_chats_only_for_selected_practice` | | OB | | |
| PDF split view/regenerate | PF `dashboard_pdf_split_flag` | N | OB | | regenerate_pdfcheck.php:12 |
| Bulk PDF download | PF `multiple_pdf_download_button` | N | OB | | filters.php:14 |
| View in-progress PDF | PF `view_in_progress_intake_pdf` | N/Y | OB | | patients.php:668 |
| Intake status popover | PF `dashboard_intake_status_popover` | N | OB | | patients.php:624 |
| Eligibility | PF `eligibility_in_dashboard`; `external_eligibility_run` (DB only) | N | OB | | patients.php:91 |
| Single-invite fields | PF `appointment_type_flag`, `provider_in_single_invite_flag`, `patient_id_field_in_single_invite`, `dob_field_in_single_invite`, `gender_field_in_single_invite` | N | OB | | lazy-load-data.php:17-67 |
| List columns | PF `show_appointment_type_in_patient_list`, `show_provider_in_patient_list` | N | OB | | patients.php:104 |
| Notifications | PF `dashboard_notification`, `self_scheduling_dashboard_notification` | N | OB | | notifications.php:21 |
| Schedule vs contacted | PF `scheduled_or_contacted_patients` | master "contacted" | OB | | patients.php:108 |
| COVID | PF `covid_schedule` | N | OB | | appointments.php:190 |
| Telehealth link | PF `telehealth_calendar` + `yosi_cms.practice_tele_health_setting.enable_goole_meet_flag` | N | OB | | patients.php:1225 |
| List views / grouping / websocket | PF `dashboard_default_tab_view`, `provider_grouping_flag`, `web_socket_flag`, `appointment_list_view_v2`, `dashboard_manage_views` | N code / Y master | OB | pending tab only if multi_view; EMR 19 forces completed | appointments.php:19-156 |
| Scheduling configuration menu | PF `self_scheduling_flag` (EMR 1/17/19) | | OB | | header.tpl:164 |
| First Outcomes AI phone | PF `enable_fo_feature`, `is_fo_location_phone_enabled` | N | OB | | header.tpl:78 |
| iPad Yosicode | `yosi_practice.practice_ipad_yosicode` | | Onboard | hidden EMR 7 | header.tpl:222 |
| Users tab | `super_admin==1`, not Azure | | | | menu.php:76 |
| Reports tab | always; PS `dashboard_reporting_days_limit` (31), `_records_limit` (1000) | | | | ReportsTable.php:1644 |
| Copy intake link | `yosi_emr.practice.enable_copylink_dashboard` column (OB writes PF + column) | N | OB | | |
| Spanish (OD send / reminders) | PS `enable_spanish` AND `enable_spanish_messaging` both Y | N | Page CMS Practice settings | | api_ycc OndemandTable.php:191 |
Patient side (not dashboard): PS `enable_walkin_button` (master Y), `enable_walkin`, `enable_create_appointment` (walk-in/OD create EMR appt; OD reads OD copy).

Page CMS menu: `is_enable_*_tab` default **Y** if no row; Page CMS "On-Demand" menu also needs `ondemand_form` (portal API defaults it N if no row). `is_enable_ondemand_tab` does NOT control the qaportal On-Demand tab.

## 2. On-Demand flags
**Practice level**
- `ondemand_form` (PF): dashboard OD tab (re-login), Page CMS OD menu, and **all Registration→OD syncs** (`RegistrationTable::isPracticeODEnabled` L14635): page edits, pageActive, payment, PDF mapping mirror only while Y.
- OD bootstrap: first open of Page CMS On-Demand tab → `onDemandPageCreate` (portal Ondemand/OndemandTable.php:1011) clones practice_page, page_question, question_option, page_section_mapping, page_pdf_page, EMR custom fields into `yosi_ondemand_forms` (`ref_id`, `source='registration'`) — **once**; seeds OD payment settings 'N'.
- Messaging: `yosi_ondemand_forms.practice_ondemand_messaging_settings` per language over `master_ondemand_messaging_settings` (first list copies defaults). Per recipient (Patient / Parent-Guardian / Someone else): email/text content (+payment/insurance/card-on-file variants), instruction text, button caption "Click to Start", include parent/recipient name, already_completed, allow_recipients ("Edit Forms").
- Recipient + delivery (`ajax/ondemand_patients_details.php`): Patient / Parent-Guardian / Someone else (always); Phone / Email / Alternate; iPad only if `ipad_ondemand_form=Y`. Someone else → `od_type=s`, token path, **no DOB check**.
- Payment on OD: `yosi_ondemand_forms.practice_setting.collect_payment` (not yosi_cms); past-due cutoff from yosi_cms PS (`pastdue_cutoff_settings`, `pastdue_date_range`, `show_department_specific_pastdue`, Athena). OD collect_payment changes only via Registration payment save while ondemand_form=Y. card_on_file excluded without appointment.
- PDF: `PdfTable::ondemandgeneratePdf` (registration Pdf L783) needs `<phtml_path>/<practice_id>.phtml`; maps OD `page_pdf_page` → `yosi_cms.practice_pdf_setting`; PS `powered_by_yosi`, `always_last_page_flag`, `yosi_emr.practice.page_condition_flag`. Triggered on completion (PatientTable.php:715 web, :2595 iPad).
- **EMR push — auto**: after PDF build, if `emr_update_flag≠N` (default Y) curl `pushemr/yosiemrupdate/v1/ondemandemrupdateDataPush` (PdfTable.php:1341, outside success branch). No practice on/off flag. **Confirmed in CTS-1853 (auto push ~30-60 s after completion).**
- **Dashboard "Push EMR" button** (ondemand_list.php:157 → `ajax/ondemandregenerate_pdf`) sends `emr_update_flag=N` → **regenerates PDF only, no push**, but UI may say "Data pushed successfully". Consistent with CTS-1853 TC1 (no 2nd push row). Treat a manual "Push EMR" as NOT a push.
- Push routing by `yosi_emr.practice.emr_id` (`YosiemrupdateTable::ondemandemrupdateDataPush` L368-640):
| emr_id | EMR | Call | Condition |
|---|---|---|---|
| 1 | Athena | `yosiathena/v1/ondemand/athenaOndemandDataPush` (+ encounter push if checkin has encounter_id) | needs patient_id; log `yosi_tracking.emr_push_results_ondemand` |
| 3 / 9 / 11 / 14 | Allscripts / RevEHR / Smartlink / Epic | intake route | patient + appointment |
| 5 / 7 / 18 | eMD / Cerner(+HL7) / Patagonia | — | |
| 13 | Elation | `elationDataPush` | patient_id; PS `elation_sign_off_flag` |
| 15 | MicroMD | `ondemandsendMessaging` | `yosi_emr.practice_setting.webservice_enable_flag='Y'` |
| 17 | AdvancedMD | `ondemandadvancedMDPush` | patient_id, not self-schedule |
| 19 | UrgentIQ | `yositourgentiq/ondemandEmrDataPush` | |
| 21 | generic | `yositoemr/ondemandEmrDataPush` | |

**Per form (`yosi_ondemand_forms.practice_page`)**
- `ondemand_enabled` (default N): pickable in "Select form(s)". Page CMS OD tab checkbox `ondemand_enabled` (`#check_<n>`), save `savePage` (portal OndemandTable.php:697).
- `page_active_flag` (default Y): inactive → not listed, not rendered. Registration pageActive mirrors by ref_id while OD on.
- Always excluded: walkin_create_appt, walkin_visit_type, verification(_walkin), esign, thankyou, workflow_select.
- Age/gender: `additional_filter_flag='Y'` + `age_condition_*`, `gender_condition_*` — patient side only; pages hidden by conditions still reach the PDF query.
- Patient-response conditions only if `yosi_emr.practice.page_condition_flag='Y'`.
- PDF pages: OD `page_pdf_page` cloned at bootstrap, synced on Page CMS saves via `convertToShell` → `registration/v1/dataSyncToOdTable` (portal RegistrationTable.php:15269). Field hidden/disabled on OD tab — edit on the **Registration** page. CTS-1853: sync failures now logged; config-portal `pdfPageDefault` rebuilds OD mapping, `clonePdfSetting` doesn't.
- Code note (RegistrationTable::savePage ~L3821): page_pdf_page cleared only when `pdf_page_list` non-empty — clearing ALL PDF pages in UI may not remove the mapping (UNVERIFIED in UI).

## 3. Read a practice's flags (SELECT only)
```sql
-- A. feature flags with master defaults (dup>1 = duplicate rows)
SELECT m.field_name, m.default_value, f.field_value, COUNT(f.id) dup
FROM yosi_cms.master_feature m
LEFT JOIN yosi_cms.practice_features f ON f.field_name=m.field_name AND f.practice_id='<PID>' AND f.delete_flag='N'
WHERE m.delete_flag='N' GROUP BY m.field_name, m.default_value, f.field_value;
-- flags without master row (code default): survey_manual_sending(Y), od_emr_search_flag(Y), urgentcare_*/wait_time_management_flag(N), external_eligibility_run(N), dashboard_manage_views(N)
-- B. practice settings
SELECT m.setting_access_name, m.default_value, s.setting_value FROM yosi_cms.master_practice_setting m
LEFT JOIN yosi_cms.practice_setting s ON s.setting_id=m.id AND s.practice_id='<PID>' AND s.delete_flag='N'
WHERE m.delete_flag='N' AND m.setting_access_name IN ('collect_payment','payment_gateway','enable_cc_on_file','cc_on_file_gateway','enable_adhoc_payment','visit_specific_copay','enable_spanish','enable_spanish_messaging','dashboard_past_due_hide_flag','dashboard_show_patient_id','allow_appointment_cancellation_yosi','read_cancel_flag_from_emr','enable_walkin_button','enable_create_appointment');
-- C. OD copies
SELECT m.setting_access_name, s.setting_value FROM yosi_ondemand_forms.practice_setting s JOIN yosi_cms.master_practice_setting m ON m.id=s.setting_id WHERE s.practice_id='<PID>' AND s.delete_flag='N';
SELECT id, ref_id, source, page_name, ondemand_enabled, page_active_flag, additional_filter_flag, age_condition_flag, gender_condition_flag FROM yosi_ondemand_forms.practice_page WHERE practice_id='<PID>' AND delete_flag='N' ORDER BY page_order;
SELECT b.id, b.page_id, b.pdf_page_id, c.practice_id setting_practice, c.page_name, c.page_active FROM yosi_ondemand_forms.page_pdf_page b JOIN yosi_ondemand_forms.practice_page p ON p.id=b.page_id LEFT JOIN yosi_cms.practice_pdf_setting c ON c.id=b.pdf_page_id WHERE p.practice_id='<PID>' AND b.delete_flag='N';
SELECT practice_id, emr_id, page_condition_flag, enable_copylink_dashboard FROM yosi_emr.practice WHERE practice_id='<PID>';
```
100602 (2026-12-09): ondemand_form / ipad_ondemand_form / is_enable_ondemand_tab = Y; 29 OD pages, 15 ondemand_enabled; no od_emr_search_flag row (code default Y).

## 4. Gotchas
1. Flags cached at dashboard login → re-login after any change.
2. SSO/ajax first-login path may leave `od_emr_search_flag`, `dashboard_multi_view`, `web_socket_flag` unset until location switch (UNVERIFIED).
3. Opening Onboard → Features seeds master defaults for missing rows (code default N → master Y for ondemand_form, ipad_ondemand_form, two_way_v2, invite_patient_flag, reputation_management_flag, view_in_progress_intake_pdf, web_socket_flag, provider_grouping_flag, dashboard_default_tab_view, appointment_list_view_v2, yosichat_bulk_messaging, self_scheduling_flag). Saving posts every radio.
4. Two places must agree: OD payment (OD copy vs yosi_cms; mirrored only while ondemand_form=Y, update-only); OD pages/PDF mapping (copy, synced only while OD on, bootstrap once); `self_scheduling_flag` ↔ PS `self_scheduling`; copy-link PF ↔ practice column; Surveys = config + flag.
5. Duplicate PF rows → last row wins (order-dependent). Check dup.
6. Hard-coded for all practices: `practice_queue_tab_flag='N'`, `cerner_flag='N'`, `practice_referral='N'`.
7. OD push: no PDF (missing phtml or bad mapping) → auto push still curls, and the log still writes `pdf.CLINICALDOCUMENT` "uploaded successfully" with an EMPTY id (verified CTS-1853 TC2) — check Athena, not the log message.
Open: source of loginNew flags `post_visit_flag`, `scheduling_flag`, `setting_tool_flag`.

Key files: `api_ycc/dashboard/module/Practice/src/v1/Model/Practicetable.php`, `app_ycc/dashboard/{ajax/login.php, config/config.php, includes/menu.php, themes/default/layouts/header.tpl}`, `api_ycc/dashboard/module/Ondemand/src/v1/Model/OndemandTable.php`, `api_internal/portal/module/{Ondemand,Practice,Registration,Mapping}/…`, `app_internal/page-cms/includes/config-menu.php`, `api_application/registration/module/{Practice/…/OndemandPracticeTable.php, Pdf/…/PdfTable.php}`, `api_application/pushemr/module/Yosiemrupdate/src/v1/Model/YosiemrupdateTable.php`.
