# athenahealth Preview API — Usage Guide

Practice **1959031** (PREVIEW / sandbox). Companion to `athena-preview-complete.postman_collection.json` (107 requests).

> This guide is generated from the Postman collection and the team's athena test-data + webhook work. It is for **sandbox testing only**.

---

## 1. Base URLs

| Purpose | Base |
|---|---|
| athenaOne REST (proprietary) | `https://api.preview.platform.athenahealth.com/v1/1959031` |
| FHIR R4 / Subscriptions | `https://api.preview.platform.athenahealth.com/fhir/r4` |
| OAuth token | `https://api.preview.platform.athenahealth.com/oauth2/v1/token` |

## 2. Authentication (OAuth2 client-credentials)

Every call (except the token call) sends `Authorization: Bearer <token>`.

```
POST /oauth2/v1/token
Authorization: Basic base64(clientId:clientSecret)
Content-Type: application/x-www-form-urlencoded

grant_type=client_credentials&scope=athena/service/Athenanet.MDP.*
```

- Token lifetime ~**1 hour**; re-request when it expires.
- In Postman, run **00 Auth → Get Token** first; its test script saves `{{accessToken}}` automatically.
- Secrets live in collection variables `clientId` / `clientSecret` — never commit them.

## 3. Conventions

- **Writes** (POST/PUT) to the athenaOne REST API use `Content-Type: application/x-www-form-urlencoded`, not JSON.
- **Dates**: `MM/DD/YYYY`. **Times**: `HH:MM` 24-hour. **Datetimes**: `MM/DD/YYYY HH:MM:SS`.
- **Phone numbers** must be valid NANP (no `555`, no leading `0`/`1`) or athena silently drops them.
- `appointmentstatus` codes: `o` open · `f` future/booked · `2` checked-in · `3`/`4` checked-out/charged · `x` cancelled.

## 4. Collection variables

| Variable | Meaning |
|---|---|
| `{{baseUrl}}` | API host |
| `{{practiceid}}` | Practice id (1959031) |
| `{{clientId}}` | OAuth client id |
| `{{clientSecret}}` | OAuth client secret |
| `{{accessToken}}` | Bearer token (auto-saved) |
| `{{departmentid}}` | Target department |
| `{{providerid}}` | Target provider (must be in the dept provider group) |
| `{{appointmenttypeid}}` | Appointment type |
| `{{reasonid}}` | Patient appointment reason (-1 = any) |
| `{{appointmentdate}}` | MM/DD/YYYY |
| `{{appointmenttime}}` | HH:MM |
| `{{appointmentid}}` | Current appointment/slot id (auto-saved) |
| `{{newappointmentid}}` | Target open slot for reschedule |
| `{{patientid}}` | Current patient id (auto-saved) |
| `{{insuranceid}}` | Current insurance id (auto-saved) |
| `{{claimid}}` | Current claim id (auto-saved) |
| `{{dob}}` | Patient DOB |
| `{{firstname}}` | Patient first name |
| `{{lastname}}` | Patient last name |
| `{{mobile}}` | Patient mobile |
| `{{fhirBase}}` | FHIR R4 base |
| `{{encounterid}}` | Encounter id |
| `{{documentid}}` | Document id |
| `{{id}}` | Generic FHIR resource id |
| `{{insurancepackageid}}` | Payer package id |

## 5. Endpoint reference

### 00 Auth

Get the bearer token. Run first.

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/oauth2/v1/token` | Get Token | body: grant_type, scope |

### 01 Reference

Look up the ids you need before creating anything (department, provider, appointment type/reason, payer).

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/v1/{{practiceid}}/departments` | Departments | — |
| `GET` | `/v1/{{practiceid}}/providers` | Providers (by dept) | query: departmentid, showallproviderids |
| `GET` | `/v1/{{practiceid}}/appointmenttypes` | Appointment Types | — |
| `GET` | `/v1/{{practiceid}}/patientappointmentreasons` | Appointment Reasons | query: departmentid, providerid |
| `GET` | `/v1/{{practiceid}}/insurancepackages` | Insurance Packages (search) | query: searchvalue, insuranceplanname, memberid, limit |

### 02 Patients

