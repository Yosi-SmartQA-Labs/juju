# Onboard — QA operator map (QA env)
Source: code `origin/qa` app_internal c4e17f6 / api_internal 609cd3c (2026-12-08) + read-only QA DB + read-only UI tour of 100602 (2026-12-09, `scripts/cms-tour.cjs --app onboard`).
Abbrev: `FE`=`app_internal/onboard/`, `PT`=`api_internal/onboard/module/Practice/src/v1/Model/PracticeTable.php`.
Complements `app-map-internal.md` §2 + Appendix B (AJAX→API map, per-EMR fields, defaultSetting/clone seeding) and `workflows/dashboard-login.md` (User page, check_password).

## 0. Plumbing
- API base (`configuration_app/front-end-config/onboard/config.php`): `CURL_URL`=`https://qainternalapi.yosicare.com/onboard/`, `CURL_URL_PORTAL`=`…/portal/`, `CURL_URL_CONFIG_PORTAL`=`https://qasettingsapi.yosicare.com/`. File also holds secrets — never copy it.
- All calls: `FE Functions/api_curl_function.php getData()` (server-side POST); logged on web server `/opt/yosi/logs/httpd/onboard-YYYY-MM-DD.csv`. Browser only sees `AjaxContents/*.php`.
- Login `FE index.php` (`#username`,`#password`,`.login_btn`) → `user/v1/login` vs `yosi_emr.onboard_access` → session `USER_ID, ACCESS_TYPE, EDIT_ACCESS, RESET_ACCESS`. Creds in `.env` (`ONBOARDING_*`), load-env only.
- Write guard `_auth_guard.php` on state-changing AJAX. NOT guarded: `refresh_practice.php`, `sync_future_appointment.php`, `get_*`, `elation_webhook_subscription.php`, `zoho_console.php`.

## 1. Landing `dashboard.php`
| Action | Target |
|---|---|
| ONBOARD NEW PRACTICE | `onboard.php` |
| MODIFY EXISTING PRACTICE | `modify_practice.php` |
| Header: Home, Practice Upload, Customer, Practice Staff Export (EDIT_ACCESS=Y), Ipad log, Logout | `dashboard.php`, `excel/file_upload.php`, `customer.php`, `practice_staff_export.php`, `ipad_log.php`, `logout.php` |
Direct-URL only: `check_password.php`, `remove_test_patients.php`, `default_question_setting.php`, `logs.php`, `logo_upload.php`, `zoho.php`, `password_config.php?staff_id=`.

## 2. Practice search + per-practice pages
### 2.1 `modify_practice.php`
- `#search_practice` (jQuery UI autocomplete, minLength 2) → `get_practice.php` → `practice/v1/getPractice` (PT:459): LIKE on practice_id, practice_name **or emr_department_name**. **Only practices with a linked super admin appear.**
- Option `.ui-menu-item-wrapper` text "`<name> - <pid>`" → `practice_details_table.php` renders row buttons (all open new tab):
| Button | URL | Shown when |
|---|---|---|
| Edit | `practice_edit.php?pid=` | always |
| User | `user.php?staff_id=` (100602 → 76) | always |
| Features | `features.php?pid=` | always |
| Settings Tool | `settings_tool.php?pid=` | `master_emr.settings_portal_flag=Y` |
| Self scheduling | `self_scheduling_settings.php?pid=` | `self_scheduling_flag=Y` |
| TeleHealth / Outlook Calender | calendar settings | `telehealth_calendar` / `outlook_calendar`=Y |
| Intesa Setting | `intesa_insurance_list.php` | `enable_intesa=Y` |
| Survey Admin | `https://qaportal.yosicare.com/login.php?pid=` | `reputation_management_flag=Y` |
| Practice Meta | `practice_meta.php?pid=` | always |
| Cross Location Practice Grouping | `cross_location_grouping.php?emr_pid=<emr practice>` | always |
- Location name inline rename (`.loc_edit_icon` → `.loc_name_update_btn`) writes `yosi_emr.practice.emr_department_name` — approval needed.
- Loading the row fires async `featuresUpdate` back-fill (see gotcha 1).

