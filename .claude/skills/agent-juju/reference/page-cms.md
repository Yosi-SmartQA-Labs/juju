# Page CMS — QA operator map (QA env)
Source: code `origin/qa` app_internal c4e17f6 / api_internal 609cd3c (2026-12-08) + read-only UI tour of 100602 (2026-12-09, `scripts/cms-tour.cjs --app pagecms`) + SELECT-only DB.
`FE`=`app_internal/page-cms/`, `BE`=`api_internal/portal/module/`. Local trees lag → `git show origin/qa:<path>`.
Complements `app-map-internal.md` §3/Appendix A, `onboard.md` (tab flags), `flags-dashboard-ondemand.md`.
[unverified] = code-reasoned, not tested in UI.

## 1. Login + practice selection
- URL `https://qainternal.yosicare.com/page-cms/` (pretty URLs `/page-cms/<p>` → `index.php?p=`). Creds `.env` `PAGE_CMS_*` (load-env only).
- Login `form#frmlogin`: `input[name=user_email]`, `input[name=user_password]`, `#login_submit`. → `ajax/login` → `practice/v1/login` (`yosi_cms.cms_portal_user`, md5). **Never tick Remember me** (`#box-1`): stores email + password in clear-text cookies on `.yosicare.com`.
- Practice picker: `input#search_id` (on every page header). Type pid → suggestion text "`<department name> (<pid>)`" → `ajax/practice-search` sets `$_SESSION['CONFIG_PRACTICE_ID']` → redirect to `dashboard` (returning practice) or `practice`.
- **One active practice per PHP session**: switching practice in another tab redirects every save. Always confirm header "Yosi settings for `<dept>` - `<pid>`" before saving.
- Browser only sees `ajax/*.php` posts; portal API payload is sodium-encrypted (`config/settings.php::getData`). Logs `/opt/yosi/logs/httpd/page_cms-<date>.csv`. Scheduling/Survey/some payment go to config-portal (`API_URL_BASE_CONFIG`).

