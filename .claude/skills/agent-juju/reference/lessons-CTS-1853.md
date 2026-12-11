# Lessons — CTS-1853 (On-Demand PDF push practice scope, QA 2026-12-09)

- On-Demand data: `yosi_ondemand_forms.invite` (status), `yosi_app.ondemand_invite_page` (page → `pdf_page_id` list, soft-deleted rows on re-open),
  `yosi_ondemand_forms.page_pdf_page` + `practice_page`, settings in `yosi_cms.practice_pdf_setting` (`page_cms` schema not readable),
  links in `yosi_emr.ondemand_short_url` (invite_type 1 email / 2 SMS), check-in `yosi_app.patient_checkin.od_invite_id`.
- Athena On-Demand push is automatic ~30-60 s after completion → `yosi_tracking.emr_push_results_ondemand`.
- Cross-practice page→PDF mappings exist in QA only on clone/location practices (e.g. 100801777 → 100801); the check-in practice equals the
  setting practice there, so practice-scope fixes keyed on the check-in practice don't drop pages. Replay query pattern: db-verification TC5.
- A defect condition absent from QA data → say so and mark PARTIALLY VERIFIED; propose a read-only preprod check.
- Practice config can differ from the ticket's practice (100602 HH is PDF-enabled; Lansing's is not) → derive expected from the test practice's config.
- Automation: dashboard list `networkidle` times out → domcontentloaded + waitForSelector; patient search option needs ArrowDown+Enter;
  close modals by reload (iframe modal intercepts clicks). Scripts: `juju-runs/CTS-1853/auto/`.
- TC2 recipe (form not PDF-enabled): Page CMS Registration page → clear PDF Pages → Update Changes (`juju-runs/CTS-1853/auto/cms_hh_pdf.cjs <pid> <cms page id> explore|clear|set <ids>`); copies to OD when ondemand_form=Y; also changes intake → revert same run. Result: no PDF, no `ondemand_invite_page` rows, push log shows a fake "uploaded successfully" with empty id; Athena unchanged.
