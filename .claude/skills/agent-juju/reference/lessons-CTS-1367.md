# Lessons – CTS-1367 (JUJU run 2026-12-09, QA)

- Dev can deploy fixes without telling anyone in Jira. Before retesting, run `git log --remotes --since=<last run> -i --grep=<KEY>` across repos. On 07-Dec, app_schedule PR #112 fixed BUG-12/14/17 with no Jira note.
- To confirm a scheduling fix is live on QA, grep the bundle `https://qaschedule.yosicare.com/templates/self-schedule/assets_en/combine.minify.landing.main.js.php` for a string from the diff. The other `combine.*.js.php` bundles don't carry `ins_unsupported.js`.
- Page CMS `ins_unsup_*` show/hide was reverted 07-Dec (app_internal e5a25ba, api_internal 593fd63). All settings now show for every practice, so BUG-13 became intended behaviour.
- Script: `CTS-1367-QA/auto/sched.js` scenario `rt12` (500203). It checks company empty after Yes, banner width, loader header/text and the result popup. 500203's Billy Brady often has no slots this week: the script clicks "Next available appointment".
- On 09-Dec the 101201 scheduling form showed no insurance section for Dr. Laura Foster's slot. That is provider config (no `insurance_page_id`), not a regression. Frasier Crane and Emily Davis show insurance.
- The QA DB times out when the VPN is off. Check `SELECT 1` early and ask the user before planning DB stages.
- The RTE log is `yosi_app.rte_patient_data` (practice_id, invite_id, schedule_id, action = Ocr_insurance / insurance_eligibility, request, response JSON). Scheduling calls are logged with schedule_id before any booking. Use `JSON_EXTRACT(response,'$.data.eligibilityStatus')`.
- The RTE workflow settings are `yosi_cms.rte_config` + `rte_config_settings` joined to `master_practice_setting` where setting_type = 'rte_workflow_setting'. Mandatory = `*_verification_status`; out-of-network stop = `patient_to_proceed_with_out_of_network_insurance = Y`.
- CTS-1367 is active whenever `practice.meta_insurance_update = N`, whether or not the custom message is on. It returns early, before the existing RTE result handling (`insurance.js` ~4092, `main_v2.0.js` ~17261) and before the out-of-network stop (`main_v2.0.js` 13689/16875/17032). Check this whenever an RTE regression is asked for.
- Scheduling insurance depends on the slot's `insurance_page_id`. Some providers (101201 Dr. Laura Foster) have none, so pick a provider (env `PROV` in sched.js).
- sched.js scenarios stop at the payment page: no booking or invite is saved.
