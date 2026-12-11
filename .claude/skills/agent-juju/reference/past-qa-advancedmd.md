# AdvancedMD (emr_id 17) — QA Process Knowledge

Compiled 2026-12-08 from the QA engineer's past AdvancedMD work. No secrets, credentials or PHI are included. Person names are omitted.

## Sources

- **[CR]** `AdvamcedMD/AdvancedMD_Code_Level_QA_Review_2026-09-28.md`: static review of the feature branch against 14 dev task docs.
- **[GAP]** `AdvamcedMD/SelfScheduling_Athena_vs_AdvancedMD_Gap_Analysis_2026-10-26.md` (v2): Athena vs AMD self-scheduling parity, with read-only DB checks on QA and preprod.
- **[PLAN]** `AdvamcedMD/AdvancedMD_QA_Plan.html`: QA plan covering entry gates, per-product suites, the 2FA adversarial suite, ENG-1..13 and exit criteria.
- **[STRAT]** `AdvancedMD_QA_Strategy_and_Test_Plan.md`: strategy and blueprint, summarised in past-qa-digest.md §5.4.
- **[GS-0928] / [GS-1009]** `.gstack/qa-reports/qa-report-qaapp-yosicare-com-2026-09-28.md` / `-10-09.md`: live browser runs on QA practice 500001.

---

## 1. Context and environment

- **Practices.** The QA practice is **500001** (Advaita Integrated Medicine), emr_practice_id 991569, dept 94 [GS-1009]. Every AMD practice in QA and preprod points at the AMD **sandbox office 991569**, so all data there is test data [GAP §4]. QA has 43 AMD practices and preprod has 46 [GAP §4].
- **Code location.** The code lives on `origin/feature/advancedmd-integration`. The local `master` checkout does **not** contain it [CR §0].
  - Merged to `qa`: api_application (registration + pushemr), api_schedule (SCHED-5), api_ycc (dashboard), configuration_app (AMD lib).
  - **Not merged to `qa`: api_cron AdvanceMDtoyosi.** The cron pull sides (ELIG-1, INTK-1/6/9) were therefore untestable on QA [CR §0, §5].
  - app_application ELIG-1 front end came in via PR #58 and was not mentioned by dev [CR §0].
- **Deploy order.** configuration_app → api_application → api_schedule / api_ycc → api_cron. SCHED-5 calls the APPT-3 endpoint by curl, so an out-of-order deploy fails silently [CR §5, §7].
- **Branch state** [GAP §0]:
  - live/preprod = `origin/master`, with AthenaTable 5,799 lines and AdvancedMDTable 757 lines.
  - QA = `origin/qa`, which adds AMD self-schedule PR #68 (cancel branch + SCHED-5).
  - The CTS-1249 Athena duplicate-booking guards exist only on unmerged branches.
- **Version mismatch.** Composer declares PHP `^5.6||^7.0`, but the new code uses `??` and `fn()` (7.4). Trait constants would need 8.2 [CR §3, §4].
- **Sandbox only.** No production writes during QA. Confirm the sandbox vs production appname split before any go-live rehearsal [PLAN §02].
- **Rate limits** (6a–6p MT weekdays):
  - Tier 1 is 1 call/min at peak.
  - Tier 2 is about 12/min.
  - Tier 3 is 24/min.
  - Run bulk or regression suites off-peak, or treat a 429 as part of the test [PLAN §02].
- **Known QA data gaps.**
  - `yosi_emr.advancedmd_appointment_slots` had 0 rows [GS-1009].
  - `advancedmd_columns` held rows for only 1 of 43 practices [GAP §4].
  - The AMD API log tables `advancedmd_selfscheduling_log` and `cron_api_log` are empty. API logs live in encrypted Mongo collections `advancedmd_api_tracking_<DD_MM_YYYY>` [GAP §4, CR §6].

---

## 2. Flows and code paths

### 2.1 Shared library — `configuration_app/back-end-config/yosi_library/AdvancedMD/`