Create and manage test patients. `POST /patients` runs athena best-match dedupe and may return an existing id.

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/patients` | Create Patient | body: departmentid, firstname, lastname, dob, sex, mobilephone |
| `GET` | `/v1/{{practiceid}}/patients` | Search Patient (best match) | query: firstname, lastname, dob, departmentid |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}` | Get Patient | query: showinsurance |
| `PUT` | `/v1/{{practiceid}}/patients/{{patientid}}` | Update Patient | body: mobilephone |

### 03 Appointments

The full appointment lifecycle. Create an open slot, book it, then check-in/out, reschedule, cancel, or freeze/unfreeze.

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/appointments/open` | Create Open Slot(s) | body: appointmentdate, appointmenttime, departmentid, providerid, appointmenttypeid |
| `GET` | `/v1/{{practiceid}}/appointments/open` | List Open Slots | query: departmentid, startdate, enddate, providerid, appointmenttypeid, showfrozenslots |
| `PUT` | `/v1/{{practiceid}}/appointments/{{appointmentid}}` | Book Slot (fill open slot) | body: patientid, appointmenttypeid, departmentid, ignoreschedulablepermission, nopatientcase |
| `GET` | `/v1/{{practiceid}}/appointments/{{appointmentid}}` | Get Appointment | query: showinsurance |
| `GET` | `/v1/{{practiceid}}/appointments/booked/multiple` | Booked Appointments (multiple) | query: departmentid, startdate, enddate, showpatientdetail |
| `PUT` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/reschedule` | Reschedule Appointment | body: newappointmentid, patientid, ignoreschedulablepermission, nopatientcase |
| `PUT` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/cancel` | Cancel Appointment | body: patientid, ignoreschedulablepermission, nopatientcase |
| `POST` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/checkin` | Check In Appointment | — |
| `POST` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/checkout` | Check Out Appointment | — |
| `PUT` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/freeze` | Freeze Slot | body: freeze |
| `PUT` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/freeze` | Unfreeze Slot | body: freeze |

### 04 Insurance

Attach/inspect patient insurance. (Copay *collection* is athenaOne-UI-only — see Workflows.)

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/patients/{{patientid}}/insurances` | Add Insurance | body: insurancepackageid, insurancepolicyholderfirstname, insurancepolicyholderlastname, insurancepolicyholderdob, insurancepolicyholdersex, insuranceidnumber, relationshiptoinsured, sequencenumber |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/insurances` | List Insurances | — |
| `DELETE` | `/v1/{{practiceid}}/patients/{{patientid}}/insurances/{{insuranceid}}` | Delete Insurance | — |

### 05 Claims

Create and read claims. Claims land in **MGRHOLD** by design in sandbox; dept 159/provider 168 produce clean claims, dept 310 holds.

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/claims` | Create Claim | body: patientid, departmentid, providerid, renderingproviderid, servicedate, icd10code1, claimcharges |
| `GET` | `/v1/{{practiceid}}/claims/{{claimid}}` | Get Claim | query: showsupervisingprovider |

### 06 Privacy

Set and read the patient Privacy Notice / signature verification.

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/patients/{{patientid}}/privacyinformationverified` | Set Privacy Information Verified | body: departmentid, signaturename, signaturedatetime, privacynotice, patientsignature, insuredsignature |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/privacyinformationverified` | Get Privacy Information Verified | query: departmentid |

### 07 Proprietary athenaOne REST (not in any public spec)

High-value endpoints athena does not publish in any OpenAPI spec — added from the API reference and this project's webhook work. Treat write bodies as starting points; confirm field names against the docs.

> High-value athenaOne REST endpoints that athena does NOT publish in any OpenAPI spec - hand-added from the API reference and this project's webhook work. Writes use application/x-www-form-urlencoded. Confirm exact field names per docs.athenahealth.com/api before relying on a body.

#### 7a Financial

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/patients/{{patientid}}/collectpayment` | Collect Payment (patient) | body: departmentid, amount, paymentmethod |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/collectpayment` | List Payment Batches | — |
| `POST` | `/v1/{{practiceid}}/patients/{{patientid}}/paymentplans` | Create Payment Plan | body: departmentid, amount, installmentamount, startdate |
| `GET` | `/v1/{{practiceid}}/claims/{{claimid}}/charges` | Get Claim Charges | — |

