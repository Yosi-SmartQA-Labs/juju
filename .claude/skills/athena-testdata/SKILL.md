---
name: athena-testdata
description: >-
  Create athenahealth SANDBOX/preview test data (practice 1959031) — patients,
  appointments, insurance, and claims — via bundled PowerShell scripts. Use this
  skill WHENEVER the user wants to create or set up a test/dummy patient in athena,
  book or schedule an appointment (for a new OR returning/existing patient),
  reschedule or cancel an appointment, add insurance to a patient, add/create a
  claim, or set/verify a patient's Privacy Notice, even if they don't name the script.
  Trigger on phrases like "create an athena patient", "new test patient", "book an
  appointment", "returning patient", "reschedule the appointment", "cancel the
  appointment", "add insurance", "add a claim", "set the privacy notice",
  "verify privacy information", "create test data in athena", or a bare
  "run it / create in dept 310". This
  is the ONLY correct way to do athena test-data tasks here; do not hand-write API calls instead.
  Note: releasing a claim from HOLD and transferring an insurance balance to the
  patient are athenaOne UI actions with NO API — this skill cannot do those.
---

# Athena test-data generator

Bundled PowerShell scripts that call the athenahealth **preview/sandbox** proprietary
API to create QA test data end to end. Self-contained: the scripts live next to this
file in `scripts/`, so the skill works from any project.

## Prerequisites (per Windows user, already configured on this machine)
These hold the credentials the scripts read. If either is missing, STOP and tell the user.
- `%USERPROFILE%\.claude\.athena.env` — client id, endpoints, practice id (1959031).
- `%USERPROFILE%\.claude\secrets\athena_client_secret.txt` — DPAPI-encrypted client
  secret. Decrypted in memory only; **never print the secret or the OAuth token**.
  DPAPI ties it to this Windows user — the scripts only work as this user, on this machine.

The scripts request scope `athena/service/Athenanet.MDP.*` and reuse one token per run.

## Running the scripts
Set `$S` to the bundled scripts folder, then call through the dispatcher. PowerShell
blocks scripts by default, so either run `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`
once per window, or prefix each call with `powershell -ExecutionPolicy Bypass -File`.

```powershell
# Script dir: use the skill's own bundled scripts whether installed as a plugin
# (CLAUDE_SKILL_DIR is set) or as a personal skill under ~/.claude/skills.
$S = if ($env:CLAUDE_SKILL_DIR) { Join-Path $env:CLAUDE_SKILL_DIR 'scripts' } else { "$env:USERPROFILE\.claude\skills\athena-testdata\scripts" }
& "$S\athena.ps1" new         [params]           # new patient (+ optional appt/insurance/claim)
& "$S\athena.ps1" returning   -PatientId N       # book appt for an EXISTING patient
& "$S\athena.ps1" reschedule  -AppointmentId M   # move an appt to a new date/time
& "$S\athena.ps1" cancel      -AppointmentId M   # cancel an appt
& "$S\athena.ps1" insurance   -PatientId N       # add insurance to an existing patient
& "$S\athena.ps1" claim       -PatientId N       # add a claim to an existing patient
& "$S\athena.ps1" privacy     -PatientId N       # set/verify the Privacy Notice for a patient
& "$S\athena.ps1" copay       -PatientId N       # add insurance + COPAY (UI/Playwright — see note)
& "$S\athena.ps1" pastdue     -PatientId N       # create a PAST-DUE claim + transfer balance (UI)
```
`& "$S\athena.ps1"` with no command prints built-in help. Extra params pass straight through.

### Parameters per command
- **new** (`athena-create-testdata.ps1`): runs patient → appointment → insurance → claim.
  Skip stages: `-SkipAppointment -SkipInsurance -SkipClaim`.
  Patient (optional; omit → auto-generate): `-FirstName -LastName -Sex M|F -Mobile -Email
  -EmailDomain -Dob -Address1 -City -State -Zip`.
  Visit: `-DepartmentId -ProviderId -AppointmentTypeId -AppointmentDate -AppointmentTime`.
  Claim: `-ProcedureCode -DiagnosisCode -Fee`.