| File | Role | Source |
|---|---|---|
| `AdvancedMDApiPlugin.php` | Login and token. The token is cached for 23 h with no re-login on 401. SSL verify is off. `office_key` is unquoted in the token UPDATE | [GAP P2, AMD-11] |
| `Models/Appointment.php` | `getAppointmentSlots` (duration defaults to 1 min, ENG-6), `cancelAppointment` (`noshowreasonid => reasonid ?? "23"` at ~:365/:372), `confirmAppointment`, booking (`episodeid ?? 111` at :333), slot SQL (raw params at :120-163, :219), freeze query (:163) | [CR B1], [GAP AMD-06/11/21], [PLAN ENG-6] |
| `Models/Patient.php` | `findPatient`/`searchPatient` (:49-117), `updatePatient @force=1` (:231-318), `getPatientCustomData` (:338), `searchPatientByName` (~920, capped at 10 results), `searchRespParty` (case-sensitive gender bug), `updateAppointmentReminderConsent` (:843, never called) | [CR], [GAP], [PLAN ENG-10] |
| `Traits/RateLimiter.php` | Tier classification is case-sensitive (`getAppts` vs `getappts`), so unknown, REST and write actions fall to Tier 1. "Block" is really a 3 s sleep followed by the send. The TTL index is never created | [CR B3] |
| `Traits/RequestActions.php` | Logging allowlist, widened independently by two features (ENG-4) | [PLAN] |
| `Traits/SlotProcess.php` | Slot math (:92-95, :131-143) | [GAP AMD-23] |
| `Common/CommonBasePlugin.php:68-143` | Transport retries **non-idempotent POST/PUT** 3x60 s, so a booking can be duplicated | [GAP AMD-09] |
| `DTO/PatientDTO.php`, `Emr/Managers/PatientManager.php`, `Emr/Managers/AppointmentManger.php` | Demographic mapping. `bookAppointmentInEmrAndYosi` cancels the old appointment on reschedule. `addRescheduleInvites` writes the wrong column name (:109) | [GAP AMD-04/05/10] |
| `Mongo/MongoPlugin.php:29` | `catch (Exception)` in namespace `CommonLibrary` never matches. Every AMD call logs to Mongo first, so a Mongo outage means ~30 s hang then fatal | [CR B2] |

API surfaces:
- PPMD XML/JSON (`ppmdmsg`)
- REST Scheduler: `POST /scheduler/Appointments`, `PUT …/move`, `/checkin`, `/checkout`, `/cancel`
- EHR REST
- PM REST
- `wc-api`: consent status, mis-wired, PLAT-4
- Telehealth REST: `/Telehealth/Invitations`, block/hold

Optimistic concurrency uses `@o_field`/`@field` pairs. A conflict returns `-2147217398`. The correct handling is to re-read and retry once, **never** auto `@force="1"` [STRAT], [PLAN §02].

### 2.2 Self-scheduling — `api_schedule/scheduling/module/Selfschedule/src/v2/Model/`

**Slots** [GAP AMD-01/02]
- Slots come from **local tables** `advancedmd_columns` and `advancedmd_blocksandholds`. The only feeder is an external on-demand Lambda.
- The repo's column sync is commented out in `MasterMeta.php:54-69`.
- The cron block sync writes a different, dead table, `advancedmd_column_blocksandholds`.
- Athena, by contrast, calls the live API.

**Booking** [GAP AMD-03/06/09/20]
- `POST /scheduler/Appointments` runs **before payment**. Athena books only after payment succeeds.
- The episode is hardcoded to 111.
- POST is retried.
- There is no `checkappointmentExist` check, and `emr_appointment` is always inserted.

**Patient match / 2FA**
- Call chain: `schedule.js` focusout → `patientEMRDataValidate.php` → `lookuppatient` → `patient_twofa_otp` → `verifyOtp.php` → `savebooking.php` [STRAT §6.4].
- `patientEMRDataValidate` urlencodes names, so names with spaces or apostrophes never match. It also builds the plugin without `emr_practice_id` [GAP P2].