### 2.2 `practice_edit.php?pid=`
- Loads `practiceDetail` (PT:569): `yosi_emr.practice` + `yosi_practice.practice` + features, PDF splits, endpoints, EMR creds, last 10 appts. Read-only mode if `edit_access≠Y`.
- Main form `#edit_practice_form`, **Update `#emr_details_update_btn`** → `practice/v1/updatePracticeDetail` (PT:1860). **Writes back the whole form**; unset radios → 'N'.
- Fields: Practice Name `practice_name`; Google Business Name; Logo (S3 `<pid>/logo.*`); Practice PDF Form (`yosi_practice.practice.practice_form`); website/phone/address/zip/city/state; Bandwidth App Id / From Number (`messaging_bandwidth_appid`, `messaging_from_number`); press-to-text numbers (if `press_to_text_enabled`); `messaging_10dlc_enabled`; consent-to-text source (yosi/emr; Athena `is_athena_consent_to_text`); lat/long/timezone; **Enable sending messages** (`active_status`) + Date From; Patient Changed Cron (`patient_changed_cron`); Insurance Update (`insurance_update_cron`); meta insurance / health history update.
- EMR blocks by emr_type: **Athena(1)** `#emr_practice_id`, `#emr_department_id`, provider group, `#emr_form_id`; 1/13/15 **Sync Future Appointment** `#maximum_days` + `#SyncFutureAppt` (pulls appts!); 17 Office Key/Dept (AMD-like, unverified); **19 UrgentIQ** client code, clinic id; Privia fields; 2 MDOffice SIU/ADT; 5 eMD FTP; 7 Cerner server type; 9 RevEHR; 11 SmartLink; 13 Elation creds; 15 MMD folder/location/org + webservice flags; 21 Tebra (cred modal); 22 Eclipse token.
- Sections that act immediately (approval!):
  - **Athena Subscribe Status** `#athena_subscribe_sts_optn` — fires on change (alert+confirm) → cron `athenametatoyosi/v1/updatePracticeSubscribeStatus`; affects all locations on the emr_practice_id. **Never touch.**
  - Elation webhook add/fetch.
  - **Dashboard PDF Split** (only if `dashboard_pdf_split_flag=Y`): `.split_addnew_btn` → `.pdf_split_name`, `.pdf_page_ids` (PDF page numbers, comma) → `.pdf_split_save_btn` → `saveDashboardPdfSplit` (PT:4094) → `yosi_emr.practice_dashboard_pdf_pages`. Edit `.pdf_split_edit_btn`; Delete `.pdf_split_delete_btn` (**no confirm**, soft delete). Effect: intake PDF generation (`api_application/registration/.../Pdf/.../PdfTable.php:669,1272`) splits into `<page_name>.pdf` (pages intersected with active `practice_pdf_setting.page_number`) → S3 `s3-pateintsplitpdf/<pid>/<checkin>/`, tracked `yosi_emr.pdf_download_tracking`.
  - End points (read-only, `yosi_emr.meta_endpoints`); Update Meta Data `#update_meta_data_btn` (EMR 1/3/9); MMD upload modal with "Remove exist data".
  - Insurance/medical/surgical/family `.no_option_flag` → `updateNoOptionFlag`.
  - **Providers / Appointment Types refresh** `.refresh_practice` `data-type="id"|"all"` → `refreshPractice` (PT:8817); `all` = every location on the emr_practice_id (shared Athena sandbox 1959031!).