#### 7b Eligibility & Insurance

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `POST` | `/v1/{{practiceid}}/patients/{{patientid}}/insurances/{{insuranceid}}/eligibility` | Trigger Eligibility Check | body: departmentid, servicetypecode, dateofservice |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/insurances/{{insuranceid}}/eligibility` | Get Eligibility Result | query: departmentid |
| `GET` | `/v1/{{practiceid}}/insurancepackages/{{insurancepackageid}}` | Insurance Package Detail | — |

#### 7c Changed Data & Subscriptions

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/v1/{{practiceid}}/appointments/changed` | Appointments - Changed | query: showprocessedstartdatetime, showprocessedenddatetime |
| `GET` | `/v1/{{practiceid}}/appointments/changed/subscription` | Appointments - Subscription (status) | — |
| `GET` | `/v1/{{practiceid}}/appointments/changed/subscription/events` | Appointments - Subscription events | — |
| `POST` | `/v1/{{practiceid}}/appointments/changed/subscription` | Appointments - Subscribe | body: eventname |
| `DELETE` | `/v1/{{practiceid}}/appointments/changed/subscription` | Appointments - Unsubscribe | — |
| `GET` | `/v1/{{practiceid}}/patients/changed` | Patients - Changed | query: showprocessedstartdatetime, showprocessedenddatetime |
| `GET` | `/v1/{{practiceid}}/patients/changed/subscription` | Patients - Subscription (status) | — |
| `GET` | `/v1/{{practiceid}}/patients/changed/subscription/events` | Patients - Subscription events | — |
| `POST` | `/v1/{{practiceid}}/patients/changed/subscription` | Patients - Subscribe | body: eventname |
| `DELETE` | `/v1/{{practiceid}}/patients/changed/subscription` | Patients - Unsubscribe | — |
| `GET` | `/v1/{{practiceid}}/providers/changed` | Providers - Changed | query: showprocessedstartdatetime, showprocessedenddatetime |
| `GET` | `/v1/{{practiceid}}/providers/changed/subscription` | Providers - Subscription (status) | — |
| `GET` | `/v1/{{practiceid}}/providers/changed/subscription/events` | Providers - Subscription events | — |
| `POST` | `/v1/{{practiceid}}/providers/changed/subscription` | Providers - Subscribe | body: eventname |
| `DELETE` | `/v1/{{practiceid}}/providers/changed/subscription` | Providers - Unsubscribe | — |
| `GET` | `/v1/{{practiceid}}/claims/changed` | Claims - Changed | query: showprocessedstartdatetime, showprocessedenddatetime |
| `GET` | `/v1/{{practiceid}}/claims/changed/subscription` | Claims - Subscription (status) | — |
| `GET` | `/v1/{{practiceid}}/claims/changed/subscription/events` | Claims - Subscription events | — |
| `POST` | `/v1/{{practiceid}}/claims/changed/subscription` | Claims - Subscribe | body: eventname |
| `DELETE` | `/v1/{{practiceid}}/claims/changed/subscription` | Claims - Unsubscribe | — |
| `GET` | `/v1/{{practiceid}}/documents/changed` | Documents - Changed | query: showprocessedstartdatetime, showprocessedenddatetime |
| `GET` | `/v1/{{practiceid}}/documents/changed/subscription` | Documents - Subscription (status) | — |
| `GET` | `/v1/{{practiceid}}/documents/changed/subscription/events` | Documents - Subscription events | — |
| `POST` | `/v1/{{practiceid}}/documents/changed/subscription` | Documents - Subscribe | body: eventname |
| `DELETE` | `/v1/{{practiceid}}/documents/changed/subscription` | Documents - Unsubscribe | — |