**Cancel / reschedule (QA only)**
- `ScheduleTable::cancelAppointment` has an emr 17 branch (PR #68).
- `AdvancedMDTable.php:565-579` (SCHED-5) takes `cancel_appointment_id` from the request:
  - raw SQL, scoped by practice only, which is an **IDOR**;
  - then `shell_exec` curl with unencoded params.
- Its "cancel old appointment" call duplicates the in-process cancel [CR B7], [GAP AMD-04/11].

**Duplicate booking**
- `patientDuplicateBooking.php` returns `show_popup_prompt_flag`. When that is `N` there is no prompt and the patient is double-booked [GS-0928 ISSUE-011].
- The reconfirm popup uses the practice timezone, not the patient's [GAP AMD-27].

**Widget** (`app_schedule/schedule-widget/templates/self-schedule`)
- `schedule.js:2510-2516` keeps a stale `column_id` after a failed booking.
- `ajax_en/locations.php:524` sends an empty `column_id` for "Join the Line".
- `two_factor_auth.js:91` hides "Continue as new patient" for non-Athena EMRs.
- `book_appointment_ui2.php:1003` defaults the gateway to `athenacollector` [GAP AMD-31..34].

### 2.3 Push / orchestration — `api_application/pushemr/module/Yositoadvancedmd`

**Controller actions:** `advancedMDPush`, `patientInsurance`, `consentsPushFromScheduling`, `postPayment`, `ondemandadvancedMDPush` [STRAT].

**`YositoAdvancedMDTable.php` key lines**
- `:2064-2067` confirm/cancel status update. Success is decided by `!empty($res)`, and confirm reads a top-level `@confuser` [CR H1/H2].
- `:2102-2107` `updateArrivedStatus` always returns 200, and `clientdatetime=date('c')` uses the server timezone [CR H4].
- `~2426-2487` `postPayment`:
  - `paymentId` is kept only in the tracking JSON, so retries double-post;
  - `process_status='Y'` is set before the ledger call;
  - `paymentMethodId "2"` is hardcoded [CR H6].
- `:929` insurance write-back stores the raw insplan `@id`, while the cron stores digits only, so every sync duplicates the plan [CR H9].
- `:1624-1673` `insuranceUpdate()` is called with 5 of 7 args, so blank subscriber/group/policy fields are pushed (**live bug**, ENG-2) [PLAN].
- `:372` `licenseUpdate()` category id 22 → 25 (ENG-12) [PLAN].
- PT `:303-307` guarantor link is commented out, which leaves orphan responsible parties. The prefilled branch can rename a shared guarantor [CR H12].
- Many `catch(Exception)` blocks lack `use Exception` and never catch (ENG-7) [CR §3], [PLAN].
- The on-demand custom-data query joins `cms_db.practice_page` instead of the on-demand DB [CR §3].
- `:2520-2529` push-status SQL takes a raw `invite_id` [GAP AMD-11].

**Duplicated `ondemand*` method set:** every intake/guarantor/consent fix must be tested on **both** paths until PLAT-5 lands [STRAT], [PLAN ODF-1].

### 2.4 Walk-in / registration — `api_application/registration`

- **`Patient/src/v1/Model/WalkinTable.php`**
  - :1105 `DateTime::createFromFormat` with no `use DateTime` causes a **fatal** on the deferred booking path [CR B4].
  - Two colliding `advancedmdCreateEMRAppointmentFromWalkin()` signatures (7-param vs 10-param, ENG-5) [PLAN].
- **`Practice/src/v1/Model/VerificationTable.php`**
  - :4154/6047/11875 send DOB as `Y-m-d` while AMD uses `MM/DD/YYYY`. A returning walk-in never matches, so a duplicate chart is created [CR B5]. Live symptom: `verification.php` returns "Unable to create a patient", with no message on screen [GS-0928 ISSUE-001].
  - :6076 `$workflow` is undefined, so duration is always 15 min. :2862 type-id typo books type 0. :4164 creates the AMD patient during search.
  - :4302 `$emr_id = 19` re-routes AMD to UrgentIQ when `continue_incomplete_walk_in_visit=Y` [CR §3].
  - :6082-6099 has no past-time filter, so a walk-in can be booked into the past [CR H5].
  - `walkingTimeSlots` has no `case '17'` [CR §3].
- **`LandingPageTable.php`**
  - :125 settings `IN (...)` omits `eligibility_source`, so the source is always `orbit` [CR B6].
  - :2372→2376 cancel fires twice. Reopening the link fires it again [CR H3].
- **`SaveAnswerTable::addPayment`** (~10483-10541) dispatches to the Athena payment cron for every EMR. AMD changes here need an Athena regression (ENG-8) [CR], [PLAN].
- **`Tablet/.../TabletTable.php::validatePatientDetails()`** (923-1300+) has **no AMD branch** for iPad 2FA (ENG-1) [PLAN].

### 2.5 Inbound sync — `api_cron/module/AdvanceMDtoyosi/src/v1/Model/`

The sync is **poll-only, with no webhooks**: `getupdatedvisits`, `getupdatedpatients`, `getdatevisits` [STRAT].

- **`MasterAppointments.php`**
  - `AdvanceMDClientDetails()` reuses alias `c` (MySQL 1066). It is used by the appointment, patient and pharmacy syncs (:404/553/968) [GAP AMD-02].
  - Watermark (:1113-1146) advances before processing, is UPDATE-only, and mixes timezones [GAP P2].
  - Debug `echo json_encode; exit;` at :1198 leaks names [GAP P2].
  - The X12 271 "parser" at :2714-2767 walks XML keys and never tokenises EDI [CR H7].
  - `paymentUpdate` at :811-865 stores a $0 COPAY row, which the next sync deletes [CR H8].
  - Emergency-contact prefill at :609/2259 reads an old shape [CR H10].
  - `insuranceEligibilityAction` never decrypts `params=` [CR B6].
- **`MasterMeta.php`**
  - Provider and appointment-type sync soft-deletes everything first, so an empty reply or a 429 wipes the list (:53-99) [GAP P2].

### 2.6 Dashboard — `api_ycc`

- `PatientTable:1116` `inviteStatusUpdate` adds a second cancel [CR H3].
- `:996-1004` fires the dashboard Athena push for all EMRs (pre-existing) [CR §3].
- Config portal `SettingsTable.php:2541-2556` offers only `adhoc` and `cconfile` payment workflow types for AMD [GAP AMD-35].

---

## 3. Athena vs AdvancedMD self-scheduling differences [GAP §2]

| Flow | Athena (emr 1, live) | AdvancedMD (emr 17, QA) | Verdict / IDs |
|---|---|---|---|
| Location list | Earliest-time badges and sort, via `athenaOpenSlots` | Distance only | MISSING (AMD-12) |
| Open slots | Live API | Local tables fed by a stale Lambda | DIFFERENT, risky (01, 02, 17, 22, 23) |
| Provider sort / promoted / masked | Shared | Shared | SAME |
| Earliest-available text / quick question | `athenaEarliestOpenSlots` | Always "No availability." | MISSING (13) |
| Slot freeze | DB row plus real EMR freeze, unfreeze and cleanup | DB row only. Leaky, with no `delete_flag` filter, and a second patient can hold the same slot | PARTIAL (21) |
| Unfreeze on back | None (timer) | None (timer) | SAME, needs a product decision |
| Booking-form custom questions | Shown when `schedule_custom_question=Y` (emr 1/15/19) | Excluded | MISSING (14) |
| Insurance page | Only with a payment workflow | Shown whenever `insurance_flag` is set | DIFFERENT |
| 2FA "new patient" button | Shown | Hidden for non-Athena | DIFFERENT (33) |
| Consent validation | EMR on-file consent plus `active_contract` | Yosi-side only. Consent flags never pushed | DIFFERENT (16) |
| Patient match / create | Best match, department-scoped. Honours the passed `patient_id` | Exact match. Blank email matches blank. Null lookup creates a new chart. Passed id ignored | BUG (07, 08, 28, 29) |
| Demographics to EMR | After booking, correct mapping | Before booking, `@force=1` overwrite. Gender: non-"male" becomes F. Mobile written to homephone. Address lines swapped | BUG (10) |
| Inactive patient block | Yes | No | MISSING (18) |
| Book in EMR | PUT open slot | POST, episode 111, retried POST | BUG (06, 09, 20) |
| Errors to patient | Real EMR message. 429 handled | Always "already booked" (203) | DIFFERENT (19) |
| Notes / custom fields | Full | `walkin_notes` only | PARTIAL (15) |
| Payment order | Book after pay | **Book before pay**. Unpaid bookings stay active | DIFFERENT / BUG (03, 30, 34, 35) |
| Reschedule | Native reschedule | Book + cancel twice. Reason 23. 500 risk from the wrong column | BUG (04, 05, 25) |
| Patient cancel from link | Athena cron with the chosen reason | Reason "23", false success, local row not updated | BUG (25) |
| Cancelled status set | — | Invites treat 10/11/12 as cancelled. The slot engine frees only 10/11 | BUG (24) |
| Invite / full-registration link | Full link fields. Pediatric when < 18. Practice timezone | Empty `appointment_type_id`. `patient_type 'S'`. Timezone defaults to America/Los_Angeles. No gating | BUG (26) |
| Override rules | `scheduling_mins`, weekday lead time, next-available days, etc. | Hours only | MISSING (17) |
| Multi-column / multi-location provider | Merged | First location and first column only | MISSING (22) |
| Slot math | EMR-defined | Increment ignored. Off-grid starts after blocks. Block/hold key mismatch | BUG (23) |
| Walk-in / queue | Shared | Empty `column_id` | RISK (32) |
| AMD-side changes back to Yosi | Athena changed feed | Sync SQL alias bug and watermark bugs | BUG (02) |
| Check-in push | Yes | Yes, but always reports 200 | SAME, with a minor AMD bug |
| Schedule PDF push | Yes | Yes | SAME |
| Admin config | Full | Fewer workflow types, no re-sync, no Q&A validation | PARTIAL (35, 36) |

Athena-only features needing a **product decision** on whether AMD should have them [GAP §2]:
- usual-provider assignment
- outstanding balance
- Privia enterprise and department registration
- invalid-provider recovery and alert emails
- non-provider telehealth group
- preferred name (`altfirstname`)
- pulling full EMR guarantor, guardian and emergency-contact data into Yosi

**DB-confirmed facts, 2026-10-26, read-only** [GAP §4]:
- **Reschedule column.** `emr_appointment` has only `rescheduledappointmentid`, so the `rescheduled_appointment_id` write fails.
- **Slot tables.** QA was stale for 4 weeks and preprod for 11+ weeks. There were **0 future blocks/holds**.
- **Appointment sync.** The sync runs on QA but **stopped on preprod around 2026-10-01**.
- **Status values.** Values seen: 0, pending, 1, 2, 3, 10, 11, 12, f, blank. Preprod also has Cancelled, Rescheduled and checked-in. Statuses 12 and pending are undocumented.
- **Duplicate charts.** QA has 11 groups and preprod 15 groups of same-name/DOB duplicates, some with consecutive AMD ids. Consecutive ids mean a double create.
- **Unpaid bookings.** QA has 3 + 11 and preprod 47 unpaid bookings still active.
- **Held slots.** QA has 9 slots and preprod 48 slots held by more than one session.

---

## 4. Defects and risks (consolidated)

### Release blockers (P0) [CR §1]

| ID | Issue |
|---|---|
| B1 | Every cancel or reschedule is sent with reason **"23"**, which is a no-show code. |
| B2 | Mongo down means every AMD call hangs for ~30 s and then hits a fatal. This can create duplicate patients on retry. |
| B3 | The rate limiter misclassifies actions and never actually blocks a call. |
| B4 | Walk-in deferred-path fatal (missing `use DateTime`). |
| B5 | Walk-in DOB format mismatch, so every returning patient gets a duplicate chart. |
| B6 | AMD eligibility is unreachable: three chained breaks, and fixing only the SQL freezes intake on the loader. |
| B7 | SCHED-5 IDOR plus SQL injection plus `shell_exec` injection. |

### High [CR §2]

| ID | Issue |
|---|---|
| H1 | A failed cancel is reported as "Updated". |
| H2 | A successful confirm is logged as failed. |
| H3 | Double or triple cancels, with no idempotency. |
| H4 | Arrived always returns 200, and the server timezone is used. |
| H5 | Walk-in can be booked in the past. |
| H6 | Payment double-post, and a ledger failure is hidden. |
| H7 | X12 271 parser is broken. |
| H8 | $0 COPAY row, so the balance is never collectable. |
| H9 | Every sync duplicates the insurance plan. |
| H10 | Emergency-contact prefill is always empty. |
| H11 | `preferredphonetype 'C'` vs `CELL`, a likely 400. |
| H12 | Guarantor never linked, or an existing guarantor renamed (HIPAA risk). |
| H13 | MSG-1 caps search results at 10 silently. |

### P0 from the gap analysis [GAP §1]

| ID | Issue |
|---|---|
| AMD-01 | Slot data is stale (Lambda). |
| AMD-02 | Sync SQL alias error. |
| AMD-03 | Unpaid bookings stay in AMD. |
| AMD-04 | Double cancel on reschedule. |
| AMD-05 | 500 after reschedule (wrong column name). |
| AMD-06 | Hardcoded episode 111. |
| AMD-07 | Blank email matches the wrong chart. |
| AMD-08 | Duplicate patient when the lookup errors. |
| AMD-09 | POST retry causes double bookings and ~3 min waits. |
| AMD-10 | Wrong demographics overwrite the chart. |
| AMD-11 | Injection points. |

### Live UI findings on QA 500001 [GS-0928], [GS-1009]

- Opening the reminder link auto-confirms (`landing.php?action=confirmed`).
- Cancel happens on GET with no confirmation. Reopening shows a blank page.
- Insurance, ID and selfie steps are skipped even though `completecheckin.php` says `Y`.
- Slot sort key `data-sorting_time` is time-of-day only.
- Emergency relationship list is built from X12 subscriber codes (Self, Organ Donor). "Foster Child" is mapped twice (`yosi_app.relationship` rows for emr 17).
- Condition search returns nothing.
- Email validation shows debug text "- test".
- `patient_checkin.emr_push_flag` is always `N`, so it can't show push status.

### Identity / 2FA (P0, all EMRs; blocks CHK-2, IDNT-2, INTK-6 prefill) [PLAN §04]

- Full record returned pre-OTP.
- Masking is client-side only.
- OTP destination taken from the POST body.
- `$patient_id` never set.
- No server-side booking gate.
- No rate limit or lockout.
- Weak OTP and no resend rotation.
- `patient_id` accepted as an input (IDOR).
- OTP traffic is logged decrypted, with a static sodium nonce.
- Walk-in insurance path is open to shell metacharacters.

### Doc / process risks

- 13 of 14 dev task docs still said "NOT implemented" after the code landed [CR §0].
- QA handoff dates passed before the code landed.
- RTM references test IDs that are never defined (TC-CHK-001..006, TC-SCH-001..004, TC-SEC-009..014, …) [CR §5].

**PO / compliance conflicts to resolve before testing** [CR §5]:
- PLAT-2 encode vs scrub (no retention policy).
- SCHED-4 native Move vs cancel + rebook.
- Medication routed via customdata (QA TC-CDM-005 will fail).
- OQ-K: is race/ethnicity writable?
- IDNT-1 hold vs schedule.
- On-demand variants deferred.
- Checkout scope.
- Immunization pull.
- Insurance image columns (ENG-9: `emr_insurance_details` has no image column, and the API field has a typo, `@backimagefilefid`).

### Platform facts [PLAN ENG-13], [PLAN ENG-3]

- AMD has **no `deletecustomdata`**. Test only that an update overwrites. Don't expect deletion.
- The confirm action is ambiguous: `@view="confirm"` in the spec vs `"checkin"` in Postman. Don't write a Confirmed-status test until engineering names the verified action.

---

## 5. Test approach (how this QA engineer worked)

1. **Static code review before live testing** [CR]:
   - Find the real branch and commits per repo.
   - Check which are merged to `qa`.
   - Read each dev task doc and give every claim a verdict: as designed / different-broken / missing / doc wrong.
   - Cite file:line.
   - PHP wasn't installed and the DB timed out, so say "ran no code, checked no DB" explicitly.
2. **Traceability pass** [CR §5]: compare plan + xlsx + product stories + QA plan against the code, then list:
   - missing work;
   - conflicts needing a PO decision;
   - xlsx release-gate violations;
   - QA-plan gaps (RTM ids with no test case, code with no test case).
3. **Read-only DB checks on QA and preprod** [GAP §4]:
   - Count only. Never read PHI.
   - State that prod is unreachable and list the checks to re-run on prod.
   - Mark each finding DB-CONFIRMED, NOT REPRODUCED, or CAN'T VERIFY.
4. **Parity matrix vs a reference EMR** [GAP §2]: one row per patient flow with a verdict of SAME / SAME* / MISSING / DIFFERENT / PARTIAL / BUG / RISK, plus dev IDs.
   - "SAME means equivalent code paths, not tested."
   - Priority key: P0 = wrong data, lost or duplicate booking, or security; P1 = parity gap; P2 = hardening.
5. **Report-only live browser QA** [GS-0928], [GS-1009]:
   - Capture network JSON when screenshots fail.
   - Link each issue to code-review IDs.
   - Add a "to verify in AMD" step (Audit History, chart contents).
   - Never enter card data or passwords. Payment is deferred.
6. **Entry gates before sign-off** [PLAN §01]:
   - A-1 PHI must not reach Mongo logs.
   - A-2 Move vs carry-forward decision. Hold RSCH-1 and SCHED-4.
   - A-3 merge collisions.
   - IDNT 1/3/5 bypass chain.
   - ENG-1 iPad 2FA has no AMD branch.
   - ENG-2 live blank-insurance push.
7. **Checks applied to every story** [PLAN §02]:
   - Result recorded against the granular feature matrix.
   - Log-content check for PHI.
   - WCAG 2.1 AA on web and iPad (touch targets ≥ 44 px).
   - No UI success after a silent EMR failure.
   - HR-1: the setting is self-serve with a stated surface, role and default.
   - The reconciliation row for the touched files is answered.
   - One conflicting-edit concurrency case per write-back.
8. **Data classes** [PLAN §02]: new, returning, ambiguous multi-match, minor with guardian, self-pay with no guarantor.
9. **Regression baselines:** Athena and MicroMD/UrgentIQ for any shared-dispatcher change (check-in, cancel, `addPayment`) [STRAT], [PLAN ENG-8].
10. **Exit criteria** [PLAN §13]:
    - All gates closed with a recorded decision.
    - IDNT 1/3/5 re-tested as a fresh flow.
    - OQ-1..4 answered in writing.
    - HR-1 met.
    - Log tests pass.
    - WCAG recorded per surface.
    - ENG-1..13 each closed.

---

## 6. QA recipes

Each recipe ends with "Verify". For DB checks, use read-only SELECTs. For the AMD side, use the AMD sandbox UI (chart / Audit History) or the API.

**R1. Cancel reason and idempotency** (B1, H1, H3, AMD-25)
1. Book via self-schedule, then cancel from the landing link.
2. Reopen the link.
3. Verify:
   - AMD Audit History shows exactly **one** cancel;
   - the reason is the practice-configured one, **not 23**;
   - a forced failure response is not reported as success;
   - local `emr_appointment` is updated.

**R2. Reschedule** (AMD-04/05, SCHED-4)
1. Turn `transfer_intake_to_rescheduled_appointment` ON.
2. Reschedule.
3. Verify:
   - one cancel only;
   - no HTTP 500;
   - new invite linked;
   - if native Move is adopted, the AMD appointment id is unchanged.

**R3. SCHED-5 security** (B7)
1. Send `cancel_appointment_id` belonging to another patient in the same practice. Expect it to be rejected.
2. Send SQL or shell metacharacters in `cancel_appointment_id`, `invite_id` and `practice_id`. Expect them to be escaped or rejected.
3. Make the new booking fail. Expect no cancel.

**R4. Payment-before-booking** (AMD-03)
1. Start booking and fail the payment, then abandon the tab.
2. Verify in AMD that the appointment is cancelled.
3. DB: count AMD invites with payment not succeeded and status 0 or 3.

**R5. Patient match / duplicates** (B5, AMD-07/08/10)
1. Returning walk-in with the same DOB should produce the same AMD id and no new chart.
2. Two charts with the same name and DOB, both without email, should give an ambiguous result (409), not the first chart.
3. Simulate a lookup error. Expect no create.
4. Gender "Male" or "Other", plus mobile, home and work phones: check the AMD chart fields and address lines.
5. DB: group by practice + name + DOB having more than one AMD id. Watch for consecutive ids.

**R6. Slots** (AMD-01/21/22/23, ENG-6)
1. DB first: `advancedmd_columns` / `advancedmd_blocksandholds` should have rows and future dates for the practice. Otherwise mark slot tests **Blocked (env)**.
2. A 15-min column with a 30-min type should offer 9:15.
3. A provider with 2 columns or 2 locations should show all slots.
4. Pick slot A, go back, pick slot B. Slot A should be free for another user.
5. A booking made directly in AMD should disappear from Yosi after the next sync.
6. Walk-in caller must never book with a 1-minute duration.

**R7. Booking robustness** (AMD-06/09/19/20/31)
1. New patient with no episode: check which episode is used.
2. Slow AMD: no double booking, and no 3-minute wait.
3. Failed booking, then pick another slot: check the `column_id` that was booked.
4. Error text shown to the patient should be the real message.

**R8. Walk-in** (B4, H5, CHK-3)
1. Deferred path (slot not pre-picked or expired): no fatal.
2. Immediate booking at 14:00: booked time ≥ now in the practice timezone.
3. Calendar vs automatic slot mode.
4. `continue_incomplete_walk_in_visit=Y` must not route to UrgentIQ.
5. Web `?pid=500001` and iPad.

**R9. Check-in** (H4, CHK-1)
1. Arrive: AMD status = 1 with `arrivetime` in practice-local time.
2. An invalid id must not return 200.
3. Yosi shows "checked in" even if the push fails, and the failure is logged.

**R10. Eligibility / payments** (B6, H6–H9)
1. Set `eligibility_source=emr` and run end to end with no loader freeze.
2. 271 fixtures: AAA reject, raw text, multiple B/C segments, IND/FAM, in/out of network.
3. A balance of 50 survives a re-sync.
4. Calling `postPayment` twice gives one `CreateNewPayment`.
5. Ledger failure: meta ≠ 200 and a staff queue entry.
6. A new insurance plan does not duplicate on the next sync.
7. ENG-2: the insurance push carries subscriber, group and policy.

**R11. Intake push** (H10–H12, INTK-*)
1. Emergency contact: POST with CELL, a second push does PUT on the same id, and the prefill works.
2. Guarantor: a match is linked; no match is created and linked; a prefilled guarantor is never renamed.
3. Custom data: second push updates; the on-demand path works; a SQL error still lets the PDF push complete.
4. Images:
   - newest license and photo;
   - PNG tagged JPG is sniffed as `.png`;
   - license files under category 25.
5. Race/ethnicity sync is idempotent, and an API failure does not wipe rows.
6. **Run every case on both `advancedMDPush` and `ondemandadvancedMDPush`.**

**R12. Platform** (B2, B3, A-1)
1. Mongo down: the AMD call still succeeds, with no echo or fatal.
2. Rate-limit classification:
   - for `getAppts`, `lookuppatient`, REST paths and unknown actions;
   - at 05:59, 06:00, 17:59 and 18:00 MT, on a Saturday, and on a DST day.
3. Force a 429: expect backoff, not a crash.
4. Log doc: no plaintext PHI, `decode(encoded_detail)` round-trips, TTL index present.

**R13. 2FA adversarial suite** (PLAN §04)

Run findings 1, 3 and 5 as **one chain** first:
1. Unauthenticated lookup returns only `{match_count, masked_email, masked_phone, verification_token}`.
2. Swap the OTP destination in the POST body. The server must resolve it from the matched `patient_id`.
3. POST `savebooking.php` without verification. Expect rejection.

Then run:
4. `$patient_id` is set after OTP.
5. Lookup rate limit and lockout.
6. OTP brute force, length and resend rotation.
7. `patient_id` as an input is rejected.
8. Log exclusion and nonce reuse.

**R14. Live smoke on QA 500001** [GS-0928]
1. Reminder link: check it doesn't auto-confirm.
2. Intake shows Insurance, ID and selfie when the practice flags say Y.
3. Same-day duplicate booking shows the prompt.
4. Cancel link asks for confirmation and handles a re-open.
5. After pay-later: AMD has no ledger entries, the PDF is filed to the chart, and the guarantor is linked.

**Prerequisites before any of the above**
- Confirm api_cron is merged to `qa` and the deploy order was followed.
- Confirm the practice's slot tables are fresh.
- Confirm the decisions on Move vs cancel+rebook, the confirm action (`confirm` vs `checkin`), and PLAT-2 logging.
- Record the decision source for each.