### 2.3 `features.php?pid=` — practice feature flags
- Store: `yosi_cms.practice_features (practice_id, field_name, field_value, delete_flag)`; defaults `master_feature`. Load `practiceFeatures` (PT:964, GROUP BY field_name).
- Save: **one Update `#practice_features_update_btn`** → `serializeArray()` of **every** radio → `updatePracticeFeatures` (PT:1039). Alert "Updated successfully..".
- Selector: `input[name="<flag>"][value="Y"|"N"]` (exceptions: `scheduled_or_contacted_patients` scheduled/contacted; GTM textareas; `#staff_notification_emails`).
- Flags (label → name; downstream). 100602 value on 2026-12-09 in [ ].
| Label | name | Downstream / note |
|---|---|---|
| Enable sending messages | `enable_sending_messages_for_practice` (+start/end date) | |
| Enable Invite patient | `invite_patient_flag` [Y] | dashboard Invite Patients |
| Enable Survey in dashboard | `reputation_management_flag` [Y] | Surveys tab, Survey Admin btn, Page CMS `is_enable_survey` |
| Manually send surveys | `survey_manual_sending` [Y] | |
| Queue management | `urgentcare_queue_management_flag` [N] | |
| Wait Time Management | `wait_time_management_flag` [N] | |
| Assign Provider (Urgentcare) | `urgentcare_assign_provider` | EMR 19 only |
| Appointment type / provider in single invite | `appointment_type_flag` [Y], `provider_in_single_invite_flag` [Y] | |
| Enhanced scheduling | `enhanced_scheduling` [Y] | sets `yosi_emr.practice.yosi_customer_id`, syncs providers/appt types |
| Old scheduling | `self_scheduling_flag` [Y] | seeds self-schedule config; Self scheduling button |
| File upload/process notification | `file_upload_notification_flag` [N], `file_process_notification_flag` [N] | |
| Dashboard PDF split | `dashboard_pdf_split_flag` [Y] | PDF Split section on Edit |
| Contacting Patients | `enable_contacting_patients` [Y] | |
| Show appt type / provider in list | `show_appointment_type_in_patient_list` [Y], `show_provider_in_patient_list` [Y] | |
| Account no / DOB / gender in single invite | `patient_id_field_in_single_invite` [N], `dob_field_in_single_invite` [Y], `gender_field_in_single_invite` [Y] | |
| Multiple PDF download | `multiple_pdf_download_button` [N] | |
| View in-progress intake PDF | `view_in_progress_intake_pdf` [Y] | |
| Intake status popover | `dashboard_intake_status_popover` [Y] | |
| Dashboard notification | `dashboard_notification` [Y] | |
| Self-scheduling dashboard notification | `self_scheduling_dashboard_notification` [Y] | |
| Eligibility in dashboard / after appt created | `eligibility_in_dashboard` [N], `eligibility_after_appointment_created` [N] | |
| Intesa / Intera | `enable_intesa` [N], `enable_intera` [N] | |
| TeleHealth calendar / EMR telehealth | `telehealth_calendar` [Y], `emr_telehealth_flag` [N] | |
| Outlook calendar | `outlook_calendar` [N] | |
| Referral source in scheduling PDF / Refer column | `appointment_referral_source_pdf` [N], `dashboard_refer_column_flag` [N] | |
| Full schedule or only contacted | `scheduled_or_contacted_patients` [scheduled] | |
| Registration completed notification | `registration_completed_notification` [Y] | toggles `yosi_emr.bulk_invite_alert` "Practice Registration" |
| Covid schedule | `covid_schedule` [N] | Y calls `covidDefaultConfig` |
| Patient Changed Cron / Insurance Update | `enable_patient_changed_cron`, `enable_patient_insurance_update` | separate from Edit-page columns |
| Appointment List View V2 | `appointment_list_view_v2` [Y] | |
| Google Tag Manager | `enable_google_tag_manager` [N] | |
| Medpod | `enable_medpod_flag` [Y] | |
| Payment contract text auto update | `payment_contracttext_update_flag` [Y] | |
| Scan card support text | `scancard_support_text_flag` [Y] | |
| HPI ROS new | `hpi_new_functionality_flag` [Y] | also copied to `yosi_emr.practice` |
| Copy intake link on dashboard | `enable_copylink_dashboard` [N] | CPT-2568; column on `yosi_emr.practice` |
| Walk-in calendar | `walkin_calendar_flag` [Y] | |
| Instant insurance EMR push | `instant_insurance_emr_push_flag` [Y] | |
| **Enable On Demand Form** | `ondemand_form` [Y] | dashboard On-Demand tab |
| Scheduling / intake subscription | `scheduling_subscription_flag`, `intake_subscription_flag` | Elation only |
| Check contact preference appt SMS | `check_contact_preference_appointment_sms` [Y] | |
| Dashboard notes / provider grouping / multi views / auto refresh | `dashboard_notes` [Y], `provider_grouping_flag` [Y], `dashboard_default_tab_view` [Y], `web_socket_flag` [Y] | |
| **iPad On Demand Form** | `ipad_ondemand_form` [Y] | OD "Add In-Office Forms to iPad" |
| First Outcomes AI phone agent | `enable_fo_feature` [N] | |
| New patient in EMR notification | `new_patient_email_notification` [N] | EMR 1/13/15/19; needs `#staff_notification_emails` |
| YosiChat: two-way scheduled / per-location / V2 / broadcast / EMR search / live translate / pharmacy / medication / all comms sync / multi patient same number / BH auto reply / press to text | `two_way_communication_for_scheduled_patients` [Y], `show_two_way_chats_only_for_selected_practice` [Y], `dashboard_two_way_communication_v2` [Y], `yosichat_bulk_messaging` [Y], `emr_search_for_two_way_communication_v2` [Y], `is_live_translate_enable` [Y], `enable_show_pharmacy` [Y], `enable_show_medication` [Y], `yosichat_all_communication_sync` [N], `enable_multi_patient_same_number_feature` [N], `is_bh_autoreply_enable` [N], `press_to_text_enabled` [N] | |
| **Page CMS menu tabs** | `is_enable_registration_tab`, `_messaging_tab`, `_customdatatransfer_tab`, `_eligibility_tab`, `_payment_tab`, `_ondemand_tab`, `_autocheckin_tab`, `_scheduling_tab`, `_pdf_tab`, `_survey_tab` [all Y] | portal `practiceDefaultSetting` defaults each to Y then overrides from practice_features (no delete_flag filter); `page-cms/includes/config-menu.php` hides tab; some pages refuse direct access |
- MRA tab is not an Onboard flag: Page CMS practice setting `allow_all_appointments=Y`.
- `master_feature` defaults: all `is_enable_*_tab`=Y, `ondemand_form`=Y, `ipad_ondemand_form`=Y, `self_scheduling_flag`=Y, `dashboard_pdf_split_flag`=N.

