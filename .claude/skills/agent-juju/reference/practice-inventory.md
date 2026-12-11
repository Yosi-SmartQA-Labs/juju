# Practice config inventory — QA + preprod (snapshot 2026-12-10, SELECT only)

**Snapshot, goes stale.** Use it to shortlist; always re-run the live query (§2) and the predicate checks in
`practice-selection.md` before choosing. Columns are effective values where a default applies
(ondemand_form default Y; self_scheduling / queue default N).

## 1. Locations by EMR (`yosi_emr.practice`, delete_flag N) — total / active
| EMR (emr_id) | QA | Preprod |
|---|---|---|
| Athena (1) | 372 / 98 | 2014 / 673 |
| MicroMD (15) | 38 / 20 | 701 / 169 |
| Elation (13) | 56 / 20 | 72 / 29 |
| AdvancedMD (17) | 42 / 17 | 45 / 23 |
| UrgentIQ (19) | 21 / 12 | 17 / 12 |
| Yosi / non-EMR (100) | 18 / 8 | 60 / 42 |
| Tebra (21) | 5 / 3 | 7 / 3 |
| ModMed (20) | 3 / 2 | 4 / 2 |
| Cerner (7) | 2 / 2 | 3 / 3 |
| Eclipse (22) | 2 / 2 | 2 / 1 |
| Others | 101 (no master row): 2 / 1 | RevolutionEHR (9) 9/2, Smartlink (11) 3/3, Epic (14) 3/3, eMD (5) 2/2, Patagonia (18) 1/1 |

Most active preprod Athena locations are customer copies on the **sandbox tenant 1959031**; some are not (e.g. 654301 "Marathon health" epid 14940): check `emr_practice_id` before booking via athena-testdata.

## 2. Live inventory query (run on `mysql-qa` or `mysql-preprod`; ~2 s QA, ~5 s preprod)
Key: rs reskin_flag · miu meta_insurance_update · od ondemand_form · ss self_scheduling_flag · q urgentcare_queue_management_flag ·
pay collect_payment · cp collect_copay · wi enable_walkin · sp enable_spanish · n_wf workflows · wf_cn workflows with enable_confirmation=N ·
lic licence card (merge_front_back/card_side of master_question 8) · last_appt.
```sql
SELECT p.practice_id, REPLACE(LEFT(p.practice_name,32),',',' ') name, p.emr_id, p.emr_practice_id epid, p.emr_department_id dept, p.reskin_flag rs, p.meta_insurance_update miu,
 COALESCE(TRIM(pf.od),'Y') od, COALESCE(TRIM(pf.ss),'N') ss, COALESCE(TRIM(pf.q),'N') q,
 TRIM(ps.pay) pay, TRIM(ps.copay) cp, TRIM(ps.walkin) wi, TRIM(ps.sp) sp, wf.n_wf, wf.wf_cn, lc.lic, la.last_appt
FROM yosi_emr.practice p
LEFT JOIN (SELECT practice_id, MAX(CASE WHEN field_name='ondemand_form' THEN field_value END) od, MAX(CASE WHEN field_name='self_scheduling_flag' THEN field_value END) ss, MAX(CASE WHEN field_name='urgentcare_queue_management_flag' THEN field_value END) q
           FROM yosi_cms.practice_features WHERE delete_flag='N' AND field_name IN ('ondemand_form','self_scheduling_flag','urgentcare_queue_management_flag') GROUP BY practice_id) pf ON pf.practice_id=p.practice_id
LEFT JOIN (SELECT s.practice_id, MAX(CASE WHEN m.setting_access_name='collect_payment' THEN s.setting_value END) pay, MAX(CASE WHEN m.setting_access_name='collect_copay' THEN s.setting_value END) copay,
                  MAX(CASE WHEN m.setting_access_name='enable_walkin' THEN s.setting_value END) walkin, MAX(CASE WHEN m.setting_access_name='enable_spanish' THEN s.setting_value END) sp
           FROM yosi_cms.practice_setting s JOIN yosi_cms.master_practice_setting m ON m.id=s.setting_id
           WHERE s.delete_flag='N' AND m.setting_access_name IN ('collect_payment','collect_copay','enable_walkin','enable_spanish') GROUP BY s.practice_id) ps ON ps.practice_id=p.practice_id
LEFT JOIN (SELECT w.practice_id, COUNT(DISTINCT w.pw_id) n_wf, COUNT(DISTINCT CASE WHEN s.setting_value='N' THEN w.pw_id END) wf_cn
           FROM yosi_cms.pms_practice_workflow w LEFT JOIN yosi_cms.pms_practice_workflow_landing_page_setting s ON s.pw_id=w.pw_id AND s.delete_flag='N' AND s.setting_id=1
           WHERE w.delete_flag='N' GROUP BY w.practice_id) wf ON wf.practice_id=p.practice_id
LEFT JOIN (SELECT pp.practice_id, MAX(CONCAT(IFNULL(NULLIF(pq.merge_front_back,''),'-'),'/',pq.card_side)) lic
           FROM yosi_cms.practice_page pp JOIN yosi_cms.page_question pq ON pq.page_id=pp.id AND pq.delete_flag='N' AND pq.question_id=8
           WHERE pp.delete_flag='N' GROUP BY pp.practice_id) lc ON lc.practice_id=p.practice_id
LEFT JOIN (SELECT practice_id, DATE(MAX(date_created)) last_appt FROM yosi_emr.emr_appointment WHERE date_created >= DATE_SUB(CURDATE(), INTERVAL 6 MONTH) GROUP BY practice_id) la ON la.practice_id=p.practice_id
WHERE p.delete_flag='N' AND p.active_status='Y'   -- add: AND p.emr_id=<n>, AND la.last_appt IS NOT NULL, extra predicate columns
ORDER BY la.last_appt DESC;
```
Add a predicate column per ticket need (pattern in `practice-selection.md` §2). Values can carry stray `\r\n`: compare with TRIM().

