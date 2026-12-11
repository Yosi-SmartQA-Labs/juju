# YosiCare internal tools / config map (QA reference)

Scope: `app_internal`, `api_internal`, `configuration_app`. Source studied from `origin/qa`
(app_internal 86e9022 2026-12-07, api_internal 461e251 2026-12-07, configuration_app d9546610 2026-11-16),
extracted read-only. Paths below are relative to `C:\Users\Jeevesh\Yosihealth\`.
No secrets/credentials reproduced. Note: several app_internal/api_internal local branches lag origin/qa — use
`git -C <repo> show origin/qa:<path>` for current code.

## 1. Sub-project inventory

Hosts (QA env, from `configuration_app/front-end-config/*/config.php` and `app_internal/page-cms/config/settings.php`):
- Internal UI: `https://qainternal.yosicare.com/<subapp>/` (landing page `app_internal/index.php` links to every sub-app)
- Internal API: `https://qainternalapi.yosicare.com/<api-subproject>/<module>/v1/<action>`
- Settings/config-portal API: `https://qasettingsapi.yosicare.com/`
- Patient API: `https://qaapi.yosicare.com/registration/...`; patient app `https://qaapp.yosicare.com`, portal `https://qaportal.yosicare.com`
- Other envs follow the same prefix scheme: `dev*`/`devinternal1`, `test1/test2/test3internal`, `cmsinternal`, `preprodinternal` / `pre-prodinternal`, `demointernal`, `uat`, prod = no prefix. Env is chosen by regex on HTTP_HOST in each app's settings file (e.g. `app_internal/page-cms/config/settings.php` ~L43-70).

### app_internal (plain PHP + jQuery/Bootstrap; each sub-folder independent; front config pulled from `configuration_app/front-end-config/<name>/config.php` via `CONFIG_DIR`)
| Folder | Purpose | Entry / routing | Backend API |
|---|---|---|---|
| `index.php` | Landing page with tiles to all tools | static | — |
| `onboard/` | Yosi staff "Onboarding" portal: create/modify practices, locations, staff users, EMR creds, features, logos, Zoho, test-patient removal, settings tool | `onboard/index.php` (login) → `dashboard.php`, `onboard.php`, `modify_practice.php`, `practice_edit*.php`, `user.php`, `features.php`, `settings_tool.php`… AJAX in `onboard/AjaxContents/` | `qainternalapi/onboard/{practice,user,features,logs}/v1/*` (+ `/portal/` and `qasettingsapi`) |
| `page-cms/` | Per-practice workflow / intake-page / question CMS ("Yosi settings for <dept> - <practice_id>") incl. registration, PDF, messaging, payment, surveys, scheduling, advanced scheduling, on-demand, self check-in, RTE eligibility, MRA, custom data transfer | `page-cms/index.php?p=<page>` → `pages/<page>-settings.php` (pretty URLs e.g. `/page-cms/registration`); AJAX `page-cms/ajax/*.php`; menu `includes/config-menu.php` | `qainternalapi/portal/<module>/v1/*` (`API_URL_BASE`), config-portal (`API_URL_BASE_CONFIG`), insurance search on patient API |
| `capsuleportal/` | Stripped clone of page-cms + Capsule pharmacy feature toggle and impression reports | `capsuleportal/index.php?p=...`, `ajax/capsule-pages.php` | `qainternalapi/capsuleportal/practice/v1/*` |
| `customer-support/` | Read-only support console: search patient, registration/EMR activity, message/payment/survey logs, webservice (EMR API) logs, regenerate PDF | `customer-support/index.php`, `search-patient.php`, `registration-activity.php`, `emr-activity.php`; AJAX `ajax/*.php` (guarded by `ajax/_auth_guard.php`) | `qainternalapi/customersupport/user/v1/*`; PDF via `qaapi/registration/pdf/v1/` |
| `bulkinvite/` | Zend app: bulk invite ETL "transmitter" (upload patient list → invites) | `/bulkinvite/etl/transmitter` | own module `Etl` |
| `language-portal/` | Manage translated strings (Spanish etc.) for dynamic fields | `language-portal/index.php`, `List.php`, `add.php`, `edit.php` | onboard config |
| `portal-developer-forms/`, `portal-manager-forms/` | Form portal (PDF form digitization): developer maps form variables, manager reviews/approves/clones (recent PR merged manager into developer portal) | `index.php`, `mybucket.php`, `view.php`, `approve.php`, `completedforms.php` | `qainternalapi/formportal/{variables,formupload}/v1/*`; DB `yosi_forms` |
| `portal-developer-agreementforms/`, `portal-manager-agreementforms/` | Same as above for card/payment agreement forms | same | `qainternalapi/formportalagreement/...`; DB `yosi_forms_card_aggrement` |
| `portal-admin-forms/` | Legacy admin: add providers, doctor profile | `addproviders.php`, `doctor_profile.php` | legacy mock API |
| `healthcheck/` | health endpoint | `healthcheck/index.php` | — |

### api_internal (Zend MVC, PHP 7; each sub-project `public/index.php`; routes `/<module>/v1[/:action]` → `<action>Action()` in `module/<M>/src/v1/Controller/IndexController.php`, SQL in `module/<M>/src/v1/Model/*Table.php`)
| Sub-project | Modules (route prefix) | Used by |
|---|---|---|
| `onboard/` | `practice/v1` (PracticeTable 16.9k lines), `user/v1` (UserTable 6.1k), `features/v1`, `logs/v1` | app_internal/onboard |
| `portal/` | `practice/v1`, `registration/v1`,`/v2`, `pdf/v1`, `message/v1`,`/v2`, `payment/v1`, `summary/v1`, `ondemand/v1`, `ondemand-message-settings/v1`, `ondemand-page-clone/v1`, `eligibility/v1`, `selfcheckin/v1`, `mra/v1`, `mapping/v1`, `reports/v1`(+`/manual`) | page-cms |
| `capsuleportal/` | `practice/v1` (login, practiceSearch, savePracticeSetting, exportImpressionCount/Logs, updateCapsuleEligibility) | capsuleportal |
| `customersupport/` | `user/v1` (UserTable 6.5k) | customer-support |
| `formportal/`, `formportalagreement/` | `variables/v1`, `formupload/v1` | form portals |
| `database/` | SQL migrations e.g. `migrations/2026_10_05_cts1612_athena_consent_category.sql`, `scripts/cts1612_convert_policy_page_in_place.sql` | manual DB deploy |

Config loading: `api_internal/<sub>/config/application.config.php` globs `configuration_app/back-end-config/yosi-config/<sub>/{global,local,config}.php`.

### configuration_app (no runtime UI; shared config + shared library)
- `back-end-config/yosi-config/<service>/{config,global,local}.php` — per-API DB connection + constants (services: bulkinvite, common, cron, customerconfig, dashboard, fileupload, formportal, formportalagreement, onboard, pmp-api, portal, postvisit, registration, scheduling, r). Contains secrets — never copy values.
- `back-end-config/yosi_library/` — shared PHP library (`CommonLibrary\*`): EMR plugins (AdvancedMD, Allscript, Athena, Elation…), AWS/Cognito (`AwsOauthPlugin`), calendar, crypto, Mandrill, `EmrServiceLayer`, and **`Database/*.php` = logical→physical table-name registries** (`$_CMS_DB_CONFIG`, `$_EMR_DB_CONFIG`, …) used everywhere as `$this->cms_db.$this->cms_tb['x']`.
- `front-end-config/<app>/config.php` — per-frontend URL/bucket constants (arrival-app, covid-schedule, customer-support, dashboard, form-portal(-agreement), onboard, page-cms, pvs-portal, registration, schedule-admin, schedule-configuration, self-scheduling), `orbit/orbitPlugin.php`.
- Feature flags are NOT in configuration_app; they live in DB (see §4).

## 2. Onboarding (app_internal/onboard + api_internal/onboard)

### 2.1 Screens (all under `https://qainternal.yosicare.com/onboard/`)
- `index.php` login (Yosi staff; `AjaxContents/user_login.php` → `user/v1/login`). AJAX files include `AjaxContents/_auth_guard.php` (session check).
- `dashboard.php` → `Includes/admin_dashboard.php`: two tiles **ONBOARD NEW PRACTICE** (`onboard.php`) and **MODIFY EXISTING PRACTICE** (`modify_practice.php`).
- Header nav (`Includes/header.php`): Home, Practice Upload (`excel/file_upload.php`), Customer (`customer.php`, Zoho customer search), Practice Staff Export (`practice_staff_export.php`), Password Config (`password_config.php`), Ipad log (`ipad_log.php`), Logout.
- `modify_practice.php` → search practice (`AjaxContents/get_practice.php` → `practice/v1/getPractice`) → result table `AjaxContents/practice_details_table.php` (Practice ID / Practice Name / Location Name (inline rename → `updateLocationName`) / Actions). Action buttons:
  - **Edit** → `practice_edit.php?pid=` (EMR connection + practice detail)
  - **User** → `user.php?staff_id=` (dashboard staff users of the practice's customer)
  - **Features** → `features.php?pid=` (per-practice feature flags, `yosi_cms.practice_features`)
  - **Settings Tool** (only if `yosi_cms.master_emr.settings_portal_flag='Y'` for the practice's EMR) → `settings_tool.php`
  - **Self scheduling** (feature `self_scheduling_flag=Y`) → `self_scheduling_settings.php`
  - **TeleHealth Calender** (feature `telehealth_calendar=Y`), **Outlook Calender** (`outlook_calendar=Y`), **Intesa Setting** (`enable_intesa=Y`) → `intesa_insurance_list.php`
  - **Survey Admin** (`reputation_management_flag=Y`) → opens patient portal `PORTAL_WEB_BASE/login.php?pid=`
  - **Practice Meta** ("CS Ticket Automate") → `practice_meta.php?pid=` — manage EMR meta lists: providers (+photo/speciality/display name/status), appointment types (status, telehealth, display name), insurance, allergies, medications, surgeries, family/past medical history; Excel bulk import (`AjaxContents/excel_*.php` → `practice/v1/excel*`).
  - **Cross Location Practice Grouping** → `cross_location_grouping.php?emr_pid=` (`practicesLocGroupList`/`savePracticesLocGroup`).
- Other pages: `default_question_setting.php` (per-EMR default question/endpoint settings → `getEmrDefaultQuestionsSettings`/`updateEmrDefaultQuestionsSettings`), `logo_upload.php`, `logs.php` (`practice/v1/logs`), `remove_test_patients.php`, `zoho.php`/`zohoConsole.php` (Zoho CRM), `SupportRemoteAuth.php`/`SupportRemotesignup.php`, `outlook_authentication.php`.
- `check_password.php` (behaviour only): "Search Password Using Email ID" page; on change of the email box, `js/admin.js` (~L1582) posts to `AjaxContents/checkPassword.php` → `user/v1/checkPassword`, which looks up `yosi_emr.practice_staff` by email (YCC variant when enabled) and returns the staff member's stored credential in readable form, rendered in `#password_dtls_table`. I.e. staff credentials are stored reversibly — flag as a security-sensitive page; QA should not use or record its output.

### 2.2 Onboard new practice (`onboard.php` → POST `practice/v1/onboard`)
Form inputs: EMR type (list from `practice/v1/getEmrTypes` = `yosi_cms.master_emr`), expected completion date, existing customer (`exist_customer_id`) OR new customer (email, mobile, name, first/last name, initial login secret), practice friendly (department) name, options `survey_option`, `self_scheduling_option`, `ondemand_form`, `privia_customer`, and N practice rows: `practice_id[]` (Yosi practice id), `practice_name[]`, `bandwidth_app_id[]`, `bandwidth_from_no[]` (SMS sender), logo file per practice (uploaded to S3 logo bucket as `<pid>/logo.<ext>` and `logo/<pid>.<ext>`). Text fields are encrypted client-side of the API (`enc()`) before POST.

EMR-specific fields by `emr_type` id (EMR names inferred from field sets in `onboard.php` L43-120):
| emr_id | EMR | onboard fields / extra tables |
|---|---|---|
| 1 | athenahealth | `emr_practice_id[]`, `emr_department_id[]`, `emr_form_id[]`; provider group fetched from cron `athenametatoyosi/v1/getProviderGroupIdFromAthena` |
| 2 | MDOffice (HL7 files) | `siu_path`, `siu_process_path`, `adt_path`, `current_text_path`, `location_key` |
| 5 | eMD (FTP) | host, port, username, folder, location_key → `yosi_emr.practice_ftp_details` |
| 7 | Cerner | `cerner_location_id`, `cerner_server_type` |
| 9 | RevEHR | username, url, emr_practice_id (+ `yosi_cms.revehr_folder_name`) |
| 11 | SmartLink | username → `yosi_emr.practice_smartlink_authentication` |
| 13 | Elation | client id, username, service location(s) → `yosi_emr.emr_credintial` |
| 15 | MicroMD (MMD) | folder, location_key, organization_id, api_location_id → `yosi_emr.mmd_api_next_run_time` |
| 19 | UrgentIQ | client code, clinic id → `yosi_emr.urgentiq_client_practice_mapping`, `urgentiq_token` |
| 21 | Tebra (Kareo) | service location, emr practice id, customer key, username → `tebra_credentials` |
| 22 | Eclipse | token → `eclipse_credentials`; default appt types copied from `yosi_emr.eclipse_static_data` into `yosi_cms.master_appointment_type` |
(Other EMRs — AdvancedMD, Epic, Allscripts, Yosi standalone — confirm ids in `yosi_cms.master_emr`; adapters live in api_cron / `yosi_library`.)

Backend: `api_internal/onboard/module/Practice/src/v1/Controller/IndexController.php::onboardAction` (~L483) → `Model/PracticeTable.php::onboard()` (L2458) or `onboard_ycc()` (L3183) when `ycc_dashboard.ycc_feature_enable.is_enabled='Y'` (`getYccEnable()` ~L16461). The same `_ycc` switch applies to most practice/user actions — **check which mode the env is in before DB verification**. Writes, in order:
1. New customer → `yosi_emr.practice_staff` (email, phone_number, friendly_name, first/last_name, super_admin, credential fields — values encrypted/encoded) — this is the **dashboard login user** ("customer" = super admin).
2. Per practice row → `yosi_emr.practice` (practice_id, practice_name, emr_id, emr_practice_id, emr_department_id/name, emr_form_id, provider_group_id/name, siu/adt/process paths, revehr_*, messaging_bandwidth_appid, messaging_from_number, practice_logo, page_condition_flag, im_register_for_edit_flag, settings_tool_access, expected_completion_date, privia flag…); EMR credential rows; `yosi_emr.practice_location`; `yosi_emr.staff_multi_practice` (staff↔practice, `staff_is_admin`); practice email settings; `yosi_emr.bulk_invite_alert` templates.
3. Calls portal API `mapping/v1/defaultSetting` (encoded `emr_id`,`practice_id`) → seeds CMS config (2.4); sets some `yosi_cms.practice_setting.setting_value='Y'`; calls `mapping/v1/featuresUpdate` (seeds `yosi_cms.practice_features` from `yosi_cms.master_feature` defaults) and `message/v1/createPracticeDefaultWorkflow`.
4. EMR meta pull via cron API: `athenametatoyosi/v1/updatePracticeMeta` (1), `revehrmetatoyosi/v1/updatePracticeMeta` (9), `micromdmetatoyosi/v1/getMetadata` + portal `registration/v1/duplicateStandAloneMetaForMicroMD` (15), `elationmetatoyosi/v1/updatePracticeMeta` (13), `urgentiqtoyosi/v1/getPracticeMeta` (19) → fills providers / appointment types (`yosi_cms.master_provider`, `master_appointment_type`).
5. `synchronizeDataToSettingPortal()` (L4985) → `yosi_customer_config.master_location`, `practice_location`, `practice_user`, `user_location`, `practice_addon`, `practice_page_completion` (settings portal / YCC config-portal).
6. `settingUpdate()` (L8559): `self_scheduling_flag` in `practice_features` + `yosi_customer_config.practice_addon` + `yosi_cms.practice_setting` (master setting_access_name `self_scheduling`); `ondemand_form` → `practice_features`.
Logging: `onboardapirequestlog`, `setLog`.
Other onboarding entry points: `practice/v1/onboardNew` (`onboardNew` L7750 / `_ycc` L8125 — used by settings portal / remote signup), `practice/v1/practiceonboard` (L5501; `onboardtestlocation` creates a test location).

### 2.3 Modify practice (`practice_edit.php` → `practice/v1/practiceDetail`, save `practice/v1/updatePracticeDetail`)
`updatePracticeDetail()` (L1840) updates `yosi_emr.practice` (active_status, enable_disable_date, practice_name, practice_phone, practice_logo, emr_practice_id, emr_department_id, emr_form_id, provider_group_*, HL7 paths, revehr_*, messaging_bandwidth_appid, messaging_from_number, messaging_10dlc_enabled, is_consent_to_text, is_athena_consent_to_text, insurance_update_cron, patient_changed_cron, meta_insurance_update, meta_healthhistory_update, page_condition_flag, im_register_for_edit_flag, revehr_cron_flag), plus `practice_location`, `practice_ftp_details`, `practice_smartlink_authentication`, `emr_credintial` (Elation), `urgentiq_client_practice_mapping`, `yosi_practice.practice`, `yosi_customer_config.master_location`, Tebra/Eclipse creds (`updateTebraCredentials` L1639, `updateEclipseCredentials` L1679). Same page: Athena subscription status (`getAthenaSubscribeStatus`/`updateAthenaSubscribeStatus`), Elation webhook subscriptions, dashboard PDF split (`saveDashboardPdfSplit` → `yosi_emr.practice_dashboard_pdf_pages`), refresh practice meta (`refreshPractice`), sync future appointments (`syncFutureAppointments`).

### 2.4 What `mapping/v1/defaultSetting` seeds (portal `Mapping/src/v1/Controller/IndexController.php` ~L35-70; `Model/MappingTable.php::defaultSetting` L59)
- If `yosi_cms.practice_onboarding_clone_mapping` has a row for the EMR (or an `emr_id IS NULL` wildcard row): fires `practice/v1/practiceClone` from `template_practice_id` with `setting_options` = keys of the `settings_clone` JSON — async `shell_exec curl`, so **failures are silent** (verify result in DB).
- Else copies defaults: `default_practice_setting_mapping`→`practice_setting`; `default_page_mapping`(+`master_page_category`)→`practice_page`; `default_page_setting_mapping`(+`master_page_setting`)→ page flags on `practice_page`; `default_page_question_mapping`(+`master_question`,`master_page_section`)→`page_section_mapping`+`page_question`(+`question_conditional_question`); updates `yosi_emr.practice`.
- `practiceClone` option codes (portal `Practice/src/v1/Model/PracticeTable.php` L1059-1378; executed in priority order 1,2,5,8,3,7,4,6,9): **1** practice settings, **2** PDF pages (S3 copy + `yosi_cms.clone_pdf_mapping`, `practice_pdf_setting`), **3** registration/intake pages (`registration/v1/cloneRegistrationSetting`), **4** messaging workflows (`message/v1/clonePracticeAllWorkflows`), **5** payment settings, **6** survey (`survey/v1/cloneSurvey`, survey API), **7** MMD default message workflow, **8** self-check-in settings, **9** On-Demand (`ondemand-message-settings/v1/cloneOndemandMessageSettings`). `syncTemplateSettings` (L2052) back-fills missing default settings into template practices (`dry_run=Y` supported).

### 2.5 Feature flags (`features.php` → `practice/v1/practiceFeatures` / `updatePracticeFeatures`)
Stored in `yosi_cms.practice_features (practice_id, field_name, field_value, delete_flag)`; catalog `yosi_cms.master_feature (field_name, default_value, field_description)`. `practiceFeatures()` (L964) auto-calls `mapping/v1/featuresUpdate` when master has more features than the practice — the practice counter is never incremented, so this async back-fill fires on every page load.
Known field_names (from `features.php`):
- page-cms tab toggles: `is_enable_{registration,messaging,customdatatransfer,eligibility,payment,ondemand,autocheckin,scheduling,pdf,survey}_tab`
- products: `self_scheduling_flag`, `enhanced_scheduling`, `reputation_management_flag`, `ondemand_form`, `ipad_ondemand_form`, `covid_schedule`, `invite_patient_flag`, `intake_subscription_flag`, `scheduling_subscription_flag`, `intake_new_design`, `hpi_new_functionality_flag`, `walkin_calendar_flag`, `wait_time_management_flag`, `urgentcare_queue_management_flag`, `urgentcare_assign_provider`, `telehealth_calendar`, `outlook_calendar`, `emr_telehealth_flag`, `enable_intesa`, `enable_intera`, `enable_medpod_flag`, `web_socket_flag`, `is_live_translate_enable`, `is_bh_autoreply_enable`, `press_to_text_enabled`
- dashboard: `dashboard_notes`, `dashboard_notification`, `dashboard_pdf_split_flag`, `dashboard_refer_column_flag`, `dashboard_default_tab_view`, `dashboard_intake_status_popover`, `dashboard_two_way_communication_v2`, `appointment_list_view_v2`, `show_provider_in_patient_list`, `show_appointment_type_in_patient_list`, `multiple_pdf_download_button`, `view_in_progress_intake_pdf`
- single invite: `dob_field_in_single_invite`, `gender_field_in_single_invite`, `patient_id_field_in_single_invite`, `provider_in_single_invite_flag`
- messaging: `two_way_communication_callback`, `two_way_communication_for_scheduled_patients`, `emr_search_for_two_way_communication_v2`, `show_two_way_chats_only_for_selected_practice`, `yosichat_all_communication_sync`, `yosichat_bulk_messaging`, `enable_sending_messages_for_practice` (+`sending_messages_start_date/_end_date`), `enable_contacting_patients`, `scheduled_or_contacted_patients`, `check_contact_preference_appointment_sms`, `survey_manual_sending`
- notifications: `new_patient_email_notification`, `staff_notification_emails`, `registration_completed_notification`, `self_scheduling_dashboard_notification`, `file_upload_notification_flag`, `file_process_notification_flag`
- EMR/data: `instant_insurance_emr_push_flag`, `enable_patient_insurance_update`, `enable_patient_changed_cron`, `eligibility_in_dashboard`, `eligibility_after_appointment_created`, `enable_show_medication`, `enable_show_pharmacy`, `enable_show_pharmacy_medication`, `appointment_referral_source_pdf`, `appointment_type_flag`, `provider_grouping_flag`, `scancard_support_text_flag`, `payment_contracttext_update_flag`, `enable_multi_patient_same_number_feature`, `enable_fo_feature`, `enable_google_tag_manager` (+`google_tag_head/body`)
Side effects in `updatePracticeFeatures()` (L1039): `hpi_new_functionality_flag` also copied to `yosi_emr.practice`; `covid_schedule=Y` calls scheduling `scheduling/portal/v1/covidDefaultConfig`; `enhanced_scheduling` assigns `yosi_emr.practice.yosi_customer_id`; `self_scheduling_flag` seeds `yosi_cms.selfschedule_question` from `master_selfschedule_question` and `yosi_emr.practice_staff_module_configs` for the super admin, then `settingUpdate`; `registration_completed_notification` toggles `yosi_emr.bulk_invite_alert.delete_flag`; `new_patient_email_notification`/`staff_notification_emails` → `updateFeatureCustomer`.

### 2.6 Dashboard practice users (`user.php` → `user/v1/*`; `api_internal/onboard/module/User/src/v1/Model/UserTable.php`)
- Legacy model (YCC off): `yosi_emr.practice_staff` (user: email, phone, names, `super_admin` 1/0, credential metadata, `delete_flag`) + `yosi_emr.staff_multi_practice (staff_id, practice_id → yosi_emr.practice.id, staff_is_admin, delete_flag)`; per-module access `yosi_emr.practice_staff_module_configs`; mirrored to `yosi_customer_config.practice_user` / `user_location`.
- YCC on: `ycc_dashboard.users`, `ycc_dashboard.user_mapped_location (user_code, yosi_location_code)`, `customer_location`, `roles`, `role_permissions`, `user_permissions`.
- Actions: list `customerAccountDetail`/`getUserList` (`AjaxContents/viewstaff.php`); add staff `addNewStaff` (L2118 / `_ycc` L2595; sends credential/activation email via Mandrill, `buildAddStaffCredentialEmail`); `verifyEmail`/`verifyMobile` (uniqueness); `makeAdmin`; `deleteStaff` (soft delete); `checkSuperAdmin`/`newSuperAdmin` (change customer owner); `updateSendEmail`; `addSecurityProtocol`/`passwordConfig` (password policy, `password_config.php`); staff OTP + reset (`practice/v1/staffOtpRequest`, `CheckStaffOTP`, `StaffResetPassword` → `yosi_emr.practice_staff_otp`); `getStaffMultiPractice`; `addLocationsToStaff` (L6036).
- Practice Staff Export: `practice_staff_export.php` → `practice/v1/getPracticeStaffExport`.

### 2.7 Remove test patients (`onboard/remove_test_patients.php` → portal `registration/v1/deleteTestPatients`)
Inputs: practice_id, appointment_date, `delete_patient_flag` (`dashboard` default | `ondemand`). Soft-deletes (`delete_flag='Y'`) invites in `yosi_emr.emr_invite` (or `yosi_ondemand_forms.invite`) joined to `emr_patient`/`emr_appointment` where appointment_date matches and patient last name = **TESTPATIENT** (compared in encrypted form). PHI columns such as `emr_patient.last_name` are stored encoded — plaintext SQL WHERE on names will not match. Source: `api_internal/portal/module/Registration/src/v1/Model/RegistrationTable.php::deleteTestPatients` (~L14073).

## 3. Page CMS (app_internal/page-cms + api_internal/portal)

### 3.1 Access & navigation
- URL: `https://qainternal.yosicare.com/page-cms/` → `index.php` routes `?p=<page>` (pretty URLs `/page-cms/<page>`) to `pages/<page>-settings.php` inside header/footer templates; `p=advanced-scheduling` without `scheduler_workflow_id` redirects to `advanced-scheduling-workflow`.
- Login `pages/login.php` → portal `practice/v1/login` against `yosi_cms.cms_portal_user`; practice visibility limited by `yosi_cms.cms_portal_user_practice_list (staff_id, practice_ids, emr_id)`. Session keys: `PRACTICE_LOGIN`, `_PAGE_CMS_STAFF_ID`, `CONFIG_PRACTICE_ID`, `CONFIG_PRACTICE_DETAILS` (department_name…).
- Practice picker: `ajax/practice-search.php` → `practice/v1/practiceSearch` (LIKE on practice_id / name; joins `yosi_practice.practice`, `yosi_cms.master_emr`). Landing `?p=dashboard` = summary of current settings with view/edit/clone.
- Header "Yosi settings for <department_name> - <practice_id>"; tab menu `includes/config-menu.php`. Tab visibility = `practice/v1/practiceDefaultSetting` flags, which come from `yosi_cms.practice_features` `is_enable_*_tab` (set in Onboard → Features) plus settings:

| Tab (`?p=`) | Page file | Shown when | Main API (base `qainternalapi/portal/`) |
|---|---|---|---|
| Practice settings (`practice`) | `pages/practice-settings.php` | always | `practice/v1/practiceSetting`, `savePracticeSetting`, `practiceSettingAutoSave` (`ajax/practice_autosave.php`), internal notes |
| PDF Pages (`pdf`) | `pdf-settings.php` | `is_enable_pdf_tab=Y` | `pdf/v1/*` (practice_pdf_setting, pdf_custom_field*) |
| Registration Settings (`registration`) | `registration-settings.php` | `is_enable_registration_tab=Y` | `registration/v1/*` (pages, sections, questions, workflow groups) |
| Messaging Settings (`messaging`) | `messaging-settings.php` | `is_enable_messaging_tab=Y` | `message/v1`, `/v2` (pms_* workflows/templates) |
| Patient Surveys (`reputation`) | `reputation-settings.php` | `is_enable_survey_tab=Y` and survey enabled | survey API `survey/v1/*` |
| Scheduling / Advanced scheduling (`scheduling`, `advanced-scheduling(-workflow)`, `payment-scheduling`) | `scheduling-settings.php`, `advanced-scheduling-*.php`, `payment-scheduling-settings.php` | `is_enable_scheduling_tab=Y` | scheduling API `schedule/v1`,`v2` (`ajax/scheduling-v3/*`, `saveSchedule*.php`) |
| Custom Data Transfer (`customdatatransfer`) | `customdatatransfer-settings.php` | `is_enable_customdatatransfer_tab=Y` | `practice/v1/addEditcustomDataTransfer` etc. (`yosi_cms.practice_custom_data_transfer`) |
| Payment (`payment`) | `payment-settings.php` | `is_enable_payment_tab=Y` | `payment/v1/*` (payment workflows) |
| On-Demand (`on-demand`, new UI `on-demand-new`) | `on-demand-settings.php`, `on-demand-new-settings.php` | `is_enable_ondemand_tab=Y` (+ feature `ondemand_form`) | `ondemand/v1`, `ondemand-message-settings/v1`, `ondemand-page-clone/v1` |
| Self check-in (`selfcheckin`) | `selfcheckin-settings.php` | `is_enable_autocheckin_tab=Y` | `selfcheckin/v1/*` |
| Eligibility / RTE (`eligibility`, `rte_eligibility`) | `eligibility-settings_v1.php`, `rte_eligibility-settings.php` | `is_enable_eligibility_tab=Y` | `eligibility/v1/*` (`yosi_cms.rte_config`, `rte_config_appointment_type`, `rte_config_provider`, `rte_config_settings`) |
| Multi-resource (MRA) (`multi-resource`) | `multi-resource-settings.php` | `is_mra_tab_enabled` = practice setting `allow_all_appointments=Y` | `mra/v1/*` (`yosi_cms.mra_groups`, `mra_group_appointment_types`, `mra_group_templates`, `mra_default_templates`, `mra_settings_log`) |
| Summary (`summary`), Dashboard (`dashboard`) | `summary-settings.php`, `dashboard-settings.php` | — | `summary/v1/*` |

`capsuleportal/` is an older fork of the same UI (practice/pdf/registration/messaging/payment/summary tabs) plus the Capsule toggle.

### 3.2 Data model for intake (all `yosi_cms` unless noted)
```
master_page_category (page type: demographics, insurance, policy/athena_consent, esign, thank-you, …; page_access_name)
  └─ practice_page (per practice: page_name/_sp, page_category_id, page_order, page_active_flag, page_skip_flag,
       page_prefill_flag, summary_page_flag, display_menu_title, page_description, disable_ipad_flag, disable_web_flag,
       age_condition_flag/start/end/measure_type, gender_condition_flag/value, returning_patient_flag + condition,
       additional_filter_flag, policy_* (text, agree/decline button text, expired_months, athena location),
       thank_you_* , walkin_* , skip_esign_page, signoff_page_setting, patient_response_condition, internal_notes, delete_flag)
     ├─ page_section_mapping (page_id, section_id→master_page_section, section_name, section_active_flag,
     │     section_add_more_flag, section_name_show_flag, section_order)
     │     └─ page_question (practice-level question config; see 3.3) → master_question (global question definition)
     │           ├─ question_option (+question_option_custom per practice, question_option_rules_mapping)
     │           ├─ question_conditional_question (show child question when parent answer matches; operator/condition)
     │           ├─ question_dynamic_option_question
     │           ├─ question_emr_custom_field_setting (+question_emr_custom_field/_option) → EMR custom field id mapping
     │           └─ page_question_policy (policy/consent question config)
     ├─ page_emr_custom_field_setting (+page_emr_custom_field/_option)
     ├─ page_pdf_page (PDF pages attached)
     └─ page_workflow_appttype_provider (page_id, ref_type ∈ {workflow, appttype, provider}, ref_id, delete_flag)  = "Display page for"
workflow_group (practice_id, name, delete_flag)
  ├─ work_flow_group_appointment (workflow_group_id, appointment_type_id→master_appointment_type.id)
  └─ work_flow_group_provider (workflow_group_id, provider_id→master_provider.id)
practice_setting (practice_id, setting_id→master_practice_setting, setting_value, required_flag, default_show_flag, delete_flag)
master_practice_setting (setting_access_name, setting_type: practice|payment|selfcheckin|…, default_value) + _category + _option
registration_appointment_type_name / registration_provider_type_name (match by "name" or "id")
```
Defaults/templates: `default_page_mapping`, `default_page_setting_mapping`, `default_page_question_mapping`, `default_practice_setting_mapping` (per EMR), `practice_onboarding_clone_mapping` (EMR → template practice). Master lookups: `master_field_type`, `master_question_type`, `master_endpoint` (EMR endpoint list), `master_emr`, `emr_field_mapping`, `language_dynamic_fields`.

### 3.3 Question fields (`includes/question_details.php`, `ajax/save-question.php` → `registration/v1/saveQuestion`; model `RegistrationTable.php::saveQuestion` ~L4311)
- **master_question** (global; created when a new custom question is added): `question_name`/`_sp`, `support_text`/`_sp`, `question_type_id` (→`master_question_type`), `field_type_id` (→`master_field_type`), `question_access_name`, `yosi_table_name` + `yosi_field_name` (where the answer is stored in Yosi tables, e.g. `yosi_app.patient_detail.<col>`), `emr_table_name` + `emr_field_name` (EMR-side mapping used by push/prefill), `pdf_field_name`, `encrypt_flag` (answer stored encrypted), `component_flag`, `option_table_name/_fields`, `field_option_dynamic_flag_name`.
- **page_question** (per practice/page): `practice_id, page_id, section_id, question_id, question_name(_sp), support_text(_sp), question_order, question_active_flag, required_flag (Y/N), patient_can_edit_flag (Y/N; prefilled answer editable by patient), question_name_show_flag, data_prefill_flag (prefill from EMR/previous visit), data_source (`yosi` | `emr` | `practice` — where prefill/options come from), emr_question_flag + emr_endpoint_id (fetch from EMR endpoint), card_side (`both` = default; otherwise a single side — exact single-side values not confirmed in code — for insurance/ID photo questions), merge_front_back (Y = merge front+back images into one; forced N by patient API when card_side ≠ both), take_photo_at (`same` | `final`), prefill_info_from_photo (OCR), show_desktop/ipad/mobile_flag, disable_ipad_flag/disable_web_flag, additinol_values_flag, negative_value_flag, no_to_other_values_flag, idont_value_flag(+text), conditional_question_flag/parrent_question_id/operator/condition, dynamic_option_flag, custom_option_flag, insurance_* (multiple dropdown, plan/type display name, skip, swap_insurance_used_flag), effective_date_flag, display_question_image_flag/question_image_path, information_text, alert_text_emr, enable_medpod_flag, intesa_radio_button, delete_flag`.
- Other question actions (`ajax/page-actions.php`): `pageActive`, `removePage`, `saveSection`, `removeSection`, `removeQuestion`, `saveQuestionOrder`, `saveSectionOrder`, `savePageOrder`, `saveQuestionRequiredAndNote`, `updatePageDetails`, `approveQuestion` (v2). Clone: `ajax/clone-question.php`, `ajax/clone_page.php`, `ajax/apply-pages.php` (`applyToOtherPages`). EMR question import: `ajax/fetch-questions.php` → `fetchEncounterQuestions`, `fetchFormIdQuestions`, `fetchMasterQuestionnaire(List)`, `intraFetchQuestions` (Intera); Athena screeners (v2 `getAthenaQuestionnairescreeners`, `saveScreenerScore`, `saveScreenerObervation`).
- Pages: `registration/v1/savePage` (L3088) writes `practice_page`, auto policy questions into `page_section_mapping`/`page_question`, `page_emr_custom_field_setting`, and "Display page for" → `page_workflow_appttype_provider` (ref_type workflow/appttype/provider, ~L3730-3815).
- Workflow groups: `registration/v1/saveWorkflow` → `workflow_group`, `work_flow_group_appointment`, `work_flow_group_provider`; delete `deleteWorkflow`.
- Patient response conditions: `savePatientResponseConditions`/`getPatientResponseConditions` (`ajax/patient_response_conditions.php`).
- **On-Demand mirror**: if feature `ondemand_form=Y` (`isPracticeODEnabled` L14635), page/question saves are mirrored into `yosi_ondemand_forms.*` (same table names; rows linked by `ref_id` = cms id) via `registration/v1/dataSyncToOdTable` (`convertToShell` ~L15267). Since CTS-1853 a failed sync is only written to the PHP error log (`CTS-1853 On-Demand sync failed`) — the UI still reports success.

### 3.4 How the patient app consumes it (api_application, for context)
`api_application/registration/module/Practice/src/v1/Model/PracticeTable.php::pagesDetails` (L252) / `pagesDetailsNew` (L6314):
1. Resolves appointment(s) for the invite (`yosi_emr.emr_invite` → `emr_appointment`, incl. multi-appointments / MRA groups) or self-schedule/walk-in params.
2. Reads practice settings `appointment_type` / `provider_type` (match by `name` or `id`), `registration_workflow_mismatch(_spanish)` message, race/ethnicity/language source, insurance title type.
3. Finds matching `workflow_group` via `work_flow_group_appointment` + `work_flow_group_provider` (~L800-815), then page ids via `page_workflow_appttype_provider`; applies age/gender/returning-patient page conditions, return-patient page block list (`yosi_emr.return_patient_page_block_list`), e-sign skip, self-schedule insurance-page skip.
4. If no page matches → shows the workflow-mismatch message ("It looks like you do not need to complete any questionnaires…").
5. Loads questions: `page_question pq` ⨝ `master_question mq` ⨝ `master_field_type` ⨝ `page_section_mapping` ⨝ `practice_page` ⨝ `master_page_category` ⟕ `question_emr_custom_field_setting`, filtered `page_active_flag='Y'`, `question_active_flag='Y'`, `delete_flag='N'`, ordered by page_order, section_order, question_order (~L1040-1140). Fields map to front-end keys: `required_flag→field_required`, `patient_can_edit_flag→field_edit_flag`, `card_side→field_card_side_flag` (default both), `merge_front_back→field_merge_image_flag`, `yosi_field_name→table_field_name`, `data_source`, `emr_field_name`.
6. Prefill: if `emr_question_flag=Y` and emr table/field set, value fetched from EMR-synced data (`yosi_emr.emr_patient`, …); answers saved by `Patient/src/v1/Model/SaveAnswerTable.php` to `yosi_app` (`patient_detail`, `patient_insurance`, `patient_custom_page_answer`, `patient_invite_page_mapping`, `patient_invite_processed_pages`, …). EMR push adapters (`api_application/pushemr/module/Yosi<emr>/`) read `page_question`/`master_question.emr_field_name` to map answers back to the EMR.
On-Demand forms use `yosi_ondemand_forms` copies (`OndemandPracticeTable.php`, `getInviteOndemandPages`).

### 3.5 Other Page CMS areas (tables)
- Messaging (`message/v1`,`v2`): `pms_practice_workflow` (workflow per practice; appointment-type/provider filters `pms_practice_workflow_appointment_type`, `pms_practice_workflow_providers_list`), `pms_practice_workflow_messaging` (+`_day`), `pms_practice_messaging_template` (SMS/email templates; keys `pms_template_key`; defaults `pms_default_messaging_template`), `pms_practice_workflow_landing_page_setting`, `pms_action_condition`, `pms_messaging_option`, clinic-closed / no-show / reschedule / wait-time templates (`ajax/*_message_template.php`), `yosi_customer_config.practice_message`. Default workflow created at onboarding by `message/v1/createPracticeDefaultWorkflow`.
- Notification settings: `ajax/notification-settings-load/save.php` → `practice/v1/getNotificationSettings`/`saveNotificationSettings` (`Practice/src/v1/Model/NotificationSettings.php`).
- PDF: `practice_pdf_setting`, `pdf_custom_field`, `pdf_custom_field_mapping`, `pdf_custom_field_option`, `pdf_custom_field_setting`, `master_pdf_location`, `clone_pdf_mapping`.
- Payment: payment workflows (`ajax/payment-workflow*.php` → `payment/v1/*`), settings in `practice_setting` (setting_type payment: `collect_payment`, `payment_appointment_types`, `self_pay_appointment_types`, `skip_payment_appointment_types`, `skip_cc_on_file_appointment_types`, `provider_payment_flag`, `location_payment_flag`, `appointment_type_payment_flag`). `createPaymentIfEnable` (Practice model L1991).
- Custom data transfer: `practice_custom_data_transfer` (+ `master_custom_action_type`, `master_custom_value_type`, `master_custom_target_field_type`); schedule query params `practice_schedule_custom_query_value`.
- Display names: `ajax/display-names.php` → `displayNameChange`/`displayNameList` (appointment type / provider friendly names).
- Department settings: `ajax/department-settings.php` → `practiceDepartmentUpdate`.

## 4. Configuration app (`configuration_app`) and where configuration actually lives

### 4.1 Files (static, deploy-time; NOT editable through any UI)
- `back-end-config/yosi-config/<service>/global.php` — Zend `db.adapters` (`default_db`, `tracking_db`, `readonly_db` for portal) DSN/user per env. Secrets — never copy.
- `back-end-config/yosi-config/<service>/config.php` — `configurations.ENVIRONNMENT` + `GLOBAL_CONFIG` URLs/buckets. Example `portal/config.php`: `CRON_MODULE_URL` (qacronapi), `PAGE_CMS_URL`, `PORTAL_CMS_URL` (qainternalapi/portal), `SETTING_TOOL_URL` (qasettingsapi), `CAPSULE_PORTAL_URL`, S3 buckets (form collection, selfie, id-proof/licence, insurance, pdf, signature, reporting csv), log/report paths. `portal/txn-notifications.config.php` (transactional notification config), `common/config.php` (shared DB constants + crypto constants — secret).
- `back-end-config/yosi_library/` — shared `CommonLibrary` code loaded by every API: `Database/*.php` table registries (§6), `Cryptography` (PHI encode/decode used for names, emails, phone, request params), `Mandrill` (email), `Bandwidth` (SMS; OAuth 2.0 token mgmt YSC-269), `Aws`/`AwsOauthPlugin` (S3, Cognito), `AwsWebSocket` (Lambda push), EMR plugins (`Athena`, `Elation`, `AdvancedMD` (recent PR #99), `Allscript`, `Epic`, `MicroMD`, `ModMed`, `Smartlink`, `UrgentIQ`, `YosiEmr`, `EmrServiceLayer`), `RTE` (eligibility), `GoogleTranslator`, `UrlShortner`, `Webhook`, `Mongo` (UrgentIQ token log CTS-1959), `Log` (`LogPlugin` posts to `onboard/logs/v1/logs`). Commit `ccf636c8` adds `RequestGuard` request signing of shared-library calls to own APIs (inactive until a signing secret env var is set).
- `front-end-config/<app>/config.php` — frontend constants: API base URLs, S3 bucket names, Zoho OAuth endpoints (onboard), `PORTAL_WEB_BASE`, PDF preview endpoint (form-portal). `prod-secret/` holds key files (do not open/copy). `orbit/orbitPlugin.php` (Orbit HC API client).
- Env selection: each app maps HTTP_HOST → env (`qainternal`→qa, `preprodinternal`→preprod, `test1/2/3`, `cmsinternal`, `demointernal`, `uat`, else production). Locally modified (unstaged) on this machine: `configuration_app/front-end-config/dashboard/config.php` — check before trusting local copy.

### 4.2 Runtime configuration (DB) — what is configurable and where
| What | Table (schema.table) | Edited from |
|---|---|---|
| Per-practice product/feature flags (Y/N + some text) | `yosi_cms.practice_features` (field_name/field_value), catalog `yosi_cms.master_feature` | Onboard → Features |
| Practice settings (registration, scheduling, payment, self-check-in, walk-in, language, 2FA, branding…) | `yosi_cms.practice_setting` ⨝ `master_practice_setting` (setting_access_name, setting_type, default_value) + `master_practice_setting_category`/`_option` | Page CMS → Practice settings / other tabs; settings portal (`qasettingsapi`) |
| Practice/EMR connection + practice-level flags | `yosi_emr.practice` (emr_id, emr_practice_id, emr_department_id, active_status, messaging numbers, consent-to-text, cron flags, hpi_new_functionality_flag, settings_tool_access, enable_capsule/capsule_flag, yosi_customer_id…) | Onboard → Onboard / Edit |
| Additional named practice flags | `yosi_emr.practice_additional_flags (practice_id, name, flag)` e.g. `privia_customer_flag` | Onboard (privia customer) |
| EMR credentials/connection detail | `yosi_emr.emr_credintial`, `practice_ftp_details`, `practice_smartlink_authentication`, `practice_allscript_details`, `urgentiq_*`, `tebra_credentials`, `eclipse_credentials`, `practice_configs`, `practice_emr_detail`, `meta_endpoints` | Onboard |
| EMR capability per EMR | `yosi_cms.master_emr` (incl. `settings_portal_flag`), `master_endpoint` | DB only |
| Default question/endpoint config per EMR | via `practice/v1/updateEmrDefaultQuestionsSettings` | Onboard → `default_question_setting.php` |
| Onboarding template per EMR | `yosi_cms.practice_onboarding_clone_mapping (emr_id, template_practice_id, settings_clone JSON, delete_flag)` | DB only |
| Intake pages/questions/workflows | `yosi_cms.practice_page`, `page_section_mapping`, `page_question`, `workflow_group*`, `page_workflow_appttype_provider` | Page CMS → Registration |
| Messaging workflows/templates | `yosi_cms.pms_*` | Page CMS → Messaging |
| On-Demand forms | `yosi_ondemand_forms.*` (`practice_ondemand_messaging_settings`, `invite`, `od_users`…) | Page CMS → On-Demand |
| Self-scheduling | `yosi_selfschedule.*`, `yosi_emr.practice_self_scheduling_setting`, `yosi_cms.selfschedule_question` | Onboard → Self scheduling; Page CMS → Scheduling; schedule-admin (app_ycc) |
| Settings portal / YCC customer config | `yosi_customer_config.master_location`, `practice_location`, `practice_user`, `user_location`, `practice_addon (addon_id = product)`, `practice_page_completion`, `master_page` | Onboard sync; config-portal (app_ycc) |
| YCC dashboard switch | `ycc_dashboard.ycc_feature_enable.is_enabled` (Y → all `_ycc` code paths, users in `ycc_dashboard.users`) | DB only (global) |
| Capsule pharmacy | `yosi_emr.practice.enable_capsule/capsule_flag`, `yosi_cms.capsule_api_setting`, `yosi_emr.capsule_eligible_patient_details` | Capsule portal |
| Session timeout / portal users | `yosi_cms.session_timeout`, `cms_portal_user`, `cms_portal_user_practice_list` | DB |
| Notification settings | `yosi_emr.practice_notifications`, `practice_email_notifications`, `practice_email_settings` | Page CMS notification settings |

## 5. Customer support / admin tools — QA uses

### 5.1 Customer Support portal (`https://qainternal.yosicare.com/customer-support/`)
Read-only investigative console; backend `qainternalapi/customersupport/user/v1/<action>` (`api_internal/customersupport/module/User/src/v1/Model/UserTable.php`). Login `ajax/login.php`; all AJAX guarded by `ajax/_auth_guard.php`. Pages: `search-patient.php`, `registration-activity.php`, `emr-activity.php`.
| UI (ajax file) | API action | What it shows / QA use |
|---|---|---|
| `search_patient.php` | `searchPatients` (L190) | find patient/invite by practice_id + first/last name + phone; joins `yosi_emr.emr_invite/emr_patient/emr_appointment`, `yosi_tracking.invite_tracking`, `pci_server_log` → get invite_id/appointment for a test patient |
| `emrlist.php` | `emrlist` | EMR list for filter |
| `patient_details.php` | `patientDetails` (L1335) | full rendered intake answers per page/question (re-implements page/question resolution like the patient API) → compare against what patient entered |
| `registration_details.php` | `registrationDetailsToEmr` (L574) | EMR push result rows from `yosi_tracking.emr_push_results` for an invite → verify push success/failure + request/response |
| `emr_activity.php` | `emrToYosi` (L463) | EMR→Yosi sync activity (`emr_push_results` ⨝ `emr_invite`) by practice/date/patient |
| `ondemand_details.php` | `ondemandDetailsToEmr` (L6022) | On-Demand form push results |
| `message_log.php` | `messagingDetails` (L1038) | SMS/email workflow messages sent for an invite (workflow_msg_key, content, timestamps) |
| `registration_activity.php` | `bandwidthLog` (L1211) | Bandwidth SMS delivery log |
| `payment_log.php` | `paymentLog` (L1286) | payment attempts (card on file, success flag) |
| `schedule_details.php` | `schedulingLog` (L5720) | self-scheduling log |
| `survey_log.php` | `postvisitsurveyDetails` (L5564) | post-visit survey invites/answers |
| `patientlog.php` | `patientlog` (L5687) | patient activity log |
| `summarylist.php` | `summaryList` (Appt/SIU based summary L5064/L5401) | per-day summary of invites (appointment- or HL7 SIU-based) |
| `webservice_log*.php` | `mmdApiDetailsLog`, `mmdApiDetailsLogSingle` | MicroMD API/file processing logs (`yosi_tracking.micromd_api_process`, `micromd_file_process`) incl. request/response/file content |
| `adtandJsonDetails.php`, `pvJsonDetails.php` | `AdtandJsonDetails` | HL7 ADT / JSON payload views |
| `generate_pdf.php` | patient API `registration/pdf/v1/` | regenerate intake PDF |

### 5.2 Other internal tools
- **Onboard** (§2): practice/EMR setup, features, users, Practice Meta (provider/appointment-type/insurance lists, Excel import), test-patient cleanup, iPad version log (`ipad_log.php` → `ipadVersionHistory`, `yosi_app.ipad_version_history`), logs (`logs.php`), Zoho customer (`customer.php`), Outlook/Telehealth calendar settings, Intesa insurance list.
- **Page CMS** (§3): all per-practice workflow configuration; also internal notes per practice (`practice/v1/saveUpadateInternalNotes`).
- **Capsule portal** (`/capsuleportal/`): enable Capsule per practice (`savePracticeSetting` → `yosi_emr.practice.enable_capsule/capsule_flag`), impression count/log Excel exports (`exportImpressionCount`/`exportImpressionLogs` from `yosi_emr.capsule_eligible_patient_details`, flags `capsule_impression_flag`, status), `updateCapsuleEligibility` (calls Capsule zip-deliverability API per athena (emr_id=1) practice zipcode; config `yosi_cms.capsule_api_setting`).
- **Bulk invite ETL** (`/bulkinvite/etl/transmitter`, Zend `bulkinvite/module/Etl`): per practice invite *transmitter* rules, *exclude* rules, *loader* (file load) — tables `practice_invite`, `practice_invite_transmitter`, `practice_invite_exclude`, `practice_invite_loader` (bulk-invite DB, see `yosi-config/bulkinvite`); `practiceinvitedownload` export.
- **Language portal** (`/language-portal/`): CRUD of translated question/page strings in `yosi_cms.language_dynamic_fields` (Practice_id, type, page_id, question_name…; uses `master_question_type`).
- **Form portals** (`/portal-developer-forms/`, `/portal-manager-forms/`, agreement variants): practice PDF form digitization pipeline. API `formportal/formupload/v1`: `search`, `addtobucket` (developer claims form → `yosi_forms.form_bucket`), `developerupload` (mapped form upload), `movetomanager`/`managerbucket`, `approve`/`approvelist`, `reviewlatter*` (`review_later`), `secondvalidationforms` (`second_validation_form`), `movetoproduction` (`practice_form`), `reopen`, `practiceFormClone`, `analytics`; variables via `formportal/variables/v1/getVariables|getPracticePages` (form field variable names to bind PDF fields to intake answers). Agreement variant uses DB `yosi_forms_card_aggrement`. Manager features were merged into developer portal (PR #128).
- **Portal admin forms** (`/portal-admin-forms/`): legacy add providers / doctor profile (mock API base) — low value for QA.

## 6. DB tables (schema.table → purpose → key columns / flag values)

Logical→physical names: `configuration_app/back-end-config/yosi_library/Database/*.php` (`$_CMS_DB_CONFIG`→`yosi_cms`, `$_EMR_DB_CONFIG`→`yosi_emr`, `$_APP_DB_CONFIG`→`yosi_app`, `$_PRACTICE_DB_CONFIG`→`yosi_practice`, `$_CUSTOMER_CONFIG_DB_CONFIG`→`yosi_customer_config`, `$_SCHEDULE_DB_CONFIG`→`yosi_selfschedule`, ondemand→`yosi_ondemand_forms`, forms→`yosi_forms` / `yosi_forms_card_aggrement`, tracking→`yosi_tracking`, YCC→`ycc_dashboard`, webhook→`yosi_webhook`). Conventions: almost every table has `delete_flag` ('N' active / 'Y' soft-deleted), `date_created`, `date_modified`, `last_modified_by`; flags are 'Y'/'N' strings; PHI/contact fields are stored encoded via `CryptographyPlugin` (compare encoded values, not plaintext). Read-only SELECT only on QA/preprod.

### yosi_emr (practice + EMR runtime)
| Table | Purpose | Key columns / values |
|---|---|---|
| `practice` | one row per Yosi practice/location | `id` (internal PK, used by staff_multi_practice), `practice_id` (Yosi practice id used everywhere else), `practice_name`, `emr_id` (→yosi_cms.master_emr; 1 athena, 2 MDOffice, 5 eMD, 7 Cerner, 9 RevEHR, 11 SmartLink, 13 Elation, 15 MicroMD, 19 UrgentIQ, 21 Tebra, 22 Eclipse), `emr_practice_id`, `emr_department_id/_name`, `emr_form_id`, `provider_group_id/_name`, `active_status` Y/N, `messaging_bandwidth_appid`, `messaging_from_number`, `messaging_10dlc_enabled`, `is_consent_to_text`, `is_athena_consent_to_text`, `insurance_update_cron`, `patient_changed_cron`, `meta_insurance_update`, `meta_healthhistory_update`, `page_condition_flag`, `im_register_for_edit_flag`, `settings_tool_access`, `hpi_new_functionality_flag`, `enable_capsule`/`capsule_flag`, `yosi_customer_id`, `practice_logo`, `delete_flag` |
| `practice_staff` | dashboard users (customers/staff) | `id`, `email`, `phone_number`, `first_name`, `last_name`, `friendly_name`, `super_admin` (1 = customer owner), credential/encoded fields (sensitive), `password_reset`, `delete_flag` |
| `staff_multi_practice` | user ↔ practice access | `staff_id`→practice_staff.id, `practice_id`→**practice.id**, `staff_is_admin`, `delete_flag` |
| `practice_staff_module_configs` | per-user module access (e.g. self scheduling) | staff/practice/module |
| `practice_staff_otp` | staff OTP for reset | |
| `practice_location`, `practice_ftp_details`, `practice_smartlink_authentication`, `practice_allscript_details/_tokens`, `emr_credintial`, `urgentiq_client_practice_mapping`, `urgentiq_token`, `mmd_api_next_run_time`, `tebra_credentials`, `eclipse_credentials`, `eclipse_static_data`, `practice_configs`, `practice_emr_detail`, `meta_endpoints` | EMR connection detail per practice | creds are secrets |
| `practice_additional_flags` | named extra flags | `practice_id`, `name` (e.g. `privia_customer_flag`), `flag` Y/N |
| `emr_invite` | patient intake invite (one per appointment/visit) | `id` (invite_id), `practice_id`, `patient_ref_id`→emr_patient.id, `appointment_ref_id`→emr_appointment.id, `multi_appointments`, `main_appointment`, `delete_flag` |
| `emr_patient` / `emr_appointment` | EMR-synced patient (encoded PHI) / appointment | `appointment_date`, `appointment_type(_id)`, `provider_id`, provider names, `appointment_rematch_id` |
| `emr_invite_status`, `invite_master`, `practice_invite`, `bulk_invite_alert` | invite status, bulk invite + alert email templates (`registration_completed_notification` toggles delete_flag) | |
| `practice_dashboard_pdf_pages` | dashboard PDF split config | |
| `practice_self_scheduling_setting`, `practice_scheduler_apps`, `athena_appointment_slots`, `revehr_appointment_slots`, `micromd_appointment_slots` | scheduling | |
| `practice_notifications`, `practice_email_notifications`, `practice_email_settings` | notification config | |
| `capsule_eligible_patient_details` | Capsule eligibility/impressions | `invite_id`, `status`, `capsule_impression_flag` |
| `return_patient_page_block_list` | pages hidden for returning patients | |
| `practice_post_visit_survey_config`, `post_visit_survey_*` | survey | |

### yosi_cms (configuration / CMS)
| Table | Purpose | Key columns |
|---|---|---|
| `master_emr` | EMR catalog | `id`, name, `settings_portal_flag` (shows "Settings Tool") |
| `master_feature` / `practice_features` | feature catalog / per-practice flags | `field_name`, `default_value`, `field_description` / `practice_id`, `field_name`, `field_value`, `delete_flag` |
| `master_practice_setting` (+`_category`, `_option`) / `practice_setting` | setting catalog / per-practice values | `id`, `setting_access_name`, `setting_type` (practice, payment, selfcheckin…), `default_value` / `practice_id`, `setting_id`, `setting_value`, `required_flag`, `default_show_flag` |
| `default_practice_setting_mapping`, `default_page_mapping`, `default_page_setting_mapping` (`emr_id, page_category_id, setting_id, default, required`), `default_page_question_mapping` | per-EMR defaults applied at onboarding | |
| `practice_onboarding_clone_mapping` | EMR → template practice for onboarding clone | `emr_id` (NULL = wildcard), `template_practice_id`, `settings_clone` (JSON keys = clone codes 1-9) |
| `master_page_category` | page types | `id`, `category_name`, `page_access_name` (e.g. `athena_consent` added by CTS-1612 migration; patient API treats it as `policy`), `display_name` |
| `master_page_setting` | page-level setting catalog | `setting_name` (page_active_flag, policy_expired_months, display_menu_title…) |
| `practice_page` | practice intake pages | see §3.2 |
| `master_page_section` / `page_section_mapping` | sections | `section_order`, `section_active_flag`, `section_add_more_flag` |
| `master_question` | global question definitions | `question_type_id`, `field_type_id`, `question_access_name`, `yosi_table_name`, `yosi_field_name`, `emr_table_name`, `emr_field_name`, `pdf_field_name`, `encrypt_flag`, `component_flag` |
| `page_question` | per-practice question config | `required_flag`, `patient_can_edit_flag`, `question_active_flag`, `data_prefill_flag`, `data_source` (yosi/emr/practice), `emr_question_flag`, `emr_endpoint_id`, `card_side` (both = default; else single side), `merge_front_back`, `take_photo_at` (same/final), `prefill_info_from_photo`, `show_*_flag`, `question_order` |
| `question_option`, `question_option_custom`, `question_option_rules_mapping`, `question_conditional_question`, `question_dynamic_option_question`, `question_emr_custom_field(_option/_setting)`, `page_emr_custom_field(_option/_setting)`, `page_question_policy` | options, conditions, EMR custom field mapping, policy config | |
| `workflow_group`, `work_flow_group_appointment`, `work_flow_group_provider`, `page_workflow_appttype_provider` (`ref_type` workflow/appttype/provider) | registration workflows | |
| `master_appointment_type`, `master_provider`, `registration_appointment_type_name`, `registration_provider_type_name`, `privia_athena_provider_appointment_type` | EMR meta per practice (synced from EMR / Practice Meta) | `practice_id`, `appointment_type_id`/`provider_id`, display name, status/`delete_flag` |
| `pms_practice_workflow` (+`_messaging`, `_messaging_day`, `_appointment_type`, `_providers_list`, `_landing_page_setting`, `_setup_activity`, `_appt_provider_history`), `pms_practice_messaging_template`, `pms_default_messaging_template`, `pms_template_key`, `pms_action_condition`, `pms_messaging_option`, `message_template`, `message_workflow(_condition)` | messaging | |
| `practice_pdf_setting`, `pdf_custom_field*`, `master_pdf_location`, `clone_pdf_mapping`, `page_pdf_page` | PDF | |
| `practice_custom_data_transfer`, `master_custom_*` | custom data transfer | |
| `rte_config`, `rte_config_appointment_type`, `rte_config_provider`, `rte_config_settings` | RTE eligibility | |
| `mra_groups`, `mra_group_appointment_types`, `mra_group_templates`, `mra_default_templates`, `mra_settings_log` | multi-resource appointment groups | |
| `selfschedule_question`, `master_selfschedule_question` | self-schedule questions | |
| `cms_portal_user`, `cms_portal_user_practice_list`, `session_timeout`, `portal_log` | Page CMS users / logs | |
| `capsule_api_setting`, `revehr_folder_name`, `language_dynamic_fields`, `emr_field_mapping` | misc | |

### Other schemas
| Table | Purpose |
|---|---|
| `yosi_app.patient_detail`, `patient_insurance`, `patient_custom_page_answer`, `patient_invite_page_mapping`, `patient_invite_processed_pages`, `patient_checkin`, `patient_metadata`, `invite_page`, `ipad_version_history` | patient answers/progress (patient app) |
| `yosi_ondemand_forms.practice_page`, `page_section_mapping`, `page_question`, `question_*`, `practice_ondemand_messaging_settings`, `invite`, `invite_pages`, `od_users`, `od_user_multi_practice`, `policy_consent_*` | On-Demand mirror of CMS config (`ref_id` = yosi_cms id) + OD invites |
| `yosi_customer_config.master_location`, `practice_location`, `practice_user`, `user_location`, `practice_addon` (`addon_id` product), `practice_page_completion`, `master_page`, `practice_message` | settings portal / YCC customer config |
| `ycc_dashboard.ycc_feature_enable` (`is_enabled`), `users`, `user_mapped_location`, `customer_location`, `roles`, `role_permissions`, `user_permissions`, `master_customer` | YCC dashboard |
| `yosi_practice.practice` (legacy practice; `practice_form` PDF path), `pdf_pages`, `forms` | legacy |
| `yosi_selfschedule.practice_setting`, `practice_question`, `question_option_appointment_type/_provider`, `patient_schedule`, `widget_link`, `appointment_type_override_settings` | self-scheduling |
| `yosi_tracking.emr_push_results`, `invite_tracking`, `pci_server_log`, `registration_tracking`, `emr_tracking`, `emr_appointment_tracking`, `micromd_api_process`, `micromd_file_process`, `bandwidth_sms_tracking`, `selfscheduling_log`, `portal_tracking` | logs / push results (Customer Support reads these) |
| `yosi_forms.form_bucket`, `manager_bucket`, `practice_form`, `requested_form`, `review_later`, `second_validation_form`, `sample_form` | form portal pipeline (agreement variant: `yosi_forms_card_aggrement`) |

## 7. QA recipes and risky areas

### 7.1 Recipes ("to check X for practice P")
1. **Is practice P set up / which EMR?** Onboard → Modify Existing Practice → search P → Edit. DB: `SELECT practice_id, practice_name, emr_id, emr_practice_id, emr_department_id, active_status, delete_flag FROM yosi_emr.practice WHERE practice_id='P';` (+`yosi_cms.master_emr` for name).
2. **Is feature F on?** Onboard → Features (`features.php?pid=P`). DB: `SELECT field_name, field_value FROM yosi_cms.practice_features WHERE practice_id='P' AND field_name='F' AND delete_flag='N';` (beware duplicate rows; UI groups by field_name).
3. **Practice setting value (e.g. appointment_type match mode, enable_walkin, self_scheduling, collect_payment)**: Page CMS → Practice settings. DB: `SELECT m.setting_access_name, m.setting_type, m.default_value, s.setting_value FROM yosi_cms.master_practice_setting m LEFT JOIN yosi_cms.practice_setting s ON s.setting_id=m.id AND s.practice_id='P' AND s.delete_flag='N' WHERE m.setting_access_name IN (...);` (NULL setting_value → default_value applies in most readers).
4. **Which intake pages will patient with appointment type A / provider R see?** Page CMS → Registration Settings → Workflow Groups (which group contains A and R) → each page's "Display page for". DB: find group via `work_flow_group_appointment` ⨝ `master_appointment_type` and `work_flow_group_provider` ⨝ `master_provider`; then `page_workflow_appttype_provider WHERE ref_type='workflow' AND ref_id=<group>`; then `practice_page` (page_active_flag='Y', delete_flag='N', age/gender/returning conditions). No match → patient sees the `registration_workflow_mismatch` message. Check whether matching is by name or id (`appointment_type`/`provider_type` practice settings → `registration_*_type_name`).
5. **Question Q config (required, editable, EMR mapping, card side)**: Page CMS → Registration → page → question edit. DB: `SELECT pq.page_id, pq.required_flag, pq.patient_can_edit_flag, pq.question_active_flag, pq.data_source, pq.data_prefill_flag, pq.emr_question_flag, pq.card_side, pq.merge_front_back, pq.take_photo_at, mq.yosi_table_name, mq.yosi_field_name, mq.emr_table_name, mq.emr_field_name, mq.encrypt_flag FROM yosi_cms.page_question pq JOIN yosi_cms.master_question mq ON mq.id=pq.question_id WHERE pq.practice_id='P' AND pq.delete_flag='N' AND pq.question_name LIKE '%...%';`
6. **On-Demand form same config?** Compare `yosi_ondemand_forms.page_question` (by `ref_id`) with `yosi_cms.page_question`; if a CMS edit didn't propagate, check API error log for `CTS-1853 On-Demand sync failed`.
7. **Dashboard login user U can see practice P?** Onboard → User. DB (YCC off): `practice_staff` (email encoded) → `staff_multi_practice.staff_id` and `practice_id = yosi_emr.practice.id` (not the Yosi practice_id!). YCC on: `ycc_dashboard.user_mapped_location`. First check `SELECT is_enabled FROM ycc_dashboard.ycc_feature_enable;`.
8. **Did onboarding seed config?** After onboarding P: rows exist in `yosi_cms.practice_setting`, `practice_page`, `page_question`, `practice_features`, `pms_practice_workflow`; if the EMR has a `practice_onboarding_clone_mapping` row, compare against `template_practice_id`.
9. **EMR push result for test patient**: Customer Support → Search Patient (practice + name/phone) → invite → Registration Details (push results from `yosi_tracking.emr_push_results`) / EMR Activity; messages → Message Log; Bandwidth → Registration Activity; payments → Payment Log; MicroMD → Webservice Log.
10. **Messaging workflow for appointment type**: Page CMS → Messaging; DB `pms_practice_workflow` + `pms_practice_workflow_appointment_type` + `pms_practice_workflow_messaging` + `pms_practice_messaging_template` for P.
11. **Clean up test data**: Onboard → Remove Test Patients (last name must be TESTPATIENT, match appointment date; dashboard vs ondemand). This is a write — only on request.
12. **Capsule**: Capsule portal → practice → toggle; DB `yosi_emr.practice.enable_capsule`; reports from `capsule_eligible_patient_details`.

### 7.2 Risky areas / known pitfalls
- **Dual code paths**: almost every onboard/user action has a `_ycc` twin chosen by the single global `ycc_dashboard.ycc_feature_enable.is_enabled`; bugs/fixes often land in only one twin. Always test in the env's actual mode and verify the right tables.
- **Silent async calls**: onboarding clone (`practiceClone` via `shell_exec curl`), `featuresUpdate` back-fill, CMS→On-Demand sync (`dataSyncToOdTable`) do not surface failures to the UI. Verify DB effects, not the success toast.
- **`practiceFeatures` back-fill fires on every Features page load** (counter bug, onboard `PracticeTable.php` ~L990-1010) — can create unexpected `practice_features` rows / duplicates.
- **Soft deletes everywhere** — always filter `delete_flag='N'`; re-saves often mark old rows 'Y' and insert new ones (ids change; e.g. `practice_page`, `page_question`, `page_workflow_appttype_provider`).
- **Two practice ids**: `yosi_emr.practice.id` (internal) vs `practice_id` (Yosi id). `staff_multi_practice.practice_id` uses the internal id.
- **Encrypted PHI**: names/email/phone and many request params are encoded; plaintext WHERE clauses fail. Remove-test-patients relies on encoded `TESTPATIENT`.
- **Global master_question**: editing a custom question (type 1) updates `master_question` (name, field type, emr_table/field, pdf_field, encrypt flag) by id — if a master row is shared across practices (cloned pages), edits leak across practices.
- **Name-vs-id matching** of appointment types/providers in workflows; EMR meta refresh (Practice Meta / refresh practice) can change names/ids and break workflow matching → workflow-mismatch screen.
- **Clone side effects**: `practiceClone` option 2 overwrites PDF config/S3 file; option 1/8 overwrite settings (except `appointment_or_provider` blanked); clone order is fixed by priority.
- **Raw SQL string concatenation** with request params (practiceSearch LIKE, practice_id in WHERE, many models) — injection/quoting bugs with special characters (apostrophes in practice/question names).
- **Security-sensitive pages**: `onboard/check_password.php` exposes stored staff credentials; `prod-secret/`, `yosi-config/*` and onboard front config contain keys — never copy into reports.
- **Recent change hot-spots (origin/qa)**: CTS-1367 unsupported-insurance practice settings (reverted Page CMS visibility), CTS-1853 OD sync failure logging, CPT-2592 per-practice SMS limit + placeholder list (messaging), CPT-2332 pain diagram (portal API PDF/EMR locations), CPT-2573 notification rules, CTS-1612 Athena consent page category (`athena_consent` treated as policy page), CTS-1701 MRA edit page stale config, CTS-970 practice meta portal fixes, AdvancedMD integration (configuration_app PR #99), RequestGuard signing (ccf636c8), YSC-269 Bandwidth OAuth 2.0, CTS-1959 UrgentIQ token Mongo log.
- **Local branches are stale**: local `qa` in app_internal/api_internal/configuration_app diverges from `origin/qa`; read code with `git show origin/qa:<path>`.

## Appendix A. Page CMS AJAX file → API constant → action(s)
Constants (`app_internal/page-cms/config/settings.php`): REGISTRATION_API=registration/v1, REGISTRATION_API_V2=registration/v2, PRACTICE_API=practice/v1, PDF_API=pdf/v1, MESSAGING_API=message/v1, PAYMENT_API=payment/v1, SUMMARY_API=summary/v1, ONDEMAND_FORM_API=ondemand/v1, ONDEMAND_MESSAGE_API=ondemand-message-settings/v1, ONDEMAND_API=ondemand-page-clone/v1, ELIGIBILITY_API=eligibility/v1, SLEFCHECKIN_API=selfcheckin/v1, MRA_API=mra/v1 (all on `API_URL_BASE` = qainternalapi/portal/); SCHEDULE_API(_V2)=schedule/v1|v2, ARRIVAL_API=checkin/v1, SURVEY_API=survey/v1 on other bases. `page-actions.php`/`ondemand-form-actions.php` pick the endpoint dynamically (registration vs ondemand).
- `ajax/add_survey_feedback_questions.php` [SURVEY_API] → saveFeedbackQuestion
- `ajax/apply-pages.php` [REGISTRATION_API] → applyToOtherPages
- `ajax/appointment_list.php` [REGISTRATION_API] → appointmentTypeList
- `ajax/clinic_closed_message_template.php` [MESSAGING_API] → getPracticeRescheduleMessageTemplate practiceRescheduleMessageTemplate
- `ajax/clone-location.php` [PRACTICE_API] → practiceClone
- `ajax/clone-messaging.php` [MESSAGING_API] → clonePracticeWorkflow
- `ajax/clone-question.php` [REGISTRATION_API] → cloneQuestion
- `ajax/clone_page.php` [REGISTRATION_API] → clonePage
- `ajax/create_messagetemplate.php` [MESSAGING_API] → practiceMessageTemplate
- `ajax/cross_provider_group_master.php` [PAYMENT_API] → getCrossProviderGroupMasterData
- `ajax/custom-fields.php` [PDF_API] → pdfCustomField
- `ajax/delete_mra_group.php` [MRA_API] → deletegroup
- `ajax/delete_survey.php` [SURVEY_API] → saveSurveyPage
- `ajax/delete_survey_feedback_questions.php` [SURVEY_API] → setQuestionStatus
- `ajax/delete_survey_workflow.php` [SURVEY_API] → deleteWorkflow
- `ajax/department-settings.php` [PRACTICE_API] → practiceDepartmentUpdate
- `ajax/display-names.php` [REGISTRATION_API] → displayNameChange
- `ajax/edit_survey_feedback_questions.php` [SURVEY_API] → getSurveyPage
- `ajax/eligibility-settings.php` [ELIGIBILITY_API] → saveEligibilitySetting
- `ajax/emr-endpoint-list.php` [REGISTRATION_API] → emrEndPointList
- `ajax/fetch-applypages.php` [REGISTRATION_API] → pagesForDiplayPageApply
- `ajax/fetch-emr-data.php` [REGISTRATION_API] → tableColumnsNameList tableNameList
- `ajax/fetch-questions.php` [REGISTRATION_API] → fetchEncounterQuestions fetchFormIdQuestions fetchMasterQuestionnaire fetchMasterQuestionnaireList intraFetchQuestions
- `ajax/login.php` [PRACTICE_API] → login
- `ajax/message_template.php` [MESSAGING_API] → getPracticeMessageTemplate practiceMessageTemplate
- `ajax/message_templateConfirmBox.php` [MESSAGING_API] → templateConfirmBox
- `ajax/messaging-workflow.php` [MESSAGING_API] → postPracticeWorkflow
- `ajax/no_show_message_template.php` [MESSAGING_API] → getPracticeRescheduleMessageTemplate practiceRescheduleMessageTemplate
- `ajax/on-demand-settings.php` [ONDEMAND_FORM_API] → saveOndemandPage savePage
- `ajax/on_demand_message.php` [ONDEMAND_MESSAGE_API] → listOndemandMessageSettings
- `ajax/ondemand-emr-endpoint-list.php` [ONDEMAND_FORM_API] → emrEndPointList
- `ajax/ondemand-fetch-emr-data.php` [ONDEMAND_FORM_API] → tableColumnsNameList tableNameList
- `ajax/ondemand-fetch-questions.php` [] → fetchEncounterQuestions fetchFormIdQuestions getScreenerPage intraFetchQuestions
- `ajax/ondemand-form-actions.php` [] → approveQuestion pageActive removeOndemandQuestion removePage removePolicyField removeSection savePageOrder saveQuestionOrder saveQuestionRequiredAndNote saveSection saveSectionOrder updatePageDetails
- `ajax/ondemand-page-settings.php` [ONDEMAND_FORM_API] → pageCategorySetting
- `ajax/ondemand-pdflayer.php` [ONDEMAND_FORM_API] → pdflayer
- `ajax/ondemand-question-fields-details.php` [ONDEMAND_FORM_API REGISTRATION_API] → questionComponents questionCustomField
- `ajax/ondemand-save-question.php` [ONDEMAND_FORM_API] → saveOndemandQuestion
- `ajax/ondemandclone.php` [ONDEMAND_MESSAGE_API] → cloneOndemandMessageSettings
- `ajax/page-actions.php` [] → activePageCustomDataTransfer addEditcustomDataTransfer approveQuestion deleteCustomDataTransfer deleteScheduleQueryParameter pageActive removePage removeQuestion removeSection savePageOrder saveQuestionOrder saveQuestionRequiredAndNote saveScheduleQueryParameter saveSection saveSectionOrder updatePageDetails
- `ajax/page-settings.php` [REGISTRATION_API] → pageCategorySetting
- `ajax/patient_response_conditions.php` [REGISTRATION_API] → getPageQuestionsList getPatientResponseConditions getPreviousPagesList getQuestionOptions savePatientResponseConditions
- `ajax/payment-settings.php` [PAYMENT_API] → savePaymentSetting
- `ajax/pdf-settings.php` [PDF_API] → savePdfSetting
- `ajax/practice-settings.php` [MESSAGING_API PRACTICE_API] → savePracticeSetting
- `ajax/practiceInternalNotes.php` [PRACTICE_API] → practiceInternalNotes
- `ajax/practice_autosave.php` [PRACTICE_API] → practiceSettingAutoSave
- `ajax/provider_list.php` [REGISTRATION_API] → providerList
- `ajax/question-fields-details.php` [REGISTRATION_API] → questionComponents questionCustomField
- `ajax/question-list.php` [REGISTRATION_API] → pageQuestionList
- `ajax/registration-settings.php` [REGISTRATION_API] → savePage
- `ajax/reschedule_message_template.php` [MESSAGING_API] → getPracticeRescheduleMessageTemplate practiceRescheduleMessageTemplate
- `ajax/reset-password.php` [PRACTICE_API] → practiceChangePassword practiceCheckPassword practiceResetPassword
- `ajax/rte_config_save.php` [ELIGIBILITY_API] → saveEligibilitySetting
- `ajax/rte_config_workflow_change_status.php` [ELIGIBILITY_API] → activeInactiveEligibilityWorkFlow
- `ajax/rte_workflow_save.php` [ELIGIBILITY_API] → saveEligibilityWorkFlow
- `ajax/save-question.php` [REGISTRATION_API] → saveQuestion
- `ajax/saveSchedulePage.php` [SCHEDULE_API] → saveSettings
- `ajax/saveScheduleappointment.php` [SCHEDULE_API] → updateAppointmentType updateAppointmentTypeDefault
- `ajax/saveScheduleappointmentoverride.php` [SCHEDULE_API] → getappointmenttype updateAppointmentTypeDefault
- `ajax/saveScheduleprovider.php` [SCHEDULE_API] → updateProvider
- `ajax/save_mra_group.php` [MRA_API] → saveGroup
- `ajax/save_ondemand.php` [ONDEMAND_MESSAGE_API] → saveOndemandMessageSettings
- `ajax/save_scoring_logic.php` [REGISTRATION_API_V2] → saveScreenerScore
- `ajax/save_scoring_observation.php` [REGISTRATION_API_V2] → saveScreenerObervation
- `ajax/saveappointmentorder.php` [SCHEDULE_API] → saveAppointmentTypeOrder
- `ajax/saveproviderorder.php` [SCHEDULE_API] → saveProviderOrder
- `ajax/savesurvey.php` [SURVEY_API] → cloneSurvey saveSurveyPage
- `ajax/schedule_insurance_check.php` [REGISTRATION_API] → scheduleCheckInsurance
- `ajax/scheduling-api-process.php` [SCHEDULE_API] → addQuestion deleteQuestion getScheduleUrl saveSettings stateWidget stateWidgetUpdate updateOptionOrder updateQuestionOrder
- `ajax/selfcheckin-settings.php` [SLEFCHECKIN_API] → saveSelfcheckinSetting
- `ajax/survey_feedback_questions_action.php` [SURVEY_API] → questionsOrder
- `ajax/update-workflow-status.php` [MESSAGING_API] → updateWorkflowStatus
- `ajax/wait_time_decrease_message_template.php` [MESSAGING_API] → getPracticeRescheduleMessageTemplate practiceRescheduleMessageTemplate
- `ajax/wait_time_increase_message_template.php` [MESSAGING_API] → getPracticeRescheduleMessageTemplate practiceRescheduleMessageTemplate
- `ajax/workflow-detail-remove.php` [REGISTRATION_API] → deleteWorkflow
- `ajax/workflow-detail.php` [REGISTRATION_API] → saveWorkflow

## Appendix B. Onboard UI → onboard API (`qainternalapi/onboard/`) map
- Practice lookup/edit: `AjaxContents/get_practice.php`→`practice/v1/getPractice`; `practice_edit.php`/`settings_tool.php`→`practiceDetail`; `update_practice_detail.php`→`updatePracticeDetail`; `get_practice_onboard_fields.php`→`checkPractice`; `check_customer_email.php`→`checkCustomerEmail`; `practice_details_table.php`→`checkCustomerIsAdminById`+`practiceFeatures`; `update_location_name.php`→`updateLocationName`; `refresh_practice.php`→`refreshPractice`; `get_emr_types.php`→`getEmrTypes`; `getserviceLocation.php`/`tebra_service_locations.php`→`getserviceLocation`; `get_departments.php`→`getDepartments`.
- Features: `features.php`→`practiceFeatures`; `update_practice_features.php`→`updatePracticeFeatures`; `update_practice_meta_data.php`→`updatePracticeMetaData`; `update_no_option_flag.php`→`updateNoOptionFlag`; `update_privia_customers.php`→`updatePriviaCustomers`.
- Practice Meta (`practice_meta.php`): `Get/Create/Update/Edit/Delete{Provider,Appointment,Insurance,Allergy,PastmedicalHistory,FamilyHistory,Medication(s),Surgery}Detail(ById)`, Excel import `excel{Appointment,Provider,ProviderImage,Insurance,Allergy,PastmedicalHistory,FamilyHistory,Medication,Surgery}`; status/display toggles `updateAppointmentTypeStatus`, `updateAppointmentTypeStatusTelnet`, `updateApptTypeDisplayName`, `updateProviderStatus`, `updateProviderDisplayName`, `updateProviderSpeciality`, `updateProviderInfo`, `updateProviderPhoto`, `updateProviderCalanderkey`, `updateInsuranceStatus`.
- Provider lists by product (`get_providers.php`): `getIntakeEnabledProviders`, `getAppointmentEnabledProviders`, `getSelfSchedulingEnabledProviders`, `getReuputationEnabledProviders`, `getPaymentEnabledProviders`, `getOnDemandFormsEnabledProviders`, `getTeleHealthEnabledProviders`, `getYosiChatEnabledProviders`.
- Locations: `get_active_locations.php`→`getActivePracticeLocations`; `search_active_locations.php`→`searchActivePracticeLocations`; `filter_active_locations.php`→`filterActivePracticeLocations`; `cross_location_grouping.php`→`getPracticeList`/`practicesLocGroupList`; `savePracticesLocGroup.php`/`deletePracticesLocGroup.php`.
- Scheduling/calendars: `self_scheduling_settings.php`→`selfSchedulingSettingDetail`, `save_self_scheduling_setting.php`→`saveSelfSchedulingSetting`; `telehealth_calender_setting.php`→`telHealthSettingDetail`, `save_telehealth_setting.php`→`saveTelHealthSetting`; `outlook_calender_setting.php`→`outlookSettingDetail`, `save_outlook_setting.php`→`saveOutlookSetting`, `update_outlook_provider_status.php`, `outlook_authentication.php`→`outlookauthenticate`/`outlookaccesstoken`; `sync_future_appointment.php`→`syncFutureAppointments`.
- EMR specific: `update_athena_subscribe_status.php`→`updateAthenaSubscribeStatus` (+`getAthenaSubscribeStatus`); `elation_webhook_subscription.php`→`getWebhookSubscriptions` (+`webhookAddSubscription`/`webhookUnSubscription`); `mmd_settings_update.php`→`sendSettingtoolMail`; `default_question_setting.php`→`getEmrEndpoints`, `getEmrDefaultQuestionsSettings`, `update_emr_default_question_setting.php`→`updateEmrDefaultQuestionsSettings`; `intesa_insurance_list.php`→`insuranceSettingDetail`.
- PDF split: `save_pdf_split.php`→`saveDashboardPdfSplit`; `delete_pdf_split.php`→`deleteDashboardPdfSplit`.
- Users: `viewstaff.php`→`user/v1/customerAccountDetail`+`getUserList`; `addstaff.php`→`addNewStaff`; `checkemail.php`→`verifyEmail`; `checkmobileno.php`→`verifyMobile`; `makeadmin.php`→`makeAdmin`; `delete_staff.php`→`deleteStaff`; `superadmincheck.php`/`superadmin.php`→`checkSuperAdmin`/`newSuperAdmin`; `send_email_check.php`→`updateSendEmail`; `editpatient.php`→`editPatient`; `save_protocole.php`→`addSecurityProtocol`; `password_config.php`→`passwordConfig`; `staff_request_otp.php`→`practice/v1/staffOtpRequest`; `check_staffotp.php`→`CheckStaffOTP`; `change_staffpassword.php`→`StaffResetPassword`; `checkPassword.php`→`checkPassword` (see §2.1).
- Customers/Zoho: `search_customer.php`→`customerSearch`; `download_customer.php`→`downloadCustomerList`; `get_Implementation_list.php`→`getImplementationPracticeList`; `create_zoho_contact.php`/`delete_zoho_contact.php`→`addzohocontact`/`deletezohocontact`; `zoho.php`→`addtoken`; `search_account.php`→`gettoken`.
- Misc: `logs.php`→`practice/v1/logs`; `ipad_log.php`/`excel.php`→`ipadVersionHistory`; `practice_export.php`→`getPracticeStaffExport`; `send_golive_mail.php`, `send_review_mail.php` (emails); `delete_test_patients.php`→portal `registration/v1/deleteTestPatients`.