#### 7d Scheduling extras

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/notes` | Get Appointment Notes | — |
| `POST` | `/v1/{{practiceid}}/appointments/{{appointmentid}}/notes` | Add Appointment Note | body: notetext |
| `GET` | `/v1/{{practiceid}}/appointmentcancelreasons` | Cancel Reasons | — |
| `GET` | `/v1/{{practiceid}}/appointments/open` | Open slots - multiple depts | query: departmentid, startdate, enddate, reasonid |
| `GET` | `/v1/{{practiceid}}/appointments/waitlist` | Appointment Wait List | query: departmentid |

#### 7e Clinical chart

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/problems` | Problems | query: departmentid |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/medications` | Medications | query: departmentid |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/allergies` | Allergies | query: departmentid |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/vitals` | Vitals | query: departmentid |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/labresults` | Lab Results | query: departmentid |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/socialhistory` | Social History | query: departmentid |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/encounters` | Encounters | query: departmentid |

#### 7f Patient extras

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/v1/{{practiceid}}/patients/enhancedbestmatch` | Enhanced Best Match | query: firstname, lastname, dob, departmentid |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/documents` | Patient Documents | query: departmentid |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/photo` | Patient Photo | — |
| `GET` | `/v1/{{practiceid}}/chart/{{patientid}}/pharmacies/default` | Default Pharmacy | query: departmentid |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/medicalhistory` | Medical History | query: departmentid |
| `GET` | `/v1/{{practiceid}}/patients/{{patientid}}/ccda` | CCDA Document | query: departmentid |