## 3. Go-to practices by config — QA (active, used in the last ~3 months)
| Need | Practices (dept) | Notes |
|---|---|---|
| Athena sandbox, general intake | 500201 (310), 100602 (1), 500202 (163), 400202 (62), 109501 (145), 112701 (1) | reskin Y, od Y |
| Athena licence card merge Y / both | **101201 (396)** (14 workflows, 11 confirm-N) | most others front-only (100801, 100602, 109501) or N/both (500201, 500203, 500202) |
| Athena miu N (insurance update off) | 500203, 100801, 101201, 112701, 100021 | negative case for insurance-update tickets |
| Athena reskin N (legacy intake) | 100601 (145) | |
| Athena self-scheduling / queue | queue Y: 100098; self-sched: most Athena Y | check `self_scheduling` PS too |
| UrgentIQ (19) | 400501, 400502, 525001, 525002, 700701/700702/700703 (queue Y on 7007xx, 5250xx) | licence Y/both on most |
| MicroMD (15) | 200001, 200201, 200301, 200302 | 8–10 workflows each |
| Elation (13) | 300001, 325001, 300002 | |
| AdvancedMD (17) | 500001 (dept 94) | see `past-qa-advancedmd.md` |
| Cerner (7) / Tebra (21) / ModMed (20) / Eclipse (22) / non-EMR (100) | 400100 / 204001 / 650002, 650001 / 998801 / 600001 | |
| OD off (negative) | 998801, 300002, 500204, 126601, 600001 | |
| Walk-in off / payment off | wi N: 400202, 500204, 979001; pay N: 700703, 998801, 400100 | |

## 4. Go-to practices by config — preprod (active, appointments since 2026-06)
| Need | Practices (dept) | Notes |
|---|---|---|
| Athena sandbox, general intake | 822201 (383), 500501 (310), 500502 (148), 500504 (145), 3462001 (3100), 270001 (1), 922201 (1) | reskin Y, od Y |
| Athena licence card merge Y / both | **822201 (383)**, 822202 (395), 842002 (1), 770801 (1), 909501, 622201, 167802 / 167801, 682002, 367891 | 842003 / 136110 are reskin N |
| Athena licence front-only (negative) | 998502, 500501, 500504, 500502, 3462001 | |
| Workflow enable_confirmation N (combined confirm + paperwork) | 822201 (10 of 11), 822202, 270001, 852002, 909501, 167801/2, 428101, 855502 | confirm which workflow the appt maps to |
| Athena reskin N | 842003 (145), 136110, 146116, 910301, 112301, 622201 | |
| Not on sandbox tenant (do not book via athena-testdata) | 654301 (epid 14940) | |
| UrgentIQ (19) | 626001 (queue Y, 14 wf), 626002, 626004, 626003, 500401 | licence Y/both on 626001/626002/500401 |
| MicroMD (15) | 852001, 852002, 124002, 124003 | |
| Elation (13) | 755501, 755508, 754801, 929001 | |
| AdvancedMD (17) | 995613 (94), 995612 (230), 889901 / 889903 | |
| Cerner (7) / Tebra (21) / Eclipse (22) / non-EMR (100) | 690000, 136124 / 102301 / 898901 / 310014 (35 workflows) | |
| OD off (negative) | 654301, 136110, 112401, 777301, 909501, 270002, 755502, 889901 | |
| Payment off / copay off / walk-in off | pay N: 10601376, 690000, 102301, 124003; cp N: 842003, 229901, 344501; wi N: 500503, 777801, 220301, 725001 | |

Avoid for routine tests unless the ticket needs them: customer-named UAT/regression practices (10601376 "Marathon UAT", 151101 "Preprod regression"), and anything with dup flag rows.
