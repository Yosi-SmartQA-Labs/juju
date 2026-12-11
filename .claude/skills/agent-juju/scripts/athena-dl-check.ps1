# READ-ONLY: show a patient's driver's licence data + whether a DL image exists in athena sandbox.
# Reuses athena-testdata auth (~/.claude/.athena.env + DPAPI secret). Never prints token, secret or image bytes.
# Usage: powershell -ExecutionPolicy Bypass -File athena-dl-check.ps1 -PatientId 77845 [-PracticeId 1959031]
param([Parameter(Mandatory)][string]$PatientId, [string]$PracticeId = '1959031')
$ErrorActionPreference = 'Stop'
$base = Join-Path $env:USERPROFILE '.claude'
$cfg = @{}
Get-Content (Join-Path $base '.athena.env') | ForEach-Object { if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*$') { $cfg[$matches[1]] = $matches[2] } }
$sec  = Get-Content (Join-Path $base 'secrets\athena_client_secret.txt') | ConvertTo-SecureString
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
try { $cs = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("$($cfg['ATHENA_CLIENT_ID']):$cs")); $cs = $null
$tok = (Invoke-RestMethod -Method Post -Uri $cfg['ATHENA_TOKEN_ENDPOINT'] -ContentType 'application/x-www-form-urlencoded' -Headers @{ Authorization = "Basic $b64" } -Body @{ grant_type = 'client_credentials'; scope = 'athena/service/Athenanet.MDP.*' }).access_token
$b64 = $null
$hdr = @{ Authorization = "Bearer $tok" }
$api = $cfg['ATHENA_API_BASE_URL']

$p = Invoke-RestMethod -Uri "$api/v1/$PracticeId/patients/$PatientId" -Headers $hdr
if ($p -is [array]) { $p = $p[0] }
$img = 'unknown'
try {
  $r = Invoke-WebRequest -UseBasicParsing -Uri "$api/v1/$PracticeId/patients/$PatientId/driverslicense" -Headers $hdr
  $j = $r.Content | ConvertFrom-Json
  $img = if ($j.image) { "PRESENT (base64 length $($j.image.Length))" } else { "ABSENT (HTTP $($r.StatusCode), no image)" }
} catch { $img = "ABSENT/ERROR: $($_.Exception.Message)" }
[pscustomobject]@{
  patientid                    = $PatientId
  driverslicensenumber         = $p.driverslicensenumber
  driverslicensestateid        = $p.driverslicensestateid
  driverslicenseexpirationdate = $p.driverslicenseexpirationdate
  driverslicense_image         = $img
  lastupdated                  = $p.lastupdated
} | Format-List