## 2. Tabs (menu `includes/config-menu.php`; flags from `practice/v1/practiceDefaultSetting`)
`is_enable_*_tab` default **Y** if no `practice_features` row (query ignores delete_flag, no ORDER BY → duplicates = arbitrary). `ondemand_form`, `reputation_management_flag`, `show_selfcheckin_tab_flag` default N. Most pages redirect to `practice` when their flag is N.
| Tab (URL) | Shown when | Configures | Save → API | Tables |
|---|---|---|---|---|
| Practice settings (`practice`) | always | `practice_settings[<access_name>][setting_id\|setting_value]`, `#section_<setting_id>` | **autosave on change** `ajax/practice_autosave`; `#practice_submit` / `#save_exit` → `savePracticeSetting` (L1720) | `yosi_cms.practice_setting` (UPDATE only — missing row won't save); OD mirror if OD on |
| PDF Pages (`pdf`) | `is_enable_pdf_tab` | per PDF page card (§3.2) | `#save_pdf` / `#save_exit` → `pdf/v1/savePdfSetting` | `practice_pdf_setting`, `pdf_custom_field_setting` |
| Registration Settings (`registration`) | `is_enable_registration_tab` | workflow groups, intake pages, questions (§3.1) | per page "Update Changes" `.singlepgsave` + **autosave**; `#save_continue` "I'm done" saves nothing | `practice_page`, `page_question`, `page_section_mapping`, `page_pdf_page`, `page_workflow_appttype_provider`, `workflow_group*` + OD mirror |
| Messaging Settings (`messaging`) | `is_enable_messaging_tab` | workflows (`.edit_link`, `.clone_btn`, `.delete-link`, default switch), templates (reschedule, no-show, clinic-closed, wait time) | `#workflow-save-submit` → `message/v1/postPracticeWorkflow` | `pms_practice_workflow*`, `pms_practice_messaging_template` |
| Patient Surveys (`reputation`) | `is_enable_survey_tab` + `reputation_management_flag=Y` | survey pages/questions | `survey/v1` (config-portal) | [unverified] |
| Scheduling / Enhanced (`scheduling`, `advanced-scheduling-workflow`) | `is_enable_scheduling_tab` + PS `self_scheduling=Y` | providers, appt types, questions, consents, payment | `schedule/v1|v2` (config-portal); 409 → `#scheduler-workflow-error-modal` | [unverified] |
| Payment Settings (`payment`) | `is_enable_payment_tab` + PS `collect_payment=Y` | `#frmpaymentsetting`, payment workflows | `#payment_submit` → `payment/v1/savePaymentSetting` | `practice_setting` (payment), OD copy |
| Custom Data Transfer (`customdatatransfer`) | flag + Athena (emr 1) | action/value/target rows | `ajax/page-actions` | `practice_custom_data_transfer` |
| On-Demand (`on-demand`) | `is_enable_ondemand_tab`; menu hidden if `ondemand_form=N` (URL still works) | §3.3 | `#save_ondemand_page` → `ondemand/v1/savePage` | `yosi_ondemand_forms.*` |
| Self-check-in (`selfcheckin`) | `is_enable_autocheckin_tab` + `show_selfcheckin_tab_flag=Y` | `#frmselfcheckinsetting` | `selfcheckin/v1/saveSelfcheckinSetting` | `practice_setting` (selfcheckin) |
| Enhanced Eligibility and OCR (`rte_eligibility`) | `is_enable_eligibility_tab` | RTE config + workflows | `eligibility/v1` | `rte_config*` |
| Multi-Resource (`multi-resource`) | PS `allow_all_appointments=Y` | MRA groups | `mra/v1` | `mra_groups*` |
| Dashboard (`dashboard`) | landing for returning practice | summary + **`#clone_settings_location` "Clone to another location"** (writes other practices) | `practice/v1/practiceClone` | other practices |
| Summary (`summary`) | — | read-only | `summary/v1/summary` | — |
100602 (2026-12-09): all 12 tabs visible.

## 3. Deep dives
### 3.1 Registration settings
- Workflow groups `#accordion2`: `#add_workflow_group_button`; form `#right_workflow_name`, `#enable_appointment_type`, `#enable_provider_type`, appt/provider checkboxes; save `.savegroup` → `saveWorkflow` (L2901, soft-delete + re-insert members); delete `.remove_workflow` (only `workflow_group.delete_flag`). Name column `workflow_group.workflow_group_name`.
- Pages list: active toggle `#page_active_top<k>` (→ modal → `.page_status_change` → `registration/v1/pageActive` L4065 — **only path that changes `page_active_flag`**); delete `.remove_reg_page` → `removePage`; new page `#add_new_reg_page` → `.create_page`.
- Expand page header → lazy-loads `includes/registration_page_details`. Fields `registration_page[k][…]`: `page_name(_spanish)`, `page_category_id`, **Display page for** `display_page_for[]` (`#select2_workflow_k`) → `page_workflow_appttype_provider`; walk-in selects; conditions `additional_filter_flag`, `patient_response_condition_flag`, age `age_condition_*` (`#enable_age_k`), gender `gender_condition_*`, returning `returning_patient_*`, `disable_ipad_flag`, `disable_web_flag`; **PDF Pages** `pdf_page_list[]` `select#select2_pdfpage_k` (options = active PDF pages only; value `{"id":"","ref_id":<practice_pdf_setting.id>}`; hidden for categories without `pdf_pages_flag` and pain_diagram); prefill, required, skip, schedule-insurance (one per practice), policy/consent fields (`policy_athena_location` = EMR location for policy pages), thank-you, summary, ROS mandatory, auto question, Intera send, `days_after_reschedule`. Bottom: `#page_active_<k>`, **"Update Changes"** `button.singlepgsave[data-uid=k]`.
- Save paths: (1) **autosave** on Select2 close / checkbox change / text blur (only if form changed) → `savePage`; (2) "Update Changes" → `savePage` + `updatePageDetails` (questions required/notes); (3) active toggle → `pageActive`; (4) delete → `removePage` (athena_consent undeletable).
- Questions: `.add_new_question` / `.edit_question` → `#form_single_question` → `saveQuestion` (custom question edit updates global `master_question`!); `.delete_question`; drag reorder; sections; **Clone page** `.clone_page_link` → `clone_practice_ids[]` writes other practices.

### 3.2 PDF Pages
- Source PDF `s3://<bucket>/<pid>/<pid>.pdf`; page count cached in session until practice re-selected. Shows source pages + 3 cards: insurance, license, selfie (`scan_card_type`).
- Card `pdf_settings[i][…]`: `page_active` `#page_active_i`, `always_last_page_flag` `#always_last_i`, hidden `id`, `page_name`, `page_number` (ro), `folder_name` (RevEHR 9 only), `file_name`, **EMR Location** `select.emrlocationfld_name` → hidden `.emrlochidfld` `location_id` → `emr_pdf_location_id` (options `master_pdf_location WHERE emr_id`), custom fields, `pdf_notes`, `sign_off_flag`; edit pencil `.addnl_settings`. Pain card `#pain_emr_card`.
- Save `savePdfSetting` (L254): insert if id empty else update. **Never touches `page_pdf_page` or On-Demand.**

### 3.3 On-Demand tab
- Opening it runs `onDemandPageList` → **`onDemandPageCreate`** (L1011) one-time bulk clone of CMS pages (+questions, sections, `page_pdf_page`, EMR custom fields) into `yosi_ondemand_forms` (`ref_id`, `source='registration'`) when practice has none; also message settings; Payment page if OD collect_payment=Y. (Writes on view for a practice without OD pages.)
- Card: `input.custom_checkbox[name=ondemand_enabled]#check_<k>` = available on-demand; `#page_active_top<k>` = OD `page_active_flag` (OD row only, via `ondemand/v1/pageActive` L6252); `data-pgflag` = source; trash only for `source=ondemand`.
- Save `#save_ondemand_page` → `savePage` (L672) updates `ondemand_enabled` + order, then reloads.
- `source=registration` card body: **disabled/inherited** — category, display-for, filters, **PDF Pages**, EMR location, prefill, decline, privacy, medpod. **Editable OD-only** — page name (sets `edit_flag=Y`, stops rename sync), additional signature, e-sign type, disable iPad/Web, validation, skip, expiry, recipient prefill, provider/witness signature. `source=ondemand` forms (Add New Form `.add_form_btn`) have editable PDF Pages.
- **Intake → OD sync** `convertToShell` (RegistrationTable L15269 → `registration/v1/dataSyncToOdTable`) from savePage, pageActive, removePage, updatePageDetails, question/section saves — **only when PF `ondemand_form='Y'`**. Match by `ref_id`. Display-for NOT synced. New CMS page → OD row `ondemand_enabled='N'`. Failures only in PHP error log ("CTS-1853 On-Demand sync failed"), UI shows success.
- Patient/dashboard OD list = `yosi_ondemand_forms.practice_page` `delete_flag='N' AND ondemand_enabled='Y' AND page_active_flag='Y'`.
- `on-demand-new` page is legacy; its toggles post to intake `pageActive` with OD ids — **don't use**.

### 3.4 Lighter tabs
Practice settings render `practice/v1/practiceSetting` by category (`default_show_flag=N` hidden); time fields "HH:MM AP,HH:MM AP". Messaging: workflows filtered by appt type/provider (name or id per PS `appointment_type`/`provider_type`). Payment: appt types derived from pages' display-for when `enable_payment_specific=N`. Summary: read-only + downloads.

## 4. Gotchas
1. **Clearing all PDF Pages chips clears the mapping** (VERIFIED CTS-1853 TC2, 2026-12-09: CMS + OD rows delete_flag=Y; restore = new row ids): `.val()` null → `"[null]"` → savePage soft-deletes all `page_pdf_page` rows for the page. Not touched when field hidden.
2. **Deactivated PDF page silently drops off form pages** on next save of that form page (inactive pages not offered as options). Reactivating does not restore — re-map manually.
3. Every PDF Pages save re-inserts `page_pdf_page` rows (new ids). Don't track by id.
4. Intake → OD coupling (when `ondemand_form=Y`): intake active/inactive/delete/edits/PDF mapping propagate to OD; OD changes never go back. Disabling a page for intake disables it for OD. Pages created while OD sync off never reach OD after the first clone.
5. Sync failures silent → always verify OD rows in DB. Sync matches OD rows by `ref_id` across practices: clone practices whose OD pages reference the same CMS page (e.g. 100602555, 1006025555 → CMS 1555) get updated too (verified TC2).
6. **Autosave** on blur/change/Select2 close — clicking around writes. "I'm done" saves nothing.
7. Cross-practice writes: PS `allow_appointment_cancellation_yosi` / `read_cancel_flag_from_emr` (all practices on same emr_practice_id), `efn_apply_for_all_location`, Clone Page, Clone to another location, OD/messaging clone, custom question edit (global master_question).
8. **Writes just from viewing**: Messaging tab (creates default workflow if none), Self-check-in tab (seeds settings), On-Demand tab (bulk clone if none). The read-only tour must skip these on practices where they'd seed.
9. Practice setting side effects: `enable_walkin`, `enable_create_appointment`, `emd_page_enable` toggle system pages; `self_scheduling` → settingUpdate; `collect_payment` with OD on → creates OD Payment page.
10. Single session practice id (gotcha in §1). `is_schedule_insurance_flag` exclusive per practice. Athena consent: undeletable, can't activate before first Update Changes, expiry 1-12.

## 5. Recipes (P = practice_id, X = `yosi_cms.practice_page.id`) — any save needs user approval; baseline first, revert after
A. Page on/off for intake: Registration → `#page_active_top<k>` → modal Yes.
```sql
SELECT id,page_name,page_active_flag,delete_flag,date_modified FROM yosi_cms.practice_page WHERE practice_id='P' AND id=X;
SELECT id,ref_id,page_active_flag,ondemand_enabled FROM yosi_ondemand_forms.practice_page WHERE ref_id=X;
SELECT ref_type,ref_id FROM yosi_cms.page_workflow_appttype_provider WHERE page_id=X AND delete_flag='N';
```
B. Form on/off for On-Demand: On-Demand → `#check_<k>` → `#save_ondemand_page`; OD-only inactive: card `#page_active_top<k>`.
```sql
SELECT id,ref_id,source,page_name,ondemand_enabled,page_active_flag,edit_flag FROM yosi_ondemand_forms.practice_page WHERE practice_id='P' AND delete_flag='N' ORDER BY page_order;
```
C. **Map/unmap PDF pages for a form page** (e.g. CTS-1853 TC2 "HH not PDF-enabled"): Registration → open page → PDF Pages `#select2_pdfpage_<k>` → remove chips → close dropdown + **Update Changes**. With `ondemand_form=Y` this also clears the OD copy — and **also changes intake** for that practice. Revert: re-select the same PDF pages (new row ids) + Update Changes.
```sql
SELECT m.id,m.pdf_page_id,s.page_name,s.page_active,m.delete_flag FROM yosi_cms.page_pdf_page m JOIN yosi_cms.practice_pdf_setting s ON s.id=m.pdf_page_id WHERE m.page_id=X ORDER BY m.id DESC;
SELECT o.id,o.ref_id,o.pdf_page_id,o.delete_flag FROM yosi_ondemand_forms.page_pdf_page o JOIN yosi_ondemand_forms.practice_page p ON p.id=o.page_id WHERE p.ref_id=X ORDER BY o.id DESC;
```
D. Deactivate a PDF page: PDF Pages → `#page_active_<N-1>` off → `#save_pdf`. Revert: on + save + re-map form pages (gotcha 2).
```sql
SELECT id,page_name,page_number,page_active,emr_pdf_location_id,delete_flag FROM yosi_cms.practice_pdf_setting WHERE practice_id='P' AND delete_flag='N' ORDER BY CAST(page_number AS UNSIGNED);
SELECT page_id FROM yosi_cms.page_pdf_page WHERE pdf_page_id=<pdf_id> AND delete_flag='N';
```
E. PDF EMR location: PDF Pages → card → `.addnl_settings` → EMR Location → save.
```sql
SELECT s.id,s.page_name,s.emr_pdf_location_id,l.location_name FROM yosi_cms.practice_pdf_setting s LEFT JOIN yosi_cms.master_pdf_location l ON l.id=s.emr_pdf_location_id WHERE s.practice_id='P' AND s.delete_flag='N';
```
F. Practice setting value: Practice settings → `#section_<setting_id>` → change (autosaves) → `#practice_submit`.
```sql
SELECT m.id,m.setting_access_name,m.default_value,s.setting_value FROM yosi_cms.master_practice_setting m LEFT JOIN yosi_cms.practice_setting s ON s.setting_id=m.id AND s.practice_id='P' WHERE m.setting_access_name='<name>';
```
G. Why a tab is missing:
```sql
SELECT field_name,field_value,delete_flag FROM yosi_cms.practice_features WHERE practice_id='P' AND (field_name LIKE 'is_enable_%_tab' OR field_name IN ('ondemand_form','show_selfcheckin_tab_flag','reputation_management_flag'));
```
H. Workflow groups:
```sql
SELECT g.id,g.workflow_group_name,a.appointment_type_id,p.provider_id FROM yosi_cms.workflow_group g LEFT JOIN yosi_cms.work_flow_group_appointment a ON a.workflow_group_id=g.id AND a.delete_flag='N' LEFT JOIN yosi_cms.work_flow_group_provider p ON p.workflow_group_id=g.id AND p.delete_flag='N' WHERE g.practice_id='P' AND g.delete_flag='N';
```
Unverified: Select2 chip removal firing autosave; `[null]` clear path (confirm with C); Scheduling/Survey tables; `on-demand-new` misrouting.
