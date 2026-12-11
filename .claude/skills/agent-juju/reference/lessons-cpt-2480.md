# Worked example + lessons: CPT-2480 (Athena ↔ Yosi driver's licence sync), 2026-12-08

Run folder: `C:\Users\Jeevesh\Yosihealth\juju-runs\CPT-2480\` (report, test-plan, evidence, screenshots).
Previous manual QA: `C:\Users\Jeevesh\Yosihealth\CPT-2480_QA_report.md` (12/04).

## Flow that worked
Jira + comments → code diff in 3 repos (api_cron AthenatoyosiUpdateDetailsTable sync, api_application pushemr, app_application registration/ondemand) →
test plan TC-01..14 → athena-testdata `returning` appt → processbooked cron → dashboard Resend email → short_url → intake-runner.js →
DB checks (answers, patient_detail, emr_patient, emr_invite) → athena-dl-check.ps1 → report.

## Results summary
PASS: AC1 data prefill, AC2 data push, AC3 front+back image push, AC5/AC6 no stale data after the Athena delete.
Defects: D1 saved DL answers show empty on reopen. D2 front-only image with merge Y never uploaded (main_v2.0.js ~2520 uploads only `.merge-card`).
D3 reopen re-prefills from the EMR and overwrites the patient's edits and images. D4 clearing DL in Yosi does not clear it in Athena.

## Lessons (apply to every EMR-sync ticket)
1. **One test case = one fresh appointment/invite.** A reopen changes state (EMR-driven prefill). Abort the run if a page you already submitted shows again.
2. Check **all three layers**: Yosi answers (patient_custom_page_answer), Yosi patient/EMR cache (patient_detail, emr_patient), EMR via API.
3. Push evidence = the EMR state changed (e.g. image went 404 → PRESENT). Don't use `emr_update_flag` alone.
4. Correlate DB `date_modified` with runner log timestamps to tell which action wrote a row.
5. Test image upload with front-only, back-only and both, and with merge flag Y/N. Front-only + merge Y is the known gap.
6. Distinguish "data saved but not displayed" (D1) from "data lost", using the DB.
7. Preprod: check the branch merge state before planning a preprod run.

## Preprod 822201 run (2026-12-09)
- Same intake drives fine with `intake-runner.cjs` (must use .cjs: `~/.claude/skills/package.json` is `"type":"module"`; `cp intake-runner.js intake-runner.cjs && node --check` after every edit).
- New runner env: `STOP_AT=checkin|dob|verified|demo` (demo = log DL state on Demographics, save nothing), `MAKE_PAYMENT=1`, `RESUME=1`, `NETLOG=1` (logs slow/failed XHR), `INSURANCE_NO` (default answers "No" to "using your insurance").
- 822201 workflow 9415 pages needing handlers: Pain Diagram ("I don't have any pain"), Health History (Yes/No buttons, Continue hidden until answered, "Yes, I want to proceed" modal, 5 sub-pages under one title), Consent Forms (5 "By agreeing" checkboxes), E-Sign "Submit & Continue" can take 30 s+.
- Runner `dlState` image check looks at crop elements only: a prefilled Athena image renders as a merged preview, so it reports BLANK falsely. Check the screenshot.
- Licence prefill source = `yosi_emr.emr_patient.licence_image/licence_front_image`, refreshed at appointment pull (file name `patient_licence_<pt>_<appt>`).
- D3 (reopen wipes DL) reproduces on preprod.
- Auto invite at pull creates `short_url` type 1 with `action=confirmed`; no dashboard send needed.
- Don't set `RESUME=1` on an invite whose Demographics was never saved: the runner takes the reopen branch and skips FRONT/BACK/DL edits.
- D2 reproduces on preprod: front-only upload over a prefilled Athena image is shown but not saved (changed_flag N, Athena image unchanged). Compare `athena-dl-check` base64 length before and after to tell whether the image changed.
- On-Demand DL: `juju-runs/PREPROD-822201-Dec10/auto/od_send.cjs` (preprod; ticks the Email row by its YOPMAIL text, so the Alternate box is never ticked) + `od_patient.cjs` (env FRONT/BACK/DLSET; OD fields have ids `license_number`, `license_expiration_date`, `drivers_license_state`). OD push log `yosi_tracking.emr_push_results_ondemand` is keyed by the linked `emr_invite_id`, not the OD invite id.