#### 7g Reference extras

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/v1/{{practiceid}}/providers/{{providerid}}` | Provider Detail | — |
| `GET` | `/v1/{{practiceid}}/departments/{{departmentid}}` | Department Detail | — |
| `GET` | `/v1/{{practiceid}}/customfields` | Custom Fields | — |
| `GET` | `/v1/{{practiceid}}/practiceinfo` | Practice Info | — |
| `GET` | `/v1/{{practiceid}}/insurancepackages` | Insurance Packages (search) | query: searchvalue, insuranceplanname, memberid, limit |

### 08 FHIR R4 & Subscriptions (spec-derived)

FHIR R4 read endpoints and Subscription CRUD. **Different base** (`{{fhirBase}}`) and often different scopes than the proprietary REST API.

| Method | Endpoint | Purpose | Key params |
|---|---|---|---|
| `GET` | `/fhir/r4/AllergyIntolerance` | Search Allergies | — |
| `GET` | `/fhir/r4/Appointment` | Search Appointments | — |
| `GET` | `/fhir/r4/Group/{{id}}/$export` | Group Bulk Export | — |
| `GET` | `/fhir/r4/bulk/status/{{jobid}}` | Get Bulk Export Status | — |
| `DELETE` | `/fhir/r4/bulk/status/{{jobid}}` | Cancel Bulk Export | — |
| `GET` | `/fhir/r4/cds-services` | Discover CDS Services | — |
| `POST` | `/fhir/r4/cds-services/{{id}}` | Invoke CDS Service | body: JSON |
| `GET` | `/fhir/r4/Condition` | Search Conditions | — |
| `GET` | `/fhir/r4/metadata` | Get Capability Statement | — |
| `GET` | `/fhir/r4/DiagnosticReport` | Search Diagnostic Reports | — |
| `GET` | `/fhir/r4/DocumentReference` | Search Document References | — |
| `GET` | `/fhir/r4/Encounter` | Search Encounters | — |
| `GET` | `/fhir/r4/Encounter/{{id}}` | Read Encounter | — |
| `GET` | `/fhir/r4/Immunization` | Search Immunizations | — |
| `GET` | `/fhir/r4/MedicationRequest` | Search Medication Requests | — |
| `GET` | `/fhir/r4/Observation` | Search Observations | — |
| `GET` | `/fhir/r4/Patient` | Search Patients | — |
| `GET` | `/fhir/r4/Patient/{{id}}` | Read Patient | — |
| `GET` | `/fhir/r4/Subscription` | Search Subscriptions | — |
| `POST` | `/fhir/r4/Subscription` | Create Subscription | body: JSON |
| `GET` | `/fhir/r4/Subscription/{{id}}` | Read Subscription | — |
| `DELETE` | `/fhir/r4/Subscription/{{id}}` | Delete Subscription | — |
| `GET` | `/fhir/r4/Subscription/{{id}}/$status` | Get Subscription Status | — |

---

## 6. End-to-end workflows

### 6.1 Create a complete test patient
```
00 Get Token
01 Departments / Providers / Appointment Types   # pick ids
02 Create Patient                                 # -> {{patientid}}
03 Create Open Slot                               # -> {{appointmentid}}
03 Book Slot                                      # status f
04 Add Insurance                                  # -> {{insuranceid}}
06 Set Privacy Information Verified
05 Create Claim                                   # -> {{claimid}} (MGRHOLD)
```

### 6.2 Open-slot → EMR sync (freeze/unfreeze trigger)
A bare `POST /appointments/open` fires **no webhook**, so the slot never syncs to `emr_appointment`. To make it sync as `appointment_status='o'`:
```
03 Create Open Slot        # -> {{appointmentid}}
03 Freeze Slot             # fires Appointment.freeze  -> enqueues id
03 Unfreeze Slot           # fires Appointment.unfreeze -> single-GET fallback fetches it as 'o'
```
The webhook pipeline fetches via `GET /appointments/booked/multiple` (misses open slots) then falls back to `GET /appointments/{id}` (returns the open slot). The gating factor is only whether the id reaches `athena_fetch_queue` — which freeze/unfreeze does, but raw creation does not.

### 6.3 Copay / past-due
`POST /patients/{id}/collectpayment` posts **cash/check** amounts via API. Real **card/CVV** entry is **athenaOne-UI-only** — automated separately via the Playwright Smoke Test flow, not this API.

## 7. Gotchas (learned in this project)

| Symptom | Cause / fix |
|---|---|
| `Provider ID N is not valid` | Provider not in the department's provider group. Use `01 Providers (by dept)` and pick a provider listed for that dept. |
| Phone not saved | `555` / invalid NANP number — athena drops it silently. Use a real area/exchange. |
| Claim stuck in HOLD | By design in sandbox (MGRHOLD). Dept 159 / provider 168 = clean; dept 310 = holds. |
| Claim charge rejected | Charge fields are `procedurecode` / `icd10code1` / `units` / `unitamount`; set `unitamount` when the dept has no fee schedule. |
| Open slot not in DB | No webhook on bare creation — use freeze/unfreeze (6.2) or a queue backfill. |
| Frozen open slot missing from list | `GET /appointments/open` hides frozen slots unless `showfrozenslots=true`. |
| `GET /appointments/{id}` 404 on an open slot | Caused by `showpatientdetail=true` (an open slot has no patient). Drop the param — plain `GET /appointments/{id}` returns the slot as `o`. |
| Token rejected | Expired (>1h) — re-run `00 Get Token`. |

## 8. Verified against preview 1959031

Spot-checked live (read-only) on the sandbox:

| Endpoint | Result |
|---|---|
| `GET /practiceinfo` | 200 |
| `GET /customfields` | 200 |
| `GET /providers/{id}` | 200 |
| `GET /appointmentcancelreasons` | 200 (11 reasons) |
| `GET /appointments/changed/subscription` | 200 — status **INACTIVE** |
| `GET /patients\|providers\|claims/changed/subscription` | 200 — all **INACTIVE** |
| `GET /appointments/changed/subscription/events` | 200 — ScheduleAppointment, CheckIn, CheckOut, UpdateAppointment… |
| `GET /patientappointmentreasons` | 200 |
| `GET /insurancepackages` | 200 **only** with `searchvalue` + `insuranceplanname` + `memberid` |
| `POST /appointments/open` → `PUT /{id}/freeze` (true) → (false) | all succeed; slot reads back `o` |
| `GET /appointments/{id}` (open slot) | 200 as `o` **without** `showpatientdetail`; 404 **with** it |

Corrections already applied to the collection: the Changed-Data feeds confirm the **proprietary polling subscriptions are all INACTIVE** in this sandbox (so bare open-slot creation does not sync — consistent with the freeze/unfreeze workflow in 6.2). The invalid `/appointmentreasons` path was removed (use `/patientappointmentreasons`). `/insurancepackages` search requires the extra fields shown.

## 9. Notes on completeness

athenahealth does **not** publish a single complete OpenAPI spec for the proprietary athenaOne REST API. Folders **00–06** are the project's verified working set; **07** is hand-curated from the API reference; **08** is derived from athena's FHIR specs. Folders 07/08 request bodies are starting points — verify exact field names at <https://docs.athenahealth.com/api> before relying on a write.
