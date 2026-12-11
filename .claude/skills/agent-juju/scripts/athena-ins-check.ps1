# READ-ONLY: list a patient's insurance policies (sequence, package, copays) in athena sandbox. Added 2026-12-09 (CTS-1727).
# Reuses athena-testdata auth (~/.claude/.athena.env + DPAPI secret). Never prints token or secret. Prints no member ids.
# Usage: powershell -ExecutionPolicy Bypass -File athena-ins-check.ps1 -PatientId 78055 [-PracticeId 1959031]
param([Parameter(Mandatory)][string]$PatientId, [string]$PracticeId = '1959031', [string[]]$AppointmentId = @())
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
$r = Invoke-RestMethod -Uri "$api/v1/$PracticeId/patients/$PatientId/insurances?showcancelled=false" -Headers $hdr
foreach ($i in $r.insurances) {
  $cp = @($i.copays | ForEach-Object { "$($_.copaytype)=$($_.copayamount)" }) -join '; '
  [pscustomobject]@{
    sequencenumber = $i.sequencenumber
    package        = "$($i.insurancepackageid) $($i.insuranceplanname)"
    eligibility    = $i.eligibilitystatus
    copays         = $cp
  }
}
# Optional: appointment-level copay (second writer of emr_appointment.copay_amount, AthenatoyosiTable 'copay')
foreach ($a in $AppointmentId) {
  try { $ap = Invoke-RestMethod -Uri "$api/v1/$PracticeId/appointments/$($a)?showinsurance=true" -Headers $hdr } catch { "appointment $($a): GET failed ($($_.Exception.Message))"; continue }
  if ($ap -is [array]) { $ap = $ap[0] }
  [pscustomobject]@{ appointmentid = $a; date = $ap.date; status = $ap.appointmentstatus; appt_copay = $ap.copay; insurances = (@($ap.insurances | ForEach-Object { "$($_.sequencenumber):$($_.insuranceplanname)" }) -join ', ') } | Format-List | Out-String -Width 200
}