- **returning** (`athena-book-returning.ps1 -PatientId N`): reuses the patient's most recent
  appt's type/provider/dept. Optional overrides: `-NewDate -Time -AppointmentTypeId
  -ProviderId -DepartmentId` (omit `-NewDate` → last appt date + 7 days).
- **reschedule** (`athena-reschedule.ps1 -AppointmentId M`): opens a fresh slot (reusing the
  appt's provider/dept/type unless overridden) and moves the booking via the `/reschedule`
  endpoint. The old appointment id becomes status `x`; a NEW appointmentid is returned.
  Optional: `-NewDate -Time -DepartmentId -ProviderId -AppointmentTypeId -Reason` (omit
  `-NewDate` → original date + 7 days). PatientId is auto-derived from the appointment.
- **cancel** (`athena-cancel-appointment.ps1 -AppointmentId M`): cancels the appointment
  (sets status `x`). PatientId is auto-derived from the appointment; optional `-PatientId
  -Reason`.
- **insurance** (`athena-add-insurance.ps1 -PatientId N`): primary AETNA (self) by default.
  Optional: `-InsurancePackageId -MemberId -SequenceNumber 1|2|3` (1 = primary).
- **claim** (`athena-add-claim.ps1 -PatientId N`): patient must already have primary
  insurance. Auto-falls back through billable providers. Optional: `-ProcedureCode
  -DiagnosisCode -Fee -ProviderId -DepartmentId`.
- **copay / pastdue** (`athena-payment.ps1 -Type copay|pastdue -PatientId N`): add an
  insurance policy **with a copay**, or create a **past-due claim** and transfer the balance
  to the patient. These are **UI-only in athenahealth (no API)**, so this shells out to the
  Playwright automation in the "Smoke Test" project (`athena-add-copay.js` /
  `athena-add-pastdue.js`) — Node + @playwright/test required, path via `-ProjectDir`
  (default `D:\Downloads\Smoke Test\Smoke Test`). Optional: `-Copay 25`, `-Login`.
  **Auth model:** the FIRST run (or `-Login`, or after the session expires) is HEADED so
  the user signs in with their password + MFA once; the session caches to
  `.athena-session.json` and every later run is HEADLESS / background. Credentials live only
  in the Smoke Test project's own `.env` (`ATHENA_UI_USERNAME` / `ATHENA_UI_PASSWORD` /
  `PAYMENT_DEPARTMENT_ID`), which the user populates — the skill never stores the password
  or generates MFA codes. Typical flow: create the patient via the API (`new`), then
  `copay` / `pastdue` for that patient id.
- **privacy** (`athena-privacy.ps1 -PatientId N`): marks the **Privacy Notice** on file
  for a patient (the "patient clicked the Privacy Notice" action) via
  `POST /v1/{practiceid}/patients/{patientid}/privacyinformationverified`. Defaults:
  department = patient's dept, signer name = patient's name, signature time = now, and
  `privacynotice` set. Optional: `-DepartmentId -SignatureName -SignatureDateTime`
  (mm/dd/yyyy HH:mm:ss), `-PatientSignature` (Release of Billing Info), `-InsuredSignature`
  (Assignment of Benefits), `-PrivacyNotice $false` to skip the notice, `-Show` (read status
  only, no update). Verify with the GET the script prints (`isprivacynoticeonfile`).

## Choosing IDs (sandbox practice 1959031)
Default to **dept 159 / provider 168** — it's fully configured, so claims can be worked.
Use dept 310 only when the user asks; its claims get stuck in HOLD (see gotchas).

- **Departments**: `159` Lombardi Office (group 22) — clean; `310` athena Testing_1 QA
  (group 1) — claims hold (invalid medical-group NPI).
- **Providers**: dept 159 → `168`. dept 310 → only `71` works for CLAIMS (`101,70,157,191`
  are schedulable but claim-rejected; the claim script's fallback handles this).
- **Appointment types**: `1291` Primary Care, `2` Office Visit, `6` Surgery, `5` Lab Works,
  `862` Colonoscopy, `1290` Urgent Care.
- **Insurance package**: `1352` AETNA.  **Claim defaults**: proc `99213`, dx `Z00.00`, fee `175`.

## Gotchas (read before running)
- **Mobile** must be a valid 10-digit NANP number (no `555` exchange; area/exchange digit
  can't be 0/1) or athena rejects the patient. **Default mobile = `9147528040`** (QA testing
  number) for every new patient. Pass `-Mobile <number>` to override, or `-Mobile ''` to
  auto-generate a random valid one.
- **Claims always land in HOLD** (MGRHOLD) by design. **Releasing a claim and transferring
  an insurance balance to the patient are athenaOne UI actions — there is NO API for it**
  (every payment/transfer endpoint 404s). Never promise to do those via script/API; if asked,
  explain it's a UI step (post the insurance adjudication / "transfer to patient" in the
  Claim Inbox). A claim's `patientpayer.status = DROP` means a balance already moved to the patient.
- **Provider/appointment-type/department must be valid** for the combo, or the API 400s with a
  clear message (e.g. "Provider ID N is not valid"). Prefer the reference IDs above.
- **Rate limit (429)**: each run uses one token; don't fire many runs in a tight burst.

## Verifying a result
Confirm any record by GETting it with a short-lived token (same auth the scripts use):
`/v1/1959031/patients/{id}`, `/v1/1959031/claims/{claimid}` (check `primaryinsurancepayer.status`
and `patientpayer.status`), `/v1/1959031/appointments/{id}`. Report the new IDs back to the user.

## Reference material (for manual/Postman use)
The `reference/` folder bundles a full manual API kit — use it when the user wants to
explore or run calls by hand rather than through the scripts:
- `athena-preview-complete.postman_collection.json` — 107 requests covering auth,
  patients, the full appointment lifecycle (incl. freeze/unfreeze), insurance, claims,
  privacy, the proprietary Changed-Data/subscription feeds, clinical chart, and FHIR R4.
  Import into Postman, set `clientId`/`clientSecret`, run **00 Auth → Get Token** first.
- `ATHENA_API_USAGE.md` — the usage guide: base URLs, auth, conventions, an endpoint
  table for every request, end-to-end workflows (incl. open-slot → EMR sync via
  freeze/unfreeze), and the project gotchas. Point teammates here first.
