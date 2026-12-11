# Practice selection from config (read-only)

Use when a ticket's behaviour depends on configuration (feature flag, practice setting, messaging
workflow, intake page/question, EMR). Rule: **pick the practice from the config, not the other way round.**
Never change config to make a practice fit when another practice already has the needed config.
Verified on preprod 2026-12-10 (MySQL 8.0.42: CTEs OK). Same schemas on QA.

## 1. Turn the ticket into config predicates
1. From Jira (description, comments) list the behaviour and the condition it applies to.
2. From the dev code (§2 of SKILL.md) find **what the code actually checks**, with file:line, and
   which store holds it (table below). A predicate is: store · key · required value · source (code file:line).
3. Add the environment predicates: EMR (`emr_id`), EMR test tenant (Athena sandbox `emr_practice_id='1959031'`),
   active location, reskin if the intake is in scope.
4. For config-driven cases add a **negative predicate** (the opposite value): test the "off" path on a second
   practice that already has it off, instead of flipping a flag.

| Store | Table / key | Typical predicates |
|---|---|---|
| Location row | `yosi_emr.practice` (`practice_id`, `emr_id`, `emr_practice_id`, `emr_department_id`, `active_status`, `delete_flag`, `reskin_flag`, `meta_insurance_update`, `insurance_enhancement_flag`, `page_condition_flag`, `enable_copylink_dashboard`) | EMR, dept, reskin, insurance update |
| Feature flags (Onboard › Features) | `yosi_cms.practice_features(practice_id, field_name, field_value, delete_flag)`, default `yosi_cms.master_feature(field_name, default_value)` | ondemand_form, invite_patient_flag, self_scheduling_flag … (labels: `onboard.md`, effects: `flags-dashboard-ondemand.md`) |
| Practice settings (Page CMS settings) | `yosi_cms.practice_setting(practice_id, setting_id, setting_value, delete_flag)` ⨝ `yosi_cms.master_practice_setting(id, setting_access_name, default_value)` | collect_payment, collect_copay, payment_gateway, enable_spanish, enable_walkin … |
| Messaging workflow / landing page | `yosi_cms.pms_practice_workflow(pw_id, practice_id, workflow_name, is_default, pw_status, delete_flag)` → `pms_practice_workflow_landing_page_setting(pw_id, setting_id, setting_value, delete_flag)` ⨝ `pms_master_landing_page_setting(id, setting_access_name)` | enable_confirmation (1), confirmation (2), update_confirmation_in_emr (9), cancel (21), update_cancel_in_emr (24), allow_cancel_reschedule_after_arrival (72) |
| Workflow messages | `pms_practice_workflow_messaging(pw_id, pwm_key, pwm_condition JSON, pwm_delete_flag)`; appt types `pms_practice_workflow_appointment_type` | reminder cadence, which appt types the workflow covers |
| Intake pages / questions (Page CMS › Registration) | `yosi_cms.practice_page(id, practice_id, page_name, page_category_id, delete_flag, …conditions)` → `yosi_cms.page_question(page_id, question_id, required_flag, card_side, merge_front_back, question_active_flag, data_prefill_flag, delete_flag)` ⨝ `yosi_cms.master_question(id, question_access_name, field_type_id, yosi_table_name, yosi_field_name, emr_table_name, emr_field_name)` | licence card = master_question **8** `scan_license` (merge/side on page_question); DL text = emr_field_name `driverslicense*` |
| On-Demand copies | `yosi_ondemand_forms.practice_page` (`ondemand_enabled`, `page_active_flag`), `yosi_ondemand_forms.practice_setting` | OD form has the page; OD payment settings |

## 2. Find candidates (SELECT only; run on the target env's MCP: `mysql-qa` / `mysql-preprod`)

```sql
-- A. Base: active Athena-sandbox locations, most recently used first
SELECT p.practice_id, p.practice_name, p.emr_id, p.emr_practice_id, p.emr_department_id, p.reskin_flag, p.meta_insurance_update,
       (SELECT MAX(a.date_created) FROM yosi_emr.emr_appointment a WHERE a.practice_id=p.practice_id) last_appt
FROM yosi_emr.practice p
WHERE p.delete_flag='N' AND p.active_status='Y' AND p.emr_id=1 AND p.emr_practice_id='1959031'
ORDER BY last_appt DESC LIMIT 30;

-- B. Feature flag with master default (effective value), per candidate
SELECT p.practice_id, COALESCE(TRIM(f.field_value), m.default_value) effective, TRIM(f.field_value) stored_val, m.default_value, COUNT(f.id) dup
FROM yosi_emr.practice p
JOIN yosi_cms.master_feature m ON m.field_name='<flag>' AND m.delete_flag='N'
LEFT JOIN yosi_cms.practice_features f ON f.practice_id=p.practice_id AND f.field_name=m.field_name AND f.delete_flag='N'
WHERE p.practice_id IN (<candidates>) GROUP BY p.practice_id, f.field_value, m.default_value;
-- flags with no master row use the code default (see flags-dashboard-ondemand.md §3); dup>1 = last row wins

-- C. Practice setting (effective value)
SELECT p.practice_id, COALESCE(TRIM(s.setting_value), m.default_value) effective, TRIM(s.setting_value) stored_val
FROM yosi_emr.practice p
JOIN yosi_cms.master_practice_setting m ON m.setting_access_name='<setting>' AND m.delete_flag='N'
LEFT JOIN yosi_cms.practice_setting s ON s.setting_id=m.id AND s.practice_id=p.practice_id AND s.delete_flag='N'
WHERE p.practice_id IN (<candidates>);

-- D. Workflow landing setting (which workflows have it)
SELECT w.practice_id, w.pw_id, w.workflow_name, w.is_default, w.pw_status, s.setting_value
FROM yosi_cms.pms_practice_workflow w
JOIN yosi_cms.pms_practice_workflow_landing_page_setting s ON s.pw_id=w.pw_id AND s.delete_flag='N'
JOIN yosi_cms.pms_master_landing_page_setting m ON m.id=s.setting_id AND m.setting_access_name='<setting e.g. enable_confirmation>'
WHERE w.practice_id IN (<candidates>) AND w.delete_flag='N';
-- Then confirm which workflow the test appointment will get (appt type / provider in pms_practice_workflow_appointment_type / _providers_list).

-- E. Intake question config (e.g. licence card)
SELECT pp.practice_id, pp.page_name, pq.question_id, pq.required_flag, pq.card_side, pq.merge_front_back, pq.question_active_flag, pq.data_prefill_flag
FROM yosi_cms.practice_page pp
JOIN yosi_cms.page_question pq ON pq.page_id=pp.id AND pq.delete_flag='N'
JOIN yosi_cms.master_question mq ON mq.id=pq.question_id
WHERE pp.practice_id IN (<candidates>) AND pp.delete_flag='N'
  AND (mq.question_access_name='<access name>' OR mq.emr_field_name LIKE '<emr field>%');
```