### 2.4 Other pages
- `self_scheduling_settings.php?pid=`: field Active/Required pairs, thank-you texts, slot options → `.self_scheduling_save_btn` → `yosi_emr.practice_self_scheduling_setting`, `yosi_cms.practice_selfschedule_default_provider`; appointment-type list toggles (patient-facing).
- `settings_tool.php?pid=`: radios `access_tool_type`, `schedule_type`, `survey_type`, `#complete_date` → `practice/v1/updateSettings`; `#readyforreview` sends email.
- `user.php`: also `#readyforlive` (go-live email), `#removesa` (remove super admin).

## 3. Create new practice (`onboard.php`) — account creation → user approval
- Prereq: pid exists in `yosi_practice.practice` (else "not a valid Id"); not already in `ycc_dashboard.user_mapped_location`. How new ids are seeded: unverified (ask dev).
- Steps: `.customer_type` new/exist → (exist: `#search_customer`; new: `#new_customer_email`, `#new_customer_name`, `#first_name`, `#last_name`, `#new_customer_mobile`, password field) → Location Name `practice_friendly_name` → `#emr_type` → `complete_date`, `self_scheduling_option`, `survey_option`, `ondemand_form`, `privia_customer` → tagsinput `#new_practices` (per pid: name, logo, Bandwidth app id/from no; Athena `emr_practice_id[]`=1959031, `emr_department_id[]`, `emr_form_id[]`) → `#onboard_submit` → `practice/v1/onboard` (PT:2478).
- Success banner shows **regardless of API result** — verify in DB.

