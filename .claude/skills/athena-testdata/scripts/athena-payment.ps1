<#
.SYNOPSIS
  Add a COPAY (insurance policy + copay) or a PAST-DUE claim to an existing athena
  patient. These are UI-ONLY in athenahealth (no API), so this shells out to the
  Playwright automation in the "Smoke Test" project (athena-add-copay.js /
  athena-add-pastdue.js).

  Auth model (deliberate, for safety): you log in ONCE interactively (your password
  plus MFA, in a visible browser) so the session caches to .athena-session.json; every
  later run reuses that session and runs HEADLESS / in the background. This script
  never stores your password or generates your MFA codes - those live only in the
  Smoke Test project's own .env, which YOU populate.

.EXAMPLE
  .\athena-payment.ps1 -Type copay -PatientId 74091 -Login
.EXAMPLE
  .\athena-payment.ps1 -Type copay   -PatientId 74091 -Copay 25
  .\athena-payment.ps1 -Type pastdue -PatientId 74091
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][ValidateSet('copay','pastdue')][string]$Type,
  [Parameter(Mandatory)][string]$PatientId,
  [string]$Copay = '25',
  [switch]$Login,
  [string]$ProjectDir = 'D:\Downloads\Smoke Test\Smoke Test'
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path $ProjectDir)) { throw "Smoke Test project not found: $ProjectDir (pass -ProjectDir)" }
$envFile = Join-Path $ProjectDir '.env'
if (-not (Test-Path $envFile)) { throw "Missing $envFile. Create it with ATHENA_UI_USERNAME, ATHENA_UI_PASSWORD, PAYMENT_DEPARTMENT_ID. You populate it; this script never writes your password." }
$sessionFile = Join-Path $ProjectDir '.athena-session.json'
$haveSession = Test-Path $sessionFile

$headed = $Login -or (-not $haveSession)
if ($headed -and -not $haveSession) {
  Write-Host "No cached athena session yet - this run is HEADED so you can log in and enter MFA once." -ForegroundColor Yellow
  Write-Host "After it finishes the session caches and future runs go headless/background." -ForegroundColor Yellow
} elseif ($headed) {
  Write-Host "-Login given - running HEADED to refresh the session (MFA may be prompted)." -ForegroundColor Yellow
} else {
  Write-Host "Cached session found - running HEADLESS (background)." -ForegroundColor Cyan
}

# -Login means "start clean": drop the (possibly stale) cached session so the run
# does a REAL fresh login + MFA, instead of loading dead cookies and stalling.
if ($Login -and (Test-Path $sessionFile)) {
  Remove-Item $sessionFile -Force
  Write-Host "cleared stale cached session - a fresh login + MFA will be needed." -ForegroundColor Yellow
}
$env:ATHENA_REUSE_SESSION = '1'
$env:HEADLESS = if ($headed) { '0' } else { '1' }

$scriptRel = if ($Type -eq 'copay') { 'scripts\athena-add-copay.js' } else { 'scripts\athena-add-pastdue.js' }
$nodeArgs = @($scriptRel, $PatientId)
if ($Type -eq 'copay') { $nodeArgs += $Copay }

$extra = if ($Type -eq 'copay') { ", copay `$$Copay" } else { "" }
Write-Host ("Running: node {0}  (patient {1}{2})" -f $scriptRel, $PatientId, $extra) -ForegroundColor Green
Push-Location $ProjectDir
try {
  & node @nodeArgs
  $code = $LASTEXITCODE
} finally { Pop-Location }

if ($code -ne 0) { throw "payment run failed (node exit $code). Check the screenshots folder in the Smoke Test project." }
Write-Host ("DONE: {0} added for patient {1}" -f $Type, $PatientId) -ForegroundColor Green