Combined one-shot (edit the predicates; each sub-select = one predicate column, NULL = not met):
```sql
SELECT p.practice_id, p.practice_name, p.emr_department_id dept, p.reskin_flag,
 (SELECT GROUP_CONCAT(DISTINCT w.pw_id) FROM yosi_cms.pms_practice_workflow w
   JOIN yosi_cms.pms_practice_workflow_landing_page_setting s ON s.pw_id=w.pw_id AND s.delete_flag='N'
   JOIN yosi_cms.pms_master_landing_page_setting m ON m.id=s.setting_id AND m.setting_access_name='enable_confirmation'
   WHERE w.practice_id=p.practice_id AND w.delete_flag='N' AND s.setting_value='N') pred_workflow,
 (SELECT CONCAT(pq.merge_front_back,'/',pq.card_side) FROM yosi_cms.practice_page pp
   JOIN yosi_cms.page_question pq ON pq.page_id=pp.id AND pq.delete_flag='N' AND pq.question_id=8
   WHERE pp.practice_id=p.practice_id AND pp.delete_flag='N' LIMIT 1) pred_licence_card,
 (SELECT COALESCE(MAX(f.field_value),(SELECT default_value FROM yosi_cms.master_feature WHERE field_name='ondemand_form' AND delete_flag='N' LIMIT 1))
   FROM yosi_cms.practice_features f WHERE f.practice_id=p.practice_id AND f.field_name='ondemand_form' AND f.delete_flag='N') pred_od,
 (SELECT MAX(a.date_created) FROM yosi_emr.emr_appointment a WHERE a.practice_id=p.practice_id) last_appt
FROM yosi_emr.practice p
WHERE p.delete_flag='N' AND p.active_status='Y' AND p.emr_id=1 AND p.emr_practice_id='1959031'
ORDER BY last_appt DESC LIMIT 20;
```
Example (preprod 2026-12-10): of the Athena-sandbox practices, only 822201 has licence card `merge Y / both`; 500501/500502/500504/998502 have `front` only.

## 3. Rank and choose
1. Must match **every** positive predicate (effective values, not stored-only).
2. Prefer: the practice the user named > a practice used in earlier runs for the same module (`past-sessions.md`,
   `environments.md`) > most recent `last_appt` (live, maintained) > has a known dashboard user (`workflows/dashboard-login.md`).
3. Avoid: duplicate flag rows (dup>1), `delete_flag` workflows, practices other teams use for demos (UAT/customer-named,
   e.g. "UAT", real hospital names) unless nothing else matches; inactive EMR department.
4. Pick one positive (and one negative, if needed). Record in `evidence/config-snapshot.md`:
   predicate · source (Jira/code file:line) · effective value per candidate · chosen practice · why.
5. Tell the user the choice in one line with the reason, then carry on (no need to wait unless the
   user named a different practice or nothing matches).

## 4. When the DB is not enough: read the portals (read-only)
- Config whose effect is only visible in the UI (page layout, conditional display, PDF mapping, button captions),
  or values the DB can't settle (code default vs master default, cache): confirm in the UI.
- Page CMS / Onboard: `scripts/cms-tour.cjs --app pagecms|onboard --pid <P> --out <dir> --pages "<p1,p2>"` (never saves;
  skips Page CMS tabs that write on view). Rules and write-traps: `page-cms.md`, `onboard.md`.
- Dashboard: `scripts/dashboard-login.cjs` (onboard → check_password flow) then Playwright with `dash_state_<pid>.json`;
  flags are cached at login.
- Never click Save / Update / Clone on these portals while reading.

## 5. Nothing matches
- Say which predicate no practice meets (with the query result).
- Options for the user: (a) a practice that meets all but one, plus the one config change needed;
  (b) a config change on the named practice. Any change follows SKILL.md §3: approval, DB baseline, one change,
  revert after, dashboard re-login.