## 4. Gotchas / need approval
1. **Features Update rewrites all flags.** If rows not yet back-filled, page shows Disable → saving writes N everywhere (e.g. all Page CMS tabs vanish). Reload once, check rows exist, change only one radio.
2. Duplicate `practice_features` rows exist (2 pairs in QA, 2026-12-09); update only touches last id; `date_modified` not updated on update.
3. Edit page Update rewrites whole form incl. EMR ids, `active_status`, cron flags.
4. Athena subscribe select fires on change; affects all locations on emr_practice_id.
5. Refresh All / Save & Update all locations / Sync Future Appointments / Elation webhook / MMD "Remove exist data" — shared sandbox impact.
6. Emails: go-live, review email, add staff activation.
7. PDF split delete (no confirm), location rename, remove super admin, make admin/delete staff, `remove_test_patients`, Practice Meta imports, provider/appt-type status toggles.
8. `emr_department_name` text can disagree with `emr_department_id` (e.g. 100601 "(163)" has dept 145) — always use the id. Practices with no super admin can't be searched.
9. `ycc_dashboard.ycc_feature_enable` not readable by QA DB user.

## 5. Recipes (SELECT-only verification)
A. Practice → EMR/department:
```sql
SELECT p.practice_id,p.practice_name,p.emr_id,m.emr_name,p.emr_practice_id,p.emr_department_id,p.emr_department_name,p.emr_form_id,p.active_status
FROM yosi_emr.practice p LEFT JOIN yosi_cms.master_emr m ON m.id=p.emr_id WHERE p.practice_id='<PID>' AND p.delete_flag='N';
SELECT practice_id,emr_department_id,emr_department_name,active_status FROM yosi_emr.practice WHERE emr_practice_id='1959031' AND delete_flag='N';
```
B. Toggle a feature flag (e.g. `is_enable_pdf_tab`, `ondemand_form`) and revert — approval needed: pre-check rows + duplicates → open features.php, reload → click one radio → `#practice_features_update_btn` → verify downstream → revert.
```sql
SELECT id,field_name,field_value,delete_flag,date_created,date_modified FROM yosi_cms.practice_features
WHERE practice_id='<PID>' AND field_name IN ('is_enable_pdf_tab','is_enable_ondemand_tab','ondemand_form','dashboard_pdf_split_flag') ORDER BY field_name,id;
SELECT field_name,COUNT(*) c FROM yosi_cms.practice_features WHERE practice_id='<PID>' AND delete_flag='N' GROUP BY field_name HAVING c>1;
```
C. Dashboard PDF split: flag Y → Edit → Add New PDF Split → name + page numbers → Save; verify:
```sql
SELECT id,page_name,pages,delete_flag,date_modified FROM yosi_emr.practice_dashboard_pdf_pages WHERE practice_id='<PID>' ORDER BY id;
SELECT page_number,page_name,page_active FROM yosi_cms.practice_pdf_setting WHERE practice_id='<PID>' AND delete_flag='N' ORDER BY page_number+0;
```
D. Add staff user: `workflows/dashboard-login.md` Flow B (approval).
E. All enabled flags: `SELECT field_name,field_value FROM yosi_cms.practice_features WHERE practice_id='<PID>' AND delete_flag='N' AND field_value='Y' ORDER BY field_name;`

Unverified: EMR 17 name; seeding of new `yosi_practice.practice` ids; full downstream of each dashboard/YosiChat flag (see `flags-dashboard-ondemand.md` when present).
