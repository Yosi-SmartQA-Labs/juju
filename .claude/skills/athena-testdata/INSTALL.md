# Installing the athena-testdata skill (Windows)

This skill creates athenahealth **sandbox** test data (patients, appointments, insurance,
claims) from Claude Code. Windows only (uses DPAPI to protect the secret).

## What you need from the skill owner
1. This skill folder (a `.zip`).
2. The athena **client secret** (a short string) — sent via a secure channel, NOT in the zip.

## Steps
1. **Unzip the skill** into your Claude skills folder so you end up with
   `%USERPROFILE%\.claude\skills\athena-testdata\`. In PowerShell:
   ```
   Expand-Archive -Path "$env:USERPROFILE\Downloads\athena-testdata-skill.zip" -DestinationPath "$env:USERPROFILE\.claude\skills\" -Force
   ```

2. **Run the setup script** (creates config, encrypts the secret for your user, tests it):
   ```
   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\skills\athena-testdata\setup.ps1"
   ```
   Paste the client secret when prompted. You should see `OK - token prefix ...`.

3. **Open a new Claude Code session.** The `athena-testdata` skill is now available — ask it
   to "create an athena test patient", or run directly:
   ```
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   & "$env:USERPROFILE\.claude\skills\athena-testdata\scripts\athena.ps1" new -SkipAppointment -SkipInsurance -SkipClaim
   ```

## Manual API kit (`reference/` folder)
For running calls by hand instead of through the scripts, the skill bundles:
- **`reference\athena-preview-complete.postman_collection.json`** — 107 requests (auth,
  patients, full appointment lifecycle incl. freeze/unfreeze, insurance, claims, privacy,
  Changed-Data/subscription feeds, clinical chart, FHIR R4). Import into Postman, set
  `clientId`/`clientSecret` in **Variables**, run **00 Auth → Get Token** first.
- **`reference\ATHENA_API_USAGE.md`** — the usage guide (base URLs, auth, conventions,
  an endpoint table for every request, end-to-end workflows, and gotchas). Read this first.

## Notes
- The secret is stored **DPAPI-encrypted for your Windows user only** — it can't be copied to
  anyone else; each person runs `setup.ps1` on their own machine.
- Everyone shares the same athena app (practice 1959031 preview), so rate limits/audit logs
  are shared. It's a sandbox — fine for QA.
- Mac/Linux is not supported (DPAPI is Windows-only).
