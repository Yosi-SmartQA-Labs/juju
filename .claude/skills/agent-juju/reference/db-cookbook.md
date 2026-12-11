# DB cookbook (QA / preprod MySQL): READ-ONLY

MCP tools: `mcp__mysql-qa__execute_sql`, `mcp__mysql-preprod__execute_sql`. **SELECT only.** Never INSERT/UPDATE/DELETE, and never "fix" flags to make a test pass.
VPN required. Intermittent timeouts mean the VPN dropped: ask the user to reconnect. Return booleans like `(col<>'')` instead of PII values.
Column names verified on QA 2026-12-08. If unsure, query `information_schema.COLUMNS` first.
(See also `app-map-*.md` for tables discovered from code, and `past-*.md` for queries used in earlier tickets.)

## Schemas
| Schema | What lives there |
|---|---|
| yosi_emr | EMR-side copies: practice, emr_patient, emr_appointment, emr_invite, short_url, emr_patient_additional_fields |
| yosi_app | Patient-app data: patient_custom_page_answer (intake answers), patient_detail (ID/insurance image paths, demographics) |
| yosi_cms | Intake config: master_question (question catalogue + EMR field mapping) |

## Key tables / columns
- `yosi_emr.practice`: the Yosi practice. `emr_department_id` maps to the EMR department (Athena dept 396 ↔ practice 101201).
- `yosi_emr.emr_appointment`: `id`, `appointment_id` (= EMR appointment id), `appointment_date`, `appointment_time`, `appointment_type_id`, `appointment_status`, `rescheduledappointmentid`.
- `yosi_emr.emr_invite`: `id` (invite_id), `appointment_ref_id` → emr_appointment.id, `yosi_paper_work_flag`, `yosi_checkin_flag`, `emr_update_flag`, `emr_update_status`, `emr_update_date`, `invite_web_app_link` (empty when resent from the dashboard).
  NB (CPT-2480): the DL push to Athena happened on completion while `emr_update_flag` stayed N. Don't use that flag alone as push evidence; check the EMR.
- `yosi_emr.short_url`: `invite_id`, `invite_type` (1 email, 2 SMS, 5 SMS self-checkin), `short_url`, `long_url`, `date_created`.
- `yosi_emr.emr_patient`: `id` (Yosi EMR-patient id, e.g. 51151 ↔ Athena 77845), `licence_image`, `licence_front_image`, `licence_back_image`, `date_modified`. This is the EMR→Yosi cache.
- `yosi_app.patient_detail`: `yosi_patient_id`, `id_proof_image_path` (merged: `web_<invite>_idproof_merge_<ts>.jpg`), `id_proof_image_path_front`, `id_proof_image_path_back`, `id_proof_image_changed_flag`.
- `yosi_app.patient_custom_page_answer`: `patient_id`, `invite_id`, `temp_invite_id`, `od_invite_id` (on-demand), `page_id`, `question_id`, `answer_id`, `answer`, `answer_sequence_number`, `delete_flag`, `date_modified`.
- `yosi_cms.master_question`: `id`, `question_name`, `emr_table_name`, `emr_field_name` (e.g. driverslicensenumber / driverslicensestateid / driverslicenseexpirationdate), `yosi_table_name`, `yosi_field_name`, `card_side`, `merge_front_back`, `required_flag`, `patient_can_edit_flag`, `data_source`, `encrypt_flag`, `delete_flag`.

## Recipes
```sql
-- Appointment -> invite
SELECT i.id invite_id, a.appointment_id, a.appointment_date, a.appointment_status
FROM yosi_emr.emr_appointment a LEFT JOIN yosi_emr.emr_invite i ON i.appointment_ref_id=a.id
WHERE a.appointment_id='<emr appt id>';

-- Intake link
SELECT invite_type, short_url, date_created FROM yosi_emr.short_url WHERE invite_id=<invite>;

-- Invite status / push flags
SELECT yosi_paper_work_flag, yosi_checkin_flag, emr_update_flag, emr_update_status, emr_update_date
FROM yosi_emr.emr_invite WHERE id=<invite>;

-- Answers for EMR-mapped questions (presence only, no PII)
SELECT mq.emr_field_name, (a.answer<>'' AND a.answer IS NOT NULL) has_answer, a.delete_flag, a.date_modified
FROM yosi_app.patient_custom_page_answer a JOIN yosi_cms.master_question mq ON mq.id=a.question_id
WHERE a.invite_id=<invite> AND mq.emr_field_name LIKE 'driverslicense%';

-- ID images, Yosi side (presence only)
SELECT id, LEFT(id_proof_image_path,50) merged, (id_proof_image_path_front<>'') f, (id_proof_image_path_back<>'') b,
       id_proof_image_changed_flag, date_modified
FROM yosi_app.patient_detail WHERE yosi_patient_id=<emr_patient.id>;

-- EMR cache of licence images
SELECT (licence_image<>'') li, (licence_front_image<>'') lf, (licence_back_image<>'') lb, date_modified
FROM yosi_emr.emr_patient WHERE id=<emr_patient.id>;

-- Find a column anywhere
SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA IN ('yosi_app','yosi_emr','yosi_cms') AND COLUMN_NAME LIKE '%<term>%';
```
Use `date_modified` to pin which UI action wrote a row: compare it with the runner log times (UTC).

## Added from code maps (2026-12-08)
- **Push evidence:** `yosi_tracking.emr_push_results` records each intake push per invite. Pushes are fire-and-forget, so the UI shows success either way: always check this table and the EMR itself. (`emr_update_flag` / `emr_push_flag` are not reliable push markers.)
- **Send evidence:** `yosi_tracking.invite_tracking`, `email_tracking`, `bandwidth_apicall_logs`.
- **Intake status (dashboard icon):** Complete = `emr_invite.yosi_checkin_id` set. In progress = `yosi_paper_work_flag='Y'`. Otherwise Not started.
- **EMR field mapping** for pushes: `emr_field_mapping` with `emr_question_flag=Y` (see app-map-patient.md §5).
- **Practice flags** that change the code path: `yosi_emr.practice.reskin_flag` (Y → `reskin/ajax/`, otherwise `ajax/`; test both kinds), `enable_copylink_dashboard` (CPT-2568). Full list: app-map-patient.md §8.
- emr_id: 1 Athena, 7 Cerner, 13 Elation, 14 Epic, 15 MicroMD, 17 AdvancedMD, 19 UrgentIQ, 21/22 Tebra/Eclipse, 100 "Yosi" in master_emr (CSV-style), 101 used by 2 practices with no master row; full list in `db-catalog.md` §1 (code comments for 13/14 are swapped; trust these numbers).
- Never query `yosi_hrms` (unrelated HR system, employee data). `yosi_tracking.invite_tracking` and `short_url.long_url` hold plain-text PHI: select only ids/counts. `practice_setting` has ~16K duplicate (practice_id, setting_id) pairs: use `ORDER BY id DESC` and check dups.
